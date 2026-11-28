-- :MakePdf  current markdown file -> file.pdf next to it (pandoc -> html -> headless chromium)
local M = { pandoc = "pandoc", chromium = "chromium" }

local function err(msg) vim.notify("MakePdf: " .. msg, vim.log.levels.ERROR) end

function M.make()
  local src = vim.api.nvim_buf_get_name(0)
  if src == "" then return err("buffer has no file") end
  if vim.bo.modified then return err("save the file first") end
  for _, bin in ipairs({ M.pandoc, M.chromium }) do
    if vim.fn.executable(bin) == 0 then return err(bin .. " not found on PATH") end
  end
  local out = vim.fn.fnamemodify(src, ":r") .. ".pdf"
  local tmp = vim.fn.tempname()
  local html = tmp .. ".html"
  local function fail(what, r)
    err(what .. " failed: " .. vim.trim(r.stderr or ""))
    vim.fn.delete(tmp, "rf")
    vim.fn.delete(html)
  end
  -- gfm: tables, task lists, raw <details>; cwd + embed so relative images survive the move to /tmp
  vim.system({ M.pandoc, src, "-f", "gfm", "-s", "--embed-resources",
    "--metadata", "pagetitle=" .. vim.fn.fnamemodify(src, ":t:r"), "-o", html },
    { cwd = vim.fs.dirname(src) }, vim.schedule_wrap(function(r)
      if r.code ~= 0 then return fail("pandoc", r) end
      -- own profile dir: never touches a running chromium
      vim.system({ M.chromium, "--headless", "--disable-gpu", "--no-pdf-header-footer",
        "--user-data-dir=" .. tmp, "--print-to-pdf=" .. out, "file://" .. html }, {}, vim.schedule_wrap(function(c)
        vim.fn.delete(tmp, "rf")
        vim.fn.delete(html)
        if c.code ~= 0 or not vim.uv.fs_stat(out) then return fail("chromium", c) end
        vim.notify("MakePdf: wrote " .. vim.fn.fnamemodify(out, ":~:."))
      end))
    end))
end

vim.api.nvim_create_user_command("MakePdf", M.make, { desc = "Export current markdown to PDF" })

return M
