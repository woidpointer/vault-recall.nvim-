local M = {}

M.NO_VAULT = "vault-recall: no vault. Set `vault` in setup() or install obsidian.nvim."

--- Returns the vault path. Order: setup() option, then obsidian.nvim (`Obsidian.dir`).
--- The function reads `Obsidian.dir` on every call, so a workspace switch takes effect.
---@param opts { vault: string|nil }
---@return string|nil path
---@return string|nil err
function M.resolve(opts)
  if opts.vault then
    return vim.fn.expand(opts.vault), nil
  end
  -- lazy.nvim loads obsidian.nvim on require; its setup() sets the global `Obsidian`.
  if pcall(require, "obsidian") and type(_G.Obsidian) == "table" and _G.Obsidian.dir then
    return tostring(_G.Obsidian.dir), nil
  end
  return nil, M.NO_VAULT
end

return M
