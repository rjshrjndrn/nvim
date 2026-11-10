-- Lazy loading on top of vim.pack (which has none).
--   pack.lazy({ src = "https://github.com/x/y", keys = {...}, cmd = {...}, event = {...}, pattern = "*.md", init = fn, config = fn })
--   pack.lazy({ dir = "/local/plugin", ... })   -- local dev plugin, never cloned
-- vim.pack installs `src` plugins but does not load them (load = noop); first trigger runs :packadd.
local M = { loaded = {}, specs = {} }

local function name_of(spec)
  return spec.name or vim.fs.basename(spec.dir or spec.src):gsub("%.git$", "")
end

local function source_dir(dir)
  vim.opt.rtp:prepend(dir)
  for _, sub in ipairs({ "plugin", "ftdetect" }) do
    for _, f in ipairs(vim.fn.glob(dir .. "/" .. sub .. "/**/*.{vim,lua}", false, true)) do
      vim.cmd.source(vim.fn.fnameescape(f))
    end
  end
end

function M.load(spec)
  local name = name_of(spec)
  if M.loaded[name] then return end
  M.loaded[name] = true
  for _, c in ipairs(spec._cmds or {}) do pcall(vim.api.nvim_del_user_command, c) end
  for _, k in ipairs(spec._keys or {}) do pcall(vim.keymap.del, k.mode, k[1]) end
  if spec.dir then source_dir(spec.dir) else vim.cmd.packadd(name) end
  -- keys with an rhs are user maps: re-set after plugin/ so they win over plugin defaults
  for _, k in ipairs(spec._keys or {}) do
    if k[2] then vim.keymap.set(k.mode, k[1], k[2], { desc = k.desc }) end
  end
  if spec.config then spec.config() end
  vim.api.nvim_exec_autocmds("User", { pattern = "PackLoad", data = name, modeline = false })
end

local function list(x) return type(x) == "table" and x or { x } end

function M.lazy(spec)
  M.specs[name_of(spec)] = spec
  if spec.src then
    vim.pack.add({ { src = spec.src, name = spec.name, version = spec.version } }, { load = function() end, confirm = false })
  end
  if spec.init then spec.init() end
  -- :Reload: plugin already live, re-apply user keys + config only, never put stubs back
  if M.loaded[name_of(spec)] then
    for _, k in ipairs(spec.keys and list(spec.keys) or {}) do
      if type(k) == "table" and k[2] then vim.keymap.set(k.mode or "n", k[1], k[2], { desc = k.desc }) end
    end
    if spec.config then spec.config() end
    return
  end
  if not (spec.cmd or spec.keys or spec.event) then return M.load(spec) end

  spec._cmds = spec.cmd and list(spec.cmd) or {}
  for _, c in ipairs(spec._cmds) do
    vim.api.nvim_create_user_command(c, function(a)
      M.load(spec)
      vim.cmd({ cmd = c, args = a.fargs, bang = a.bang, range = a.range > 0 and { a.line1, a.line2 } or nil })
    end, { nargs = "*", bang = true, range = true, complete = function(arg, line)
      M.load(spec)
      return vim.fn.getcompletion(line, "cmdline")
    end })
  end

  spec._keys = {}
  for _, k in ipairs(spec.keys and list(spec.keys) or {}) do
    k = type(k) == "string" and { k } or k
    k.mode = k.mode or "n"
    table.insert(spec._keys, k)
    vim.keymap.set(k.mode, k[1], function()
      M.load(spec)
      if type(k[2]) == "function" then return k[2]() end
      -- replay: rhs if given, else the key itself (now mapped by the plugin)
      vim.api.nvim_feedkeys(vim.keycode(k[2] or k[1]), "m", false)
    end, { desc = k.desc })
  end

  if spec.event then
    vim.api.nvim_create_autocmd(spec.event, {
      group = vim.api.nvim_create_augroup("pack_" .. name_of(spec), { clear = true }),
      pattern = spec.pattern,
      once = true,
      callback = function() M.load(spec) end,
    })
  end
end

return M
