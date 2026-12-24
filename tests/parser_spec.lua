local parser = require("vault-recall.parser")

local function read(name)
  local f = assert(io.open("tests/fixtures/vault/" .. name, "rb"))
  local text = f:read("*a")
  f:close()
  return text
end

local function find(cards, question)
  for _, c in ipairs(cards) do
    if c.question == question then
      return c
    end
  end
  error("no card with question: " .. question)
end

describe("parser.parse", function()
  local basic = parser.parse(read("basic.md"))
  local mixed = parser.parse(read("mixed.md"))

  it("reads a single-line card", function()
    local c = find(basic, "What does git rebase do?")
    assert.are.equal("single", c.kind)
    assert.are.equal("It moves commits onto a new base", c.answer)
    assert.are.equal(6, c.first)
    assert.are.equal(c.first, c.text_last)
    assert.are.equal(c.text_last, c.last)
    assert.is_nil(c.comment)
    assert.are.same({}, c.schedules)
  end)

  it("reads a schedule comment on the next line", function()
    local c = find(basic, "What is TCP?")
    assert.are.equal("<!--SR:!2026-11-10,7,230-->", c.comment)
    assert.is_false(c.comment_same_line)
    assert.are.equal(c.text_last + 1, c.last)
    assert.are.same({ { due = "2026-11-10", interval = 7, ease = 230 } }, c.schedules)
  end)

  it("reads a schedule comment on the same line", function()
    local c = find(basic, "Same line card")
    assert.are.equal("Answer here", c.answer)
    assert.is_true(c.comment_same_line)
    assert.are.equal(c.text_last, c.last)
    assert.are.same({ { due = "2026-11-25", interval = 5, ease = 270 } }, c.schedules)
  end)

  it("reads a multi-line card up to the empty line", function()
    local c = find(basic, "Which HTTP methods are idempotent?")
    assert.are.equal("multi", c.kind)
    assert.are.equal("GET, PUT, DELETE", c.answer)
    assert.are.equal(8, c.first)
    assert.are.equal(10, c.text_last)
    assert.are.equal(11, c.last)
    assert.are.same({ "Which HTTP methods are idempotent?", "?", "GET, PUT, DELETE" }, c.lines)
  end)

  it("detects reversed, multi-line reversed and cloze cards", function()
    assert.are.equal("reversed", find(mixed, "Rev").kind)
    assert.are.equal("multi_reversed", find(mixed, "Multi question").kind)
    local cloze
    for _, c in ipairs(mixed) do
      if c.kind == "cloze" then
        cloze = c
      end
    end
    assert.is_not_nil(cloze)
    assert.are.equal(9, cloze.first)
  end)

  it("ignores a separator inside inline code", function()
    for _, c in ipairs(mixed) do
      assert.is_nil(c.question:find("Use `a", 1, true))
    end
  end)

  it("ignores cards inside an HTML comment", function()
    for _, c in ipairs(mixed) do
      assert.are_not.equal("Hidden", c.question)
    end
  end)

  it("ignores cards in the frontmatter", function()
    local cards = parser.parse("---\ntitle: a::b\n---\nQ::A\n")
    assert.are.equal(1, #cards)
    assert.are.equal("Q", cards[1].question)
    assert.are.equal(4, cards[1].first)
  end)

  it("keeps a code block with an empty line in the answer", function()
    local c = find(mixed, "Code question")
    assert.are.equal("multi", c.kind)
    assert.is_true(c.ends_with_code)
    assert.is_truthy(c.answer:find("print(x)", 1, true))
    assert.are.equal(c.text_last + 1, c.last)
    assert.are.equal("<!--SR:!2026-11-20,3,250-->", c.comment)
  end)

  it("treats the dummy date as a new card", function()
    local c = find(mixed, "New sibling")
    assert.are.same({ { due = nil, interval = 1, ease = 250 } }, c.schedules)
  end)

  it("truncates a decimal interval", function()
    assert.are.equal(7, find(mixed, "Decimal").schedules[1].interval)
  end)

  it("splits off a block ID", function()
    local c = find(mixed, "Block")
    assert.are.equal("Card", c.answer)
    assert.are.equal("^abc", c.block_id)
  end)

  it("detects the callout form", function()
    local c = find(mixed, "Callout")
    assert.is_true(c.callout)
    assert.are.equal("<!--SR:!2026-11-20,3,250-->", c.comment)
  end)

  it("removes a leading flashcard tag from the question", function()
    local cards = parser.parse("#flashcards/git Q::A\n")
    assert.are.equal("Q", cards[1].question)
  end)

  it("marks a schedule comment that is not on the last card line", function()
    local cards = parser.parse("Q\n?\nA\n<!--SR:!2026-11-01,3,250-->\nmore\n")
    assert.are.equal("<!--SR:!2026-11-01,3,250-->", cards[1].comment)
    assert.is_true(cards[1].misplaced)
  end)

  it("does not mark a comment on the last line", function()
    assert.is_false(find(basic, "Which HTTP methods are idempotent?").misplaced)
  end)

  it("reads CRLF notes like LF notes", function()
    local crlf = parser.parse(read("crlf.md"))
    local lf = parser.parse((read("crlf.md"):gsub("\r", "")))
    assert.are.same(lf, crlf)
    assert.are.equal("CRLF answer", crlf[1].answer)
    assert.are.equal("Line answer", crlf[2].answer)
  end)
end)

describe("parser.has_tag", function()
  local tags = { "#flashcards" }

  it("finds the tag in the body", function()
    assert.is_true(parser.has_tag("text\n#flashcards\n", tags))
  end)

  it("finds a sub-tag in the body", function()
    assert.is_true(parser.has_tag("see #flashcards/git here", tags))
  end)

  it("finds the tag in a frontmatter list", function()
    assert.is_true(parser.has_tag("---\ntags:\n  - flashcards/analysis\n---\n", tags))
  end)

  it("finds the tag in an inline frontmatter list", function()
    assert.is_true(parser.has_tag("---\ntags: [work, flashcards]\n---\n", tags))
  end)

  it("rejects a longer tag", function()
    assert.is_false(parser.has_tag("#flashcardsX", tags))
  end)

  it("rejects a tag inside a word", function()
    assert.is_false(parser.has_tag("x#flashcards", tags))
  end)

  it("rejects an untagged note", function()
    assert.is_false(parser.has_tag(read("untagged.md"), tags))
  end)
end)

describe("parser.format_comment", function()
  it("writes an integer interval without decimals", function()
    assert.are.equal("<!--SR:!2026-12-13,25,250-->", parser.format_comment("2026-12-13", 25, 250))
  end)

  it("writes a decimal interval with one decimal", function()
    assert.are.equal("<!--SR:!2026-11-20,2.5,250-->", parser.format_comment("2026-11-20", 2.5, 250))
  end)
end)

describe("parser.parse with an end marker", function()
  local M = { end_marker = "+++" }

  it("keeps empty lines in the answer up to the marker", function()
    local cards = parser.parse("Q\\\n?\n\n- a\n- b\n\nSecond\n\n+++\n\nNext\n", M)
    assert.are.equal(1, #cards)
    local c = cards[1]
    assert.are.equal("multi", c.kind)
    assert.are.equal("Q", c.question)
    assert.are.equal("- a\n- b\n\nSecond", c.answer)
    assert.are.equal(1, c.first)
    assert.are.equal(7, c.text_last)
    assert.are.equal(7, c.last)
    assert.are.same({ "Q\\", "?", "", "- a", "- b", "", "Second" }, c.lines)
  end)

  it("reads a schedule comment after an empty line", function()
    local c = parser.parse("Q\\\n?\n\nA\n\n<!--SR:!2026-11-20,3,250-->\n\n+++\n", M)[1]
    assert.are.equal("<!--SR:!2026-11-20,3,250-->", c.comment)
    assert.is_false(c.comment_same_line)
    assert.is_false(c.misplaced)
    assert.are.equal(4, c.text_last)
    assert.are.equal(6, c.last)
    assert.are.equal("A", c.answer)
  end)

  it("drops the question when an empty line comes before the separator", function()
    assert.are.same({}, parser.parse("Q\n\n?\nA\n+++\n", M))
  end)

  it("ends the card at the end of the note without a marker", function()
    assert.are.equal("A\n\nB", parser.parse("Q\\\n?\nA\n\nB\n", M)[1].answer)
  end)

  it("still reads single-line cards", function()
    local c = parser.parse("Q::A\n<!--SR:!2026-11-20,3,250-->\n", M)[1]
    assert.are.equal("single", c.kind)
    assert.are.equal(2, c.last)
  end)

  it("starts a new block after the marker", function()
    local cards = parser.parse("x\n+++\nQ\\\n?\nA\n+++\n", M)
    assert.are.equal(1, #cards)
    assert.are.equal(3, cards[1].first)
  end)

  it("removes the hard line break at the end of the question", function()
    local c = parser.parse("Long question\\\nend\\\n?\nA\n", M)[1]
    assert.are.equal("Long question\nend", c.question)
  end)
end)

describe("parser.parse with tags", function()
  local TAGS = { "#flashcards" }

  local function topics(text)
    local out = {}
    for _, c in ipairs(parser.parse(text, { tags = TAGS })) do
      out[#out + 1] = c.topics
    end
    return out
  end

  it("gives no topics without the tags option", function()
    assert.is_nil(parser.parse("#flashcards\n\nQ::A\n")[1].topics)
  end)

  it("takes the frontmatter tags", function()
    local text = "---\ntags:\n  - notes\n  - flashcards/otel\n---\nQ::A\n"
    assert.are.same({ { "flashcards/otel" } }, topics(text))
  end)

  it("takes the last tag line before the card", function()
    local text = "---\ntags: [flashcards/a]\n---\nQ1::A1\n\n#flashcards/b\n\nQ2::A2\n\n#flashcards/c\nQ3::A3\n"
    assert.are.same({ { "flashcards/a" }, { "flashcards/b" }, { "flashcards/c" } }, topics(text))
  end)

  it("takes all flashcard tags of one line", function()
    local text = "#flashcards/a #other #flashcards/b\n\nQ::A\n"
    assert.are.same({ { "flashcards/a", "flashcards/b" } }, topics(text))
  end)

  it("gives a tag at the start of the question precedence", function()
    local text = "#flashcards/a\n\n#flashcards/b Q1::A1\n\nQ2::A2\n"
    assert.are.same({ { "flashcards/b" }, { "flashcards/a" } }, topics(text))
  end)

  it("ignores a tag inside a card for the next cards", function()
    local text = "#flashcards/a\n\nQ1::A1 #flashcards/b\n\nQ2::A2\n"
    assert.are.same({ { "flashcards/a" }, { "flashcards/a" } }, topics(text))
  end)

  it("ignores a tag in a code block", function()
    local text = "#flashcards/a\n\n```\n#flashcards/b\n```\n\nQ::A\n"
    assert.are.same({ { "flashcards/a" } }, topics(text))
  end)

  it("takes the first flashcard tag when no tag stands before the card", function()
    local text = "Q1::A1\n\n#flashcards/b Q2::A2\n"
    assert.are.same({ { "flashcards/b" }, { "flashcards/b" } }, topics(text))
  end)
end)

describe("parser.topic_tags", function()
  it("returns the flashcard tags of the note without #", function()
    local text = "---\ntags: [flashcards/a, notes]\n---\n#flashcards/b/c text\n\nQ::A #flashcards #other\n"
    assert.are.same({ "flashcards/a", "flashcards/b/c", "flashcards" }, parser.topic_tags(text, { "#flashcards" }))
  end)
end)
