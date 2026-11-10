-- vimwiki folds: <details> blocks only, <summary> shown as fold text.
vim.api.nvim_set_hl(0, "VimwikiFoldSummary", { italic = true, bold = true, fg = "#c0caf5" })
vim.api.nvim_set_hl(0, "VimwikiFoldInfo", { fg = "#565f89", italic = true })

local cache = {} -- buf -> { tick, levels }

-- one line scan, no treesitter: a markdown re-parse costs ~20ms per keystroke on a 60KB page.
-- Only <details> folds: heading/list folds overlapped <details> ranges and cut them short.
local function compute(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local ranges, stack = {}, {}
  for i, l in ipairs(lines) do
    if l:match("^%s*<details[%s>]") then
      stack[#stack + 1] = i
    elseif l:match("^%s*</details>") and #stack > 0 then
      ranges[#ranges + 1] = { table.remove(stack), i }
    end
  end

  -- level = ranges covering the line; ">N" where a range starts
  local levels, opens = {}, {}
  for _, r in ipairs(ranges) do
    for i = r[1], r[2] do levels[i] = (levels[i] or 0) + 1 end
    opens[r[1]] = true
  end
  for i = 1, #lines do
    local n = levels[i] or 0
    levels[i] = opens[i] and (">" .. n) or tostring(n)
  end
  return levels
end

function _G.VimwikiFold(lnum)
  local buf = vim.api.nvim_get_current_buf()
  local tick = vim.b[buf].changedtick
  local c = cache[buf]
  if not c or c.tick ~= tick then
    c = { tick = tick, levels = compute(buf) }
    cache[buf] = c
  end
  return c.levels[lnum] or "0"
end

function _G.VimwikiFoldText()
  local fs, fe = vim.v.foldstart, vim.v.foldend
  local line = vim.fn.getline(fs)
  local info = { "  > " .. (fe - fs + 1) .. " lines ", "VimwikiFoldInfo" }
  if line:match("<details") then
    local indent = line:match("^(%s*)") or ""
    for i = fs + 1, math.min(fs + 3, fe) do
      local summary = vim.fn.getline(i):match("<summary>(.-)</summary>")
      if summary then return { { indent .. summary, "VimwikiFoldSummary" }, info } end
    end
    return { { indent .. "<details>", "VimwikiFoldSummary" }, info }
  end
  return { { line .. " ", "Normal" }, info }
end

local function apply(buf, keep_level)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    vim.wo[win].foldmethod = "expr"
    vim.wo[win].foldexpr = "v:lua.VimwikiFold(v:lnum)"
    vim.wo[win].foldtext = "v:lua.VimwikiFoldText()"
    if not keep_level then vim.wo[win].foldlevel = 0 end
  end
end

local g = vim.api.nvim_create_augroup("wikifold", { clear = true })
vim.api.nvim_create_autocmd("FileType", { group = g, pattern = "vimwiki", callback = function(a) apply(a.buf) end })
vim.api.nvim_create_autocmd("BufWipeout", { group = g, callback = function(a) cache[a.buf] = nil end })
-- buffers that already have the filetype: the one that triggered the lazy load, or all of
-- them on :Reload (core/options resets foldexpr). Open windows keep their fold state.
for _, b in ipairs(vim.api.nvim_list_bufs()) do
  if vim.bo[b].filetype == "vimwiki" then
    cache[b] = nil
    apply(b, b ~= vim.api.nvim_get_current_buf() or vim.wo.foldexpr == "v:lua.VimwikiFold(v:lnum)")
  end
end
