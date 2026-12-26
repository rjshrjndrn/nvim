local au = vim.api.nvim_create_autocmd
local g = vim.api.nvim_create_augroup("core", { clear = true })

au("TextYankPost", { group = g, callback = function() vim.hl.on_yank() end })

-- secrets never hit disk via undo/swap/backup, or via shada (copied text)
au({ "BufReadPre", "BufNewFile" }, {
  group = g,
  pattern = { "*.age", "*.gpg", "*.enc", "*.encrypted", "*/.cred/*", "*/.aws/*", ".env*", "*.env" },
  callback = function()
    vim.bo.undofile, vim.bo.swapfile = false, false
    vim.o.backup, vim.o.writebackup = false, false
    vim.o.shada = vim.o.shada:gsub("<%d+", "<0") -- save no registers from this session
  end,
})

-- restore cursor position
au("BufReadPost", {
  group = g,
  callback = function(a)
    local mark = vim.api.nvim_buf_get_mark(a.buf, '"')
    if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(a.buf) then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- argocd yaml + helm templates
local argocd = { ApplicationSet = "argocd-applicationset", Application = "argocd-application" }
local function yaml_kind(_, buf)
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 20, false)) do
    local kind = line:match("^kind:%s*(%w+)%s*$")
    if argocd[kind] then return argocd[kind] end
  end
  return "yaml"
end
vim.filetype.add({
  extension = { yaml = yaml_kind, yml = yaml_kind, tpl = "helm" },
  pattern = {
    [".*%.argocd%-application%.ya?ml"] = "argocd-application",
    [".*%.argocd%-applicationset%.ya?ml"] = "argocd-applicationset",
    [".*/templates/.*%.ya?ml"] = "helm",
  },
})
for _, ft in pairs(argocd) do vim.treesitter.language.register("yaml", ft) end
