-- ISO date helpers ("YYYY-MM-DD"). Pure Lua, no vim API.
local M = {}

local DAY = 24 * 60 * 60

-- Noon keeps a DST shift of one hour from moving the date.
local function to_time(iso)
  local y, m, d = iso:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  if not y then
    error("vault-recall: invalid date: " .. tostring(iso))
  end
  return os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
end

---@param iso string
---@param n integer
---@return string
function M.add_days(iso, n)
  return os.date("%Y-%m-%d", to_time(iso) + n * DAY)
end

--- Days from b to a (a minus b).
---@param a string
---@param b string
---@return integer
function M.diff_days(a, b)
  return math.floor((to_time(a) - to_time(b)) / DAY + 0.5)
end

---@return string
function M.today()
  return os.date("%Y-%m-%d")
end

return M
