-- Finds tagged notes in the vault and collects their cards.
local parser = require("vault-recall.parser")

local M = {}

local function read(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text
end

local function is_ignored(rel, ignore)
  for _, dir in ipairs(ignore) do
    if rel == dir or rel:sub(1, #dir + 1) == dir .. "/" then
      return true
    end
  end
  return false
end

local function rg_candidates(vault, opts)
  local cmd = { "rg", "--files-with-matches", "--fixed-strings", "--no-ignore", "--hidden" }
  vim.list_extend(cmd, { "--glob", "*.md", "--glob", "!.git/**" })
  for _, dir in ipairs(opts.ignore) do
    vim.list_extend(cmd, { "--glob", "!" .. dir .. "/**" })
  end
  for _, tag in ipairs(opts.tags) do
    vim.list_extend(cmd, { "-e", (tag:gsub("^#", "")) })
  end
  cmd[#cmd + 1] = "."
  local res = vim.system(cmd, { cwd = vault, text = true }):wait()
  -- rg exits with 1 when nothing matches.
  if res.code ~= 0 and res.code ~= 1 then
    return nil
  end
  local files = {}
  for line in res.stdout:gmatch("[^\n]+") do
    files[#files + 1] = vault .. "/" .. line:gsub("^%./", "")
  end
  return files
end

local function lua_candidates(vault, opts)
  local ignore = vim.list_extend({ ".git" }, opts.ignore)
  local files = {}
  local iter = vim.fs.dir(vault, {
    depth = math.huge,
    skip = function(rel)
      return not is_ignored(rel, ignore)
    end,
  })
  for rel, kind in iter do
    if kind == "file" and rel:match("%.md$") and not is_ignored(rel, ignore) then
      files[#files + 1] = vault .. "/" .. rel
    end
  end
  return files
end

--- Returns the tagged notes in the vault, sorted.
---@param vault string
---@param opts vault_recall.Options
---@return string[]
function M.files(vault, opts)
  vault = vault:gsub("/$", "")
  local candidates
  if not opts._no_rg and vim.fn.executable("rg") == 1 then
    candidates = rg_candidates(vault, opts)
  end
  candidates = candidates or lua_candidates(vault, opts)

  local files = {}
  for _, path in ipairs(candidates) do
    local text = read(path)
    if text and parser.has_tag(text, opts.tags) then
      files[#files + 1] = path
    end
  end
  table.sort(files)
  return files
end

local function learnable(card)
  return (card.kind == "single" or card.kind == "multi") and not card.callout and not card.fsrs and not card.misplaced
end

--- Returns the learnable cards of all tagged notes.
---@param vault string
---@param opts vault_recall.Options
---@return (vault_recall.Card|{ path: string })[] cards
---@return { notes: integer, cards: integer, skipped: integer } stats
function M.collect(vault, opts)
  local cards = {}
  local stats = { notes = 0, cards = 0, skipped = 0 }
  for _, path in ipairs(M.files(vault, opts)) do
    stats.notes = stats.notes + 1
    for _, card in ipairs(parser.parse(read(path) or "", { end_marker = opts.multiline_end_marker, tags = opts.tags })) do
      if learnable(card) then
        card.path = path
        cards[#cards + 1] = card
      else
        stats.skipped = stats.skipped + 1
      end
    end
  end
  stats.cards = #cards
  return cards, stats
end

--- Returns the cards whose topics hold one of `tags` or a sub-tag of it.
---@param cards { topics: string[]|nil }[]
---@param tags string[]  e.g. { "#flashcards/pcie" }
---@return table[]
function M.in_topic(cards, tags)
  local names = {}
  for _, t in ipairs(tags) do
    names[#names + 1] = (t:gsub("^#", ""))
  end
  local out = {}
  for _, card in ipairs(cards) do
    local keep = false
    for _, topic in ipairs(card.topics or {}) do
      for _, name in ipairs(names) do
        if topic == name or topic:sub(1, #name + 1) == name .. "/" then
          keep = true
        end
      end
    end
    if keep then
      out[#out + 1] = card
    end
  end
  return out
end

--- Returns the sub-tags of `opts.tags` in the tagged notes, sorted: "pcie" for #flashcards/pcie.
---@param vault string
---@param opts vault_recall.Options
---@return string[]
function M.topics(vault, opts)
  local seen = {}
  for _, path in ipairs(M.files(vault, opts)) do
    for _, name in ipairs(parser.topic_tags(read(path) or "", opts.tags)) do
      for _, tag in ipairs(opts.tags) do
        local base = tag:gsub("^#", "") .. "/"
        if name:sub(1, #base) == base and #name > #base then
          seen[name:sub(#base + 1)] = true
        end
      end
    end
  end
  local out = vim.tbl_keys(seen)
  table.sort(out)
  return out
end

return M
