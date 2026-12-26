-- Both keys come from gopass, not from files. gopass is a stub here.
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
-- like the real one: exit 11 while locked, and `age agent unlock` reads the PIN from stdin
script("gopass", {
  "cd " .. tmp,
  'case "$*" in',
  '"cat files/age.pub") [ -f unlocked ] && exec cat pub; echo "gopass: locked" >&2; exit 11;;',
  '"cat files/age.key") [ -f unlocked ] && exec cat key; echo "gopass: locked" >&2; exit 11;;',
  '"age agent unlock") [ -n "$GOPASS_AGE_STDIN_PASSPHRASE" ] && read -r pin && [ "$pin" = 1234 ] && touch unlocked;;',
  "*) exit 1;;",
  "esac",
})
local function unlocked() vim.fn.writefile({}, tmp .. "/unlocked") end
local function locked() vim.fn.delete(tmp .. "/unlocked") end
local asked
local function type_pin(pin)
  asked = 0
  vim.fn.inputsecret = function()
    asked = asked + 1
    return pin
  end
end
vim.env.PATH = tmp .. "/bin:" .. vim.env.PATH

local messages = {}
vim.notify = function(m, level) table.insert(messages, { m, level }) end
local function buffer(lines)
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
end
local function lines() return vim.api.nvim_buf_get_lines(0, 0, -1, false) end

test("encrypt: public key from gopass, buffer has no warning", function()
  unlocked()
  type_pin("1234")
  buffer({ "one", "two" })
  age.encrypt_buffer()
  eq(lines()[1], "-----BEGIN AGE ENCRYPTED FILE-----")
  eq(table.concat(lines(), "\n"):find("warning"), nil)
  eq(asked, 0, "no PIN prompt while unlocked")
end)

test("decrypt: key from gopass gives the text back, no warning", function()
  unlocked()
  type_pin("1234")
  age.decrypt_buffer()
  eq(lines(), { "one", "two" })
  eq(asked, 0, "no PIN prompt while unlocked")
end)

test("locked gopass: wrong PIN leaves the buffer unchanged", function()
  age.encrypt_buffer()
  local before = lines()
  locked()
  type_pin("9999")
  messages = {}
  age.decrypt_buffer()
  eq(lines(), before)
  eq(asked, 1)
  eq(messages, { { "gopass is still locked: wrong PIN?", vim.log.levels.ERROR } })
end)

test("locked gopass: no PIN typed cancels without a change", function()
  local before = lines()
  type_pin("")
  messages = {}
  age.decrypt_buffer()
  eq(lines(), before)
  eq(messages, {})
end)

test("locked gopass: right PIN unlocks and decrypts", function()
  type_pin("1234")
  age.decrypt_buffer()
  eq(lines(), { "one", "two" })
  eq(asked, 1)
end)

test("locked gopass: encrypt with a wrong PIN leaves the buffer unchanged", function()
  buffer({ "one", "two" })
  locked()
  type_pin("9999")
  messages = {}
  age.encrypt_buffer()
  eq(lines(), { "one", "two" })
  eq(messages, { { "gopass is still locked: wrong PIN?", vim.log.levels.ERROR } })
end)

test("locked gopass: right PIN unlocks and encrypts", function()
  type_pin("1234")
  age.encrypt_buffer()
  eq(lines()[1], "-----BEGIN AGE ENCRYPTED FILE-----")
  eq(asked, 1)
end)

test("decrypt error: buffer unchanged, no PIN prompt", function()
  buffer({ "not encrypted" })
  type_pin("1234")
  messages = {}
  age.decrypt_buffer()
  eq(lines(), { "not encrypted" })
  eq(asked, 0)
  eq(messages[1][2], vim.log.levels.ERROR)
end)

test("encrypt error: buffer unchanged", function()
  buffer({ "keep" })
  vim.fn.delete(tmp .. "/pub")
  messages = {}
  age.encrypt_buffer()
  eq(lines(), { "keep" })
  eq(messages[1][2], vim.log.levels.ERROR)
end)

H.done()
