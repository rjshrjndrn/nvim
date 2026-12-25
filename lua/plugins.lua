local lazy = require("core.pack").lazy

-- :PackUpdate [names] -> review tab, :write applies, :quit cancels. :PackList same tab, no fetch.
-- vim.pack.update() blocks the editor while fetching, so fetch here in the background
-- (same git args as vim.pack) and open the review offline once every fetch is done.
vim.api.nvim_create_user_command("PackUpdate", function(a)
  local names = #a.fargs > 0 and a.fargs or nil
  local plugs, errs = vim.pack.get(names, { info = false }), {}
  local left = #plugs
  local env = vim.fn.environ()
  env.GIT_DIR, env.GIT_WORK_TREE = nil, nil
  vim.notify(("Fetching %d plugins..."):format(left))
  for _, p in ipairs(plugs) do
    vim.system({ "git", "-c", "gc.auto=0", "fetch", "--quiet", "--tags", "--force", "--recurse-submodules=yes", "origin" },
      { cwd = p.path, text = true, env = env, clear_env = true }, vim.schedule_wrap(function(r)
        if r.code ~= 0 then errs[#errs + 1] = p.spec.name .. ": " .. vim.trim(r.stderr or "") end
        left = left - 1
        if left > 0 then return end
        if #errs > 0 then vim.notify("Fetch failed:\n" .. table.concat(errs, "\n"), vim.log.levels.WARN) end
        vim.pack.update(names, { offline = true })
      end))
  end
end, { nargs = "*", desc = "Update plugins", complete = function(lead)
  return vim.tbl_filter(function(n) return vim.startswith(n, lead) end,
    vim.tbl_map(function(p) return p.spec.name end, vim.pack.get()))
end })
vim.api.nvim_create_user_command("PackList", function() vim.pack.update(nil, { offline = true }) end,
  { desc = "List plugins" })

-- LSP server installer, loaded by :Mason* or when feat.lsp finds a missing server
lazy({
  src = "https://github.com/mason-org/mason.nvim",
  cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUpdate", "MasonLog" },
  config = function() require("mason").setup({ PATH = "skip" }) end,
})

-- open symlinks (stowed dotfiles) as their real path so fugitive/gitsigns see the repo.
-- BufReadPre load: its BufReadPost hook is in place before the same read finishes.
lazy({ src = "https://github.com/aymericbeaumet/vim-symlink", event = "BufReadPre" })

-- git
lazy({
  src = "https://github.com/tpope/vim-fugitive",
  cmd = { "Git", "G", "Gwrite", "Gread", "Gdiffsplit", "Ggrep", "Gclog" },
  keys = {
    { "gw", "<cmd>Gwrite<CR>", desc = "Git write" },
    { "gs", "<cmd>Git<CR>", desc = "Git status" },
    { "<leader>gc", "<cmd>Git commit --sign<CR>", desc = "Git commit signed" },
  },
})

-- gutter signs: staged hunks use their own (dimmer) highlight so staged vs unstaged is visible
lazy({
  src = "https://github.com/lewis6991/gitsigns.nvim",
  event = { "BufReadPre", "BufNewFile" },
  config = function()
    local gs = require("gitsigns")
    gs.setup({
      signs_staged_enable = true,
      on_attach = function(buf)
        local function m(lhs, rhs, desc) vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc }) end
        m("]h", function() gs.nav_hunk("next") end, "Next hunk")
        m("[h", function() gs.nav_hunk("prev") end, "Prev hunk")
        m("<leader>ghs", gs.stage_hunk, "Stage/unstage hunk")
        m("<leader>ghr", gs.reset_hunk, "Reset hunk")
        m("<leader>ghp", gs.preview_hunk_inline, "Preview hunk")
        m("<leader>ghb", function() gs.blame_line({ full = true }) end, "Blame line")
      end,
    })
  end,
})

