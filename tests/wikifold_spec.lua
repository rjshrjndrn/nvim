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

H.done()
