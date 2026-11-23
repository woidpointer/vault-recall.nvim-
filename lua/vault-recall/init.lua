local config = require("vault-recall.config")

local M = {}

--- Sets the options. Calling it is optional.
---@param opts table|nil
function M.setup(opts)
  config.setup(opts)
end

--- Collects the due cards of the vault and starts a review session.
---@param over { today: string|nil }|nil  `today` is for tests
---@return vault_recall.Session|nil
function M.run(over)
  over = over or {}
  local opts = config.get()
  local date = require("vault-recall.date")
  local scheduler = require("vault-recall.scheduler")

  local vault, err = require("vault-recall.vault").resolve(opts)
  if not vault then
    vim.notify(err, vim.log.levels.ERROR)
    return nil
  end
  if vim.fn.isdirectory(vault) == 0 then
    vim.notify("vault-recall: vault folder not found: " .. vault, vim.log.levels.ERROR)
    return nil
  end

  local today = over.today or date.today()
  local cards = require("vault-recall.scan").collect(vault, opts)

  local eases = {}
  for _, card in ipairs(cards) do
    local s = card.schedules[1]
    if s and s.due then
      eases[card.path] = eases[card.path] or {}
      table.insert(eases[card.path], s.ease)
    end
  end
  local note_eases = {}
  for path, list in pairs(eases) do
    note_eases[path] = scheduler.note_ease(list, opts.scheduling.base_ease)
  end

  local ctx = {
    today = today,
    opts = opts.scheduling,
    histogram = scheduler.histogram(cards, today),
  }
  local queue = require("vault-recall.queue").new(cards, today, opts.include_new)
  return require("vault-recall.session").start(queue, ctx, opts, note_eases)
end

return M
