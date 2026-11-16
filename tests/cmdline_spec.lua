-- ui: needs attached UI (ui2), run via tests/tui.sh
local H = dofile("tests/helper.lua")
local test, eq = H.test, H.eq
local ui2 = require("vim._core.ui2")
local cl = require("feat.cmdline")

-- probe: record popup state from inside cmdline mode, then abort the cmdline
local state
vim.keymap.set("c", "<F12>", function()
  local cmd = vim.api.nvim_win_get_config(ui2.wins.cmd)
  local frame = cl.frame and vim.api.nvim_win_is_valid(cl.frame) and vim.api.nvim_win_get_config(cl.frame)
  vim.cmd.redraw()
  state = {
    cmd = cmd, frame = frame, line = vim.fn.getcmdline(), cmdheight = vim.o.cmdheight,
    text = vim.api.nvim_buf_get_lines(ui2.bufs.cmd, 0, -1, false)[1],
  }
end)
local function probe(keys, after)
  state = nil
  -- wildtrigger() waits for empty typeahead, so tests open the menu with <Tab> (noselect)
  if after then keys = keys .. "<Tab>" .. after end
  vim.api.nvim_feedkeys(vim.keycode(keys .. "<F12><C-c>"), "xt", false)
  return state
end
local function title(cfg) return cfg.title and cfg.title[1][1] end

test("ui2 internals still present (guard for nvim upgrades)", function()
  assert(ui2.wins and ui2.wins.cmd and vim.api.nvim_win_is_valid(ui2.wins.cmd), "ui2.wins.cmd gone")
end)

test(": opens centered popup", function()
  local s = probe(":")
  eq(s.cmd.relative, "editor")
  assert(s.cmd.border == nil or s.cmd.border == "none", "cmd window borderless so the pum lines up")
  local w = s.cmd.width
  assert(math.abs(s.cmd.col - (vim.o.columns - w) / 2) <= 1, "centered col " .. s.cmd.col)
  assert(math.abs(s.cmd.row - math.floor(vim.o.lines / 2)) <= 3, "centered row " .. s.cmd.row)
end)

test("frame wraps cmd window with border + title", function()
  local s = probe(":")
  assert(s.frame, "frame window")
  eq(s.frame.border[1], "╭")
  eq(s.frame.row, s.cmd.row - 1)
  eq(s.frame.col, s.cmd.col - 1)
  eq(s.frame.width, s.cmd.width)
  assert(s.frame.zindex < s.cmd.zindex, "frame behind cmd")
  eq(title(s.frame), " Cmdline ")
end)

test("title follows the command", function()
  for keys, want in pairs({
    [":find x"] = " Find ",
    [":Recent x"] = " Recent ",
    [":Keys x"] = " Keys ",
    [":Grep x"] = " Grep ",
    [":buffer x"] = " Buffers ",
    [":help x"] = " Help ",
    ["/foo"] = " Search ",
    ["?foo"] = " Search ",
    [":lua ="] = " Lua ",
  }) do
    eq(title(probe(keys).frame), want, keys)
  end
end)

test("no empty row under statusline while popup is open", function()
  eq(probe(":").cmdheight, 0)
  eq(probe("/foo").cmdheight, 0)
end)

test("firstc (: / ?) not shown, title says it", function()
  eq(probe(":Keys lazyg").text, "Keys lazyg ")
  eq(probe("/foo").text, "foo ")
  eq(probe("?bar").text, "bar ")
end)

test("<Down>/<Up> select in the popup menu", function()
  eq(probe(":Keys lazyg", "<Down>").line, "Keys n <Space>gg  Lazygit")
  eq(probe(":Keys lazyg", "<Down><Down>").line, "Keys n <Space>gl  Lazygit log")
  eq(probe(":Keys lazyg", "<Down><Down><Up>").line, "Keys n <Space>gg  Lazygit")
end)

test("<Up> without menu still walks history", function()
  vim.fn.histadd(":", "echo 'hist1'")
  eq(probe(":<Up>").line, "echo 'hist1'")
end)

test("frame hidden after leaving cmdline", function()
  probe(":")
  local c = vim.api.nvim_win_get_config(cl.frame)
  eq(c.hide, true)
end)

test("transparent: Normal/float/sign bg cleared, Pmenu kept", function()
  local bg = function(n) return vim.api.nvim_get_hl(0, { name = n, link = false }).bg end
  for _, g in ipairs({ "Normal", "NormalNC", "NormalFloat", "FloatBorder", "SignColumn", "EndOfBuffer", "LineNr", "StatusLine", "MsgArea" }) do
    eq(bg(g), nil, g)
  end
  assert(bg("Pmenu"), "Pmenu must keep bg for readable completion")
end)

test("transparent survives :colorscheme", function()
  vim.cmd.colorscheme("catppuccin")
  eq(vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg, nil)
end)

test(":w from another window does not resize a terminal split (pi footer shift)", function()
  local log, script, file = vim.fn.tempname(), vim.fn.tempname(), vim.fn.tempname()
  vim.fn.writefile({ "#!/bin/bash", ("trap 'echo W >> %s' WINCH"):format(log), "echo ready", "while :; do sleep 0.05; done" }, script)
  vim.fn.setfperm(script, "rwx------")
  vim.cmd.edit(file)
  vim.cmd("vsplit | wincmd l | terminal " .. script)
  local term = vim.api.nvim_get_current_buf()
  H.wait(3000, function() return vim.api.nvim_buf_get_lines(term, 0, 1, false)[1] == "ready" end)
  vim.cmd("stopinsert | wincmd h")
  vim.wait(300)
  vim.fn.writefile({}, log) -- drop resizes from opening the split
  for _ = 1, 2 do
    H.feed(":w<CR>")
    vim.cmd.redraw()
    vim.wait(300)
  end
  local n = #vim.fn.readfile(log)
  vim.cmd("only!")
  vim.api.nvim_buf_delete(term, { force = true })
  eq(n, 0, "SIGWINCH sent to terminal")
  eq(vim.o.cmdheight, 0)
end)

test("message popup sits top-right, not over the bottom of terminals", function()
  for i = 1, 3 do vim.notify("popup msg " .. i) end
  vim.cmd.redraw()
  local win = ui2.wins.msg
  local cfg = vim.api.nvim_win_get_config(win)
  eq(cfg.hide, false, "visible")
  local pos = vim.api.nvim_win_get_position(win)
  local w = vim.api.nvim_win_get_width(win)
  local bw = cfg.border and 2 or 0
  eq(pos[1], 0, "top row")
  eq(pos[2] + w + bw, vim.o.columns, "flush right")
  eq(vim.api.nvim_win_get_height(win), vim.api.nvim_buf_line_count(ui2.bufs.msg), "all lines shown")
end)

H.done()
