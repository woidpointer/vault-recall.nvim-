local config = require("vault-recall.config")

describe("config.setup", function()
  it("merges user keys with the defaults", function()
    local o = config.setup({ keys = { good = "g" } })
    assert.are.equal("g", o.keys.good)
    assert.are.equal("3", o.keys.easy)
  end)

  it("returns the merged options from get()", function()
    config.setup({ include_new = false })
    assert.is_false(config.get().include_new)
  end)

  it("rejects a vault that is not a string", function()
    assert.has_error(function()
      config.setup({ vault = 3 })
    end)
    local ok, err = pcall(config.setup, { vault = 3 })
    assert.is_false(ok)
    assert.is_truthy(tostring(err):find("vault", 1, true))
  end)

  it("uses the defaults without setup()", function()
    config.setup()
    assert.are.same({ "#flashcards" }, config.get().tags)
    assert.are.equal(250, config.get().scheduling.base_ease)
  end)

  it("has no end marker by default and checks its type", function()
    assert.are.equal("", config.setup().multiline_end_marker)
    assert.has_error(function()
      config.setup({ multiline_end_marker = 1 })
    end)
  end)
end)

describe("config.scoped_tags", function()
  it("returns the tags unchanged without a scope", function()
    assert.are.same({ "#flashcards" }, config.scoped_tags({ "#flashcards" }, nil))
    assert.are.same({ "#flashcards" }, config.scoped_tags({ "#flashcards" }, ""))
  end)

  it("makes a sub-tag of each tag from a plain name", function()
    assert.are.same({ "#flashcards/pcie" }, config.scoped_tags({ "#flashcards" }, "pcie"))
    assert.are.same(
      { "#flashcards/pcie", "#cards/pcie" },
      config.scoped_tags({ "#flashcards", "#cards" }, "pcie")
    )
  end)

  it("keeps a nested name and strips slashes at its ends", function()
    assert.are.same({ "#flashcards/pcie/dma" }, config.scoped_tags({ "#flashcards" }, "/pcie/dma/"))
  end)

  it("takes a name with # as the full tag", function()
    assert.are.same({ "#other/topic" }, config.scoped_tags({ "#flashcards" }, "#other/topic"))
  end)
end)
