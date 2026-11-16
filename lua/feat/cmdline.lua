-- Centered floating cmdline on top of ui2 (noice-like), titled by command.
-- ui2's cmd window stays borderless so the completion pum anchors right under the text;
-- a separate frame window behind it draws the border + title.
-- shortcut: pokes ui2 internals (ui2.wins.cmd, experimental in 0.12); tests/cmdline_spec guards it.
local M = { frame = nil }
local ui2 = require("vim._core.ui2")

local titles = {
  find = "Find", Recent = "Recent", Keys = "Keys", Grep = "Grep", grep = "Grep",
  buffer = "Buffers", help = "Help", lua = "Lua", substitute = "Replace", Git = "Git",
}

local function title()
  local t = vim.fn.getcmdtype()
  if t == "/" or t == "?" then return " Search " end
  if t ~= ":" then return " Input " end
  local word = vim.fn.getcmdline():match("^[%s%d,.$'<>%%]*(%a+)")
  local full = word and vim.fn.fullcommand(word) or ""
  return " " .. (titles[full] or "Cmdline") .. " "
end

local function frame_buf()
  M.fbuf = M.fbuf and vim.api.nvim_buf_is_valid(M.fbuf) and M.fbuf or vim.api.nvim_create_buf(false, true)
  return M.fbuf
end

local function place()
  local cmd = ui2.wins and ui2.wins.cmd
  if not (cmd and vim.api.nvim_win_is_valid(cmd)) then return end
  local width = math.max(40, math.floor(vim.o.columns * 0.6))
  local row, col = math.floor(vim.o.lines / 2) - 1, math.floor((vim.o.columns - width) / 2)
  local height = math.max(1, vim.api.nvim_win_get_height(cmd))
  vim.api.nvim_win_set_config(cmd, { relative = "editor", row = row, col = col, width = width })
  local z = vim.api.nvim_win_get_config(cmd).zindex - 1
  local fcfg = {
    relative = "editor", row = row - 1, col = col - 1, width = width, height = height,
    border = "rounded", title = title(), title_pos = "center",
    style = "minimal", focusable = false, zindex = z, hide = false, noautocmd = true,
  }
  if M.frame and vim.api.nvim_win_is_valid(M.frame) then
    fcfg.noautocmd = nil
    vim.api.nvim_win_set_config(M.frame, fcfg)
  else
    M.frame = vim.api.nvim_open_win(frame_buf(), false, fcfg)
  end
end

-- ui2 looks handlers up per event (M.cmd[event]), so wrapping cmdline_show takes effect.
-- firstc dropped: the frame title already says Search/Cmdline/...
-- cmdheight kept at 0: ui2 sets it to 1 on cmdline open, which resizes every window
-- and sends SIGWINCH to terminals (pi redraws its footer one row up). Skip that write.
-- shortcut: matches ui2's only vim._with({noautocmd, o={splitkeep}}) call in 0.12; tests/cmdline_spec guards it.
-- shortcut: dropping firstc also drops ui2's vimscript highlight of ':' lines (it keys on a leading ':').
if ui2.cmd and not ui2.cmd._float_wrapped then
  local show = ui2.cmd.cmdline_show
  ui2.cmd.cmdline_show = function(content, pos, _, ...)
    local with = vim._with
    vim._with = function(ctx, f)
      if ctx.noautocmd and ctx.o and ctx.o.splitkeep and not ctx.win then return end
      return with(ctx, f)
    end
    local ok, err = pcall(show, content, pos, "", ...)
    vim._with = with
    if not ok then error(err) end
  end
  ui2.cmd._float_wrapped = true
end

local g = vim.api.nvim_create_augroup("float_cmdline", { clear = true })
vim.api.nvim_create_autocmd({ "CmdlineEnter", "CmdlineChanged" }, { group = g, callback = place })
vim.api.nvim_create_autocmd("CmdlineLeave", {
  group = g,
  callback = function()
    if M.frame and vim.api.nvim_win_is_valid(M.frame) then vim.api.nvim_win_set_config(M.frame, { hide = true }) end
  end,
})

return M
