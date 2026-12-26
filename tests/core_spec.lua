local H = dofile("tests/helper.lua")
local test, eq, map = H.test, H.eq, H.map

test("leaders", function()
  eq(vim.g.mapleader, " ")
  eq(vim.g.maplocalleader, ",")
end)

test("options ported from LazyVim setup", function()
  eq(vim.o.clipboard, "", "no implicit system clipboard")
  eq(vim.o.relativenumber, false)
  eq(vim.o.number, true)
  eq(vim.o.updatetime, 100)
  eq(vim.o.ttimeoutlen, 0)
  eq(vim.o.foldlevelstart, 99)
  eq(vim.o.foldmethod, "expr")
  eq(vim.o.undofile, true)
  eq(vim.o.ignorecase and vim.o.smartcase, true)
  eq(vim.o.expandtab, true)
  eq(vim.o.shiftwidth, 2)
  eq(vim.o.laststatus, 3)
  eq(vim.o.signcolumn, "yes")
  eq(vim.o.winborder, "rounded")
  eq(vim.o.smoothscroll, true, "scroll wrapped lines by screen line (LazyVim)")
  assert(vim.o.diffopt:find("algorithm:patience"), vim.o.diffopt)
  assert(vim.o.diffopt:find("iwhite"), vim.o.diffopt)
  assert(vim.o.shada:find("'1000"), vim.o.shada)
  assert(vim.o.grepprg:find("^rg"), vim.o.grepprg)
end)

test("keymaps: clipboard + edit helpers", function()
  for _, k in ipairs({
    { "x", "p", '"_dP' },
    { "n", "<leader>y", '"+y' },
    { "x", "<leader>y", '"+y' },
    { "n", "<leader>Y", '"+y$' },
    { "x", "Y", '"+y' },
    { "n", "<leader>p", '"+p' },
    { "n", "<leader>P", '"+P' },
    { "x", "<", "<gv" },
    { "x", ">", ">gv" },
    { "n", ";z", "zM" },
    { "n", ";a", "zA" },
  }) do
    local m = map(k[1], k[2])
    assert(m, k[1] .. " " .. k[2] .. " missing")
    eq(m.rhs, k[3], k[1] .. " " .. k[2])
  end
end)

test("keymaps: used LazyVim defaults kept (from usage data)", function()
  for _, k in ipairs({ { "n", "<Esc>" }, { "n", "<leader>qq" }, { "n", "H" }, { "n", "L" }, { "n", "j" }, { "x", "j" }, { "n", "k" }, { "n", "<C-/>" }, { "n", "<C-;>" }, { "n", "<leader>tn" } }) do
    assert(map(k[1], k[2]), k[1] .. " " .. k[2] .. " missing")
  end
end)

test("<Esc> clears hlsearch", function()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo", "foo" })
  vim.fn.setreg("/", "foo")
  vim.o.hlsearch = true
  vim.v.hlsearch = 1
  H.feed("<Esc>")
  eq(vim.v.hlsearch, 0)
end)

test("j/k move by display line without count, by line with count", function()
  eq(map("n", "j").expr, 1)
  eq(vim.api.nvim_eval(map("n", "j").rhs), "gj")
end)

