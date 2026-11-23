-- SM-2 variant of obsidian-spaced-repetition (OSR).
-- Port of OSR src/scheduling/algorithms/osr/note-scheduling.ts and
-- src/scheduling/due-date-histogram.ts (commit 298c19f). Pure Lua, no vim API.
local date = require("vault-recall.date")

local M = {}

---@alias vault_recall.Rating "again"|"hard"|"good"|"easy"

---@class vault_recall.SchedulingOpts
---@field base_ease integer
---@field lapses_interval_change number
---@field easy_bonus number
---@field maximum_interval integer
---@field load_balance boolean

---@class vault_recall.Context
---@field today string
---@field opts vault_recall.SchedulingOpts
---@field histogram table<integer, integer>|nil  days from today -> card count
---@field start_ease integer|nil  start ease of a new card

--- JavaScript Math.round: round half up.
local function round(x)
  return math.floor(x + 0.5)
end

--- OSR findLeastUsedIntervalOverRange.
local function least_used(histogram, original, fuzz)
  if not histogram[original] then
    return original
  end
  local interval = original
  for i = 1, fuzz do
    for _, ivl in ipairs({ original - i, original + i }) do
      if not histogram[ivl] then
        return ivl
      end
      if histogram[ivl] < histogram[interval] then
        interval = ivl
      end
    end
  end
  return interval
end

local function fuzz_for(interval)
  if interval <= 21 then
    return 1
  elseif interval <= 180 then
    return math.min(3, math.floor(interval * 0.05))
  end
  return math.min(7, math.floor(interval * 0.025))
end

--- Computes the next schedule of a card.
---@param rating vault_recall.Rating
---@param state vault_recall.Schedule|nil  nil for a new card
---@param ctx vault_recall.Context
---@return { due: string, interval: number, ease: integer }
function M.review(rating, state, ctx)
  local o = ctx.opts
  local interval, ease, delay
  if state and state.due then
    interval = state.interval
    ease = state.ease
    delay = math.max(0, date.diff_days(ctx.today, state.due))
  else
    interval = 1
    ease = ctx.start_ease or o.base_ease
    delay = 0
  end
  interval = math.max(1, interval)

  if rating == "easy" then
    ease = ease + 20
    interval = (interval + delay) * ease / 100 * o.easy_bonus
  elseif rating == "good" then
    interval = (interval + delay / 2) * ease / 100
  elseif rating == "hard" then
    ease = math.max(130, ease - 20)
    interval = math.max(1, (interval + delay / 4) * o.lapses_interval_change)
  elseif rating == "again" then
    ease = math.max(130, ease - 20)
    interval = 0
  else
    error("vault-recall: unknown rating: " .. tostring(rating))
  end

  if o.load_balance and ctx.histogram then
    interval = round(interval)
    if interval > 7 then
      interval = least_used(ctx.histogram, interval, fuzz_for(interval))
    end
  end

  interval = math.min(interval, o.maximum_interval)
  interval = round(interval * 10) / 10

  return { due = date.add_days(ctx.today, round(interval)), interval = interval, ease = ease }
end

--- Start ease of a new card from the scheduled cards of its note.
--- OSR SRAlgorithmOsr.calculateFlashcardAvgEase, rounded like cardGetNewSchedule.
---@param eases integer[]
---@param base_ease integer
---@return integer|nil
function M.note_ease(eases, base_ease)
  local n = #eases
  if n == 0 then
    return nil
  end
  local sum = 0
  for _, e in ipairs(eases) do
    sum = sum + e
  end
  local c = math.min(1, math.log(n + 0.5) / math.log(64))
  return round((sum / n) * c + base_ease * (1 - c))
end

--- Counts the due dates of all scheduled cards, in days from today.
---@param cards { schedules: vault_recall.Schedule[] }[]
---@param today string
---@return table<integer, integer>
function M.histogram(cards, today)
  local h = {}
  for _, card in ipairs(cards) do
    for _, s in ipairs(card.schedules) do
      if s.due then
        local days = math.max(0, date.diff_days(s.due, today))
        h[days] = (h[days] or 0) + 1
      end
    end
  end
  return h
end

---@param h table<integer, integer>
---@param interval number
function M.add_to_histogram(h, interval)
  local days = round(interval)
  h[days] = (h[days] or 0) + 1
end

return M
