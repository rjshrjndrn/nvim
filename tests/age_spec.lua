-- The private key comes from gopass, not from a file. gopass is a stub here.
-- age is wrapped to print a warning, as age 1.4 does for old keys.
local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq
local age = require("core.age")

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp .. "/bin", "p")
local function script(name, lines)
  vim.fn.writefile(vim.list_extend({ "#!/bin/sh" }, lines), tmp .. "/bin/" .. name)
  vim.fn.setfperm(tmp .. "/bin/" .. name, "rwx------")
end
local real_age = vim.fn.exepath("age")
vim.fn.system({ "age-keygen", "-o", tmp .. "/key" })
vim.fn.writefile({ vim.trim(vim.system({ "age-keygen", "-y", tmp .. "/key" }, { text = true }):wait().stdout) }, tmp .. "/pub")
script("age", { "echo 'age: warning: test' >&2", "exec " .. real_age .. ' "$@"' })
local function unlocked() script("gopass", { '[ "$*" = "cat files/age.key" ] && exec cat ' .. tmp .. "/key", "exit 11" }) end
local function locked() script("gopass", { "echo 'gopass: locked' >&2", "exit 11" }) end
vim.env.PATH = tmp .. "/bin:" .. vim.env.PATH
age.setup({ public_key_path = tmp .. "/pub" })

local messages = {}
vim.notify = function(m, level) table.insert(messages, { m, level }) end
local function buffer(lines)
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
end
local function lines() return vim.api.nvim_buf_get_lines(0, 0, -1, false) end

test("encrypt: buffer has only the encrypted text, no warning", function()
  buffer({ "one", "two" })
  age.encrypt_buffer()
  eq(lines()[1], "-----BEGIN AGE ENCRYPTED FILE-----")
  eq(table.concat(lines(), "\n"):find("warning"), nil)
end)

test("decrypt: key from gopass gives the text back, no warning", function()
  unlocked()
  age.decrypt_buffer()
  eq(lines(), { "one", "two" })
end)

test("locked gopass: buffer unchanged, message says how to unlock", function()
  age.encrypt_buffer()
  local before = lines()
  locked()
  messages = {}
  age.decrypt_buffer()
  eq(lines(), before)
  eq(messages[1][2], vim.log.levels.ERROR)
  assert(messages[1][1]:find("gopass cat files/age.key >/dev/null", 1, true), messages[1][1])
end)

test("encrypt error: buffer unchanged", function()
  buffer({ "keep" })
  age.setup({ public_key_path = tmp .. "/missing" })
  messages = {}
  age.encrypt_buffer()
  eq(lines(), { "keep" })
  eq(messages[1][2], vim.log.levels.ERROR)
end)

H.done()