test("<C-h/j/k/l>: move window, fall through to tmux at edge", function()
  vim.cmd("silent! only | vsplit | wincmd h")
  local left = vim.api.nvim_get_current_win()
  H.feed("<C-l>")
  assert(vim.api.nvim_get_current_win() ~= left, "did not move right")
  local calls = {}
  local orig, env = vim.system, vim.env.TMUX
  vim.env.TMUX = "fake"
  vim.system = function(cmd) calls[#calls + 1] = table.concat(cmd, " ") end
  H.feed("<C-l>") -- already rightmost
  vim.system, vim.env.TMUX = orig, env
  eq(calls, { "tmux select-pane -R" })
  vim.cmd("only")
end)

test("<C-h/j/k/l>: terminal split leaves to neighbour window", function()
  vim.cmd("silent! only | vsplit | wincmd l | terminal")
  local term = vim.api.nvim_get_current_win()
  -- headless feedkeys drops out of terminal mode, so call the t-mode map directly
  H.map("t", "<C-h>").callback()
  assert(vim.api.nvim_get_current_win() ~= term, "stayed in terminal")
  vim.cmd("silent! only! | enew!")
end)

test("<C-h/j/k/l>: floating terminal keeps the key", function()
  local f = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true,
    { relative = "editor", row = 1, col = 1, width = 20, height = 5 })
  vim.cmd.terminal()
  local calls, sent = {}, {}
  local orig, env, send = vim.system, vim.env.TMUX, vim.api.nvim_chan_send
  vim.env.TMUX = "fake"
  vim.system = function(cmd) calls[#calls + 1] = table.concat(cmd, " ") end
  vim.api.nvim_chan_send = function(_, data) sent[#sent + 1] = data end
  H.map("t", "<C-j>").callback()
  vim.system, vim.env.TMUX, vim.api.nvim_chan_send = orig, env, send
  eq(sent, { vim.keycode("<C-j>") }, "key passed through to the program")
  eq(vim.api.nvim_get_current_win(), f)
  eq(calls, {})
  vim.api.nvim_win_close(f, true)
end)

test("<C-l>: netrw buffer navigates instead of refresh", function()
  vim.cmd("silent! only | vsplit | wincmd h | Explore")
  eq(H.map("n", "<C-l>").desc, "Window l")
  vim.cmd("silent! only | enew!")
end)

test("<leader>e toggles a netrw sidebar on the left", function()
  vim.cmd("silent! only | enew!")
  local file_win = vim.api.nvim_get_current_win()
  eq(H.map("n", "<leader>e").desc, "Explorer")
  H.feed("<leader>e")
  eq(vim.bo.filetype, "netrw")
  eq(#vim.api.nvim_tabpage_list_wins(0), 2)
  eq(vim.fn.winnr(), 1, "leftmost window")
  assert(vim.api.nvim_win_get_width(0) < vim.o.columns / 3, "sidebar width " .. vim.api.nvim_win_get_width(0))
  H.feed("<leader>e")
  eq(#vim.api.nvim_tabpage_list_wins(0), 1, "second press closes it")
  eq(vim.api.nvim_get_current_win(), file_win)
end)

test("<leader>e reveals the current file: its folder, cursor on it", function()
  local dir = vim.fn.tempname()
  for _, f in ipairs({ "a.txt", "b.lua", "c.md", "d.lua" }) do vim.fn.writefile({}, dir .. "/" .. f, "p") end
  vim.cmd("silent! only | edit " .. dir .. "/c.md")
  H.feed("<leader>e")
  eq(vim.bo.filetype, "netrw")
  eq(vim.fn.resolve(vim.b.netrw_curdir):gsub("/$", ""), vim.fn.resolve(dir))
  eq(vim.api.nvim_get_current_line(), "c.md")
  H.feed("<leader>e")
  eq(#vim.api.nvim_tabpage_list_wins(0), 1)
  -- no file (unnamed / terminal): project root
  vim.cmd("enew!")
  H.feed("<leader>e")
  eq(vim.fn.resolve(vim.b.netrw_curdir):gsub("/$", ""), vim.fn.resolve(vim.fn.getcwd()))
  H.feed("<leader>e")
  vim.cmd("silent! %bwipe!")
end)

test("autocmds: secret files leave no undo, swap or copied text on disk", function()
  local dir, orig = vim.fn.tempname(), vim.o.shada
  local function saved(path) -- copy the text of a file, and return what shada saves
    vim.o.shada = orig
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile({ "MARKER" }, path)
    vim.cmd("edit " .. path)
    vim.cmd('normal! "ayy') -- "a: plain yy goes to the system clipboard
    vim.cmd("wshada! " .. dir .. "/shada")
    return table.concat(vim.fn.readfile(dir .. "/shada", "b"), "\n"):find("MARKER") ~= nil
  end
  eq(saved(dir .. "/plain.txt"), true, "normal file: copied text is saved")
  eq(vim.bo.undofile, true, "normal file: undo is saved")
  for _, f in ipairs({ "x.age", ".cred/org/key.pem", ".aws/credentials", "app/.env", "app/.env.local", "app/prod.env" }) do
    eq(saved(dir .. "/" .. f), false, f)
    eq({ vim.bo.undofile, vim.bo.swapfile }, { false, false }, f)
  end
  assert(vim.o.shada:find("'1000"), "recent files are still saved")
  vim.o.shada = orig
end)

test("autocmds: argocd Application yaml gets its filetype", function()
  local f = vim.fn.tempname() .. ".yaml"
  vim.fn.writefile({ "apiVersion: argoproj.io/v1alpha1", "kind: Application" }, f)
  vim.cmd("edit " .. f)
  eq(vim.bo.filetype, "argocd-application")
  vim.cmd("bwipe!")
end)

test("age commands available", function()
  assert(map("n", "<leader>ae"), "encrypt")
  assert(map("n", "<leader>ad"), "decrypt")
end)

test("yow / yoh toggle wrap and hlsearch", function()
  for _, k in ipairs({ { "yow", "wrap" }, { "yoh", "hlsearch" } }) do
    local before = vim.o[k[2]]
    H.feed(k[1])
    eq(vim.o[k[2]], not before, k[1] .. " flips " .. k[2])
    H.feed(k[1])
    eq(vim.o[k[2]], before, k[1] .. " flips back")
  end
end)

H.done()
