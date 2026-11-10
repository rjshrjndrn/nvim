-- Native LSP: no lspconfig, no mason. Binaries come from the old mason install.
-- shortcut: reuses ~/.local/share/nvim/mason/bin from the LazyVim profile; install servers via mise/pacman if that dir goes away.
vim.env.PATH = vim.fn.expand("~/.local/share/nvim/mason/bin") .. ":" .. vim.env.PATH

local servers = {
  marksman = { cmd = { "marksman", "server" }, filetypes = { "markdown", "vimwiki" }, root_markers = { ".marksman.toml" } },
  yamlls = {
    cmd = { "yaml-language-server", "--stdio" },
    filetypes = { "yaml", "yaml.docker-compose", "argocd-application", "argocd-applicationset" },
    settings = { yaml = { keyOrdering = false, schemaStore = { enable = true, url = "https://www.schemastore.org/api/json/catalog.json" }, schemas = {} } },
  },
  gopls = {
    cmd = { "gopls" },
    filetypes = { "go", "gomod", "gowork", "gotmpl" },
    root_markers = { "go.work", "go.mod" },
    settings = { gopls = { gofumpt = true, staticcheck = true, usePlaceholders = true, hints = { parameterNames = true, assignVariableTypes = true } } },
  },
  pyright = { cmd = { "pyright-langserver", "--stdio" }, filetypes = { "python" }, root_markers = { "pyproject.toml", "setup.py", "requirements.txt" } },
  vtsls = { cmd = { "vtsls", "--stdio" }, filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" }, root_markers = { "tsconfig.json", "package.json" } },
  bashls = { cmd = { "bash-language-server", "start" }, filetypes = { "sh", "bash" } },
  lua_ls = {
    cmd = { "lua-language-server" },
    filetypes = { "lua" },
    root_markers = { ".luarc.json", "stylua.toml" },
    settings = { Lua = { runtime = { version = "LuaJIT" }, workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } } } },
  },
  jsonls = { cmd = { "vscode-json-language-server", "--stdio" }, filetypes = { "json", "jsonc" } },
  helm_ls = { cmd = { "helm_ls", "serve" }, filetypes = { "helm" }, root_markers = { "Chart.yaml" } },
  dockerls = { cmd = { "docker-langserver", "--stdio" }, filetypes = { "dockerfile" } },
}

vim.lsp.config("*", { root_markers = { ".git" } })
for name, cfg in pairs(servers) do
  if cfg.root_markers then table.insert(cfg.root_markers, ".git") end
  vim.lsp.config(name, cfg)
end
vim.lsp.enable(vim.tbl_keys(servers))

-- argocd: point yamlls at the CRD schema for this buffer
local ARGO = "https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/argoproj.io/"
local argo_schema = { ["argocd-application"] = ARGO .. "application_v1alpha1.json", ["argocd-applicationset"] = ARGO .. "applicationset_v1alpha1.json" }

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("lsp_attach", { clear = true }),
  callback = function(a)
    local client = assert(vim.lsp.get_client_by_id(a.data.client_id))
    local buf = a.buf
    local map = function(lhs, rhs, desc, mode) vim.keymap.set(mode or "n", lhs, rhs, { buffer = buf, desc = desc }) end
    -- 0.12 defaults already: K, grn, gra, grr, gri, grt, gO, <C-s>, [d ]d
    map("gd", vim.lsp.buf.definition, "Goto definition")
    map("gD", vim.lsp.buf.declaration, "Goto declaration")
    -- LazyVim aliases for the 0.12 gri/grt/gra/grn/gO defaults
    map("gI", vim.lsp.buf.implementation, "Goto implementation")
    map("gy", vim.lsp.buf.type_definition, "Goto type definition")
    map("<leader>ca", vim.lsp.buf.code_action, "Code action", { "n", "x" })
    map("<leader>cr", vim.lsp.buf.rename, "Rename")
    map("<leader>ss", vim.lsp.buf.document_symbol, "Document symbols")
    map("<leader>cf", function() vim.lsp.buf.format({ async = true }) end, "Format", { "n", "x" })
    map("<leader>cd", vim.diagnostic.open_float, "Line diagnostics")
    map("<leader>uh", function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = buf }), { bufnr = buf })
    end, "Toggle inlay hints")

    if client:supports_method("textDocument/foldingRange") then
      for _, win in ipairs(vim.fn.win_findbuf(buf)) do vim.wo[win].foldexpr = "v:lua.vim.lsp.foldexpr()" end
    end
    if client:supports_method("textDocument/documentColor") then vim.lsp.document_color.enable(true, { bufnr = buf }) end

    local schema = client.name == "yamlls" and argo_schema[vim.bo[buf].filetype]
    if schema then
      client.settings.yaml.schemas[schema] = vim.api.nvim_buf_get_name(buf)
      client:notify("workspace/didChangeConfiguration", { settings = client.settings })
    end
  end,
})
