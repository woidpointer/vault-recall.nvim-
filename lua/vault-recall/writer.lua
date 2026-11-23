-- Writes a schedule comment into a note through a Neovim buffer.
local parser = require("vault-recall.parser")

local M = {}

--- Loads the note into a buffer. Returns the buffer and whether it was loaded before.
local function load(path)
  local buf = vim.fn.bufadd(path)
  if vim.api.nvim_buf_is_loaded(buf) then
    if not vim.bo[buf].modified then
      -- Read changes on disk, for example from Obsidian or a sync.
      pcall(vim.api.nvim_buf_call, buf, function()
        vim.cmd("silent! edit!")
      end)
    end
    return buf, true
  end
  vim.fn.bufload(buf)
  return buf, false
end

--- Swap files that Neovim would use for `path`, from the 'directory' option.
--- (swapfilelist() returns broken paths for entries that end in "//".)
local function swap_candidates(path)
  local files = {}
  for _, dir in ipairs(vim.split(vim.o.directory, ",", { trimempty = true })) do
    local pattern
    if dir:match("//$") then
      pattern = dir:gsub("/+$", "") .. "/" .. path:gsub("/", "%%") .. ".sw?"
    else
      if dir == "." then
        dir = vim.fs.dirname(path)
      end
      pattern = dir:gsub("/+$", "") .. "/." .. vim.fs.basename(path) .. ".sw?"
    end
    vim.list_extend(files, vim.fn.glob(vim.fn.expand(pattern), true, true))
  end
  return files
end

--- True when another running Neovim holds a swap file for the note.
--- bufload() shows no swap dialog, so the writer checks this itself.
local function foreign_swap(path)
  local target = vim.fn.fnamemodify(path, ":p")
  for _, swap in ipairs(swap_candidates(target)) do
    local info = vim.fn.swapinfo(swap)
    if
      type(info) == "table"
      and type(info.pid) == "number"
      and info.pid ~= vim.fn.getpid()
      and vim.uv.kill(info.pid, 0) == 0
    then
      return true
    end
  end
  return false
end

--- The lines without empty lines. A formatter can add empty lines inside a card.
local function text_only(lines)
  return vim.tbl_filter(function(l)
    return vim.trim(l) ~= ""
  end, lines)
end

--- Returns the card as parsed from the buffer, or nil and an error text.
--- The match uses the parsed cards, so text inside a code block never matches.
local function locate(lines, card, opts)
  local found
  local want = text_only(card.lines)
  local parsed = parser.parse(table.concat(lines, "\n"), { end_marker = opts.multiline_end_marker })
  for _, c in ipairs(parsed) do
    if c.kind == card.kind and vim.deep_equal(text_only(c.lines), want) then
      if found then
        return nil, "card found more than once"
      end
      found = c
    end
  end
  if not found then
    return nil, "card not found"
  end
  return found
end

local function plain(s)
  return (s:gsub("[%%%]%^%-$().[*+?]", "%%%0"))
end

--- Writes `comment` for `card` and saves the note.
--- On success the card gets its new position and comment, so a later write finds it.
---@param card vault_recall.Card|{ path: string }
---@param comment string
---@param opts { comment_on_same_line: boolean, multiline_end_marker: string|nil }
---@return boolean ok
---@return string|nil err
function M.write(card, comment, opts)
  if not vim.api.nvim_buf_is_loaded(vim.fn.bufadd(card.path)) and foreign_swap(card.path) then
    return false, "note is open in another Neovim"
  end
  local buf, was_loaded = load(card.path)
  local ok, err = M._write(buf, card, comment, opts)
  if not was_loaded and vim.api.nvim_buf_is_loaded(buf) and not vim.bo[buf].modified then
    -- Unload the note again, so its swap file goes away.
    pcall(vim.api.nvim_buf_delete, buf, { unload = true })
  end
  return ok, err
end

function M._write(buf, card, comment, opts)
  if vim.bo[buf].modified then
    return false, "unsaved changes"
  end

  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local found, err = locate(lines, card, opts)
  if not found then
    return false, err
  end
  if found.comment ~= card.comment or found.misplaced or found.callout then
    return false, "schedule changed since scan"
  end
  local first, text_last = found.first, found.text_last

  local last = text_last
  if found.comment and not found.comment_same_line then
    -- The comment line is the last card line. It can stand after an empty line.
    vim.api.nvim_buf_set_lines(buf, found.last - 1, found.last, false, { comment })
    last = found.last
  elseif found.comment then
    local line = lines[text_last]:gsub(plain(found.comment), (comment:gsub("%%", "%%%%")), 1)
    vim.api.nvim_buf_set_lines(buf, text_last - 1, text_last, false, { line })
  elseif opts.comment_on_same_line and not card.ends_with_code then
    local line = parser.strip_comment(lines[text_last])
    if card.block_id and line:sub(-#card.block_id - 1) == " " .. card.block_id then
      line = line:sub(1, #line - #card.block_id - 1) .. " " .. comment .. " " .. card.block_id
    else
      line = line .. " " .. comment
    end
    vim.api.nvim_buf_set_lines(buf, text_last - 1, text_last, false, { line })
  else
    vim.api.nvim_buf_set_lines(buf, text_last, text_last, false, { comment })
    last = text_last + 1
  end

  local wok, werr = pcall(vim.api.nvim_buf_call, buf, function()
    vim.cmd("silent write")
  end)
  if not wok then
    return false, "write failed: " .. tostring(werr)
  end

  card.first, card.text_last, card.last = first, text_last, last
  card.comment = comment
  card.comment_same_line = last == text_last
  return true
end

return M
