-- experimental in 0.12: floating cmdline + messages, replaces noice
vim.o.cmdheight = 0
require("vim._core.ui2").enable({ msg = { targets = "msg" } })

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
