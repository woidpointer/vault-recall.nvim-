local config = require("vault-recall.config")

local M = {}

--- Sets the options. Calling it is optional.
---@param opts table|nil
function M.setup(opts)
  config.setup(opts)
end

--- Collects the due cards of the vault and starts a review session.
---@param over { today: string|nil, scope: string|nil }|nil  `today` is for tests;
--- `scope` limits the run to one topic, e.g. "pcie" for #flashcards/pcie,
--- or to the note in the current buffer with "%"
---@return vault_recall.Session|nil
function M.run(over)
  over = over or {}
  local opts = config.get()
  local scoped, note
  if over.scope == "%" then
    local name = vim.api.nvim_buf_get_name(0)
    if name == "" then
      vim.notify("vault-recall: the current buffer has no file", vim.log.levels.ERROR)
      return nil
    end
    note = vim.uv.fs_realpath(name) or name
  elseif over.scope and over.scope ~= "" then
    scoped = config.scoped_tags(opts.tags, over.scope)
    -- Scan the card tags and the scope tag, so a full tag such as "#other/topic" is found too.
    opts = vim.deepcopy(opts)
    for _, tag in ipairs(scoped) do
      if not vim.tbl_contains(opts.tags, tag) then
        table.insert(opts.tags, tag)
      end
    end
  end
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
  -- The histogram and the note eases use all cards. Only the queue takes the scope.
  local queued = scoped and require("vault-recall.scan").in_topic(cards, scoped) or cards
  if note then
    queued = vim.tbl_filter(function(card)
      return (vim.uv.fs_realpath(card.path) or card.path) == note
    end, cards)
  end
  local queue = require("vault-recall.queue").new(queued, today, opts.include_new)
  return require("vault-recall.session").start(queue, ctx, opts, note_eases)
end

--- Returns the topics of the vault for `:VaultRecall {topic}`: "pcie" for #flashcards/pcie.
---@return string[]
function M.topics()
  local opts = config.get()
  local vault = require("vault-recall.vault").resolve(opts)
  if not vault or vim.fn.isdirectory(vault) == 0 then
    return {}
  end
  return require("vault-recall.scan").topics(vault, opts)
end

--- Completion for `:VaultRecall`: "%" and the topics that start with `lead`.
---@param lead string
---@return string[]
function M.complete(lead)
  local items = vim.list_extend({ "%" }, M.topics())
  return vim.tbl_filter(function(t)
    return vim.startswith(t, lead)
  end, items)
end

return M
