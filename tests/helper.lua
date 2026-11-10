-- Tiny test harness. Specs run inside a full `NVIM_APPNAME=nvim-revamped` session.
local H = { fails = 0, n = 0 }

-- SPEC_OUT: TUI runs (tests/tui.sh) write to a file since stdout is the terminal
local function out(s)
  if vim.env.SPEC_OUT then
    local f = assert(io.open(vim.env.SPEC_OUT, "a"))
    f:write(s .. "\n")
    f:close()
  else
    io.stdout:write(s .. "\n")
  end
end
H.out = out

-- any startup error (init.lua) fails the whole spec
local startup_errs = vim.tbl_filter(function(l) return l:match("^E%d+") or l:match("^Error") end,
  vim.split(vim.fn.execute("messages"), "\n"))
if #startup_errs > 0 then
  out("FAIL startup errors:\n     " .. table.concat(startup_errs, "\n     "))
  vim.cmd("cq!")
end

function H.test(name, fn)
  H.n = H.n + 1
  local ok, err = pcall(fn)
  out((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ("\n     " .. tostring(err))))
  if not ok then H.fails = H.fails + 1 end
end

function H.eq(a, b, msg)
  if not vim.deep_equal(a, b) then
    error((msg and msg .. ": " or "") .. "expected " .. vim.inspect(b) .. " got " .. vim.inspect(a), 2)
  end
end

function H.feed(keys) vim.api.nvim_feedkeys(vim.keycode(keys), "xt", false) end

--- mapping info for lhs in mode, or nil
function H.map(mode, lhs)
  local m = vim.fn.maparg(lhs, mode, false, true)
  return m.lhs and m or nil
end

function H.wait(ms, cond) return vim.wait(ms, cond, 20) end

function H.done()
  out(string.format("%d/%d passed", H.n - H.fails, H.n))
  vim.cmd(H.fails == 0 and "qa!" or "cq!")
end

return H
