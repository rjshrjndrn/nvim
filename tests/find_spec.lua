local H = dofile("tests/helper.lua")
local test, eq, map = H.test, H.eq, H.map
local find = require("feat.find")

local root = vim.fn.tempname()
vim.fn.mkdir(root .. "/src/deep", "p")
vim.fn.mkdir(root .. "/.git", "p")
vim.fn.mkdir(root .. "/node_modules/x", "p")
vim.fn.writefile({ "needle here" }, root .. "/src/deep/alpha.lua")
vim.fn.writefile({ "nothing" }, root .. "/src/beta.go")
vim.fn.writefile({ "needle" }, root .. "/node_modules/x/ignored.js")
vim.fn.writefile({ "node_modules/" }, root .. "/.gitignore")
vim.cmd.cd(root)

test("cmdline autocompletion wired", function()
  eq(vim.o.findfunc, "v:lua.require'feat.find'.files")
  eq(vim.o.wildmode, "noselect:lastused,full")
  assert(vim.o.wildoptions:find("pum"), vim.o.wildoptions)
  assert(#vim.api.nvim_get_autocmds({ event = "CmdlineChanged", group = "find" }) > 0, "wildtrigger autocmd")
end)

test("files: rg list, respects .gitignore, fuzzy match", function()
  local all = find.files("", false)
  table.sort(all)
  eq(all, { ".gitignore", "src/beta.go", "src/deep/alpha.lua" })
  eq(find.files("alp", false)[1], "src/deep/alpha.lua")
end)

test(":find with fuzzy arg opens first match on <CR>", function()
  H.feed(":find dalph<CR>")
  eq(vim.fn.expand("%:."), "src/deep/alpha.lua")
end)

test("grep: rg results as qf-style lines, needs 2+ chars", function()
  eq(find.grep("n"), {})
  local r = find.grep("needle")
  eq(#r, 1)
  assert(r[1]:find("^src/deep/alpha.lua:1:1:needle here"), r[1])
end)

test(":Grep file:l:c:text (picked) jumps there", function()
  vim.cmd("enew")
  vim.cmd("Grep src/deep/alpha.lua:1:8:needle here")
  eq(vim.fn.expand("%:."), "src/deep/alpha.lua")
  eq(vim.api.nvim_win_get_cursor(0), { 1, 7 })
end)

test(":Grep pattern (nothing picked) jumps to first + fills quickfix", function()
  vim.cmd("enew")
  vim.cmd("Grep needle")
  eq(vim.fn.expand("%:."), "src/deep/alpha.lua")
  eq(#vim.fn.getqflist(), 1)
end)

test("keymaps", function()
  -- <leader><leader> would make every <leader> key wait timeoutlen for a second <Space>
  assert(not map("n", "<leader><leader>"), "<leader><leader> must stay unmapped")
  for _, k in ipairs({ "<leader>ff", "<leader>fr", "<leader>fb", "<leader>/", "<leader>sw" }) do
    assert(map("n", k), k)
  end
end)

test("recent: oldfiles that exist, cwd files shown relative", function()
  local r = find.recent("", false)
  assert(vim.tbl_contains(r, "src/deep/alpha.lua"), vim.inspect(r))
end)

test("recent: sees files opened in other nvims after this one started", function()
  local shada = vim.fn.tempname() .. ".shada"
  local other = vim.fn.tempname() .. "-elsewhere.txt"
  vim.fn.writefile({ "x" }, other)
  -- default 'shada' skips /tmp (r/tmp/), where tempname() lives
  vim.fn.system({ "nvim", "--headless", "--clean", "--cmd", "set shada='100", "-i", shada, other, "-c", "q" })
  eq(vim.v.shell_error, 0)
  local reg = vim.fn.getreg("a")
  find.shada = shada
  vim.api.nvim_exec_autocmds("CmdlineEnter", { pattern = ":" }) -- drops the per-cmdline cache
  local r = find.recent("", false)
  find.shada = nil
  assert(vim.tbl_contains(r, vim.fn.fnamemodify(other, ":~")), vim.inspect(r))
  eq(vim.fn.getreg("a"), reg, "registers untouched")
end)

test("recent: unreadable shada falls back to v:oldfiles", function()
  find.shada = "/nonexistent/x.shada"
  vim.api.nvim_exec_autocmds("CmdlineEnter", { pattern = ":" })
  local r = find.recent("", false)
  find.shada = nil
  assert(vim.tbl_contains(r, "src/deep/alpha.lua"), vim.inspect(r))
end)

test("recent: newest first across all dirs, cwd files not pulled ahead", function()
  local shada = vim.fn.tempname() .. ".shada"
  local other = vim.fn.tempname() .. "-newer.txt"
  vim.fn.writefile({ "x" }, other)
  local function open(f)
    vim.fn.system({ "nvim", "--headless", "--clean", "--cmd", "set shada='100", "-i", shada, f, "-c", "q" })
  end
  vim.fn.writefile({ "x" }, root .. "/src/gamma.txt")
  open(root .. "/src/gamma.txt") -- older, inside cwd, never opened as a buffer here
  vim.wait(1100) -- shada timestamps are in seconds
  open(other) -- newer, outside cwd
  find.shada = shada
  vim.api.nvim_exec_autocmds("CmdlineEnter", { pattern = ":" })
  local r = find.recent("", false)
  find.shada = nil
  local io_, ic = vim.fn.index(r, vim.fn.fnamemodify(other, ":~")), vim.fn.index(r, "src/gamma.txt")
  assert(io_ >= 0 and ic >= 0, vim.inspect(r))
  assert(io_ < ic, "newer outside file should come first: " .. vim.inspect(r))
end)

H.done()