-- markdown preview in the browser. The server is a prebuilt binary fetched by app/install.sh
-- (curl, no node needed); PackChanged runs it on install/update.
vim.api.nvim_create_autocmd("PackChanged", {
  group = vim.api.nvim_create_augroup("pack_mkdp_build", { clear = true }),
  callback = function(ev)
    local d = ev.data
    if d.spec.name == "markdown-preview.nvim" and (d.kind == "install" or d.kind == "update") then
      local version = vim.json.decode(table.concat(vim.fn.readfile(d.path .. "/package.json"), "")).version
      -- sync (~10s, install/update only): async got killed when nvim exited first (headless +qa)
      local r = vim.system({ "./install.sh", "v" .. version }, { cwd = d.path .. "/app" }):wait()
      if r.code ~= 0 then vim.notify("markdown-preview build failed: " .. r.stderr, vim.log.levels.ERROR) end
    end
  end,
})
lazy({
  src = "https://github.com/iamcco/markdown-preview.nvim",
  cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
  keys = { { "<leader>cp", "<cmd>MarkdownPreviewToggle<CR>", desc = "Markdown preview" } },
  init = function()
    vim.g.mkdp_filetypes = { "markdown", "vimwiki" }
    vim.g.mkdp_auto_close = 0
  end,
  -- plugin/ sets up its commands on BufEnter/FileType: run them for the buffer we're already in
  config = function() vim.cmd("doautocmd <nomodeline> mkdp_init BufEnter") end,
})

-- in-buffer markdown rendering (tables, headings, code blocks). vimwiki needs its ft listed
-- and the markdown parser registered for it (done in the vimwiki spec)
local md_fts = { "markdown", "norg", "rmd", "org", "codecompanion", "vimwiki" }
lazy({
  src = "https://github.com/MeanderingProgrammer/render-markdown.nvim",
  event = "FileType",
  pattern = md_fts,
  keys = { { "<leader>um", "<cmd>RenderMarkdown toggle<CR>", desc = "Toggle markdown render" } },
  -- LazyVim's markdown extra + the old lua/plugins/render-markdown.lua (tag final-lazyvim)
  config = function()
    require("render-markdown").setup({
      file_types = md_fts,
      code = { sign = false, width = "block", right_pad = 1 },
      heading = { sign = false, icons = {} }, -- default icons are boxed digits; keep raw ##
      checkbox = {
        enabled = true,
        render_modes = false,
        bullet = false,
        left_pad = 0,
        right_pad = 1,
        unchecked = { icon = "󰄱 ", highlight = "RenderMarkdownUnchecked" },
        checked = { icon = "󰱒 ", highlight = "RenderMarkdownChecked" },
        custom = { todo = { raw = "[-]", rendered = "󰥔 ", highlight = "RenderMarkdownTodo" } },
      },
    })
  end,
})

