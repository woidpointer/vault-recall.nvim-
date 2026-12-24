local M = {}

---@class vault_recall.Options
M.defaults = {
  vault = nil, -- string; nil means: ask obsidian.nvim
  tags = { "#flashcards" },
  ignore = { ".obsidian", ".trash" },
  include_new = true,
  comment_on_same_line = false,
  multiline_end_marker = "", -- "" means: an empty line ends a multi-line card
  scheduling = {
    base_ease = 250,
    lapses_interval_change = 0.5,
    easy_bonus = 1.3,
    maximum_interval = 36525,
    load_balance = true,
  },
  keys = {
    reveal = "<Space>",
    again = "0",
    hard = "1",
    good = "2",
    easy = "3",
    edit = "e",
    quit = "q",
  },
  window = { width = 0.6, height = 0.6, border = "rounded" },
}

local options = vim.deepcopy(M.defaults)

local function validate(o)
  vim.validate({
    vault = { o.vault, "string", true },
    tags = { o.tags, "table" },
    ignore = { o.ignore, "table" },
    include_new = { o.include_new, "boolean" },
    comment_on_same_line = { o.comment_on_same_line, "boolean" },
    multiline_end_marker = { o.multiline_end_marker, "string" },
    scheduling = { o.scheduling, "table" },
    keys = { o.keys, "table" },
    window = { o.window, "table" },
  })
  local s = o.scheduling
  vim.validate({
    ["scheduling.base_ease"] = { s.base_ease, "number" },
    ["scheduling.lapses_interval_change"] = { s.lapses_interval_change, "number" },
    ["scheduling.easy_bonus"] = { s.easy_bonus, "number" },
    ["scheduling.maximum_interval"] = { s.maximum_interval, "number" },
    ["scheduling.load_balance"] = { s.load_balance, "boolean" },
  })
end

--- Narrows the card tags to one topic for a single run.
--- A plain name becomes a sub-tag of each tag: "pcie" -> "#flashcards/pcie".
--- A name that starts with "#" is the full tag.
---@param tags string[]
---@param scope string|nil
---@return string[]
function M.scoped_tags(tags, scope)
  if scope == nil or scope == "" then
    return tags
  end
  if scope:sub(1, 1) == "#" then
    return { scope }
  end
  local name = scope:gsub("^/+", ""):gsub("/+$", "")
  local out = {}
  for _, tag in ipairs(tags) do
    table.insert(out, tag .. "/" .. name)
  end
  return out
end

---@param user table|nil
---@return vault_recall.Options
function M.setup(user)
  local merged = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), user or {})
  validate(merged)
  options = merged
  return options
end

---@return vault_recall.Options
function M.get()
  return options
end

return M
