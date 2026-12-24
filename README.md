# nvim-revamped

Native nvim 0.12 config. 4 plugins, ~14ms startup (LazyVim: ~86ms).

    NVIM_APPNAME=nvim-revamped nvim

```
init.lua
 ├─ feat/ui          ui2 (floating cmdline/msgs), catppuccin (built-in), statusline
 ├─ core/            options, keymaps, autocmds (age/argocd/helm), age
 ├─ core/pack        lazy loader on vim.pack (cmd/keys/event triggers)
 ├─ plugins          vimwiki, fugitive, pi.nvim, mini.clue (all lazy)
 ├─ core/root        lcd each window to its project root
 ├─ feat/lsp         vim.lsp.config x10, argocd schemas
 ├─ feat/term        <C-t> float shell, <leader>gg lazygit
 └─ feat/find        :find fuzzy (rg), :Grep live, :Recent
```

| Key | Action |
|---|---|
| `<leader>ff` | find file (fuzzy, live) |
| `<leader>fr` / `<leader>fb` | recent files (all dirs, newest first) / buffers |
| `<leader>/` / `<leader>sw` | live grep / grep word to quickfix |
| `<leader>sk` | search keymaps (fuzzy by key or desc, <CR> runs it) |
| `<leader>e` | file explorer sidebar on the current file (netrw, toggle) |
| `yow` / `yoh` | toggle wrap / hlsearch |
| `yoa` `:Autosave` | toggle autosave for the buffer (on in `~/vimwiki`) |
| `<C-t>` `<A-.>` | toggle float terminal |
| `<A-]>` | terminal normal mode (any terminal, incl. pi) |
| `<leader>gg` / `<leader>gl` | lazygit / lazygit log |
| `gs` `gw` `<leader>gc` | fugitive status / write / signed commit |
| `<leader>ww` `<leader>wi` `<leader>w<leader>w` | wiki index / diary / today |
| `<leader>um` | toggle markdown render (tables, headings, code blocks) |
| `:MakePdf` | export current markdown file to `file.pdf` next to it (needs pandoc + chromium) |
| `<leader>ap` `<leader>pp` `<leader>pe` `<leader>pc` | pi ask / toggle / expand / commit msg |
| `gd` `gI` `gy` `grr` `K` | LSP goto (0.12 defaults + LazyVim aliases) |
| `<leader>ca` `<leader>cr` `<leader>ss` | code action / rename / symbols (also `gra` `grn` `gO`) |
| `<leader>cf` `<leader>cd` `<leader>uh` | format / line diag / inlay hints |
| `<leader>ae` `<leader>ad` | age encrypt / decrypt |

```
make test    # headless specs inside this profile
make bench   # startup time
make update  # vim.pack.update()  (in nvim: :PackUpdate [name], :PackList)
```

LSP servers: mason.nvim installs any missing one in the background on start. `:Mason` to update/uninstall.
