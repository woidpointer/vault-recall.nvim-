local date = require("vault-recall.date")

describe("date", function()
  it("adds days across a month end", function()
    assert.are.equal("2026-12-13", date.add_days("2026-11-18", 25))
  end)

  it("adds days across a DST change", function()
    assert.are.equal("2026-03-30", date.add_days("2026-03-28", 2))
  end)

  it("returns a positive difference when a is later", function()
    assert.are.equal(4, date.diff_days("2026-11-22", "2026-11-18"))
  end)

  it("returns a negative difference when a is earlier", function()
    assert.are.equal(-4, date.diff_days("2026-11-18", "2026-11-22"))
  end)

  it("returns today as an ISO date", function()
    assert.are.equal(os.date("%Y-%m-%d"), date.today())
  end)
end)
