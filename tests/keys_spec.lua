local H = dofile("tests/helper.lua")
local test, eq, map = H.test, H.eq, H.map
local find = require("feat.find")

test("<leader>sk mapped", function()
  assert(map("n", "<leader>sk"), "<leader>sk")
end)

test("keys(): lists maps as 'mode lhs  desc', <Space> for leader", function()
  local all = find.keys("", false)
  local hit = vim.tbl_filter(function(l) return l:find("^n <Space>gg%s+Lazygit$") end, all)
  eq(#hit, 1, vim.inspect(vim.list_slice(all, 1, 5)))
end)

test("keys(): includes buffer-local maps", function()
  vim.keymap.set("n", "<leader>zq", "<Nop>", { buffer = 0, desc = "buffer local thing" })
  assert(vim.tbl_contains(find.keys("", false), "n <Space>zq  buffer local thing"), "buffer map missing")
end)

test("keys(): fuzzy by desc", function()
  eq(find.keys("lazygit log", false)[1], "n <Space>gl  Lazygit log")
end)

test("keys(): skips <Plug> and desc-less internal maps", function()
  for _, l in ipairs(find.keys("", false)) do
    assert(not l:find("<Plug>", 1, true), l)
  end
end)

test(":Keys <line> runs the map", function()
  local ran
  vim.keymap.set("n", "<leader>zr", function() ran = true end, { desc = "run me" })
  vim.cmd("Keys n <Space>zr  run me")
  H.wait(100, function() return false end) -- let vim.schedule run
  vim.api.nvim_feedkeys("", "x", false) -- headless: process queued typeahead
  eq(ran, true)
end)

H.done()
