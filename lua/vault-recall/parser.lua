-- Card parser for the obsidian-spaced-repetition (OSR) note format.
-- Port of OSR src/parser.ts (commit 298c19f). Pure Lua, no vim API.
local M = {}

local SR_PREFIX = "<!--SR:"
local SR_PATTERN = "<!%-%-SR:.-%-%->"
local CALLOUT = "> [!sr|card-metadata]"
local DUMMY_DATE = "2000-01-01"

---@class vault_recall.Schedule
---@field due string|nil  nil means "new card"
---@field interval integer
---@field ease integer

---@class vault_recall.Card
---@field kind "single"|"multi"|"reversed"|"multi_reversed"|"cloze"
---@field question string
---@field answer string
---@field first integer
---@field text_last integer
---@field last integer
---@field lines string[]
---@field comment string|nil
---@field comment_same_line boolean
---@field schedules vault_recall.Schedule[]
---@field block_id string|nil
---@field callout boolean
---@field fsrs boolean
---@field misplaced boolean  a schedule comment stands before the last card line
---@field ends_with_code boolean

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function rtrim(s)
  return (s:gsub("%s+$", ""))
end

local function starts_with(s, prefix)
  return s:sub(1, #prefix) == prefix
end

--- Splits text into lines and removes "\r".
---@param text string
---@return string[]
function M.split_lines(text)
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = (line:gsub("\r$", ""))
  end
  if lines[#lines] == "" and text:sub(-1) == "\n" then
    lines[#lines] = nil
  end
  return lines
end

--- Returns the index of the closing "---" of the frontmatter, or 0.
local function frontmatter_end(lines)
  if lines[1] ~= "---" then
    return 0
  end
  for i = 2, #lines do
    if lines[i] == "---" then
      return i
    end
  end
  return 0
end

local function count_backticks(s)
  local _, n = s:gsub("`", "")
  return n
end

--- OSR hasInlineMarker: the first occurrence counts, unless it is inside inline code.
local function inline_marker_at(line, marker)
  local idx = line:find(marker, 1, true)
  if not idx then
    return nil
  end
  local before = count_backticks(line:sub(1, idx - 1))
  local after = count_backticks(line:sub(idx + #marker))
  if before % 2 == 1 and after % 2 == 1 then
    return nil
  end
  return idx
end

local function is_cloze(line)
  return line:find("==[^=].-==") ~= nil
end

local function strip_comment(line)
  return rtrim((line:gsub("%s?" .. SR_PATTERN, "")))
end

local function strip_topic_tag(s)
  return (s:gsub("^#flashcards[^%s]*%s+", ""))
end

--- Parses "<!--SR:!d,i,e!d,i,e-->" into schedules. Integer truncation like OSR parseInt.
local function parse_schedules(comment)
  local schedules = {}
  if not comment then
    return schedules
  end
  for due, ivl, ease in comment:gmatch("!([%d%-]+),(%-?[%d%.]+),(%-?[%d%.]+)") do
    schedules[#schedules + 1] = {
      due = due ~= DUMMY_DATE and due or nil,
      interval = math.floor(tonumber(ivl)),
      ease = math.floor(tonumber(ease)),
    }
  end
  return schedules
end

local function new_card(kind)
  return {
    kind = kind,
    question = "",
    answer = "",
    lines = {},
    comment = nil,
    comment_same_line = false,
    schedules = {},
    block_id = nil,
    callout = false,
    fsrs = false,
    misplaced = false,
    ends_with_code = false,
  }
end

local function set_comment(card, comment, same_line)
  card.comment = comment
  card.comment_same_line = same_line
  card.schedules = parse_schedules(comment)
  card.fsrs = comment ~= nil and starts_with(comment, "<!--SR:!fsrs") or false
end

local function split_block_id(text)
  local id = text:match(" (%^[%w%-]+)$")
  if id then
    return rtrim(text:sub(1, #text - #id - 1)), id
  end
  return text, nil
end

local function make_inline(lines, i, last, kind, marker)
  local card = new_card(kind)
  local raw = lines[i]
  card.first, card.text_last, card.last = i, i, last
  local same = raw:match(SR_PATTERN)
  local text = strip_comment(raw)
  if same then
    set_comment(card, same, true)
  elseif last > i then
    set_comment(card, lines[last]:match(SR_PATTERN), false)
    card.callout = starts_with(lines[i + 1], CALLOUT)
  end
  card.lines = { text }
  local body, id = split_block_id(text)
  card.block_id = id
  local idx = inline_marker_at(body, marker)
  card.question = trim(strip_topic_tag(body:sub(1, idx - 1)))
  card.answer = trim(body:sub(idx + #marker))
  return card
end

local function make_block(lines, idx, kind, sep_pos)
  local card = new_card(kind)
  -- With an end marker the block can end with empty lines. They are not part of the card.
  while #idx > 1 and trim(lines[idx[#idx]]) == "" do
    idx[#idx] = nil
  end
  card.first = idx[1]
  card.last = idx[#idx]
  card.text_last = card.last
  local last_line = lines[card.last]
  if starts_with(last_line, SR_PREFIX) and #idx > 1 then
    -- A formatter can put an empty line between the text and the comment.
    local n = #idx - 1
    while n > 1 and trim(lines[idx[n]]) == "" do
      n = n - 1
    end
    card.text_last = idx[n]
    set_comment(card, last_line:match(SR_PATTERN), false)
  elseif last_line:match(SR_PATTERN) then
    set_comment(card, last_line:match(SR_PATTERN), true)
  end
  -- OSR reads the first schedule comment of the card text (notes-data-store.ts:31).
  local used = card.comment and (card.comment_same_line and card.text_last or card.last) or nil
  for _, li in ipairs(idx) do
    local found = lines[li]:match(SR_PATTERN)
    if found then
      if li ~= used then
        set_comment(card, found, false)
        card.misplaced = true
      end
      break
    end
  end

  local q, a = {}, {}
  for n, li in ipairs(idx) do
    if li <= card.text_last then
      local text = strip_comment(lines[li])
      card.lines[#card.lines + 1] = text
      if sep_pos and n < sep_pos then
        q[#q + 1] = text
      elseif sep_pos and n > sep_pos then
        a[#a + 1] = text
      elseif not sep_pos then
        q[#q + 1] = text
      end
    end
  end
  -- A trailing backslash is a Markdown hard line break. It keeps a formatter from joining the lines.
  for n, text in ipairs(q) do
    q[n] = text:gsub("\\$", "")
  end
  card.question = trim(strip_topic_tag(table.concat(q, "\n")))
  card.answer = trim(table.concat(a, "\n"))
  card.ends_with_code = card.lines[#card.lines]:match("^%s*[`~][`~][`~]") ~= nil
  return card
end

local assign_topics -- defined below the tag helpers

--- Returns all cards in the note text.
--- With `end_marker` a multi-line card ends at a line with only the marker, not at an empty
--- line (OSR setting multilineCardEndMarker).
--- With `tags` each card gets `topics`: the flashcard tags it belongs to, without "#".
---@param text string
---@param opts { end_marker: string|nil, tags: string[]|nil }|nil
---@return vault_recall.Card[]
function M.parse(text, opts)
  local marker = opts and opts.end_marker or ""
  local lines = M.split_lines(text)
  local fm_lines = { unpack(lines, 1, frontmatter_end(lines)) }
  for j = 1, frontmatter_end(lines) do
    lines[j] = ""
  end

  local cards = {}
  local idx, kind, sep_pos = {}, nil, nil
  local function reset()
    idx, kind, sep_pos = {}, nil, nil
  end

  local n = #lines
  local i = 1
  while i <= n do
    local line = lines[i]
    local trimmed = trim(line)

    if starts_with(line, "<!--") and not starts_with(line, SR_PREFIX) then
      -- Skip the HTML comment up to and including the line with "-->".
      while i <= n and not lines[i]:find("-->", 1, true) do
        i = i + 1
      end
    elseif marker ~= "" and trimmed == marker then
      if kind then
        cards[#cards + 1] = make_block(lines, idx, kind, sep_pos)
      end
      reset()
    elseif trimmed == "" and kind and marker ~= "" then
      -- The card goes on until the end marker.
      idx[#idx + 1] = i
    elseif trimmed == "" then
      if kind then
        cards[#cards + 1] = make_block(lines, idx, kind, sep_pos)
      end
      reset()
    else
      idx[#idx + 1] = i
      local marker, inline_kind
      if inline_marker_at(line, ":::") then
        marker, inline_kind = ":::", "reversed"
      elseif inline_marker_at(line, "::") then
        marker, inline_kind = "::", "single"
      end

      if inline_kind then
        local last = i
        local nxt = lines[i + 1]
        if nxt and starts_with(nxt, SR_PREFIX) then
          last = i + 1
        elseif nxt and starts_with(nxt, CALLOUT) then
          for j = i + 1, n do
            last = j
            if lines[j]:find(SR_PREFIX, 1, true) then
              break
            end
          end
        end
        cards[#cards + 1] = make_inline(lines, i, last, inline_kind, marker)
        i = last
        reset()
      elseif trimmed == "?" or trimmed == "??" then
        if #idx > 1 then
          kind = trimmed == "?" and "multi" or "multi_reversed"
          sep_pos = sep_pos or #idx
        end
      elseif starts_with(line, "```") or starts_with(line, "~~~") then
        local fence = line:match("^[`~]+")
        while i + 1 <= n and not starts_with(lines[i + 1], fence) do
          i = i + 1
          idx[#idx + 1] = i
        end
        if i + 1 <= n then
          i = i + 1
          idx[#idx + 1] = i
        end
      elseif kind == nil and is_cloze(line) then
        kind = "cloze"
      end
    end
    i = i + 1
  end
  if kind and #idx > 0 then
    cards[#cards + 1] = make_block(lines, idx, kind, sep_pos)
  end
  if opts and opts.tags then
    assign_topics(cards, fm_lines, lines, opts.tags)
  end
  return cards
end

local function tag_names(tags)
  local names = {}
  for _, t in ipairs(tags) do
    names[#names + 1] = (t:gsub("^#", ""))
  end
  return names
end

local function name_matches(value, names)
  value = trim(value):gsub("^[\"']", ""):gsub("[\"']$", ""):gsub("^#", "")
  for _, name in ipairs(names) do
    if value == name or starts_with(value, name .. "/") then
      return true
    end
  end
  return false
end

--- The values of the frontmatter `tags` that match `names`, in file order.
local function frontmatter_tags(lines, fm_end, names)
  local out = {}
  local function add(value)
    value = trim(value):gsub("^[\"']", ""):gsub("[\"']$", ""):gsub("^#", "")
    if name_matches(value, names) then
      out[#out + 1] = value
    end
  end
  local in_tags = false
  for j = 2, fm_end - 1 do
    local line = lines[j]
    local key, rest = line:match("^(%w+):%s*(.-)%s*$")
    if key then
      in_tags = key == "tags" or key == "tag"
      if in_tags and rest ~= "" then
        for value in rest:gsub("^%[", ""):gsub("%]$", ""):gmatch("[^,]+") do
          add(value)
        end
      end
    elseif in_tags then
      local item = line:match("^%s*%-%s*(.-)%s*$")
      if item then
        add(item)
      end
    end
  end
  return out
end

local function body_has_tag(lines, from, tags)
  for j = from, #lines do
    local line = lines[j]
    for _, tag in ipairs(tags) do
      local init = 1
      while true do
        local s, e = line:find(tag, init, true)
        if not s then
          break
        end
        local before = s == 1 and "" or line:sub(s - 1, s - 1)
        local after = line:sub(e + 1, e + 1)
        if (before == "" or before:match("%s")) and (after == "" or after:match("[%s/]")) then
          return true
        end
        init = e + 1
      end
    end
  end
  return false
end

--- True when the note carries a flashcard tag in the body or the frontmatter.
---@param text string
---@param tags string[]  e.g. { "#flashcards" }
---@return boolean
function M.has_tag(text, tags)
  local lines = M.split_lines(text)
  local fm_end = frontmatter_end(lines)
  if fm_end > 0 and #frontmatter_tags(lines, fm_end, tag_names(tags)) > 0 then
    return true
  end
  return body_has_tag(lines, fm_end + 1, tags)
end

--- The tags of a body line, without "#". A tag starts the line or follows a space.
local function line_tags(line)
  local out = {}
  for s, name in line:gmatch("()#([^%s#]+)") do
    if s == 1 or line:sub(s - 1, s - 1):match("%s") then
      name = name:gsub("[%.,;:!?%)%]\"']+$", "")
      if name ~= "" then
        out[#out + 1] = name
      end
    end
  end
  return out
end

--- Calls fn(i, line) for each body line outside a fenced code block.
local function each_text_line(lines, from, fn)
  local fence
  for i = from, #lines do
    local line = lines[i]
    if fence then
      if starts_with(line, fence) then
        fence = nil
      end
    elseif starts_with(line, "```") or starts_with(line, "~~~") then
      fence = line:match("^[`~]+")
    else
      fn(i, line)
    end
  end
end

local function matching(list, names)
  local out = {}
  for _, name in ipairs(list) do
    if name_matches(name, names) then
      out[#out + 1] = name
    end
  end
  return out
end

--- Sets `card.topics` like OSR (note-question-parser.ts:333-370):
--- 1. a tag at the start of the question,
--- 2. else the flashcard tags of the last tag line above the card that is not part of a card,
--- 3. else the flashcard tags of the frontmatter,
--- 4. else the first flashcard tag of the note.
assign_topics = function(cards, fm_lines, lines, tags)
  local names = tag_names(tags)
  local fm_end = #fm_lines
  local fm = fm_end > 0 and frontmatter_tags(fm_lines, fm_end, names) or {}

  local in_card = {}
  for _, c in ipairs(cards) do
    for i = c.first, c.last do
      in_card[i] = true
    end
  end

  local tag_lines, first = {}, fm[1]
  each_text_line(lines, fm_end + 1, function(i, line)
    local found = matching(line_tags(line), names)
    if #found > 0 then
      first = first or found[1]
      if not in_card[i] then
        tag_lines[#tag_lines + 1] = { line = i, names = found }
      end
    end
  end)

  for _, c in ipairs(cards) do
    local own = lines[c.first]:match("^%s*#([^%s#]+)")
    if own then
      c.topics = { own }
    else
      local topics = #fm > 0 and fm or nil
      for k = #tag_lines, 1, -1 do
        if tag_lines[k].line < c.first then
          topics = tag_lines[k].names
          break
        end
      end
      c.topics = topics or (first and { first }) or {}
    end
  end
end

--- All flashcard tags of the note, without "#", in file order and without repeats.
---@param text string
---@param tags string[]
---@return string[]
function M.topic_tags(text, tags)
  local names = tag_names(tags)
  local lines = M.split_lines(text)
  local fm_end = frontmatter_end(lines)
  local out, seen = {}, {}
  local function add(list)
    for _, name in ipairs(list) do
      if not seen[name] then
        seen[name] = true
        out[#out + 1] = name
      end
    end
  end
  if fm_end > 0 then
    add(frontmatter_tags(lines, fm_end, names))
  end
  each_text_line(lines, fm_end + 1, function(_, line)
    add(matching(line_tags(line), names))
  end)
  return out
end

local function format_number(x)
  if x == math.floor(x) then
    return string.format("%d", x)
  end
  return (string.format("%.1f", x))
end

---@param due string
---@param interval number
---@param ease integer
---@return string
function M.format_comment(due, interval, ease)
  return string.format("<!--SR:!%s,%s,%d-->", due, format_number(interval), ease)
end

M.SR_PATTERN = SR_PATTERN
M.SR_PREFIX = SR_PREFIX
--- Removes the schedule comment and trailing whitespace from one line.
M.strip_comment = strip_comment

return M
