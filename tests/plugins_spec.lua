local H = dofile("tests/helper.lua")
local test, eq, map = H.test, H.eq, H.map
local pack = require("core.pack")

test("nothing loaded at startup", function()
  eq(pack.loaded, {})
  eq(package.loaded.pi, nil)
  eq(vim.g.loaded_fugitive, nil)
  eq(vim.g.loaded_vimwiki, nil)
end)

test("plugins installed by vim.pack", function()
  local names = vim.tbl_map(function(p) return p.spec.name end, vim.pack.get())
  table.sort(names)
  eq(names, { "blink.cmp", "friendly-snippets", "gitsigns.nvim", "markdown-preview.nvim", "mini.clue", "vim-fugitive", "vimwiki" })
end)

test("lazy stubs: keys + cmds", function()
  for _, k in ipairs({
    { "n", "<leader>ww" }, { "n", "<leader>wi" }, { "n", "<leader>w<leader>w" },
    { "n", "gw" }, { "n", "gs" }, { "n", "<leader>gc" },
    { "n", "<leader>ap" }, { "x", "<leader>ap" }, { "n", "<leader>pp" }, { "n", "<leader>pe" }, { "n", "<leader>pc" },
  }) do
    assert(map(k[1], k[2]), k[1] .. " " .. k[2] .. " missing")
  end
  for _, c in ipairs({ "VimwikiIndex", "Git", "Gwrite", "PiToggle", "PiAsk" }) do
    eq(vim.fn.exists(":" .. c), 2, c)
  end
end)

test("fugitive loads on :Git", function()
  vim.cmd("silent! Git --version")
  eq(vim.g.loaded_fugitive, 1)
end)

test("vimwiki loads on *.md and sets filetype in wiki dir", function()
  local f = vim.fn.expand("~/vimwiki/index.md")
  vim.cmd("edit " .. f)
  eq(vim.g.loaded_vimwiki, 1)
  eq(vim.bo.filetype, "vimwiki")
  eq(vim.wo.foldexpr, "v:lua.VimwikiFold(v:lnum)", "custom fold")
  vim.cmd("bwipe!")
end)

-- real repo: one staged hunk, one unstaged hunk
local function git_fixture()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local function git(...) vim.system({ "git", "-C", dir, ... }):wait() end
  git("init", "-q")
  git("config", "user.email", "t@t")
  git("config", "user.name", "t")
  git("config", "commit.gpgsign", "false")
  vim.fn.writefile({ "a", "b", "c", "d", "e", "f", "g", "h" }, dir .. "/f.txt")
  git("add", "f.txt")
  git("commit", "-qm", "init")
  vim.fn.writefile({ "A", "b", "c", "d", "e", "f", "g", "h" }, dir .. "/f.txt")
  git("add", "f.txt")                                                         -- line 1 staged
  vim.fn.writefile({ "A", "b", "c", "d", "e", "f", "g", "H" }, dir .. "/f.txt") -- line 8 unstaged
  return dir .. "/f.txt"
end

test("gitsigns: loads on file read, staged and unstaged signs differ", function()
  vim.cmd("edit " .. git_fixture())
  assert(pack.loaded["gitsigns.nvim"], "gitsigns not loaded on BufReadPre")
  local signs = {}
  assert(H.wait(5000, function()
    signs = {}
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true, type = "sign" })) do
      signs[m[2] + 1] = m[4].sign_hl_group
    end
    return signs[1] and signs[8]
  end), "signs never appeared: " .. vim.inspect(signs))
  eq(signs[1], "GitSignsStagedChange")
  eq(signs[8], "GitSignsChange")
  -- hunk keys are buffer-local, set on attach
  for _, k in ipairs({ "]h", "[h", "<leader>ghs", "<leader>ghr", "<leader>ghp", "<leader>ghb" }) do
    local m = map("n", k)
    assert(m and m.buffer == 1, k .. " missing")
  end
  vim.cmd("bwipe!")
end)

test("markdown-preview: lazy, <leader>cp, works in vimwiki buffers, server binary present", function()
  eq(pack.loaded["markdown-preview.nvim"], nil)
  eq(map("n", "<leader>cp").desc, "Markdown preview")
  eq(vim.fn.exists(":MarkdownPreviewToggle"), 2)
  local f = vim.fn.tempname() .. ".md"
  vim.fn.writefile({ "# x" }, f)
  vim.cmd("edit " .. f)
  vim.g.mkdp_browserfunc = "MkdpTestOpen" -- don't launch a real browser
  vim.cmd("function! MkdpTestOpen(url)\n let g:mkdp_test_url = a:url\n endfunction")
  vim.cmd("MarkdownPreviewToggle") -- stub: loads plugin, then runs the real command
  eq(pack.loaded["markdown-preview.nvim"], true)
  eq(vim.fn.exists(":MarkdownPreviewToggle"), 2, "buffer command after load")
  assert(vim.wait(10000, function() return vim.g.mkdp_test_url ~= nil end), "server never opened the page")
  assert(vim.g.mkdp_test_url:match("^http://.*:%d+/page/%d+$"), vim.g.mkdp_test_url)
  vim.cmd("MarkdownPreviewStop")
  vim.cmd("bwipe!")
  assert(vim.tbl_contains(vim.g.mkdp_filetypes, "vimwiki"), vim.inspect(vim.g.mkdp_filetypes))
  local dir = vim.fn.globpath(vim.o.packpath, "pack/*/opt/markdown-preview.nvim", false, true)[1]
  eq(vim.fn.executable(dir .. "/app/bin/markdown-preview-linux"), 1)
end)

test("pi: load replaces stubs with pi's own maps", function()
  pack.load(pack.specs["pi.nvim"])
  assert(package.loaded.pi, "pi not required")
  eq(require("pi.config").options.keymaps.prefix, "<leader>p")
  local m = map("n", "<leader>pp")
  assert(m and m.callback, "<leader>pp")
  local src = debug.getinfo(m.callback, "S").source
  assert(src:find("pi.nvim"), "map still a stub: " .. src)
end)

test(":PackUpdate / :PackList wrap vim.pack.update", function()
  local orig, calls = vim.pack.update, {}
  vim.pack.update = function(names, opts) calls[#calls + 1] = { names, opts } end
  vim.cmd("PackUpdate")
  vim.cmd("PackUpdate blink.cmp vimwiki")
  vim.cmd("PackList")
  vim.pack.update = orig
  eq(calls, { { nil, nil }, { { "blink.cmp", "vimwiki" }, nil }, { nil, { offline = true } } })
  eq(vim.fn.getcompletion("PackUpdate bl", "cmdline"), { "blink.cmp" }, "completes plugin names")
end)

H.done()
