-- Window-local project cwd (replaces project.nvim): on BufEnter, :lcd to the nearest root.
local M = {}

-- nearest of these wins; wiki dirs are roots too (vimwiki_personal has no .git)
M.markers = { ".git", "Makefile", "go.mod", "package.json", "pyproject.toml", "Chart.yaml" }
M.dirs = { vim.fn.expand("~/vimwiki"), vim.fn.expand("~/vimwiki_personal") }

--- @param path string absolute file path
--- @return string? root
function M.find(path)
  for _, d in ipairs(M.dirs) do
    if vim.startswith(path, d .. "/") then return d end
  end
  -- vim.fs.root with a flat list prefers earlier markers over nearer dirs; we want nearest dir
  for dir in vim.fs.parents(path) do
    for _, m in ipairs(M.markers) do
      if vim.uv.fs_stat(dir .. "/" .. m) then return dir end
    end
  end
end

vim.api.nvim_create_autocmd("BufEnter", {
  group = vim.api.nvim_create_augroup("root", { clear = true }),
  callback = function(a)
    if vim.bo[a.buf].buftype ~= "" then return end
    local name = vim.api.nvim_buf_get_name(a.buf)
    if name == "" or name:find("^%w+://") then return end -- unnamed / fugitive:// / oil://
    local root = M.find(name)
    if root and root ~= vim.fn.getcwd(0) then vim.cmd.lcd(vim.fn.fnameescape(root)) end
  end,
})

return M
