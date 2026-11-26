local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq
require("feat.wikifold")

local lines = {
  "**Title A**",            -- 1  no fold
  "- item",                 -- 2  no fold
  "  <details>",            -- 3  details 3-9, inside a list item
  "  <summary>S</summary>", -- 4
  "  - sub",                -- 5
  "  <details>",            -- 6  nested details 6-8
  "  <summary>T</summary>", -- 7
  "  </details>",           -- 8
  "  </details>",           -- 9
  "## Heading",             -- 10 no fold
  "```bash",                -- 11 no fold
  "# comment",              -- 12
  "```",                    -- 13
}

local function fixture()
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.filetype = "vimwiki"
  vim.cmd("normal! zx")
end

-- open everything, close the innermost fold at lnum, return its range
local function fold_at(lnum)
  vim.cmd("normal! zR")
  vim.api.nvim_win_set_cursor(0, { lnum, 0 })
  pcall(vim.cmd, "normal! zc") -- E490 when there is no fold
  return { vim.fn.foldclosed(lnum), vim.fn.foldclosedend(lnum) }
end

test("opens fully closed (foldlevel 0)", function()
  fixture()
  eq(vim.wo.foldlevel, 0)
  eq(vim.fn.foldclosed(5), 3)
end)

test("details folds exactly its own lines", function()
  fixture()
  eq(fold_at(3), { 3, 9 })
  eq(fold_at(5), { 3, 9 }, "list item inside details does not fold")
end)

test("nested details nests", function()
  fixture()
  eq(fold_at(6), { 6, 8 })
  vim.cmd("normal! zc")
  eq(vim.fn.foldclosed(6), 3, "outer closes around inner")
end)

test("headings, bold titles, lists, code do not fold", function()
  fixture()
  for _, l in ipairs({ 1, 2, 10, 11, 12 }) do eq(fold_at(l), { -1, -1 }, "line " .. l) end
end)

test("summary as fold text", function()
  fixture()
  vim.v.foldstart, vim.v.foldend = 3, 9 -- foldtext reads these
  eq(_G.VimwikiFoldText()[1][1], "  S")
end)

test("fast: <3ms per edit on a 2000-line wiki page", function()
  vim.cmd("enew!")
  local l = {}
  for i = 1, 400 do vim.list_extend(l, { "## H" .. i, "<details>", "<summary>s</summary>", "x", "</details>" }) end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, l)
  vim.bo.filetype = "vimwiki"
  local t = vim.uv.hrtime()
  for _ = 1, 10 do
    vim.api.nvim_buf_set_lines(0, 1000, 1000, false, { "x" })
    _G.VimwikiFold(1)
  end
  local ms = (vim.uv.hrtime() - t) / 1e7
  assert(ms < 3, ("%.2f ms"):format(ms))
end)

local tasks = {
  "## Todo",               -- 1
  "- [ ] open a",          -- 2
  "- [x] done 1",          -- 3  done run 3-8
  "  - [x] sub",           -- 4
  "  note under done",     -- 5
  "",                      -- 6
  "- [x] done 2",          -- 7
  "- [X] done 3",          -- 8
  "",                      -- 9  trailing blank stays visible
  "- [ ] open b",          -- 10
  "  - [x] child done",    -- 11 done run 11-12 under an open task
  "  - [x] child done 2",  -- 12
  "  - [ ] child open",    -- 13
  "  - [x] lone done",     -- 14 single line: no fold, it would save nothing
  "<details>",             -- 15 details 15-19
  "<summary>S</summary>",  -- 16
  "1. [x] in details",     -- 17 done run 17-18 inside details
  "2. [x] in details 2",   -- 18
  "</details>",            -- 19
}

local function task_fixture()
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, tasks)
  vim.bo.filetype = "vimwiki"
  vim.cmd("normal! zx")
end

test("done tasks: a run (with children, notes, blank lines) is one fold", function()
  task_fixture()
  eq(fold_at(3), { 3, 8 })
  eq(fold_at(5), { 3, 8 }, "note under a done task")
  for _, l in ipairs({ 1, 2, 9, 10, 13, 14 }) do eq(fold_at(l), { -1, -1 }, "line " .. l) end
end)

test("done tasks: done children of an open task fold, the open task stays", function()
  task_fixture()
  eq(fold_at(11), { 11, 12 })
  eq(fold_at(10), { -1, -1 })
end)

test("done tasks inside details nest in the details fold", function()
  task_fixture()
  eq(fold_at(17), { 17, 18 })
  vim.cmd("normal! zc")
  eq(vim.fn.foldclosed(17), 15)
end)

test("done tasks start folded, open tasks stay visible", function()
  task_fixture()
  eq(vim.fn.foldclosed(4), 3)
  eq(vim.fn.foldclosed(12), 11)
  for _, l in ipairs({ 2, 10, 13 }) do eq(vim.fn.foldclosed(l), -1, "line " .. l) end
end)

test("done fold text: count of done tasks, indent kept", function()
  task_fixture()
  vim.v.foldstart, vim.v.foldend = 3, 8
  eq(_G.VimwikiFoldText()[1][1], "✓ 3 done")
  vim.v.foldstart, vim.v.foldend = 11, 12
  eq(_G.VimwikiFoldText()[1][1], "  ✓ 2 done")
end)

test("folds close again when a wiki buffer is shown again", function()
  vim.o.foldlevelstart = 99
  local a, b = vim.fn.tempname() .. ".md", vim.fn.tempname() .. ".txt"
  vim.fn.writefile(lines, a)
  vim.fn.writefile({ "x" }, b)
  vim.cmd("edit " .. a)
  vim.bo.filetype = "vimwiki"
  vim.cmd("normal! zx")
  eq(vim.fn.foldclosed(5), 3, "first open")
  vim.cmd("edit " .. b)
  vim.cmd("edit #")
  eq(vim.bo.filetype, "vimwiki")
  eq(vim.wo.foldlevel, 0)
  eq(vim.fn.foldclosed(5), 3, "after coming back")
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  vim.cmd("normal! zo")
  vim.api.nvim_buf_set_lines(0, 0, 0, false, { "edit" })
  eq(vim.fn.foldclosed(6), -1, "a fold opened with zo stays open while editing")
  vim.cmd("%bwipe!")
end)

H.done()
