local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq
local pack = require("core.pack")

-- fake local plugin: plugin/ file sets a global, defines a command and a map
local function fake(name)
  local dir = vim.fn.tempname() .. "/" .. name
  vim.fn.mkdir(dir .. "/plugin", "p")
  vim.fn.writefile({
    ("vim.g.%s_loaded = (vim.g.%s_loaded or 0) + 1"):format(name, name),
    ("vim.api.nvim_create_user_command('%sCmd', function(a) vim.g.%s_args = a.args end, { nargs = '*' })"):format(name:sub(1, 1):upper() .. name:sub(2), name),
    ("vim.keymap.set('n', '<leader>z%s', function() vim.g.%s_key = true end)"):format(name:sub(1, 1), name),
  }, dir .. "/plugin/" .. name .. ".lua")
  return dir
end

test("not loaded until triggered", function()
  pack.lazy({ dir = fake("alpha"), cmd = { "AlphaCmd" } })
  eq(vim.g.alpha_loaded, nil)
end)

test("cmd trigger loads once and replays args", function()
  vim.cmd("AlphaCmd hello world")
  eq(vim.g.alpha_loaded, 1)
  eq(vim.g.alpha_args, "hello world")
  vim.cmd("AlphaCmd again")
  eq(vim.g.alpha_loaded, 1, "loaded once")
end)

test("key trigger loads and replays the key", function()
  pack.lazy({ dir = fake("bravo"), keys = { "<leader>zb" } })
  eq(vim.g.bravo_loaded, nil)
  H.feed("<leader>zb")
  eq(vim.g.bravo_loaded, 1)
  eq(vim.g.bravo_key, true)
end)

test("key with rhs: loads then runs rhs", function()
  local ran
  pack.lazy({ dir = fake("charlie"), keys = { { "<leader>zx", function() ran = vim.g.charlie_loaded end, desc = "x" } } })
  eq(vim.fn.maparg("<leader>zx", "n", false, true).desc, "x")
  H.feed("<leader>zx")
  eq(ran, 1, "rhs ran after load")
end)

test("key with string rhs keeps working after load", function()
  pack.lazy({ dir = fake("golf"), keys = { { "<leader>zg", "<cmd>let g:golf_rhs = get(g:, 'golf_rhs', 0) + 1<CR>" } } })
  H.feed("<leader>zg")
  eq(vim.g.golf_loaded, 1)
  eq(vim.g.golf_rhs, 1, "first press")
  H.feed("<leader>zg")
  eq(vim.g.golf_rhs, 2, "second press")
end)

test("specs registry by name", function()
  assert(pack.specs.alpha, "alpha spec")
end)

test("event + pattern trigger, config runs after plugin/ files", function()
  local seen
  pack.lazy({
    dir = fake("delta"),
    event = { "BufReadPre", "BufNewFile" },
    pattern = "*.dlt",
    config = function() seen = vim.g.delta_loaded end,
  })
  vim.cmd("edit " .. vim.fn.tempname() .. ".txt")
  eq(vim.g.delta_loaded, nil, "other pattern")
  vim.cmd("edit " .. vim.fn.tempname() .. ".dlt")
  eq(vim.g.delta_loaded, 1)
  eq(seen, 1)
end)

test("User PackLoad fires with name", function()
  local got
  vim.api.nvim_create_autocmd("User", { pattern = "PackLoad", once = true, callback = function(a) got = a.data end })
  pack.lazy({ dir = fake("echo"), cmd = "EchoCmd" })
  vim.cmd("EchoCmd")
  eq(got, "echo")
end)

H.done()
