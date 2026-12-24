-- Autosave: on for files under ~/vimwiki, off elsewhere. `yoa` / :Autosave switch it per buffer.
-- Never saves while you type in insert mode.
local M = { dir = vim.fn.expand("~/vimwiki") }

function M.is_wiki(path, dir) return path:sub(1, #dir + 1) == dir .. "/" end

-- b:autosave set by yoa wins, else the path decides
local function enabled(buf)
  buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
  local v = vim.b[buf].autosave
  if v ~= nil then return v end
  return M.is_wiki(vim.api.nvim_buf_get_name(buf), M.dir)
end

local function save(buf)
  local bo = vim.bo[buf]
  if not vim.api.nvim_buf_is_valid(buf) or not enabled(buf) or not bo.modified then return end
  if bo.buftype ~= "" or bo.readonly or not bo.modifiable or vim.api.nvim_buf_get_name(buf) == "" then return end
  vim.api.nvim_buf_call(buf, function() pcall(vim.cmd, "silent lockmarks update") end)
end

local timer = assert(vim.uv.new_timer())
local g = vim.api.nvim_create_augroup("autosave", { clear = true })
vim.api.nvim_create_autocmd("TextChanged", {
  group = g,
  callback = function(ev)
    timer:stop()
    timer:start(1000, 0, vim.schedule_wrap(function() save(ev.buf) end))
  end,
})
vim.api.nvim_create_autocmd({ "InsertLeave", "BufLeave", "FocusLost" }, {
  group = g,
  callback = function(ev) save(ev.buf) end,
})

local function toggle()
  vim.b.autosave = not enabled(0)
  vim.notify("autosave " .. (vim.b.autosave and "on" or "off"))
  vim.cmd.redrawstatus()
end
vim.keymap.set("n", "yoa", toggle, { desc = "Toggle autosave (buffer)" })
vim.api.nvim_create_user_command("Autosave", toggle, { desc = "Toggle autosave (buffer)" })

M.enabled = enabled
return M
