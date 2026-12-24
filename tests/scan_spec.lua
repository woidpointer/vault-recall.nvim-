local scan = require("vault-recall.scan")
local config = require("vault-recall.config")
local h = require("helpers")

local function rel(vault, files)
  local out = {}
  for _, f in ipairs(files) do
    out[#out + 1] = f:sub(#vault + 2)
  end
  return out
end

describe("scan.files", function()
  local opts = config.setup()
  local expected = { "basic.md", "crlf.md", "mixed.md", "sub/frontmatter.md" }

  it("finds tagged notes with rg", function()
    assert.are.same(expected, rel(h.FIXTURES, scan.files(h.FIXTURES, opts)))
  end)

  it("finds tagged notes without rg", function()
    local o = vim.tbl_extend("force", opts, { _no_rg = true })
    assert.are.same(expected, rel(h.FIXTURES, scan.files(h.FIXTURES, o)))
  end)

  it("skips the folders in ignore", function()
    local o = vim.tbl_extend("force", opts, { ignore = { ".obsidian", "sub" } })
    assert.are.same({ "basic.md", "crlf.md", "mixed.md" }, rel(h.FIXTURES, scan.files(h.FIXTURES, o)))
    o._no_rg = true
    assert.are.same({ "basic.md", "crlf.md", "mixed.md" }, rel(h.FIXTURES, scan.files(h.FIXTURES, o)))
  end)

  it("works with a space in the vault path", function()
    local vault = h.copy_vault("vault with space")
    assert.are.same(expected, rel(vault, scan.files(vault, opts)))
    local o = vim.tbl_extend("force", opts, { _no_rg = true })
    assert.are.same(expected, rel(vault, scan.files(vault, o)))
  end)
end)

describe("scan.collect", function()
  it("returns only single and multi cards with their path", function()
    local cards, stats = scan.collect(h.FIXTURES, config.setup())
    for _, c in ipairs(cards) do
      assert.is_true(c.kind == "single" or c.kind == "multi")
      assert.is_false(c.callout)
      assert.is_false(c.misplaced)
      assert.is_truthy(c.path:find(h.FIXTURES, 1, true))
    end
    -- basic 4, crlf 2, mixed: Code question, Block, New sibling, Decimal = 4, frontmatter 1
    assert.are.equal(11, #cards)
    -- mixed: Rev, Multi question, cloze, Callout
    assert.are.same({ notes = 4, cards = 11, skipped = 4 }, stats)
  end)
end)

describe("scan.collect with an end marker", function()
  it("passes the marker to the parser", function()
    local vault = vim.fn.tempname()
    vim.fn.mkdir(vault, "p")
    h.write(vault .. "/n.md", "#flashcards\n\nQ\\\n?\n\nA\n\nB\n\n+++\n")
    local cards = scan.collect(vault, config.setup({ multiline_end_marker = "+++" }))
    assert.are.equal(1, #cards)
    assert.are.equal("A\n\nB", cards[1].answer)
    config.setup()
  end)
end)

describe("scan.in_topic", function()
  local function card(...)
    return { topics = { ... } }
  end

  it("keeps the cards with the tag or a sub-tag of it", function()
    local cards = { card("flashcards/pcie"), card("flashcards/pcie/dma"), card("flashcards/pciex"), card("flashcards") }
    local got = scan.in_topic(cards, { "#flashcards/pcie" })
    assert.are.same({ cards[1], cards[2] }, got)
  end)

  it("keeps a card when one of its topics matches", function()
    local cards = { card("flashcards/a", "flashcards/b") }
    assert.are.same(cards, scan.in_topic(cards, { "#flashcards/b" }))
  end)
end)
