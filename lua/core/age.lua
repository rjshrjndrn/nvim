local M = {}

local GOPASS_LOCKED = 11 -- gopass: failed to decrypt

-- Run age on the buffer with a key from gopass. If gopass is locked, ask for the PIN.
-- Returns the output, or nil after an error.
local function run_age(entry, args, content)
  -- /dev/null: gopass must not read the buffer from stdin
  local cmd = ("key=$(gopass cat %s </dev/null) || exit; age %s <(print -r -- $key)"):format(entry, args)
  local function run() return vim.system({ "zsh", "-c", cmd }, { stdin = content }):wait() end

  local r = run()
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
    r = run()
  end
  if r.code ~= 0 then
    vim.notify("age failed: " .. r.stderr, vim.log.levels.ERROR)
    return
  end
  return r.stdout
end

local function replace_buffer(entry, args)
  local content = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  local out = run_age(entry, args, content)
  if out then vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(out, "\n")) end
  return out ~= nil
end

function M.encrypt_buffer()
  if replace_buffer("files/age.pub", "-e -a -R") then
    vim.bo.filetype = "age"
    vim.notify("Buffer encrypted with age", vim.log.levels.INFO)
  end
end

function M.decrypt_buffer()
  if replace_buffer("files/age.key", "-d -i") then
    vim.notify("Buffer decrypted with age", vim.log.levels.INFO)
  end
end

vim.keymap.set("n", "<leader>ad", M.decrypt_buffer, { desc = "Age Decrypt file" })
vim.keymap.set("n", "<leader>ae", M.encrypt_buffer, { desc = "Age Encrypt file" })
return M
