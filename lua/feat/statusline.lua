-- Statusline: mode | branch | file [+] | diagnostics | lsp progress ... autosave ft | l:c
local M = {}

local modes = {
  n = { "NORMAL", "StlNormal" }, i = { "INSERT", "StlInsert" }, v = { "VISUAL", "StlVisual" },
  V = { "V-LINE", "StlVisual" }, ["\22"] = { "V-BLOCK", "StlVisual" }, c = { "COMMAND", "StlCommand" },
  R = { "REPLACE", "StlReplace" }, t = { "TERM", "StlCommand" }, s = { "SELECT", "StlVisual" },
}

local progress = {} -- client_id -> "title 40%"
local rec -- register being recorded; cmdheight=0 hides nvim's own "recording @k"

local function hl()
  local get = function(n) return vim.api.nvim_get_hl(0, { name = n, link = false }) end
  local bg = get("StatusLine").bg
  local chip_fg = bg or get("Pmenu").bg -- transparent StatusLine: mode chip text still needs a dark fg
  for name, from in pairs({ StlNormal = "Function", StlInsert = "String", StlVisual = "Statement", StlCommand = "Constant", StlReplace = "DiagnosticError", StlRec = "DiagnosticWarn" }) do
    vim.api.nvim_set_hl(0, name, { fg = chip_fg, bg = get(from).fg, bold = true })
  end
  vim.api.nvim_set_hl(0, "StlDim", { fg = get("Comment").fg, bg = bg })
end

function M.render()
  local m = modes[vim.api.nvim_get_mode().mode:sub(1, 1)] or modes.n
  local parts = { "%#" .. m[2] .. "# " .. m[1] .. " %*" }
  if rec then parts[#parts + 1] = "%#StlRec# REC @" .. rec .. " %*" end
  local branch = vim.b.git_branch
  if branch then parts[#parts + 1] = "%#StlDim# " .. branch .. "%*" end
  parts[#parts + 1] = " %<%f %m%r"
  local diag = vim.diagnostic.status()
  if diag ~= "" then parts[#parts + 1] = " " .. diag end
  local p = next(progress) and progress[next(progress)]
  if p then parts[#parts + 1] = " %#StlDim#" .. p .. "%*" end
  parts[#parts + 1] = "%="
  local as = package.loaded["feat.autosave"] -- loaded after this module
  if as and as.enabled(0) then parts[#parts + 1] = "%#StlDim#autosave%* " end
  parts[#parts + 1] = (vim.bo.filetype ~= "" and "%#StlDim#" .. vim.bo.filetype .. "%* " or "")
  parts[#parts + 1] = "%#" .. m[2] .. "# %l:%c %*"
  return table.concat(parts)
end

vim.o.statusline = "%!v:lua.require'feat.statusline'.render()"

local g = vim.api.nvim_create_augroup("statusline", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", { group = g, callback = hl })
-- reg_recording() is still set during RecordingLeave, so track it from the event
vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
  group = g,
  callback = function(a)
    rec = a.event == "RecordingEnter" and vim.fn.reg_recording() or nil
    vim.cmd.redrawstatus()
  end,
})
hl()

vim.api.nvim_create_autocmd("LspProgress", {
  group = g,
  callback = function(a)
    local v = a.data.params.value
    local id = a.data.client_id
    progress[id] = v.kind ~= "end" and ((v.title or "") .. (v.percentage and (" " .. v.percentage .. "%%") or "")) or nil
    vim.cmd.redrawstatus()
  end,
})

-- branch per buffer, async (never blocks redraw)
vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained" }, {
  group = g,
  callback = function(a)
    local dir = vim.fs.dirname(vim.api.nvim_buf_get_name(a.buf))
    if dir == "" or vim.bo[a.buf].buftype ~= "" or vim.fn.isdirectory(dir) == 0 then return end
    vim.system({ "git", "-C", dir, "branch", "--show-current" }, { text = true }, function(r)
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(a.buf) then return end
        local b = vim.trim(r.stdout or "")
        vim.b[a.buf].git_branch = (r.code == 0 and b ~= "") and b or nil
        vim.cmd.redrawstatus()
      end)
    end)
  end,
})

return M
