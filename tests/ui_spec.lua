local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq
local sl = require("feat.statusline")
local function render() return vim.api.nvim_eval_statusline(sl.render(), { maxwidth = 200 }).str end

test("ui2 enabled (floating msgs/cmdline, cmdheight 0)", function()
  eq(require("vim._core.ui2").cfg.enable, true)
  eq(vim.o.cmdheight, 0)
end)

test("colorscheme set, no plugin", function()
  assert(vim.g.colors_name and vim.g.colors_name ~= "default", tostring(vim.g.colors_name))
end)

test("statusline uses module", function()
  eq(vim.o.statusline, "%!v:lua.require'feat.statusline'.render()")
end)

test("render: mode, file, position", function()
  vim.cmd("enew")
  vim.api.nvim_buf_set_name(0, vim.fn.tempname() .. "/foo.lua")
  vim.bo.filetype = "lua"
  local s = render()
  assert(s:find("NORMAL"), s)
  assert(s:find("foo.lua", 1, true), s)
  assert(s:find(" lua ", 1, true), s)
  assert(s:find("%d+:%d+ $"), s)
end)

test("render: modified flag", function()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "x" })
  assert(render():find("[+]", 1, true), render())
end)

test("render: git branch via vim.b.git_branch", function()
  vim.b.git_branch = "feat/x"
  assert(render():find("feat/x", 1, true), render())
end)

test("git branch detected on BufEnter in a repo", function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.system({ "git", "init", "-q", "-b", "trunk", dir }):wait()
  vim.fn.writefile({ "x" }, dir .. "/a.txt")
  vim.cmd("edit " .. dir .. "/a.txt")
  H.wait(2000, function() return vim.b.git_branch ~= nil end)
  eq(vim.b.git_branch, "trunk")
end)

test("render: diagnostics counts", function()
  local ns = vim.api.nvim_create_namespace("t")
  vim.diagnostic.set(ns, 0, { { lnum = 0, col = 0, message = "e", severity = 1 }, { lnum = 0, col = 0, message = "w", severity = 2 } })
  local s = render()
  assert(s:find("E:1", 1, true) and s:find("W:1", 1, true), s)
end)

test("render: lsp progress shown then cleared", function()
  vim.api.nvim_exec_autocmds("LspProgress", { pattern = "begin", data = { client_id = 1, params = { value = { kind = "begin", title = "indexing", percentage = 40 } } } })
  assert(render():find("indexing 40%", 1, true), render())
  vim.api.nvim_exec_autocmds("LspProgress", { pattern = "end", data = { client_id = 1, params = { value = { kind = "end" } } } })
  assert(not render():find("indexing", 1, true), render())
end)

test("render is fast (<50us)", function()
  local N, t = 2000, vim.uv.hrtime()
  for _ = 1, N do sl.render() end
  local us = (vim.uv.hrtime() - t) / N / 1000
  io.stdout:write(string.format("     render %.1f us\n", us))
  assert(us < 50, us)
end)

test("statusline shows the macro being recorded", function()
  local seen
  local id = vim.api.nvim_create_autocmd("RecordingEnter", { callback = function() seen = render() end })
  H.feed("qk")
  local during = render()
  H.feed("q")
  vim.api.nvim_del_autocmd(id)
  assert(seen and seen:find("@k", 1, true), "on RecordingEnter: " .. tostring(seen))
  assert(during:find("@k", 1, true), "while recording: " .. during)
  assert(not render():find("@k", 1, true), "after q: " .. render())
end)

H.done()
