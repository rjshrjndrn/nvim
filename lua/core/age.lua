local M = {}

function M.encrypt_buffer()
  -- Get current buffer content
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local content = table.concat(lines, "\n")

  -- Encrypt the content using age via stdin with ASCII armor (-a)
  local r = vim.system({ "age", "-e", "-a", "-R", vim.fn.expand(M.config.public_key_path) }, { stdin = content }):wait()

  -- Check for encryption errors
  if r.code ~= 0 then
    vim.notify("Encryption failed: " .. r.stderr, vim.log.levels.ERROR)
    return
  end

  -- Replace buffer content with encrypted data
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(r.stdout, "\n"))
  -- Set file type as age
  vim.bo.filetype = "age"
  vim.notify("Buffer encrypted with age", vim.log.levels.INFO)
end

local GOPASS_LOCKED = 11 -- gopass: failed to decrypt

local function decrypt(content)
  -- The key stays in gopass. /dev/null: gopass must not read the buffer from stdin
  local cmd = "key=$(gopass cat files/age.key </dev/null) || exit; age -d -i <(print -r -- $key)"
  return vim.system({ "zsh", "-c", cmd }, { stdin = content }):wait()
end

function M.decrypt_buffer()
  -- Get current buffer content
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local content = table.concat(lines, "\n")

  local r = decrypt(content)
  if r.code == GOPASS_LOCKED then
    local ok, pin = pcall(vim.fn.inputsecret, "gopass PIN: ") -- Ctrl-C raises an error
    if not ok or pin == "" then return end
    local unlock = vim.system({ "gopass", "age", "agent", "unlock" }, {
      stdin = pin .. "\n",
      env = { GOPASS_AGE_STDIN_PASSPHRASE = "1" },
    }):wait()
    if unlock.code ~= 0 then
      vim.notify("gopass is still locked: wrong PIN?", vim.log.levels.ERROR)
      return
    end
    r = decrypt(content)
  end

  if r.code ~= 0 then
    vim.notify("Decryption failed: " .. r.stderr, vim.log.levels.ERROR)
    return
  end

  -- Replace buffer content with decrypted output
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(r.stdout, "\n"))

  vim.notify("Buffer decrypted with age", vim.log.levels.INFO)
end

-- Default configuration
M.config = {
  public_key_path = "~/.cred/age.pub",
}

-- Function to update configuration
function M.setup(opts)
  opts = opts or {}
  M.config = vim.tbl_deep_extend("force", M.config, opts)
end

vim.keymap.set("n", "<leader>ad", M.decrypt_buffer, { desc = "Age Decrypt file" })
vim.keymap.set("n", "<leader>ae", M.encrypt_buffer, { desc = "Age Encrypt file" })
return M
