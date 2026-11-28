local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")

local notes = {}
vim.notify = function(m, l) notes[#notes + 1] = { m = m, l = l } end
local function last_note() return notes[#notes] or {} end

local function open_md(name, lines)
  local f = dir .. "/" .. name
  vim.fn.writefile(lines, f)
  vim.cmd("edit! " .. f)
  return f, f:gsub("%.md$", ".pdf")
end

test(":MakePdf exists", function() eq(vim.fn.exists(":MakePdf"), 2) end)

test(":MakePdf writes file.pdf next to the .md, in the background", function()
  local _, pdf = open_md("report.md", {
    "# Report Title", "", "| a | bb |", "|---|---|", "| long cell | x |", "",
    "- [x] done task", "- [ ] open task", "", "```lua", "local x = 1", "```",
  })
  eq(vim.bo.filetype, "vimwiki")
  notes = {}
  vim.cmd("MakePdf")
  eq(vim.uv.fs_stat(pdf), nil, "returned before the pdf exists (async)")
  assert(H.wait(30000, function() return last_note().m and last_note().m:find("wrote") end),
    "no 'wrote' notification: " .. vim.inspect(notes))
  assert(vim.uv.fs_stat(pdf), "pdf missing")
  local text = vim.fn.system({ "pdftotext", "-layout", pdf, "-" })
  assert(text:find("Report Title", 1, true), "heading missing:\n" .. text)
  assert(text:find("long cell", 1, true), "table cell missing:\n" .. text)
  assert(text:find("local x = 1", 1, true), "code missing:\n" .. text)
end)

test(":MakePdf refuses unsaved changes", function()
  local _, pdf = open_md("dirty.md", { "# d" })
  vim.api.nvim_buf_set_lines(0, 0, 0, false, { "new" })
  notes = {}
  vim.cmd("MakePdf")
  eq(last_note().l, vim.log.levels.ERROR)
  assert(last_note().m:find("save"), last_note().m)
  vim.wait(1500)
  eq(vim.uv.fs_stat(pdf), nil)
  vim.cmd("bwipe!")
end)

test(":MakePdf refuses a buffer with no file", function()
  vim.cmd("enew!")
  notes = {}
  vim.cmd("MakePdf")
  eq(last_note().l, vim.log.levels.ERROR)
end)

test(":MakePdf names a missing tool", function()
  local pdfmod = require("feat.pdf")
  local orig = pdfmod.pandoc
  pdfmod.pandoc = "no-such-pandoc"
  local _, pdf = open_md("missing.md", { "# m" })
  notes = {}
  vim.cmd("MakePdf")
  pdfmod.pandoc = orig
  eq(last_note().l, vim.log.levels.ERROR)
  assert(last_note().m:find("no-such-pandoc", 1, true), last_note().m)
  eq(vim.uv.fs_stat(pdf), nil)
end)

H.done()
