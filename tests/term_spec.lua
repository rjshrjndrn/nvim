local H = dofile("tests/helper.lua")
local test, eq, map = H.test, H.eq, H.map
local term = require("feat.term")

local function floats()
  return vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative ~= "" end, vim.api.nvim_list_wins())
end

test("keymaps: <C-t>/<A-.> in n+t, <leader>gg, <leader>gl", function()
  for _, k in ipairs({ { "n", "<C-t>" }, { "t", "<C-t>" }, { "n", "<A-.>" }, { "t", "<A-.>" }, { "n", "<leader>gg" }, { "n", "<leader>gl" } }) do
    assert(map(k[1], k[2]), k[1] .. " " .. k[2])
  end
end)

test("toggle opens float terminal in insert mode", function()
  -- probe key: records mode from inside terminal mode, then leaves it so feedkeys returns
  local mode
  vim.keymap.set("t", "<F12>", function() mode = vim.api.nvim_get_mode().mode vim.cmd.stopinsert() end)
  vim.api.nvim_feedkeys(vim.keycode("<C-t><F12>"), "xt!", false)
  eq(#floats(), 1)
  eq(vim.bo.buftype, "terminal")
  eq(mode, "t")
end)

test("toggle again hides; reopen reuses same buffer (session kept)", function()
  local buf = vim.api.nvim_get_current_buf()
  term.toggle()
  eq(#floats(), 0)
  assert(vim.api.nvim_buf_is_valid(buf), "buffer wiped")
  term.toggle()
  eq(vim.api.nvim_get_current_buf(), buf)
  term.toggle()
end)

test("lazygit float runs lazygit in cwd, closes on exit", function()
  local orig = vim.fn.jobstart
  local seen
  vim.fn.jobstart = function(cmd, opts)
    seen = { cmd = cmd, cwd = opts.cwd }
    return orig({ "true" }, opts) -- exits immediately
  end
  term.lazygit()
  vim.fn.jobstart = orig
  eq(seen.cmd, { "lazygit" })
  eq(seen.cwd, vim.fn.getcwd())
  H.wait(2000, function() return #floats() == 0 end)
  eq(#floats(), 0, "float closed after exit")
end)

-- any terminal-mode map starting with <Esc> makes nvim hold <Esc> for timeoutlen (1000ms)
-- before a TUI (pi, lazygit) sees it
local function esc_maps()
  local out = {}
  for _, m in ipairs(vim.list_extend(vim.api.nvim_get_keymap("t"), vim.api.nvim_buf_get_keymap(0, "t"))) do
    if m.lhs:upper():find("^<ESC>") then out[#out + 1] = m.lhs end
  end
  return out
end

test("<Esc> passes straight through in every terminal (no <Esc>* map)", function()
  eq(esc_maps(), {}, "global")
  term.toggle()
  eq(esc_maps(), {}, "shell float")
  term.toggle()
  local orig = vim.fn.jobstart
  vim.fn.jobstart = function(_, opts) return orig({ "sleep", "5" }, opts) end
  term.lazygit()
  vim.fn.jobstart = orig
  eq(esc_maps(), {}, "lazygit float")
  vim.cmd("stopinsert | bwipe!")
end)

test("<A-]> leaves terminal mode (pi binds <C-]>)", function()
  eq(vim.fn.maparg("<A-]>", "t"), "<C-\\><C-N>")
end)

test("lazygit log variant", function()
  local orig, seen = vim.fn.jobstart, nil
  vim.fn.jobstart = function(cmd, opts) seen = cmd return orig({ "true" }, opts) end
  H.feed("<leader>gl")
  vim.fn.jobstart = orig
  eq(seen, { "lazygit", "log" })
  H.wait(2000, function() return #floats() == 0 end)
end)

H.done()
