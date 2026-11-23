local scheduler = require("vault-recall.scheduler")

local TODAY = "2026-11-18"

local function opts(over)
  local o = {
    base_ease = 250,
    lapses_interval_change = 0.5,
    easy_bonus = 1.3,
    maximum_interval = 36525,
    load_balance = true,
  }
  for k, v in pairs(over or {}) do
    o[k] = v
  end
  return o
end

local function ctx(over, extra)
  local c = { today = TODAY, opts = opts(over) }
  for k, v in pairs(extra or {}) do
    c[k] = v
  end
  return c
end

local STATE = { due = TODAY, interval = 10, ease = 250 }

describe("scheduler.review", function()
  it("halves the interval and lowers the ease on hard", function()
    assert.are.same({ due = "2026-11-23", interval = 5, ease = 230 }, scheduler.review("hard", STATE, ctx()))
  end)

  it("multiplies the interval by the ease on good", function()
    assert.are.same({ due = "2026-12-13", interval = 25, ease = 250 }, scheduler.review("good", STATE, ctx()))
  end)

  it("adds the easy bonus on easy", function()
    assert.are.same(
      { due = "2026-12-23", interval = 35.1, ease = 270 },
      scheduler.review("easy", STATE, ctx({ load_balance = false }))
    )
  end)

  it("sets the interval to 0 and makes the card due today on again", function()
    assert.are.same({ due = TODAY, interval = 0, ease = 230 }, scheduler.review("again", STATE, ctx()))
  end)

  it("adds half the delay on good", function()
    local late = { due = "2026-11-14", interval = 10, ease = 250 }
    assert.are.equal(30, scheduler.review("good", late, ctx()).interval)
  end)

  it("adds the full delay on easy", function()
    local late = { due = "2026-11-14", interval = 10, ease = 250 }
    assert.are.equal(49.1, scheduler.review("easy", late, ctx({ load_balance = false })).interval)
  end)

  it("keeps the ease at 130 or more", function()
    local s = { due = TODAY, interval = 10, ease = 140 }
    assert.are.equal(130, scheduler.review("hard", s, ctx()).ease)
  end)

  it("starts a new card with interval 1 and the base ease", function()
    assert.are.equal(2.5, scheduler.review("good", nil, ctx({ load_balance = false })).interval)
  end)

  it("rounds a new card's interval with load balance", function()
    assert.are.equal(3, scheduler.review("good", nil, ctx(nil, { histogram = {} })).interval)
  end)

  it("starts a new card with the note ease", function()
    local r = scheduler.review("good", nil, ctx({ load_balance = false }, { start_ease = 259 }))
    assert.are.equal(2.6, r.interval)
    assert.are.equal(259, r.ease)
  end)

  it("limits the interval to the maximum", function()
    local s = { due = TODAY, interval = 30000, ease = 250 }
    assert.are.equal(36525, scheduler.review("easy", s, ctx()).interval)
  end)

  it("uses interval 1 after again", function()
    local s = { due = TODAY, interval = 0, ease = 230 }
    assert.are.equal(2, scheduler.review("good", s, ctx(nil, { histogram = {} })).interval)
  end)

  describe("load balance", function()
    it("moves to a day with fewer cards", function()
      local h = { [25] = 3, [24] = 1, [26] = 2 }
      assert.are.equal(24, scheduler.review("good", STATE, ctx(nil, { histogram = h })).interval)
    end)

    it("moves to a day without cards", function()
      local h = { [25] = 3, [24] = 1 }
      assert.are.equal(26, scheduler.review("good", STATE, ctx(nil, { histogram = h })).interval)
    end)

    it("keeps the interval when its day has no cards", function()
      assert.are.equal(25, scheduler.review("good", STATE, ctx(nil, { histogram = {} })).interval)
    end)

    it("does not move an interval of 7 days or less", function()
      local s = { due = TODAY, interval = 2, ease = 250 }
      local h = { [5] = 9, [4] = 0, [6] = 0 }
      assert.are.equal(5, scheduler.review("good", s, ctx(nil, { histogram = h })).interval)
    end)
  end)
end)

describe("scheduler.note_ease", function()
  it("mixes the card ease with the base ease", function()
    assert.are.equal(259, scheduler.note_ease({ 290, 290 }, 250))
  end)

  it("returns nil without scheduled cards", function()
    assert.is_nil(scheduler.note_ease({}, 250))
  end)
end)

describe("scheduler.histogram", function()
  it("counts due dates in days from today", function()
    local cards = {
      { schedules = { { due = "2026-11-20", interval = 3, ease = 250 } } },
      { schedules = { { due = "2026-11-20", interval = 3, ease = 250 } } },
      { schedules = { { due = "2026-11-10", interval = 3, ease = 250 } } },
      { schedules = { { due = nil, interval = 1, ease = 250 } } },
      { schedules = {} },
    }
    assert.are.same({ [2] = 2, [0] = 1 }, scheduler.histogram(cards, TODAY))
  end)

  it("adds one entry", function()
    local h = { [2] = 1 }
    scheduler.add_to_histogram(h, 2)
    scheduler.add_to_histogram(h, 5)
    assert.are.same({ [2] = 2, [5] = 1 }, h)
  end)
end)