-- completion: blink (fuzzy, docs window, signature help). Snippets: snippets/ in this config +
-- friendly-snippets fork, expanded with vim.snippet. Preset keys: <C-y> accept, <Tab>/<S-Tab>
-- snippet jump, else fall back to the buffer's own map (vimwiki table cells).
vim.pack.add({ { src = "https://github.com/rjshrjndrn/friendly-snippets", version = "patch-1" } }, { load = function() end })
lazy({
  src = "https://github.com/saghen/blink.cmp",
  version = vim.version.range("1.*"), -- release tag: blink downloads the prebuilt rust matcher
  event = "InsertEnter",
  config = function()
    vim.cmd.packadd("friendly-snippets")
    require("blink.cmp").setup({
      keymap = { preset = "default" },
      cmdline = { enabled = false }, -- ui2 + feat/cmdline own the cmdline popup
      completion = { documentation = { auto_show = true, auto_show_delay_ms = 200 } },
      signature = { enabled = true },
      sources = {
        default = { "lsp", "path", "snippets", "buffer" },
        per_filetype = { vimwiki = { inherit_defaults = true, "omni" } }, -- [[ wiki link completion
      },
    })
  end,
})

-- wiki
lazy({
  src = "https://github.com/vimwiki/vimwiki",
  cmd = { "VimwikiIndex", "VimwikiDiaryIndex", "VimwikiMakeDiaryNote" },
  event = { "BufReadPre", "BufNewFile" },
  pattern = { "*.md", "*.wiki" },
  keys = {
    { "<leader>ww", "<cmd>VimwikiIndex<CR>", desc = "Wiki index" },
    { "<leader>wi", "<cmd>VimwikiDiaryIndex<CR>", desc = "Wiki diary index" },
    { "<leader>w<leader>w", "<cmd>VimwikiMakeDiaryNote<CR>", desc = "Wiki diary today" },
  },
  init = function()
    vim.g.vimwiki_markdown_link_ext = 1
    vim.g.taskwiki_markup_syntax = "markdown"
    vim.g.markdown_folding = 0
    vim.g.vimwiki_list = {
      { path = "~/vimwiki/", syntax = "markdown", ext = ".md" },
      { path = "~/vimwiki_personal/", syntax = "markdown", ext = ".md" },
    }
    vim.g.vimwiki_ext2syntax = { [".md"] = "markdown", [".mkd"] = "markdown", [".wiki"] = "media", [".rajesh"] = "markdown" }
    vim.g.vimwiki_folding = "custom"
    vim.g.vimwiki_listsyms = " x"
    vim.treesitter.language.register("markdown", "vimwiki")
  end,
  config = function() require("feat.wikifold") end,
})

-- key hints: loads after first screen draw, so startup pays nothing
lazy({
  src = "https://github.com/nvim-mini/mini.clue",
  event = "UIEnter",
  config = function()
    local clue = require("mini.clue")
    local both = { "n", "x" }
    local group = function(keys, desc) return { mode = both, keys = "<Leader>" .. keys, desc = desc } end
    clue.setup({
      window = { delay = 300, config = { width = "auto", border = "rounded" } },
      triggers = {
        { mode = both, keys = "<Leader>" },
        { mode = both, keys = "g" },
        { mode = both, keys = "z" },
        { mode = "n", keys = "[" },
        { mode = "n", keys = "]" },
        { mode = "n", keys = "<C-w>" },
        { mode = both, keys = '"' },
        { mode = both, keys = "'" },
        { mode = both, keys = "`" },
        { mode = { "i", "c" }, keys = "<C-r>" },
        { mode = "i", keys = "<C-x>" },
      },
      clues = {
        group("a", "+ai/age"), group("b", "+buffer"), group("c", "+code"), group("f", "+find"),
        group("g", "+git"), group("p", "+pi/paste"), group("q", "+quit"), group("s", "+search"),
        group("t", "+tab"), group("u", "+ui"), group("w", "+wiki"),
        group("gh", "+hunk"), clue.gen_clues.square_brackets(),
        clue.gen_clues.builtin_completion(),
        clue.gen_clues.g(),
        clue.gen_clues.marks(),
        clue.gen_clues.registers(),
        clue.gen_clues.windows({ submode_resize = true }),
        clue.gen_clues.z(),
      },
    })
  end,
})

-- pi (local dev plugin)
local pi_keys = { "<leader>pp", "<leader>pe", "<leader>pc", "<leader>ap", { "<leader>ap", mode = "x" } }
lazy({
  dir = vim.fn.expand("~/Documents/Projects/pi.nvim"),
  name = "pi.nvim",
  cmd = { "PiAsk", "PiToggle", "PiStop" },
  keys = pi_keys,
  config = function()
    require("pi.backends").register("omp", { bin = "omp" })
    -- the zsh function `pi` gives pi its secrets from gopass
    require("pi").setup({
      backend = "pi",
      backend_opts = { bin = "zsh", extra_args = { "-c", 'source ~/.aliases; pi "$@"', "pi" } },
    })
  end,
})
