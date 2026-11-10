local H = dofile("tests/helper.lua")
local test, eq, map = H.test, H.eq, H.map

local SERVERS = { "marksman", "yamlls", "gopls", "pyright", "vtsls", "bashls", "lua_ls", "jsonls", "helm_ls", "dockerls" }

test("mason bin on PATH", function()
  assert(vim.env.PATH:find("mason/bin", 1, true), "PATH")
  eq(vim.fn.executable("marksman"), 1)
end)

test("servers configured + enabled", function()
  for _, s in ipairs(SERVERS) do
    local c = vim.lsp.config[s]
    assert(c and c.cmd and c.filetypes, s .. " config")
    eq(vim.lsp.is_enabled(s), true, s .. " enabled")
  end
end)

test("yamlls covers argocd + helm stays separate", function()
  local ft = vim.lsp.config.yamlls.filetypes
  assert(vim.tbl_contains(ft, "argocd-application"), "argocd ft")
  assert(not vim.tbl_contains(ft, "helm"), "helm must not get yamlls")
end)

local function attach(file, lines, name)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir .. "/.git", "p")
  vim.fn.writefile(lines, dir .. "/" .. file)
  vim.cmd("edit " .. dir .. "/" .. file)
  local ok = H.wait(10000, function() return #vim.lsp.get_clients({ bufnr = 0, name = name }) > 0 end)
  assert(ok, name .. " did not attach to " .. file)
end

test("marksman attaches to markdown", function()
  attach("a.md", { "# hi" }, "marksman")
end)

test("buffer keymaps + completion on attach", function()
  assert(map("n", "gd"), "gd")
  assert(map("n", "<leader>cf"), "format")
  assert(map("n", "<leader>uh"), "inlay hints toggle")
  -- LazyVim aliases next to the 0.12 gr* defaults; bare gr stays unmapped (no grr/gri delay)
  for lhs, desc in pairs({ gI = "Goto implementation", gy = "Goto type definition",
    ["<leader>cr"] = "Rename", ["<leader>ss"] = "Document symbols" }) do
    eq((map("n", lhs) or {}).desc, desc, lhs)
  end
  eq((map("n", "<leader>ca") or {}).desc, "Code action", "<leader>ca n")
  eq((map("x", "<leader>ca") or {}).desc, "Code action", "<leader>ca x")
  eq(vim.fn.maparg("gr", "n"), "", "no bare gr")
  eq(vim.bo.omnifunc, "Complete_wikifiles", "vimwiki keeps link completion")
  eq(vim.o.autocomplete, false, "blink owns completion")
end)

test("argocd application gets schema on yamlls", function()
  attach("app.yaml", { "apiVersion: argoproj.io/v1alpha1", "kind: Application" }, "yamlls")
  eq(vim.bo.filetype, "argocd-application")
  eq(vim.bo.omnifunc, "v:lua.vim.lsp.omnifunc")
  local c = vim.lsp.get_clients({ bufnr = 0, name = "yamlls" })[1]
  local schemas = c.settings.yaml.schemas
  local url = "https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/argoproj.io/application_v1alpha1.json"
  eq(schemas[url], vim.api.nvim_buf_get_name(0))
end)

test("mason: lazy, :Mason cmd, every server has a mason package", function()
  local lsp = require("feat.lsp")
  eq(vim.fn.exists(":Mason"), 2, ":Mason")
  for _, s in ipairs(SERVERS) do assert(lsp.servers[s].mason, s .. " mason package") end
end)

test("mason: missing() lists only servers whose binary is not on PATH", function()
  local lsp, dir, path = require("feat.lsp"), vim.fn.tempname(), vim.env.PATH
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "#!/bin/sh" }, dir .. "/marksman")
  vim.fn.setfperm(dir .. "/marksman", "rwx------")
  vim.env.PATH = dir
  local ok, m = pcall(lsp.missing)
  vim.env.PATH = path
  assert(ok, m)
  table.sort(m)
  eq(#m, #SERVERS - 1, vim.inspect(m))
  assert(not vim.tbl_contains(m, "marksman") and vim.tbl_contains(m, "lua-language-server"), vim.inspect(m))
end)

test("mason: install() refreshes registry then installs each package", function()
  local lsp, got, notes = require("feat.lsp"), {}, {}
  local pack = require("core.pack")
  pack.load(pack.specs["mason.nvim"]) -- real setup first, then stub the registry it hands out
  local orig_reg, orig_notify = package.loaded["mason-registry"], vim.notify
  package.loaded["mason-registry"] = {
    refresh = function(cb) cb() end,
    get_package = function(n)
      return { name = n, install = function(self, _, cb) got[#got + 1] = self.name cb(n ~= "gopls", "boom") end }
    end,
  }
  vim.notify = function(m, l) notes[#notes + 1] = { m, l } end
  local ok, err = pcall(lsp.install, { "marksman", "gopls" })
  H.wait(500, function() return #notes >= 2 end)
  package.loaded["mason-registry"], vim.notify = orig_reg, orig_notify
  assert(ok, err)
  eq(got, { "marksman", "gopls" })
  local errs = vim.tbl_filter(function(n) return n[2] == vim.log.levels.ERROR end, notes)
  eq(#errs, 1, vim.inspect(notes))
  assert(errs[1][1]:find("gopls"), errs[1][1])
end)

H.done()
