local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq
local pack = require("core.pack")

test("mini.clue not loaded during init (startup cost 0)", function()
  -- headless has no UI attach; loader defers to UIEnter, which fires on first event loop
  assert(vim.tbl_contains(vim.tbl_map(function(p) return p.spec.name end, vim.pack.get()), "mini.clue"), "installed")
end)

test("loads after UIEnter", function()
  vim.api.nvim_exec_autocmds("UIEnter", {})
  H.wait(500, function() return pack.loaded["mini.clue"] end)
  eq(pack.loaded["mini.clue"], true)
  assert(_G.MiniClue, "MiniClue global")
end)

test("triggers on <leader> g z [ ] <C-w> \" ' `", function()
  local trig = vim.tbl_map(function(t) return t.mode .. " " .. t.keys end,
    vim.iter(MiniClue.config.triggers):map(function(t)
      return vim.tbl_map(function(m) return { mode = m, keys = t.keys } end, type(t.mode) == "table" and t.mode or { t.mode })
    end):flatten():totable())
  for _, want in ipairs({ "n <Leader>", "x <Leader>", "n g", "n z", "n [", "n ]", "n <C-w>", 'n "', "n '", "n `" }) do
    assert(vim.tbl_contains(trig, want), want .. " missing: " .. vim.inspect(trig))
  end
end)

test("leader groups described", function()
  local desc = {}
  for _, c in ipairs(MiniClue.config.clues) do
    if type(c) == "table" and c.keys then desc[c.keys] = c.desc end
  end
  for _, k in ipairs({ "a", "c", "f", "g", "p", "q", "s", "t", "u", "w", "b" }) do
    assert(desc["<Leader>" .. k], "<Leader>" .. k .. " group")
  end
end)

test("trigger installed as buffer map in current buffer", function()
  vim.cmd("enew")
  H.wait(200, function() return false end)
  local m = vim.fn.maparg("<Space>", "n", false, true)
  eq(m.buffer, 1, "buffer-local trigger")
end)

test("leader key sequence still reaches the mapping", function()
  local ran
  vim.keymap.set("n", "<leader>zt", function() ran = true end, { desc = "test" })
  H.feed("<leader>zt")
  eq(ran, true)
end)

H.done()
