-- experimental in 0.12: floating cmdline + messages, replaces noice
vim.o.cmdheight = 0
local ui2 = require("vim._core.ui2")
ui2.enable({ msg = { targets = "msg" } })

-- ui2 pins the msg popup bottom-right, over the input/footer of a terminal split (pi).
-- Re-anchor it top-right after ui2 places it.
-- shortcut: wraps ui2.msg.set_pos (internal, 0.12); tests/cmdline_spec guards it.
if ui2.msg and not ui2.msg._top_wrapped then
  local set_pos = ui2.msg.set_pos
  ui2.msg.set_pos = function(tgt)
    set_pos(tgt)
    local win = ui2.wins and ui2.wins.msg
    if (tgt == nil or tgt == "msg") and win and vim.api.nvim_win_is_valid(win) and not vim.api.nvim_win_get_config(win).hide then
      vim.api.nvim_win_set_config(win, { relative = "editor", anchor = "NE", row = 0, col = vim.o.columns })
    end
  end
  ui2.msg._top_wrapped = true
end

-- transparent background: clear bg on every colorscheme load (Pmenu keeps its bg for readability)
local clear = {
  "Normal", "NormalNC", "NormalFloat", "FloatBorder", "FloatTitle", "SignColumn", "EndOfBuffer",
  "LineNr", "FoldColumn", "StatusLine", "StatusLineNC", "MsgArea", "WinSeparator", "TabLine", "TabLineFill",
}
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("transparent", { clear = true }),
  callback = function()
    for _, name in ipairs(clear) do
      local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
      hl.bg, hl.ctermbg = nil, nil
      vim.api.nvim_set_hl(0, name, hl)
    end
  end,
})

vim.cmd.colorscheme("catppuccin")
require("feat.statusline")
require("feat.cmdline")
