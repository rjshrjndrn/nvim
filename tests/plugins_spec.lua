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
  eq(names, { "blink.cmp", "friendly-snippets", "gitsigns.nvim", "markdown-preview.nvim", "mason.nvim", "mini.clue", "render-markdown.nvim", "vim-fugitive", "vim-symlink", "vimwiki" })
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

-- run :PackUpdate with vim.system/vim.pack.update/vim.notify stubbed; returns recorded calls
local function pack_update(cmd)
  local orig = { sys = vim.system, upd = vim.pack.update, notify = vim.notify }
  local r = { sys = {}, upd = {}, notes = {} }
  vim.system = function(c, o, cb) r.sys[#r.sys + 1] = { cmd = c, cwd = o.cwd, cb = cb } return {} end
  vim.pack.update = function(names, opts) r.upd[#r.upd + 1] = { names, opts } end
  vim.notify = function(m, l) r.notes[#r.notes + 1] = { m, l } end
  r.restore = function() vim.system, vim.pack.update, vim.notify = orig.sys, orig.upd, orig.notify end
  local ok, err = pcall(vim.cmd, cmd)
  if not ok then r.restore() error(err) end
  return r
end

test("pi: starts through the zsh function that loads its secrets", function()
  local home = vim.fn.tempname()
  vim.fn.mkdir(home, "p")
  vim.fn.writefile({ "function pi() { print -r -- \"function got: $*\" }" }, home .. "/.aliases")
  local cmd = vim.list_extend(require("pi.config").get_launch_cmd(), { "a b" })
  local out = vim.system(cmd, { env = { HOME = home }, text = true }):wait().stdout
  assert(out:find("^function got: .*a b\n$"), out) -- the plugin adds --skill before the prompt
end)

test(":PackUpdate fetches in background, review tab opens after last fetch", function()
  local r = pack_update("PackUpdate")
  local ok, err = pcall(function()
    eq(#r.sys, #vim.pack.get(nil, { info = false }), "one fetch per plugin")
    for _, s in ipairs(r.sys) do
      assert(vim.tbl_contains(s.cmd, "fetch") and vim.tbl_contains(s.cmd, "--tags"), vim.inspect(s.cmd))
      assert(vim.uv.fs_stat(s.cwd .. "/.git"), "cwd is plugin repo: " .. tostring(s.cwd))
    end
    eq(r.upd, {}, "returns before fetches finish")
    for i = 1, #r.sys - 1 do r.sys[i].cb({ code = 0, stdout = "", stderr = "" }) end
    vim.wait(50)
    eq(r.upd, {}, "waits for the last fetch")
    r.sys[#r.sys].cb({ code = 0, stdout = "", stderr = "" })
    vim.wait(200, function() return #r.upd > 0 end)
    eq(r.upd, { { nil, { offline = true } } })
  end)
  r.restore()
  assert(ok, err)
end)

test(":PackUpdate names: fetches only those, a failed fetch warns and still opens review", function()
  local r = pack_update("PackUpdate blink.cmp vimwiki")
  local ok, err = pcall(function()
    eq(#r.sys, 2)
    r.sys[1].cb({ code = 128, stdout = "", stderr = "fatal: boom" })
    r.sys[2].cb({ code = 0, stdout = "", stderr = "" })
    vim.wait(200, function() return #r.upd > 0 end)
    eq(r.upd, { { { "blink.cmp", "vimwiki" }, { offline = true } } })
    local warn = vim.tbl_filter(function(n) return n[2] == vim.log.levels.WARN end, r.notes)
    eq(#warn, 1, vim.inspect(r.notes))
    assert(warn[1][1]:find("blink.cmp") and warn[1][1]:find("fatal: boom"), warn[1][1])
  end)
  r.restore()
  assert(ok, err)
end)

test(":PackList opens review offline, names complete", function()
  local r = pack_update("PackList")
  r.restore()
  eq(#r.sys, 0)
  eq(r.upd, { { nil, { offline = true } } })
  eq(vim.fn.getcompletion("PackUpdate bl", "cmdline"), { "blink.cmp" }, "completes plugin names")
end)

test("render-markdown: lazy on markdown filetypes, draws tables in .md (vimwiki), <leader>um toggles", function()
  -- lazy at startup: covered by "nothing loaded at startup"
  eq(map("n", "<leader>um").desc, "Toggle markdown render")
  local ns
  local function marks()
    ns = ns or vim.api.nvim_get_namespaces()["render-markdown.nvim"]
    return ns and #vim.api.nvim_buf_get_extmarks(0, ns, { 2, 0 }, { 4, -1 }, {}) or 0
  end
  local f = vim.fn.tempname() .. ".md"
  vim.fn.writefile({ "# t", "", "| a | bb |", "|---|---|", "| long cell | x |" }, f)
  vim.cmd("edit " .. f)
  eq(vim.bo.filetype, "vimwiki")
  eq(pack.loaded["render-markdown.nvim"], true)
  eq(require("render-markdown.state").config.file_types, { "markdown", "norg", "rmd", "org", "codecompanion", "vimwiki" })
  assert(vim.wait(3000, function() return marks() > 0 end), "no render marks on the table")
  H.feed("<leader>um")
  assert(vim.wait(3000, function() return marks() == 0 end), "<leader>um did not turn rendering off")
  H.feed("<leader>um")
  assert(vim.wait(3000, function() return marks() > 0 end), "<leader>um did not turn rendering back on")
  vim.cmd("bwipe!")
end)

test("render-markdown: LazyVim look (raw ## headings, no signs, [-] todo icon)", function()
  local f = vim.fn.tempname() .. ".md"
  vim.fn.writefile({ "# One", "", "## Two", "", "```lua", "local x = 1", "```", "", "- [-] doing", "" }, f)
  vim.cmd("edit " .. f)
  vim.api.nvim_win_set_cursor(0, { 10, 0 }) -- cursor line is shown raw; keep it off the checks
  local ns
  local function marks(l)
    ns = ns or vim.api.nvim_get_namespaces()["render-markdown.nvim"]
    return ns and vim.api.nvim_buf_get_extmarks(0, ns, { l - 1, 0 }, { l - 1, -1 }, { details = true }) or {}
  end
  assert(vim.wait(3000, function() return #marks(3) > 0 end), "heading not rendered")
  local function texts(l)
    local out = {}
    for _, m in ipairs(marks(l)) do
      local d = m[4]
      assert(not d.sign_text, "sign on line " .. l .. ": " .. tostring(d.sign_text))
      for _, c in ipairs(d.virt_text or {}) do out[#out + 1] = c[1] end
    end
    return table.concat(out)
  end
  for _, l in ipairs({ 1, 3 }) do
    eq(vim.trim(texts(l)), "", "heading icon on line " .. l)
  end
  texts(5) -- code block: no sign
  assert(texts(9):find("󰥔", 1, true), "[-] not drawn as todo icon: " .. vim.inspect(texts(9)))
  vim.cmd("bwipe!")
end)

H.done()
