local recall = require("vault-recall")
local h = require("helpers")

local TODAY = "2026-11-18"
local NOTE = "#flashcards\n\nQ1::A1\n\nQ2::A2\n\nQ3::A3\n"

local function make_vault(text)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  h.write(dir .. "/note.md", text)
  return dir, dir .. "/note.md"
end

local function feed(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

local function float_text()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

local function is_float(win)
  return vim.api.nvim_win_get_config(win).relative ~= ""
end

describe("session", function()
  local messages
  local orig_notify = vim.notify

  before_each(function()
    messages = {}
    vim.notify = function(msg, level)
      messages[#messages + 1] = { msg = msg, level = level }
    end
  end)

  after_each(function()
    vim.notify = orig_notify
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      if is_float(w) then
        vim.api.nvim_win_close(w, true)
      end
    end
    vim.cmd("silent! %bwipeout!")
  end)

  local function start(text)
    local dir, path = make_vault(text or NOTE)
    recall.setup({ vault = dir })
    recall.run({ today = TODAY })
    return path
  end

  it("shows the question only", function()
    start()
    assert.is_true(is_float(0))
    assert.is_truthy(float_text():find("Q1", 1, true))
    assert.is_nil(float_text():find("A1", 1, true))
  end)

  it("ignores a rating before the answer is shown", function()
    local path = start()
    feed("2")
    assert.are.equal(NOTE, h.read(path))
    assert.is_truthy(float_text():find("Q1", 1, true))
  end)

  it("shows the answer on reveal", function()
    start()
    feed("<Space>")
    assert.is_truthy(float_text():find("A1", 1, true))
  end)

  it("writes the schedule and shows the next card on good", function()
    local path = start()
    feed("<Space>2")
    assert.is_truthy(h.read(path):find("Q1::A1\n<!--SR:!2026-11-21,3,250-->", 1, true))
    assert.is_truthy(float_text():find("Q2", 1, true))
  end)

  it("writes interval 0 and repeats the card at the end on again", function()
    local path = start()
    feed("<Space>0")
    assert.is_truthy(h.read(path):find("Q1::A1\n<!--SR:!2026-11-18,0,230-->", 1, true))
    feed("<Space>2")
    feed("<Space>2")
    assert.is_truthy(float_text():find("Q1", 1, true))
    feed("<Space>2")
    assert.is_truthy(h.read(path):find("Q1::A1\n<!--SR:!2026-11-20,2,230-->", 1, true))
    assert.is_false(is_float(0))
    assert.are.equal("vault-recall: 3 reviewed", messages[#messages].msg)
  end)

  it("counts up the title after every rating, also on again", function()
    start()
    local function counter()
      return vim.api.nvim_win_get_config(0).title[1][1]:match("%d+/%d+")
    end
    assert.are.equal("1/3", counter())
    feed("<Space>0")
    assert.are.equal("2/4", counter())
    feed("<Space>2")
    assert.are.equal("3/4", counter())
    feed("<Space>2")
    assert.are.equal("4/4", counter())
  end)

  it("opens the note at the card on edit", function()
    local path = start()
    feed("<Space>2")
    feed("e")
    assert.is_false(is_float(0))
    assert.are.equal(path, vim.api.nvim_buf_get_name(0))
    assert.are.equal(5, vim.api.nvim_win_get_cursor(0)[1])
  end)

  it("closes the window on quit and keeps the written ratings", function()
    local path = start()
    feed("<Space>3")
    feed("q")
    assert.is_false(is_float(0))
    assert.is_truthy(h.read(path):find("Q1::A1\n<!--SR:", 1, true))
  end)

  it("reports an empty queue without a window", function()
    start("#flashcards\n\nQ::A\n<!--SR:!2026-12-01,10,250-->\n")
    assert.is_false(is_float(0))
    assert.are.equal("vault-recall: 0 cards due", messages[#messages].msg)
  end)

  it("counts a card that could not be written", function()
    local path = start()
    feed("<Space>2")
    local buf = vim.fn.bufadd(path)
    vim.api.nvim_buf_set_lines(buf, -1, -1, false, { "unsaved" })
    feed("<Space>2")
    -- Drop the unsaved change, so the third card can be written.
    vim.api.nvim_buf_call(buf, function()
      vim.cmd("silent edit!")
    end)
    feed("<Space>2")
    assert.are.equal("vault-recall: 2 reviewed, 1 not written", messages[#messages].msg)
  end)

  it("reports a missing vault as an error", function()
    recall.setup({})
    _G.Obsidian = nil
    recall.run({ today = TODAY })
    assert.are.equal(vim.log.levels.ERROR, messages[#messages].level)
    assert.is_truthy(messages[#messages].msg:find("no vault", 1, true))
  end)
end)
