-- Buffer tabline: shown only with 2+ named listed buffers. Click to switch, middle-click to close.
local M = {}

local function listed(skip)
  return vim.tbl_filter(function(b)
    return b ~= skip and vim.bo[b].buflisted and vim.api.nvim_buf_get_name(b) ~= ""
  end, vim.api.nvim_list_bufs())
end

function M.render()
  local bufs, cur = listed(), vim.api.nvim_get_current_buf()
  local count = {}
  for _, b in ipairs(bufs) do
    local n = vim.fs.basename(vim.api.nvim_buf_get_name(b))
    count[n] = (count[n] or 0) + 1
  end
  local parts = {}
  for _, b in ipairs(bufs) do
    local path = vim.api.nvim_buf_get_name(b)
    local n = vim.fs.basename(path)
    if count[n] > 1 then n = vim.fs.basename(vim.fs.dirname(path)) .. "/" .. n end
    parts[#parts + 1] = ("%%%d@v:lua.require'feat.tabline'.click@%%#%s# %s%s %%T"):format(
      b, b == cur and "TabLineSel" or "TabLine", n:gsub("%%", "%%%%"), vim.bo[b].modified and " +" or "")
  end
  return table.concat(parts) .. "%#TabLineFill#"
end

function M.click(buf, _, button)
  if button == "l" then
    vim.api.nvim_set_current_buf(buf)
  elseif button == "m" then
    vim.cmd.bdelete(buf)
  end
end

vim.o.tabline = "%!v:lua.require'feat.tabline'.render()"

local function update(a)
  -- BufDelete/BufWipeout fire before the buffer is gone: don't count it
  local skip = (a.event == "BufDelete" or a.event == "BufWipeout") and a.buf or nil
  vim.o.showtabline = #listed(skip) > 1 and 2 or 0
end

vim.api.nvim_create_autocmd({ "BufAdd", "BufEnter", "BufFilePost", "BufDelete", "BufWipeout" }, {
  group = vim.api.nvim_create_augroup("tabline", { clear = true }),
  callback = update,
})
update({})

return M
