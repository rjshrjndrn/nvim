local map = vim.keymap.set

-- clipboard: explicit "+ only
map("x", "p", '"_dP', { desc = "Paste without yanking" })
map({ "n", "x" }, "<leader>y", '"+y', { desc = "Yank to clipboard" })
map("n", "<leader>Y", '"+y$', { desc = "Yank to EOL to clipboard" })
map("x", "Y", '"+y', { desc = "Yank to clipboard" })
map("n", "<leader>p", '"+p', { desc = "Paste clipboard" })
map("n", "<leader>P", '"+P', { desc = "Paste clipboard before" })
map("n", "<C-Y>", 'magg0"+yG`a:delmarks a<CR>', { silent = true, desc = "Yank buffer to clipboard" })

-- movement
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, desc = "Down" })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, desc = "Up" })
map("n", "<Esc>", "<cmd>nohlsearch<CR><Esc>", { desc = "Clear hlsearch" })
map("x", "<", "<gv")
map("x", ">", ">gv")

-- buffers / tabs / quit
map("n", "H", "<cmd>bprevious<CR>", { desc = "Prev buffer" })
map("n", "L", "<cmd>bnext<CR>", { desc = "Next buffer" })
map("n", "<leader>bd", "<cmd>bdelete<CR>", { desc = "Delete buffer" })
map("n", "<leader>tn", "<cmd>tabnext<CR>", { desc = "Next tab" })
map("n", "<leader>tp", "<cmd>tabprevious<CR>", { desc = "Prev tab" })
map("n", "<leader>tl", "<cmd>tablast<CR>", { desc = "Last tab" })
map("n", "<leader>tf", "<cmd>tabfirst<CR>", { desc = "First tab" })
map("n", "<leader>qq", "<cmd>qa<CR>", { desc = "Quit all" })
map("n", "<C-/>", "<cmd>q<CR>", { desc = "Quit window" })
map("n", "<C-'>", "<cmd>q!<CR>", { desc = "Force quit window" })
map("n", "<C-;>", "<cmd>w<CR>", { desc = "Write" })

-- folds
map("n", ";z", "zM", { desc = "Close all folds" })
map("n", ";a", "zA", { desc = "Toggle fold recursively" })

-- windows: <C-hjkl> moves inside nvim, falls through to tmux at the edge
-- also from terminal mode, except floats (lazygit, <C-t>) where the program keeps the key
local function nav(key, dir)
  local win = vim.api.nvim_get_current_win()
  vim.cmd.wincmd(key)
  if win == vim.api.nvim_get_current_win() and vim.env.TMUX then
    vim.system({ "tmux", "select-pane", "-" .. dir })
  end
end
for key, dir in pairs({ h = "L", j = "D", k = "U", l = "R" }) do
  local lhs = "<C-" .. key .. ">"
  map("n", lhs, function() nav(key, dir) end, { desc = "Window " .. key })
  map("t", lhs, function()
    if vim.api.nvim_win_get_config(0).relative ~= "" then
      return vim.api.nvim_chan_send(vim.bo.channel, vim.keycode(lhs))
    end
    nav(key, dir)
  end, { desc = "Window " .. key })
end
-- netrw maps <C-l> to refresh per buffer, take it back
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("netrw_nav", { clear = true }),
  pattern = "netrw",
  callback = function(a) vim.keymap.set("n", "<C-l>", function() nav("l", "R") end, { buffer = a.buf, desc = "Window l" }) end,
})
vim.g.netrw_winsize = 25 -- % of the screen for the :Lexplore sidebar
-- open on the current file's folder with the cursor on it; no file (unnamed/terminal): cwd
map("n", "<leader>e", function()
  if vim.t.netrw_lexbufnr and vim.fn.bufwinnr(vim.t.netrw_lexbufnr) > 0 then return vim.cmd("Lexplore") end -- close
  local file = vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) or ""
  local real = file ~= "" and vim.uv.fs_stat(file) ~= nil
  vim.cmd("Lexplore " .. vim.fn.fnameescape(real and vim.fs.dirname(file) or vim.fn.getcwd()))
  -- netrw lists names bare, with a */@ suffix for executables/symlinks
  if real then vim.fn.search("\\V\\^" .. vim.fs.basename(file):gsub("\\", "\\\\") .. "\\[*@]\\?\\$", "cw") end
end, { desc = "Explorer" })

-- unimpaired-style toggles
map("n", "yow", "<cmd>setlocal wrap! wrap?<CR>", { desc = "Toggle wrap" })
map("n", "yoh", "<cmd>set hlsearch! hlsearch?<CR>", { desc = "Toggle hlsearch" })

-- quickfix
map("n", "]q", "<cmd>cnext<CR>", { desc = "Next quickfix" })
map("n", "[q", "<cmd>cprev<CR>", { desc = "Prev quickfix" })

if vim.g.neovide then
  local function scale(d) vim.g.neovide_scale_factor = vim.g.neovide_scale_factor * d end
  map("n", "<C-=>", function() scale(1.25) end)
  map("n", "<C-->", function() scale(1 / 1.25) end)
  local function paste() vim.api.nvim_paste(vim.fn.getreg("+"), true, -1) end
  map("i", "<D-v>", paste, { desc = "Paste clipboard" })
  map("i", "<C-S-V>", paste, { desc = "Paste clipboard" })
end
