-- nvim-revamped: native nvim 0.12, no framework.
--   NVIM_APPNAME=nvim-revamped nvim
vim.loader.enable()
require("feat.ui")
require("feat.tabline")

vim.g.mapleader = " "
vim.g.maplocalleader = ","

require("core.reload") -- first: :Reload must survive an error further down
require("core.options")
require("core.keymaps")
require("core.autocmds")
require("core.age")
require("core.root")
require("plugins")
require("feat.lsp")
require("feat.term")
require("feat.find")
require("feat.pdf")
require("feat.autosave")
