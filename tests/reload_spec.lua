local H = dofile("tests/helper.lua")
local test, eq, map = H.test, H.eq, H.map

local function autocmd_count() return #vim.api.nvim_get_autocmds({}) end

local function reload()
  local msgs, orig = {}, vim.notify
  vim.notify = function(m, lvl) msgs[#msgs + 1] = { m, lvl } end
  vim.cmd("Reload")
  vim.notify = orig
  return msgs
end

test(":Reload and <leader>R exist", function()
  eq(vim.fn.exists(":Reload"), 2)
  assert(map("n", "<leader>R"), "<leader>R missing")
end)

test("re-runs config: option changed at runtime is restored", function()
  local so = vim.o.scrolloff
  vim.o.scrolloff = 0
  local msgs = reload()
  eq(vim.o.scrolloff, so)
  eq(msgs[#msgs][2], vim.log.levels.INFO, vim.inspect(msgs))
end)

test("twice in a row does not stack autocmds", function()
  reload()
  local n = autocmd_count()
  reload()
  eq(autocmd_count(), n)
end)

test("loaded plugin stays loaded, no stub put back", function()
  vim.cmd("silent! Git --version")
  eq(require("core.pack").loaded["vim-fugitive"], true)
  reload()
  eq(require("core.pack").loaded["vim-fugitive"], true)
  -- fugitive's :Git is vimscript, a lazy stub would be a Lua callback
  eq(vim.api.nvim_get_commands({}).Git.callback, nil)
end)

test("open vimwiki buffers keep wiki folds after reload", function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "**T**", "x" }, dir .. "/w.md")
  vim.cmd("edit " .. dir .. "/w.md") -- real read: fires vimwiki's lazy BufReadPre trigger
  eq(vim.bo.filetype, "vimwiki")
  vim.cmd("vsplit | enew") -- second window on another buffer
  vim.cmd("wincmd p")
  local wiki_win = vim.api.nvim_get_current_win()
  eq(vim.wo[wiki_win].foldexpr, "v:lua.VimwikiFold(v:lnum)")
  reload()
  eq(vim.wo[wiki_win].foldexpr, "v:lua.VimwikiFold(v:lnum)")
  vim.cmd("wincmd p")
  reload() -- wiki window not current
  eq(vim.wo[wiki_win].foldexpr, "v:lua.VimwikiFold(v:lnum)")
  vim.cmd("only! | enew!")
end)

test("error in a module is reported, session keeps working", function()
  package.preload["core.age"] = function() error("boom") end
  local msgs = reload()
  package.preload["core.age"] = nil
  local last = msgs[#msgs]
  eq(last[2], vim.log.levels.ERROR)
  assert(last[1]:find("boom", 1, true), last[1])
  eq(vim.fn.exists(":Reload"), 2)
  reload() -- recovers
end)

H.done()
