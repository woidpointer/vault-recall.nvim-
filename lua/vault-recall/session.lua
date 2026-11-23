-- Review session: float window, key maps, rating flow.
local parser = require("vault-recall.parser")
local scheduler = require("vault-recall.scheduler")
local writer = require("vault-recall.writer")

local M = {}

local HINT_HIDDEN = " %s show answer   %s edit   %s quit "
local HINT_SHOWN = " %s again   %s hard   %s good   %s easy   %s edit   %s quit "

---@class vault_recall.Session
---@field queue vault_recall.Queue
---@field ctx vault_recall.Context
---@field opts vault_recall.Options
---@field note_eases table<string, integer>
---@field buf integer
---@field win integer
---@field revealed boolean
local Session = {}
Session.__index = Session

local function split(text)
  return vim.split(text, "\n", { plain = true })
end

function Session:close()
  if self.win and vim.api.nvim_win_is_valid(self.win) then
    vim.api.nvim_win_close(self.win, true)
  end
  self.win = nil
end

function Session:finish()
  self:close()
  local c = self.queue:counts()
  local msg = string.format("vault-recall: %d reviewed", c.reviewed)
  if c.failed > 0 then
    msg = msg .. string.format(", %d not written", c.failed)
  end
  vim.notify(msg, vim.log.levels.INFO)
end

function Session:render()
  local card = self.queue:current()
  if not card then
    return self:finish()
  end
  local lines = split(card.question)
  if self.revealed then
    lines[#lines + 1] = ""
    vim.list_extend(lines, split(card.answer))
  end
  vim.bo[self.buf].modifiable = true
  vim.api.nvim_buf_set_lines(self.buf, 0, -1, false, lines)
  vim.bo[self.buf].modifiable = false

  local k = self.opts.keys
  local c = self.queue:counts()
  local footer = self.revealed and HINT_SHOWN:format(k.again, k.hard, k.good, k.easy, k.edit, k.quit)
    or HINT_HIDDEN:format(k.reveal, k.edit, k.quit)
  vim.api.nvim_win_set_config(self.win, {
    title = string.format(" %d/%d  %s ", c.total - c.left + 1, c.total, vim.fn.fnamemodify(card.path, ":t:r")),
    title_pos = "center",
    footer = footer,
    footer_pos = "center",
  })
end

function Session:reveal()
  self.revealed = true
  self:render()
end

---@param rating vault_recall.Rating
function Session:rate(rating)
  if not self.revealed then
    return
  end
  local card = self.queue:current()
  local ctx = vim.tbl_extend("force", self.ctx, { start_ease = self.note_eases[card.path] })
  local result = scheduler.review(rating, card.schedules[1], ctx)
  local comment = parser.format_comment(result.due, result.interval, result.ease)
  local ok, err = writer.write(card, comment, self.opts)
  if ok then
    card.schedules = { { due = result.due, interval = result.interval, ease = result.ease } }
    if self.ctx.histogram then
      scheduler.add_to_histogram(self.ctx.histogram, result.interval)
    end
    if rating == "again" then
      self.queue:again()
    else
      self.queue:done()
    end
  else
    vim.notify(
      string.format("vault-recall: %s: %s:%d", err, card.path, card.first),
      vim.log.levels.WARN
    )
    self.queue:failed()
  end
  self.revealed = false
  self:render()
end

function Session:edit()
  local card = self.queue:current()
  self:close()
  if card then
    vim.cmd("edit " .. vim.fn.fnameescape(card.path))
    vim.api.nvim_win_set_cursor(0, { card.first, 0 })
  end
end

function Session:open()
  local w = self.opts.window
  local width = math.max(20, math.floor(vim.o.columns * w.width))
  local height = math.max(5, math.floor(vim.o.lines * w.height))
  self.buf = vim.api.nvim_create_buf(false, true)
  vim.bo[self.buf].bufhidden = "wipe"
  vim.bo[self.buf].filetype = "markdown"
  self.win = vim.api.nvim_open_win(self.buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = w.border,
  })
  vim.wo[self.win].wrap = true
  vim.wo[self.win].linebreak = true

  local k = self.opts.keys
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = self.buf, nowait = true, silent = true })
  end
  map(k.reveal, function() self:reveal() end)
  map(k.again, function() self:rate("again") end)
  map(k.hard, function() self:rate("hard") end)
  map(k.good, function() self:rate("good") end)
  map(k.easy, function() self:rate("easy") end)
  map(k.edit, function() self:edit() end)
  map(k.quit, function() self:close() end)
end

--- Starts a session. Shows a message and no window when the queue is empty.
---@param queue vault_recall.Queue
---@param ctx vault_recall.Context
---@param opts vault_recall.Options
---@param note_eases table<string, integer>
---@return vault_recall.Session|nil
function M.start(queue, ctx, opts, note_eases)
  if not queue:current() then
    vim.notify("vault-recall: 0 cards due", vim.log.levels.INFO)
    return nil
  end
  local s = setmetatable({ queue = queue, ctx = ctx, opts = opts, note_eases = note_eases, revealed = false }, Session)
  s:open()
  s:render()
  return s
end

return M
