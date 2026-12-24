-- Review queue. Pure Lua, no vim API.
local M = {}

---@class vault_recall.Queue
---@field items table[]
---@field reviewed integer
---@field failed_count integer
---@field total integer
---@field repeats integer  how often `again` put a card back
local Queue = {}
Queue.__index = Queue

local function due_of(card)
  local s = card.schedules[1]
  return s and s.due or nil
end

--- Builds the queue: due cards by due date, then new cards by path and line.
---@param cards table[]
---@param today string
---@param include_new boolean
---@return vault_recall.Queue
function M.new(cards, today, include_new)
  local due, new = {}, {}
  for _, card in ipairs(cards) do
    local d = due_of(card)
    if d then
      if d <= today then
        due[#due + 1] = card
      end
    elseif include_new then
      new[#new + 1] = card
    end
  end
  local function by_place(a, b)
    if a.path ~= b.path then
      return a.path < b.path
    end
    return a.first < b.first
  end
  table.sort(due, function(a, b)
    local da, db = due_of(a), due_of(b)
    if da ~= db then
      return da < db
    end
    return by_place(a, b)
  end)
  table.sort(new, by_place)
  local items = due
  for _, c in ipairs(new) do
    items[#items + 1] = c
  end
  return setmetatable({ items = items, reviewed = 0, failed_count = 0, total = #items, repeats = 0 }, Queue)
end

---@return table|nil
function Queue:current()
  return self.items[1]
end

--- Moves the current card to the end.
function Queue:again()
  local c = table.remove(self.items, 1)
  if c then
    self.items[#self.items + 1] = c
    self.repeats = self.repeats + 1
  end
end

--- Removes the current card as reviewed.
function Queue:done()
  if table.remove(self.items, 1) then
    self.reviewed = self.reviewed + 1
  end
end

--- Removes the current card as not written.
function Queue:failed()
  if table.remove(self.items, 1) then
    self.failed_count = self.failed_count + 1
  end
end

--- The step of the current card and the number of steps. Each rating is one step;
--- a card that `again` put back counts as one more step.
---@return integer step
---@return integer steps
function Queue:position()
  local taken = self.reviewed + self.failed_count + self.repeats
  return taken + 1, self.total + self.repeats
end

---@return { reviewed: integer, failed: integer, left: integer, total: integer }
function Queue:counts()
  return { reviewed = self.reviewed, failed = self.failed_count, left = #self.items, total = self.total }
end

return M
