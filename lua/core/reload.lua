-- :Reload re-runs init.lua in place. Modules must be safe to run twice (augroups with clear = true).
-- core.pack is kept: it remembers which plugins are already loaded.
local function reload()
  for name in pairs(package.loaded) do
    if (name:match("^core%.") or name:match("^feat%.") or name == "plugins") and name ~= "core.pack" then
      package.loaded[name] = nil
    end
  end
  local ok, err = pcall(dofile, vim.fn.stdpath("config") .. "/init.lua")
  if ok then
    vim.notify("config reloaded", vim.log.levels.INFO)
  else
    vim.notify("reload failed: " .. err, vim.log.levels.ERROR)
  end
end

vim.api.nvim_create_user_command("Reload", reload, { desc = "Reload config" })
vim.keymap.set("n", "<leader>R", reload, { desc = "Reload config" })
