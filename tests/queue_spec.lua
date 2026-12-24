local queue = require("vault-recall.queue")

local TODAY = "2026-11-18"

local function card(name, path, first, due)
  local schedules = due and { { due = due, interval = 3, ease = 250 } } or {}
  return { question = name, path = path, first = first, schedules = schedules }
end

local function names(q)
  local out = {}
  while q:current() do
    out[#out + 1] = q:current().question
    q:done()
  end
  return out
end

describe("queue", function()
  local cards = {
    card("new-b", "/v/b.md", 1, nil),
    card("due-late", "/v/a.md", 5, "2026-11-18"),
    card("future", "/v/a.md", 9, "2026-11-19"),
    card("due-old", "/v/c.md", 1, "2026-11-01"),
    card("new-a", "/v/a.md", 3, nil),
  }

  it("orders due cards by date, then new cards by path and line", function()
    assert.are.same({ "due-old", "due-late", "new-a", "new-b" }, names(queue.new(cards, TODAY, true)))
  end)

  it("leaves out new cards when include_new is false", function()
    assert.are.same({ "due-old", "due-late" }, names(queue.new(cards, TODAY, false)))
  end)

  it("moves the current card to the end on again", function()
    local q = queue.new(cards, TODAY, false)
    q:again()
    assert.are.same({ "due-late", "due-old" }, names(q))
  end)

  it("removes a failed card and counts it", function()
    local q = queue.new(cards, TODAY, false)
    q:again()
    q:failed()
    q:failed()
    assert.is_nil(q:current())
    assert.are.same({ reviewed = 0, failed = 2, left = 0, total = 2 }, q:counts())
  end)

  it("counts reviewed cards", function()
    local q = queue.new(cards, TODAY, false)
    q:done()
    assert.are.same({ reviewed = 1, failed = 0, left = 1, total = 2 }, q:counts())
  end)

  it("gives the position of the current card, with repeats in the steps", function()
    local q = queue.new(cards, TODAY, false)
    assert.are.same({ 1, 2 }, { q:position() })
    q:again()
    assert.are.same({ 2, 3 }, { q:position() })
    q:done()
    assert.are.same({ 3, 3 }, { q:position() })
  end)
end)
