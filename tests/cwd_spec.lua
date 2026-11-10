local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq
local real = function(p) return vim.uv.fs_realpath(p) end

local tmp = vim.fn.tempname()
local function mk(path, lines)
  vim.fn.mkdir(vim.fs.dirname(tmp .. "/" .. path), "p")
  vim.fn.writefile(lines or { "x" }, tmp .. "/" .. path)
  return tmp .. "/" .. path
end
local start = vim.fn.getcwd()

test("opening a file in a git repo lcds window to repo root", function()
  vim.fn.mkdir(tmp .. "/repoA/.git", "p")
  vim.cmd("edit " .. mk("repoA/src/deep/a.lua"))
  eq(real(vim.fn.getcwd(0)), real(tmp .. "/repoA"))
  eq(vim.fn.haslocaldir(0), 1, "window-local, not global")
  eq(vim.fn.getcwd(-1, -1), start, "global cwd untouched")
end)

test("nearest marker wins (go.mod in subdir of repo)", function()
  vim.fn.mkdir(tmp .. "/mono/.git", "p")
  mk("mono/svc/go.mod")
  vim.cmd("edit " .. mk("mono/svc/main.go"))
  eq(real(vim.fn.getcwd(0)), real(tmp .. "/mono/svc"))
end)

test("split keeps its own project", function()
  vim.fn.mkdir(tmp .. "/repoB/.git", "p")
  vim.cmd("vsplit " .. mk("repoB/b.txt"))
  eq(real(vim.fn.getcwd(0)), real(tmp .. "/repoB"))
  vim.cmd("wincmd h") -- splitright: old window is on the left
  eq(real(vim.fn.getcwd(0)), real(tmp .. "/mono/svc"), "other window unchanged")
  vim.cmd("only")
end)

test("no marker: cwd unchanged", function()
  local before = vim.fn.getcwd(0)
  vim.cmd("edit " .. mk("loose/file.txt"))
  eq(vim.fn.getcwd(0), before)
end)

test("terminal / nofile buffers ignored", function()
  local before = vim.fn.getcwd(0)
  vim.cmd("enew | setlocal buftype=nofile")
  eq(vim.fn.getcwd(0), before)
end)

test("wiki dirs are roots (vimwiki_personal has no .git)", function()
  local root = require("core.root")
  eq(root.find(vim.fn.expand("~/vimwiki_personal/sub/x.md")), vim.fn.expand("~/vimwiki_personal"))
  eq(root.find(vim.fn.expand("~/vimwiki/diary/2026-01-01.md")), vim.fn.expand("~/vimwiki"))
end)

H.done()
