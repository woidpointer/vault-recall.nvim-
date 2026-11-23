local writer = require("vault-recall.writer")
local parser = require("vault-recall.parser")
local h = require("helpers")

local C1 = "<!--SR:!2026-12-13,25,250-->"
local C2 = "<!--SR:!2026-12-20,32,250-->"

--- Writes text to a new temp note and returns its path and parsed cards.
local function note(text)
  local path = vim.fn.tempname() .. ".md"
  h.write(path, text)
  local cards = parser.parse(text)
  for _, c in ipairs(cards) do
    c.path = path
  end
  return path, cards
end

local function opts(over)
  return vim.tbl_extend("force", { comment_on_same_line = false }, over or {})
end

describe("writer.write", function()
  after_each(function()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_get_name(b):match("%.md$") then
        vim.api.nvim_buf_delete(b, { force = true })
      end
    end
  end)

  it("inserts the comment after a new single card", function()
    local path, cards = note("#flashcards\n\nQ::A\n\nNext\n")
    assert.are.same({ true }, { writer.write(cards[1], C1, opts()) })
    assert.are.equal("#flashcards\n\nQ::A\n" .. C1 .. "\n\nNext\n", h.read(path))
  end)

  it("replaces a comment on the next line", function()
    local path, cards = note("Q::A\n<!--SR:!2026-11-20,3,250-->\nX\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.are.equal("Q::A\n" .. C1 .. "\nX\n", h.read(path))
  end)

  it("replaces a comment on the same line", function()
    local path, cards = note("Q::A <!--SR:!2026-11-20,3,250-->\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.are.equal("Q::A " .. C1 .. "\n", h.read(path))
  end)

  it("appends a new comment on the same line when the option is set", function()
    local path, cards = note("Q::A\n")
    assert.is_true(writer.write(cards[1], C1, opts({ comment_on_same_line = true })))
    assert.are.equal("Q::A " .. C1 .. "\n", h.read(path))
  end)

  it("keeps a block ID on the card line", function()
    local path, cards = note("Q::A ^abc\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.are.equal("Q::A ^abc\n" .. C1 .. "\n", h.read(path))
  end)

  it("puts the comment before the block ID on the same line", function()
    local path, cards = note("Q::A ^abc\n")
    assert.is_true(writer.write(cards[1], C1, opts({ comment_on_same_line = true })))
    assert.are.equal("Q::A " .. C1 .. " ^abc\n", h.read(path))
  end)

  it("puts the comment on its own line after a code block", function()
    local path, cards = note("Q\n?\n```\ncode\n```\n")
    assert.is_true(writer.write(cards[1], C1, opts({ comment_on_same_line = true })))
    assert.are.equal("Q\n?\n```\ncode\n```\n" .. C1 .. "\n", h.read(path))
  end)

  it("refuses a buffer with unsaved changes", function()
    local text = "Q::A\n"
    local path, cards = note(text)
    local buf = vim.fn.bufadd(path)
    vim.fn.bufload(buf)
    vim.api.nvim_buf_set_lines(buf, 0, 0, false, { "edit" })
    assert.are.same({ false, "unsaved changes" }, { writer.write(cards[1], C1, opts()) })
    assert.are.equal(text, h.read(path))
  end)

  it("finds a card that moved down", function()
    local path, cards = note("Q::A\n")
    h.write(path, "new\n\nQ::A\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.are.equal("new\n\nQ::A\n" .. C1 .. "\n", h.read(path))
    assert.are.equal(3, cards[1].first)
  end)

  it("refuses a card that is missing", function()
    local path, cards = note("Q::A\n")
    h.write(path, "Other::B\n")
    assert.are.same({ false, "card not found" }, { writer.write(cards[1], C1, opts()) })
  end)

  it("refuses a card that is found more than once", function()
    local path, cards = note("Q::A\n")
    h.write(path, "x\nQ::A\n\nQ::A\n")
    assert.are.same({ false, "card found more than once" }, { writer.write(cards[1], C1, opts()) })
  end)

  it("does not write into a code block with the same text", function()
    local path, cards = note("term::def\n\nOther\n?\n```\nterm::def\n```\n")
    local before = "term::definition\n\nOther\n?\n```\nterm::def\n```\n"
    h.write(path, before)
    assert.are.same({ false, "card not found" }, { writer.write(cards[1], C1, opts()) })
    assert.are.equal(before, h.read(path))
  end)

  it("refuses two identical cards at the stored line", function()
    local _, cards = note("Q::A\n\nQ::A\n")
    assert.are.same({ false, "card found more than once" }, { writer.write(cards[1], C1, opts()) })
  end)

  it("refuses a note that another Neovim has open", function()
    local path, cards = note("Q::A\n")
    local swapdir = vim.fn.tempname()
    vim.fn.mkdir(swapdir, "p")
    local old_dir, old_swap = vim.o.directory, vim.o.swapfile
    vim.o.directory = swapdir .. "//"
    vim.o.swapfile = true
    local job = vim.fn.jobstart({ "nvim", "--clean", "--headless", "--cmd", "set directory=" .. swapdir .. "//", path })
    vim.wait(5000, function()
      return #vim.fn.glob(swapdir .. "/*", true, true) > 0
    end)
    local ok, err = writer.write(cards[1], C1, opts())
    vim.fn.jobstop(job)
    vim.o.directory, vim.o.swapfile = old_dir, old_swap
    assert.are.same({ false, "note is open in another Neovim" }, { ok, err })
    assert.are.equal("Q::A\n", h.read(path))
  end)

  it("unloads a note it loaded itself", function()
    local path, cards = note("Q::A\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.is_false(vim.api.nvim_buf_is_loaded(vim.fn.bufnr(path)))
  end)

  it("refuses a schedule that changed since the scan", function()
    local path, cards = note("Q::A\n<!--SR:!2026-11-20,3,250-->\n")
    h.write(path, "Q::A\n<!--SR:!2026-11-30,9,250-->\n")
    assert.are.same({ false, "schedule changed since scan" }, { writer.write(cards[1], C1, opts()) })
    assert.are.equal("Q::A\n<!--SR:!2026-11-30,9,250-->\n", h.read(path))
  end)

  it("keeps CRLF line ends", function()
    local path, cards = note("Q::A\r\n\r\nX\r\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.are.equal("Q::A\r\n" .. C1 .. "\r\n\r\nX\r\n", h.read(path))
  end)

  it("replaces its own comment on a second write", function()
    local path, cards = note("Q::A\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.is_true(writer.write(cards[1], C2, opts()))
    assert.are.equal("Q::A\n" .. C2 .. "\n", h.read(path))
  end)

  it("reads changes on disk into an unmodified loaded buffer", function()
    local path, cards = note("Q::A\n")
    vim.fn.bufload(vim.fn.bufadd(path))
    h.write(path, "top\n\nQ::A\n")
    assert.is_true(writer.write(cards[1], C1, opts()))
    assert.are.equal("top\n\nQ::A\n" .. C1 .. "\n", h.read(path))
  end)

  describe("with an end marker", function()
    local function mnote(text)
      local path = vim.fn.tempname() .. ".md"
      h.write(path, text)
      local cards = parser.parse(text, { end_marker = "+++" })
      for _, c in ipairs(cards) do
        c.path = path
      end
      return path, cards
    end
    local mopts = opts({ multiline_end_marker = "+++" })

    it("inserts the comment after the last text line", function()
      local path, cards = mnote("Q\\\n?\n\n- a\n\n+++\n")
      assert.is_true(writer.write(cards[1], C1, mopts))
      assert.are.equal("Q\\\n?\n\n- a\n" .. C1 .. "\n\n+++\n", h.read(path))
    end)

    it("replaces a comment after an empty line", function()
      local path, cards = mnote("Q\\\n?\n\n- a\n\n<!--SR:!2026-11-20,3,250-->\n\n+++\n")
      assert.is_true(writer.write(cards[1], C1, mopts))
      assert.are.equal("Q\\\n?\n\n- a\n\n" .. C1 .. "\n\n+++\n", h.read(path))
      assert.is_true(writer.write(cards[1], C2, mopts))
      assert.are.equal("Q\\\n?\n\n- a\n\n" .. C2 .. "\n\n+++\n", h.read(path))
    end)

    it("finds a card after a formatter added empty lines", function()
      local path, cards = mnote("Q\\\n?\n- a\n+++\n")
      h.write(path, "Q\\\n?\n\n- a\n\n+++\n")
      assert.is_true(writer.write(cards[1], C1, mopts))
      assert.are.equal("Q\\\n?\n\n- a\n" .. C1 .. "\n\n+++\n", h.read(path))
    end)
  end)
end)
