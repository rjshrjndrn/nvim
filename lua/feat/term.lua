-- Float terminal (persistent shell) + one-shot lazygit float.
local M = {}
local shell = { buf = -1, win = -1 }

local function float(buf)
  local w, h = math.floor(vim.o.columns * 0.85), math.floor(vim.o.lines * 0.8)
  return vim.api.nvim_open_win(buf, true, {
    relative = "editor", width = w, height = h,
    col = math.floor((vim.o.columns - w) / 2), row = math.floor((vim.o.lines - h) / 2) - 1,
    style = "minimal", border = "rounded",
  })
end

function M.toggle()
  if vim.api.nvim_win_is_valid(shell.win) then
    vim.api.nvim_win_hide(shell.win)
    return
  end
  if not vim.api.nvim_buf_is_valid(shell.buf) then
    shell.buf = vim.api.nvim_create_buf(false, true)
    shell.win = float(shell.buf)
    vim.fn.jobstart(vim.o.shell, {
      term = true,
      on_exit = function() vim.schedule(function() pcall(vim.api.nvim_buf_delete, shell.buf, { force = true }) end) end,
    })
  else
    shell.win = float(shell.buf)
  end
  vim.cmd.startinsert()
end

--- run cmd in a fresh float, wipe it when the process exits
function M.run(cmd)
  local buf = vim.api.nvim_create_buf(false, true)
  local win = float(buf)
  vim.fn.jobstart(cmd, {
    term = true,
    cwd = vim.fn.getcwd(),
    on_exit = function()
      vim.schedule(function()
        if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
        vim.cmd.checktime() -- lazygit may have changed files
      end)
    end,
  })
  vim.cmd.startinsert()
end

function M.lazygit() M.run({ "lazygit" }) end

local map = vim.keymap.set
map({ "n", "t" }, "<C-t>", M.toggle, { desc = "Toggle terminal" })
map({ "n", "t" }, "<A-.>", M.toggle, { desc = "Toggle terminal" })
-- not <Esc><Esc> (delays every <Esc> by timeoutlen), not <C-]> (pi: jump forward to char)
map("t", "<A-]>", "<C-\\><C-n>", { desc = "Terminal normal mode" })
map("n", "<leader>gg", M.lazygit, { desc = "Lazygit" })
map("n", "<leader>gl", function() M.run({ "lazygit", "log" }) end, { desc = "Lazygit log" })

return M
