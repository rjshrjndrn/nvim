-- Native fuzzy picker (see :h fuzzy-file-picker): :find + :Grep + :Recent with live popup.
local M = { shada = nil } -- shada file to read recent files from (nil = default)
local cache, recent_cache

-- files with marks in the shada file, most recent first. v:oldfiles is only read at startup,
-- so a long-running nvim misses files opened in other nvims. :rshada! would clobber
-- registers and jumps, so decode just the file names.
local function shada_files()
  local path = M.shada
  if not path then
    local sf = vim.o.shadafile
    path = sf ~= "" and sf or vim.fn.stdpath("state") .. "/shada/main.shada"
  end
  local f = io.open(path, "rb")
  if not f then return {} end
  local s = f:read("*a")
  f:close()
  local ok, files = pcall(function()
    local up, pos, last, order = vim.mpack.Unpacker(), 1, {}, {}
    while pos <= #s do
      local typ, ts, data, _
      typ, pos = up(s, pos)
      ts, pos = up(s, pos)
      _, pos = up(s, pos) -- length
      data, pos = up(s, pos)
      -- 7 global mark, 8 jump, 10 local mark, 11 change: all carry the file and when it was used
      if (typ == 7 or typ == 8 or typ == 10 or typ == 11) and type(data) == "table" and type(data.f) == "string" then
        if not last[data.f] then order[#order + 1] = data.f end
        last[data.f] = math.max(last[data.f] or 0, ts)
      end
    end
    local rank = {}
    for i, f in ipairs(order) do rank[f] = i end
    -- newest first; same second keeps file order
    table.sort(order, function(a, b)
      if last[a] ~= last[b] then return last[a] > last[b] end
      return rank[a] < rank[b]
    end)
    return order
  end)
  return ok and files or {}
end

--- findfunc: rg file list (respects .gitignore), fuzzy matched
function M.files(arg, _)
  cache = cache or vim.fn.systemlist({ "rg", "--files", "--hidden", "--glob", "!.git" })
  return arg == "" and cache or vim.fn.matchfuzzy(cache, arg)
end

--- open buffers (last used first), then files from every nvim, newest first; cwd paths relative
function M.recent(arg, _)
  if not recent_cache then recent_cache = M.recent_all() end
  return arg == "" and recent_cache or vim.fn.matchfuzzy(recent_cache, arg)
end

function M.recent_all()
  local cwd = vim.fn.getcwd() .. "/"
  local bufs = vim.fn.getbufinfo({ buflisted = 1 })
  table.sort(bufs, function(a, b) return a.lastused > b.lastused end)
  local files = vim.tbl_map(function(b) return b.name end, bufs)
  vim.list_extend(files, shada_files())
  vim.list_extend(files, vim.v.oldfiles)
  local seen, out = {}, {}
  for _, f in ipairs(files) do
    if not seen[f] and f ~= "" and vim.fn.filereadable(f) == 1 then
      seen[f] = true
      out[#out + 1] = vim.startswith(f, cwd) and f:sub(#cwd + 1) or vim.fn.fnamemodify(f, ":~")
    end
  end
  return out
end

--- live grep source: "file:line:col:text"
function M.grep(arg)
  if #arg < 2 then return {} end
  return vim.fn.systemlist({ "rg", "--vimgrep", "--smart-case", "--max-count=50", "--", arg })
end

--- keymap search source: "mode lhs  desc" (buffer maps first)
function M.keys(arg, _)
  local out, seen = {}, {}
  for _, mode in ipairs({ "n", "x", "o", "i", "t" }) do
    for _, m in ipairs(vim.list_extend(vim.api.nvim_buf_get_keymap(0, mode), vim.api.nvim_get_keymap(mode))) do
      local lhs = m.lhs:gsub(" ", "<Space>")
      local id = mode .. " " .. lhs
      local rhs = m.rhs or ""
      if not seen[id] and not lhs:find("<Plug>", 1, true) and not rhs:find("<Plug>", 1, true) and (m.desc or m.rhs) then
        seen[id] = true
        out[#out + 1] = id .. "  " .. (m.desc or m.rhs)
      end
    end
  end
  return arg == "" and out or vim.fn.matchfuzzy(out, arg)
end

vim.o.findfunc = "v:lua.require'feat.find'.files"
vim.o.wildmode = "noselect:lastused,full"
vim.o.wildoptions = "pum,fuzzy"
vim.o.wildignorecase = true

local cmd = vim.api.nvim_create_user_command
cmd("Grep", function(a)
  local file, l, c = a.args:match("^(.-):(%d+):(%d+):")
  if not file then -- nothing picked: all results to quickfix, jump to first
    vim.cmd("silent grep! " .. vim.fn.shellescape(a.args))
    return pcall(vim.cmd.cfirst)
  end
  vim.cmd.edit(vim.fn.fnameescape(file))
  vim.api.nvim_win_set_cursor(0, { tonumber(l), tonumber(c) - 1 })
end, { nargs = "+", complete = function(arg) return M.grep(arg) end, desc = "Live grep" })
cmd("Keys", function(a)
  local mode, lhs = a.args:match("^(%a) (%S+)")
  if not lhs then return end
  if mode == "x" then vim.cmd("normal! gv") end
  -- schedule: runs after the cmdline closes; 'm' = remap so the mapping fires
  vim.schedule(function() vim.api.nvim_feedkeys(vim.keycode(lhs), "m", false) end)
end, { nargs = 1, complete = function(arg) return M.keys(arg) end, desc = "Search keymaps" })
cmd("Recent", function(a) vim.cmd.edit(vim.fn.fnameescape(a.args)) end,
  { nargs = 1, complete = function(arg) return M.recent(arg) end, desc = "Recent files" })

local g = vim.api.nvim_create_augroup("find", { clear = true })
vim.api.nvim_create_autocmd("CmdlineEnter", { group = g, pattern = ":", callback = function() cache, recent_cache = nil, nil end })
vim.api.nvim_create_autocmd("CmdlineChanged", {
  group = g,
  pattern = { ":", "/", "?" },
  callback = function() vim.fn.wildtrigger() end,
})
-- <CR> with no selection takes the first match (find/Recent/Grep)
vim.api.nvim_create_autocmd("CmdlineLeavePre", {
  group = g,
  pattern = ":",
  callback = function()
    local info = vim.fn.cmdcomplete_info()
    if vim.tbl_isempty(info.matches or {}) or vim.v.event.abort then return end
    local line = vim.fn.getcmdline()
    local verb = line:match("^%s*(fin%a*)%s") or line:match("^%s*(Grep)%s") or line:match("^%s*(Recent)%s") or line:match("^%s*(Keys)%s")
    if not verb then return end
    local pick = info.selected ~= -1 and info.matches[info.selected + 1] or info.matches[1]
    vim.fn.setcmdline(verb .. " " .. pick)
  end,
})

-- arrows select in the popup menu; with no menu they walk history as usual
vim.keymap.set("c", "<Up>", function() return vim.fn.wildmenumode() == 1 and "<C-p>" or "<Up>" end, { expr = true })
vim.keymap.set("c", "<Down>", function() return vim.fn.wildmenumode() == 1 and "<C-n>" or "<Down>" end, { expr = true })

local map = function(lhs, rhs, desc) vim.keymap.set("n", lhs, rhs, { desc = desc }) end
map("<leader><leader>", ":find ", "Find file")
map("<leader>ff", ":find ", "Find file")
map("<leader>fr", ":Recent ", "Recent files")
map("<leader>fb", ":buffer ", "Buffers")
map("<leader>/", ":Grep ", "Live grep")
map("<leader>sk", ":Keys ", "Search keymaps")
map("<leader>sw", function() vim.cmd("silent grep! -w " .. vim.fn.shellescape(vim.fn.expand("<cword>"))) vim.cmd("copen") end, "Grep word")

return M
