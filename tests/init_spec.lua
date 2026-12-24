local recall = require("vault-recall")
local config = require("vault-recall.config")
local h = require("helpers")

local TODAY = "2026-11-18"

local function make_vault(files)
  local dir = vim.fn.tempname()
  for name, text in pairs(files) do
    local path = dir .. "/" .. name
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    h.write(path, text)
  end
  return dir
end

local function questions(session)
  local out = {}
  for _, c in ipairs(session.queue.items) do
    out[#out + 1] = c.question
  end
  return out
end

describe("run with a scope", function()
  local vault, session
  local orig_notify = vim.notify

  before_each(function()
    vim.notify = function() end
    vault = make_vault({
      ["pcie.md"] = "---\ntags: [flashcards/pcie]\n---\nP1::A\n<!--SR:!2026-11-18,3,250-->\n",
      ["otel.md"] = "---\ntags: [flashcards/otel]\n---\nO1::A\n<!--SR:!2026-11-18,3,250-->\n\nO2::A\n<!--SR:!2026-11-20,3,250-->\n",
      ["mixed.md"] = "#flashcards/otel\n\nM1::A\n\n#flashcards/pcie/dma\n\nM2::A\n",
      ["other.md"] = "#other/topic\n\nX1::A\n",
    })
    config.setup({ vault = vault })
  end)

  after_each(function()
    if session then
      session:close()
      session = nil
    end
    vim.notify = orig_notify
  end)

  it("queues only the cards of the topic", function()
    session = recall.run({ today = TODAY, scope = "pcie" })
    assert.are.same({ "P1", "M2" }, questions(session))
  end)

  it("builds the due-date histogram from all cards", function()
    session = recall.run({ today = TODAY, scope = "pcie" })
    assert.are.same({ [0] = 2, [2] = 1 }, session.ctx.histogram)
  end)

  it("takes a scope with # as the full tag", function()
    session = recall.run({ today = TODAY, scope = "#other/topic" })
    assert.are.equal("X1", session.queue:current().question)
  end)
end)

describe("topics", function()
  it("lists the sub-tags of the card tags in the vault", function()
    local vault = make_vault({
      ["a.md"] = "---\ntags: [flashcards/pcie]\n---\nQ::A\n",
      ["b.md"] = "#flashcards/pcie/dma #flashcards\n\nQ::A\n",
      ["c.md"] = "#flashcards/otel\n\nQ::A\n",
    })
    config.setup({ vault = vault })
    assert.are.same({ "otel", "pcie", "pcie/dma" }, recall.topics())
  end)

  it("completes the topics that start with the typed text", function()
    local vault = make_vault({ ["a.md"] = "#flashcards/pcie\n#flashcards/otel\n\nQ::A\n" })
    config.setup({ vault = vault })
    assert.are.same({ "pcie" }, recall.complete("p"))
  end)
end)

describe("run with the scope %", function()
  local vault, session
  local orig_notify = vim.notify
  local messages

  before_each(function()
    messages = {}
    vim.notify = function(msg)
      messages[#messages + 1] = msg
    end
    vault = make_vault({
      ["a.md"] = "---\ntags: [flashcards/x]\n---\nA1::A\n\nA2::A\n",
      ["b.md"] = "---\ntags: [flashcards/x]\n---\nB1::A\n<!--SR:!2026-11-20,3,250-->\n",
    })
    config.setup({ vault = vault })
  end)

  after_each(function()
    if session then
      session:close()
      session = nil
    end
    vim.cmd("silent! %bwipeout!")
    vim.notify = orig_notify
  end)

  it("queues only the cards of the note in the current buffer", function()
    vim.cmd.edit(vault .. "/a.md")
    session = recall.run({ today = TODAY, scope = "%" })
    assert.are.same({ "A1", "A2" }, questions(session))
    assert.are.same({ [2] = 1 }, session.ctx.histogram)
  end)

  it("reports a buffer without a file", function()
    vim.cmd.enew()
    assert.is_nil(recall.run({ today = TODAY, scope = "%" }))
    assert.are.equal("vault-recall: the current buffer has no file", messages[#messages])
  end)

  it("offers % in the completion", function()
    assert.are.same({ "%" }, recall.complete("%"))
  end)
end)
