local H = dofile("tests/helper.lua")
local test, eq, feed = H.test, H.eq, H.feed
local pack = require("core.pack")
local WIKI = vim.fn.expand("~/vimwiki/zz_completion_spec.md")

test("blink not loaded at startup, native autocomplete off", function()
  eq(pack.loaded["blink.cmp"], nil)
  eq(vim.o.autocomplete, false)
end)

-- InsertEnter lazy-loads blink; setup finishes async (prebuilt fuzzy binary check)
local function ready()
  feed("i<Esc>")
  assert(H.wait(30000, function()
    return package.loaded["blink.cmp.fuzzy"] and require("blink.cmp.fuzzy").implementation_type == "rust"
  end), "blink not ready with rust fuzzy matcher")
end

-- blink is async (menu fill, accept, snippet jump), so tests type like a person: feed `keys`
-- with "x!" (blocks while in insert mode) and let a timer type each of `chunks` on its own tick,
-- the first once want(items) holds (or `ms` passed). Leaving insert mode (<Esc>, or a snippet
-- placeholder in select mode) returns. items snapshot: label -> list of source ids.
local function live(keys, want, chunks, ms)
  local cmp, got, t0 = require("blink.cmp"), nil, vim.uv.hrtime()
  chunks = vim.deepcopy(chunks)
  local timer = assert(vim.uv.new_timer())
  timer:start(50, 50, vim.schedule_wrap(function()
    if timer:is_closing() then return end
    if not got then
      local items = {}
      for _, it in ipairs(cmp.get_items()) do
        items[it.label] = items[it.label] or {}
        table.insert(items[it.label], it.source_id)
      end
      if want and not want(items) and (vim.uv.hrtime() - t0) / 1e6 < (ms or 5000) then return end
      got = items
    end
    local k = table.remove(chunks, 1)
    if #chunks == 0 then timer:close() end
    vim.api.nvim_feedkeys(vim.keycode(k), "t", false)
  end))
  vim.api.nvim_feedkeys(vim.keycode(keys), "xt!", false)
  return got
end

-- lsp: wait for a client first; blink only asks a late-attaching server on the next keystroke
local function insert(path, text, want, chunks, ms, lsp)
  vim.cmd("edit! " .. path)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "" })
  if lsp then assert(H.wait(15000, function() return #vim.lsp.get_clients({ bufnr = 0, name = lsp }) > 0 end), lsp) end
  return live("i" .. text, want, chunks or { "<Esc>" }, ms)
end

local function has(label, source)
  return function(items) return items[label] ~= nil and (not source or vim.tbl_contains(items[label], source)) end
end

test("loads on InsertEnter with the prebuilt rust fuzzy matcher", function()
  vim.cmd("enew!")
  ready()
  eq(pack.loaded["blink.cmp"], true)
end)

test("docs window + signature help on, blink cmdline off (ui2 popup owns :)", function()
  local c = require("blink.cmp.config")
  eq(c.completion.documentation.auto_show, true)
  eq(c.signature.enabled, true)
  eq(c.cmdline.enabled, false)
end)

test("lua: friendly-snippets req in the menu", function()
  local got = insert(vim.fn.tempname() .. ".lua", "req", has("req"))
  eq(got["req"], { "snippets" })
  vim.cmd("bwipe!")
end)

test("vimwiki: details offered once, <C-y> expands, <Tab> jumps to body", function()
  -- accept selects the ${1:Summary} placeholder (select mode), which returns from insert()
  local got = insert(WIKI, "detai", has("details"), { "<C-y>" })
  eq(vim.api.nvim_get_mode().mode, "s")
  live("Why", nil, { "<Tab>", "body", "<Esc>" })
  eq(vim.bo.filetype, "vimwiki")
  eq(got["details"], { "snippets" }, "details exactly once, from snippets")
  eq(vim.api.nvim_buf_get_lines(0, 0, -1, false),
    { "<details>", "<summary>Why</summary>", "", "body", "", "</details>" })
  vim.cmd("bwipe!")
end)

test("vimwiki: wiki links from omni (vimwiki) and lsp (marksman)", function()
  local got = insert(WIKI, "[[inde", function(i) return has("index", "omni")(i) and has("index", "lsp")(i) end, nil, 5000, "marksman")
  assert(vim.tbl_contains(got["index"] or {}, "omni"), "omni: " .. vim.inspect(got["index"]))
  assert(vim.tbl_contains(got["index"] or {}, "lsp"), "lsp: " .. vim.inspect(got["index"]))
  vim.cmd("bwipe!")
end)

test("vimwiki: <Tab> without snippet moves to next table cell", function()
  vim.cmd("edit! " .. WIKI)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "| a | b |" })
  feed("o| c<Tab>d<Esc>")
  local l2 = vim.api.nvim_buf_get_lines(0, 1, 2, false)[1]
  assert(not l2:find("Vimwiki", 1, true) and l2:find("d", 1, true), l2)
  vim.cmd("bwipe!")
end)

os.remove(WIKI)
H.done()
