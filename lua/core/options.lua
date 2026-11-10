local o = vim.o

-- ui
o.number = true
o.relativenumber = false
o.signcolumn = "yes"
o.cursorline = true
o.laststatus = 3
o.showmode = false
o.winborder = "rounded"
o.pumheight = 12
o.scrolloff = 4
o.sidescrolloff = 8
o.smoothscroll = true
o.splitright = true
o.splitbelow = true
o.splitkeep = "screen"
o.wrap = false
o.linebreak = true
o.list = true
o.listchars = "tab:» ,trail:·,nbsp:␣"
o.fillchars = "eob: ,fold: ,foldopen:v,foldclose:>,foldsep: "
o.termguicolors = true
o.confirm = true
o.mouse = "a"

-- editing
o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.shiftround = true
o.smartindent = true
o.ignorecase = true
o.smartcase = true
o.inccommand = "split"
o.virtualedit = "block"
o.undofile = true
o.undolevels = 10000
o.clipboard = "" -- explicit "+ maps only
o.jumpoptions = "view"

-- timing
o.timeoutlen = 1000
o.ttimeoutlen = 0
o.updatetime = 100

-- folds: treesitter where a parser exists, LSP may override per buffer
o.foldmethod = "expr"
o.foldexpr = "v:lua.vim.treesitter.foldexpr()"
o.foldtext = ""
o.foldlevelstart = 99

-- search/grep
o.grepprg = "rg --vimgrep --smart-case"
o.grepformat = "%f:%l:%c:%m"

vim.opt.diffopt:append({ "vertical", "algorithm:patience", "iwhite", "hiddenoff" })
o.shada = "!,'1000,<100,s50,h"

vim.diagnostic.config({
  virtual_text = { current_line = true },
  severity_sort = true,
  float = { border = "rounded", source = true },
  signs = { text = { "E", "W", "I", "H" } },
})

if vim.g.neovide then
  vim.g.neovide_cursor_animation_length = 0.05
  vim.g.neovide_cursor_trail_size = 0.05
  vim.g.neovide_scale_factor = 1.0
  vim.g.neovide_transparency = 0.8
  vim.g.neovide_window_blurred = true
  vim.g.neovide_fullscreen = true
  o.linespace = 5
  o.guifont = "JetBrainsMono Nerd Font:h14"
end
