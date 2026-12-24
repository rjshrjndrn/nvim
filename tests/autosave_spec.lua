local H = dofile("tests/helper.lua")
local test, eq, feed, wait, map = H.test, H.eq, H.feed, H.wait, H.map

local tmp = vim.fn.tempname()
local wiki, other = tmp .. "/vimwiki", tmp .. "/project"
vim.fn.mkdir(wiki, "p")
vim.fn.mkdir(other, "p")

local notes = {}
vim.notify = function(m) notes[#notes + 1] = m end

local ok, autosave = pcall(require, "feat.autosave")
if ok then autosave.dir = wiki end

local function open(path)
  vim.fn.writefile({ "one", "two", "three" }, path)
  vim.cmd("edit! " .. path)
end
local function on_disk(path) return vim.fn.readfile(path) end

test("module loads, yoa mapped", function()
  assert(ok, tostring(autosave))
  assert(map("n", "yoa"), "yoa missing")
end)

test("only ~/vimwiki is a wiki dir, not ~/vimwiki_personal", function()
  local home = vim.fn.expand("~")
  eq(package.loaded["feat.autosave"].is_wiki(home .. "/vimwiki/x.md", home .. "/vimwiki"), true)
  eq(package.loaded["feat.autosave"].is_wiki(home .. "/vimwiki/a/b.md", home .. "/vimwiki"), true)
  eq(package.loaded["feat.autosave"].is_wiki(home .. "/vimwiki_personal/x.md", home .. "/vimwiki"), false)
  eq(package.loaded["feat.autosave"].is_wiki(home .. "/notes/x.md", home .. "/vimwiki"), false)
end)

test("wiki file: normal-mode change saves after the debounce", function()
  local f = wiki .. "/a.md"
  open(f)
  feed("dd")
  -- headless: TextChanged only fires when the main loop waits for a key
  vim.api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
  eq(vim.bo.modified, true)
  wait(500, function() return false end)
  eq(vim.bo.modified, true, "saved before the 1s debounce")
  assert(wait(3000, function() return not vim.bo.modified end), "not saved")
  eq(on_disk(f), { "two", "three" })
end)

test("wiki file: InsertLeave saves", function()
  local f = wiki .. "/sub/b.md"
  vim.fn.mkdir(wiki .. "/sub", "p")
  open(f)
  feed("Ozero<Esc>")
  assert(wait(500, function() return not vim.bo.modified end), "not saved")
  eq(on_disk(f)[1], "zero")
end)

test("file outside the wiki: no autosave", function()
  local f = other .. "/c.md"
  open(f)
  feed("dd")
  feed("Ozero<Esc>")
  wait(1500, function() return false end)
  eq(vim.bo.modified, true)
  eq(on_disk(f), { "one", "two", "three" })
  vim.cmd("edit!")
end)

test("BufLeave saves the wiki buffer you leave", function()
  local f = wiki .. "/d.md"
  open(f)
  vim.api.nvim_buf_set_lines(0, 0, 1, false, { "changed" })
  vim.cmd("enew")
  eq(on_disk(f)[1], "changed")
end)

test("yoa switches autosave for the current buffer only", function()
  local f, g = other .. "/e.md", wiki .. "/f.md"
  open(f)
  feed("yoa")
  eq(notes[#notes], "autosave on")
  feed("Ozero<Esc>")
  assert(wait(500, function() return not vim.bo.modified end), "yoa on did not save")
  eq(on_disk(f)[1], "zero")

  open(g)
  feed("yoa")
  eq(notes[#notes], "autosave off")
  feed("Ozero<Esc>")
  wait(1500, function() return false end)
  eq(vim.bo.modified, true, "yoa off still saved")
  vim.cmd("edit!")

  open(other .. "/h.md")
  feed("Ozero<Esc>")
  wait(300, function() return false end)
  eq(vim.bo.modified, true, "yoa leaked to another buffer")
  vim.cmd("edit!")
end)

test("statusline shows 'autosave' only where it is on", function()
  local sl = require("feat.statusline")
  local function bar() return vim.api.nvim_eval_statusline(sl.render(), { maxwidth = 200 }).str end
  open(wiki .. "/s.md")
  assert(bar():find("autosave"), "wiki: " .. bar())
  feed("yoa")
  assert(not bar():find("autosave"), "after yoa off: " .. bar())
  open(other .. "/s.md")
  assert(not bar():find("autosave"), "outside wiki: " .. bar())
  feed("yoa")
  assert(bar():find("autosave"), "after yoa on: " .. bar())
end)

test(":Autosave toggles like yoa", function()
  eq(vim.fn.exists(":Autosave"), 2)
  open(other .. "/cmd.md")
  vim.cmd("Autosave")
  eq(notes[#notes], "autosave on")
  eq(package.loaded["feat.autosave"].enabled(0), true)
  vim.cmd("Autosave")
  eq(notes[#notes], "autosave off")
  eq(package.loaded["feat.autosave"].enabled(0), false)
end)

test("buffers that are not real files never save", function()
  vim.cmd("enew")
  vim.bo.buftype = "nofile"
  vim.b.autosave = true
  feed("Ozero<Esc>")
  vim.cmd("enew")
  local ro = wiki .. "/ro.md"
  open(ro)
  vim.bo.readonly = true
  feed("Ozero<Esc>")
  wait(1500, function() return false end)
  eq(on_disk(ro), { "one", "two", "three" })
  vim.cmd("edit!")
end)

H.done()
