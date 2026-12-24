# vault-recall.nvim

Review the flashcards of your Obsidian vault in Neovim. You do not need the Obsidian app.

vault-recall.nvim reads and writes the card format and the schedule data of the Obsidian plugin
[obsidian-spaced-repetition](https://github.com/st3v3nmw/obsidian-spaced-repetition). You can
review the same cards in Neovim and in Obsidian.

## Requirements

- Neovim 0.10 or newer
- Optional: [ripgrep](https://github.com/BurntSushi/ripgrep) (`rg`) for a faster scan
- Optional: [obsidian.nvim](https://github.com/obsidian-nvim/obsidian.nvim) to get the vault path

## Installation

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "woidpointer/vault-recall.nvim",
  cmd = "VaultRecall",
  keys = {
    { "<leader>vr", "<cmd>VaultRecall<cr>", desc = "Vault recall" },
  },
  opts = {
    -- vault = "~/notes",  -- leave out to use the vault of obsidian.nvim
  },
}
```

The plugin defines no key map. The `keys` entry above is an example for your own config.

## Usage

Run `:VaultRecall`. The plugin collects all due cards of the vault and opens a window with the
first question.

Run `:VaultRecall pcie` to review one topic only: the cards with the sub-tag `#flashcards/pcie` or
deeper, such as `#flashcards/pcie/dma`. A topic that starts with `#` is the full tag. `<Tab>`
completes the topics of the vault.

A card gets its tags like in OSR:

1. A tag at the start of the question, such as `#flashcards/pcie What is DMA?::...`.
2. Else the tags of the last line with a flashcard tag above the card.
3. Else the tags in the frontmatter.

The scheduler still counts the due dates of all cards, so a topic run spreads new due dates over
the same days as a full run.

| Key       | Action |
|-----------|--------|
| `<Space>` | Show the answer |
| `0`       | Again: the card comes back at the end of this session |
| `1`       | Hard |
| `2`       | Good |
| `3`       | Easy |
| `e`       | Close the window and open the note at the card |
| `q`       | Close the window |

The rating keys work after you show the answer. After each rating the plugin writes the new
schedule into the note and saves it.

Run `:checkhealth vault-recall` to check the setup.

## Card format

A note takes part when it has the tag `#flashcards` or a sub-tag such as `#flashcards/git`. The tag
can stand in the text or in the frontmatter `tags` list.

A single-line card uses `::` between question and answer:

```markdown
#flashcards

What does git rebase do?::It moves commits onto a new base
```

A multi-line card has `?` alone on a line between question and answer. An empty line ends the
card:

```markdown
Which HTTP methods are idempotent?
?
GET, PUT, DELETE
```

After a review the plugin adds the schedule as an HTML comment on the next line:

```markdown
What does git rebase do?::It moves commits onto a new base
<!--SR:!2026-12-13,25,250-->
```

The values are the due date, the interval in days, and the ease. Obsidian does not show the
comment in the reading view.

### Cards with a formatter such as Prettier

Prettier with `proseWrap: "always"` joins the lines of a paragraph. This breaks the `?` cards:
the `?` line moves into the question line. Use an end marker instead of the empty line:

1. Set `multiline_end_marker = "+++"` in `setup()`. In obsidian-spaced-repetition, set the same
   value in "Characters denoting the end of clozes and multiline flashcards" (`multilineCardEndMarker`).
2. End the question with a backslash. In Markdown this is a hard line break, so Prettier keeps
   the `?` on its own line.
3. Put an empty line after the `?` and before the `+++`.

```markdown
What does the root span do?\
?

- It gets a new trace ID
- It makes the sampling decision

+++
```

With an end marker, empty lines inside the answer are allowed. An empty line before the `?`
ends the block, so the question gets lost. Prettier also wraps long lines, so use `::` cards
only when the whole line is shorter than the print width.

### Limits

- The plugin reviews `::` and `?` cards only. It finds reversed cards (`:::`, `??`) and cloze
  cards (`==text==`) and leaves them unchanged.
- It skips cards whose schedule is in a callout (`> [!sr|card-metadata]`) or uses the FSRS
  format.
- It supports the obsidian-spaced-repetition storage "in notes" only, not the schedule files.
- It does not write to a note with unsaved changes in a buffer. It also does not write when
  the schedule in the note changed since the scan. The end message counts such cards as
  "not written".

## Options

The defaults:

```lua
require("vault-recall").setup({
  vault = nil,                 -- path; nil: use obsidian.nvim (Obsidian.dir)
  tags = { "#flashcards" },    -- tags that mark a note with cards
  ignore = { ".obsidian", ".trash" }, -- folders in the vault to skip
  include_new = true,          -- also review cards without a schedule
  comment_on_same_line = false, -- write the schedule at the end of the card line
  multiline_end_marker = "",   -- "": an empty line ends a ? card; e.g. "+++"
  scheduling = {
    base_ease = 250,
    lapses_interval_change = 0.5, -- interval factor for "hard"
    easy_bonus = 1.3,
    maximum_interval = 36525,     -- days
    load_balance = true,          -- spread due dates over the days around the interval
  },
  keys = {
    reveal = "<Space>", again = "0", hard = "1", good = "2", easy = "3",
    edit = "e", quit = "q",
  },
  window = { width = 0.6, height = 0.6, border = "rounded" },
})
```

Use the same `scheduling` values as in obsidian-spaced-repetition, if you changed them there.

## Vault path

The plugin takes the vault path in this order:

1. The `vault` option.
2. The current workspace of obsidian.nvim (`Obsidian.dir`). After `:Obsidian workspace` the next
   `:VaultRecall` uses the new vault.
3. Otherwise `:VaultRecall` shows an error.

## Development

```sh
make deps   # installs busted and nlua into .rocks/
make test
```

## Credits

The card format, the schedule comment, and the scheduling formula come from
[obsidian-spaced-repetition](https://github.com/st3v3nmw/obsidian-spaced-repetition) by Stephen
Mwangi (MIT license). vault-recall.nvim is a new implementation in Lua and contains no code
from that project.

## License

MIT
