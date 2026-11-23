local M = {}

function M.check()
  local health = vim.health
  health.start("vault-recall")

  if vim.fn.has("nvim-0.10") == 1 then
    health.ok("Neovim 0.10 or newer")
  else
    health.error("Neovim 0.10 or newer is required")
  end

  if vim.fn.executable("rg") == 1 then
    health.ok("rg found: the scan uses ripgrep")
  else
    health.warn("rg not found: the scan reads every note in Lua")
  end

  local opts = require("vault-recall.config").get()
  local vault, err = require("vault-recall.vault").resolve(opts)
  if not vault then
    health.error(err)
  elseif vim.fn.isdirectory(vault) == 0 then
    health.error("vault folder not found: " .. vault)
  else
    health.ok("vault: " .. vault)
  end
end

return M
