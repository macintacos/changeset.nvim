# Design

This records why the sidebar looks and behaves as it does, for contributors; `README.md`
and `doc/changeset.nvim.txt` are the user reference.

## Visual system

Cohesion here means speaking the vocabulary of the Neovim config the plugin was extracted
from, not inventing one. Every glyph, colour and layout device below is already in use
somewhere in that config.

### The status rail is the one bold element

Every file row leads with a `▎` coloured by change type, drawn in **gitsigns' own
sign highlight groups** — `GitSignsAdd`, `GitSignsChange`, `GitSignsDelete`,
`GitSignsUntracked`. The colours are therefore identical to the signs already in the
margin, track the theme for free, and need no legend: it is the same language the gutter
already taught.

The rail is what makes the sidebar scannable as a map — you see three new files and one
deletion without reading a word. Everything else stays deliberately quiet. Because the
rail carries change type, added/modified files take no text marker; only `deleted` and
`renamed` do, where the old path is information the rail cannot hold.

A file row leads with the filename, its directory dimmed in parentheses after it and
trimmed from the front before the name ever is.

### Sections

```text
 󱞊  Tests               3 files      +40 -2
```

A header is the section's directory icon, its label as plain content, the file count in
the meta colour, and a right-aligned `+N -N` for the whole section — the same stat chunks
a file row draws. The count and stat are the section's own, taken before any filter, so
they stay put while a filter thins the files beneath. A header carries no rail and is
never lit as a filter match; it stays on screen only while one of its rows matches.

An empty section is left out. A lone section is still headed, so what a file was
classified as is always on screen. Files are not indented under their header: the rail
stays in the header icon's column, where the eye already scans for it. Every row opens
with one blank cell, as the header's do, so the tree's icons line up under the header's
glyphs. A blank virtual line hangs between sections — not a row, so the cursor cannot land
on it.

`h` / `l` on a section header fold and unfold the section, and the fold is remembered per
repo like a file's. `]]` / `[[` move from header to header, a folded one included. `j` /
`k` step over a header, from one section's last row to the next's first, but stop on a
folded section's, its only row. They are mapped rather than a `CursorMoved` pushing the
cursor off headers, since `]]`, `h`, `gg` and a click land on one on purpose.

Generated renders last and starts folded the first time a repository shows it; `l` unfolds
it and that is remembered like any other fold, and, like every section, `L` leaves it as it
is. Its files are never sent to a language server, so they show no `reading symbols` row
and no symbols — a Generated file is one line.

Classification starts from the path, plus whether the file's Go header or
`.gitattributes` marks it generated. Generated is checked first and beats every other
rule; then Tests → Docs → Config, and the first match wins; anything unmatched is
Implementation. A directory rule matches any directory segment, not just the first.

- **Generated** — `*.lock`, `*-lock.json`, `*-lock.yaml`, `go.sum`,
  `nvim-pack-lock.json`; a `.go` file with a `// Code generated … DO NOT EDIT.` line before
  its `package` clause; or a path `.gitattributes` marks `linguist-generated`. A deleted
  file goes by name and attribute alone.
- **Tests** — a `tests`, `test`, `spec`, `__tests__` or `testdata` directory; or a file
  named `*_spec.*`, `*_test.*`, `*.test.*`, `*.spec.*`, `test_*.py`, `conftest.py` or
  `*.bats`.
- **Docs** — `*.md`, `*.mdx`, `*.rst`, `README*`, `CHANGELOG*`; or a `*.txt` under a `doc`
  or `docs` directory.
- **Config** — `*.toml`, `*.yaml`, `*.yml`, `*.pkl`, `*.json`, `*.ini`, `*.cfg`, any
  dotfile, `Makefile`, `Dockerfile`, `go.mod`; or anything under `.github` that is not a
  script (`*.sh`, `*.bash`, `*.py`, `*.js`, `*.ts`, `*.rs`, `*.go`, `*.lua`).

So `plugin/lsp.lua` is Implementation although it configures something, and so is
`.mise/tasks/test`: `test` there is a file name, not a directory, and a dotted directory
is not a dotfile. And `tests/fixtures/package-lock.json` is Generated, not Tests.

Rust, Python and TypeScript keep tests inside implementation files, so for those a
file's symbols get a second look — only when the path rules put it in Implementation, and
only once its symbols are in. A symbol goes to Tests, with everything beneath it, when it
is a Module or Namespace named `test` or `tests` (all three languages); a Python
`test_*` function or `Test*` class; or a TypeScript `describe` / `it` / `test` callback,
which tsserver names after its call, as in `describe('refresh') callback`. Whatever its
name, a symbol also goes to Tests when its syntax marks it: a Rust item under `#[test]`,
`#[<path>::test]` (`#[tokio::test]`) or `#[cfg(test)]`, with everything inside it, and
every symbol inside a TypeScript `if (import.meta.vitest) { … }` block. Those rules
parse, with treesitter, the text the server answered for, so a file without an installed
parser keeps just the name rules. They match exactly: `cfg(test)` alone, not
`cfg(all(test, …))`.

```text
 󰴉  Implementation      1 file   +16 -4
 ▎ 󰛦 session.rs              +16 -4
   ├─󰌗 SessionStore › refresh  +8 -1
   └─󰘦 Other changes          +3 -2

 󱞊  Tests               1 file    +8 -0
 ▎ 󰛦 session.rs               +8 -0
   └─󰆧 tests › refreshes        +8 -0
```

A file whose changes reach both shows under Implementation and Tests, each copy listing
only its own symbols and hunks; each copy counts toward its own section's header, its stat
as § Stats splits it. A copy with nothing to list is left out, and the one left carries
the file's whole stat. Go, Lua and bash get no symbol rules: their tests live in files the
path rules already catch.

A change that touches only comments shows under a Docs copy of its file, whatever section
its path gives it. The unit is a changed symbol, or a hunk outside every symbol, which
lands under the Docs copy's `Other changes`. A unit goes to Docs when its changed lines
hold at least one comment line and no code line; any code line keeps it where it lands
today. Treesitter decides each line's kind, on the new side for added lines and on the
base for removed ones:

- A **comment** line is covered from its first to its last non-blank character by one
  comment node, or by a Python docstring. `x = 1  # note` is code.
- A **directive** is a comment that tells a tool what to do, such as `#!`, `//go:`,
  `// eslint-…`, `// @ts-…`, `---@diagnostic`, `-- selene:`, `-- stylua:`, `# type:`,
  `# noqa`, `# pylint:` or `# fmt:`. It counts as code, so changing one is not a docs
  change. Every other LuaCATS annotation, such as `---@param`, is a comment.
- A **blank** line counts as neither, so a unit whose only change is blank lines stays
  put.

A doc comment belongs to the declaration below it: a symbol's range reaches up over the
comment and directive lines directly above it, stopping at the previous sibling and at its
parent's own first line, never the parent's doc comment. So editing a function's doc
comment moves that function to Docs, and a class's first method still takes its own. A
removed line counts as code when git cannot read the base, and a file whose parser is not
installed, or fails to parse, keeps today's placement. The language comes from the file's
name and contents, so an extensionless shebang script is read too. Generated files and
files the path rules already put in Docs are left alone: neither their base nor their
comments are read.

```text
 󰴉  Implementation      1 file    +6 -1
 ▎ 󰌠 session.py               +6 -1
   └─󰊕 refresh                  +6 -1

 󱂷  Docs                1 file    +3 -1
 ▎ 󰌠 session.py               +3 -1
   └─󰊕 load                     +3 -1
```

### Icons come from an icon plugin, never hand-picked

`changeset.icons` asks mini.icons when it is set up, else nvim-web-devicons, else draws a
blank. devicons covers files only, so under it every other icon — section headers,
symbols, orphan hunks, the kind menu — is a blank in `Normal`. The provider is picked
once, on the first icon drawn; an icon plugin set up after that is not seen until Neovim
restarts. With mini.icons:

- Symbol rows: `MiniIcons.get("lsp", kind)` — the exact call that config's outline picker
  makes, so a method is the same glyph in the same hue in both the outline picker and the
  sidebar.
- File rows: `MiniIcons.get("file", path)`, or the viewed check (§ A viewed file
  recedes).
- Section headers: `MiniIcons.get("directory", …)` with `src`, `tests`, `docs`,
  `.config` and `build`, so each header wears the icon its kind of directory already has.
- Orphan-hunk groups: the `lsp`/`Text` icon, dimmed. Not a bespoke glyph.
- The default keys in which-key's popup: a category and name per subcommand, such
  as `filetype`/`qf` for the quickfix list, which which-key asks its own icon provider
  for. Under devicons, which has no `directory` or `lsp` icons, those keys go without.
  mini.icons has no branch, tag or commit, so the `<C-g>b` keys wear the glyphs the
  config's own git keys do, in their orange, and the `<C-g>b` group the compare glyph
  the footer sets before the base.

A future icon-set change propagates everywhere at once. That is the point.

### A viewed file recedes

A file marked viewed (`x`) is one the user has finished with, so it steps back in four ways,
in every section it shows in. Three of them (wash, check, label) are quiet signals that add
no new hue, so the status rail stays the one bold element.

- **A wash.** The file row and every line under it take `ChangesetViewed`, a background 8%
  of the way from the window's to `Comment`'s grey. Every row state tints toward
  `Statement`'s accent (selected 20%, here 12%, picked 6%), so a neutral wash never reads as
  one of them. It is clearly fainter than the selection, about as quiet as picked, and draws
  beneath all three, which still show over it. It draws beneath the pointer's
  `ChangesetHover` too, which would otherwise vanish across a viewed file's rows.
- **A check in the icon's place.** `✔` in `ChangesetViewedIcon`, linked to `Comment`, mirroring
  the `ChangesetSelected`/`ChangesetSelectedIcon` pair. The checks fill the icon column, so
  finished files read down one edge, as a checklist. It is one cell, so the width budget is
  unchanged. The config already uses `✔` as its "selected" marker, and no icon plugin has a
  "viewed" category to ask for. `Comment`'s grey is the tree's "not the point" colour;
  `DiagnosticOk` green already means "review comment".
- **A label.** `viewed`, right-aligned just left of the stat, in `ChangesetMeta`: the "not
  content" level of the three levels of emphasis. It counts in the width budget, so the
  name trims first. It says `viewed`, not "(read)", so the feature keeps one name: the
  `toggle_viewed` option, `viewed.json`, GitHub's "Viewed".
- **A fold.** Marking folds every copy of the file, to give the rest the room; unmarking
  unfolds them. A file whose mark holds the first time the session draws it at that digest
  starts folded, which covers a restart and a mark another Neovim wrote. After that the
  user's fold wins: one opened with `l` stays open until it is marked again. A mark that
  stops holding leaves the fold alone, since the user may already be reading the change.

Marking then moves the cursor to the next file row below that is not viewed, skipping other
copies of the marked file, and previews it as a cursor move does: reviewing is a walk down
the files. With none below, the cursor stays on the marked row. Unmarking leaves it put.

`X` marks every file viewed, or clears every mark once all are, so one key both finishes a
review and starts it over.

The key is `x`, which the kind menu already uses to hide or show the kind under the cursor,
so `x` means "toggle this row" in both places.

Placements rejected for the check: the left margin, where it would butt against the rail;
after the name, where it would move with the name's length and could be matched by the
filter; the right gutter, which the row-state glyphs own; and dimming the name, since
`Comment` on a name already means "context".

### Kind labels are dropped; the icon carries kind

The config's outline picker right-aligns a kind label (`Method`, `Class`). A sidebar is
too narrow to spend its right edge twice, and the kind icon already encodes kind in colour
and form. The right edge goes to the stat instead. This is the one place the sidebar
deliberately diverges from the outline picker, and it is a width decision, not a style
one.

### Tree guides and chain separators are the outline picker's

`├─ └─ │` are the guides the outline picker draws, and a compressed chain joins with
` › `, the separator its breadcrumbs use. Both are built here rather than carried over:
the outline picker's guides describe its own flat list, and this tree nests differently.
Both `rows` and `symbols.fit` take the separator from `symbols.SEP`, because `symbols.fit`
trims a chain by splitting it on the separator it was joined with. No new punctuation is introduced.

### Three levels of emphasis, all theme-derived

| Level | Used for | Group |
| --- | --- | --- |
| Content | a symbol whose own body changed | `Normal` |
| Context | ancestor-only rows — shown because a descendant changed | `Comment` |
| Meta | `⋯ reading symbols`, the orphan group's label | `Comment` + italic |

Italic means "this is not content" — the idiom the outline picker's breadcrumbs already
establish. No row is bold: the outline picker uses no bold, and adding it would break the
pairing. The two badges are, because a badge is chrome rather than content.

Ancestor-only rows carry no stat. They did not change; only their descendants did.

### A filter leaves its matches lit

While a filter is in force every occurrence of it is painted in `Search` — the group the
editor already uses for "the text you went looking for" — above whatever colour the row
already carries, so a match reads over a dimmed ancestor as clearly as over a symbol name.
The runs are found in the rendered line rather than in the row's name, so a directory
trimmed to `(…/plugins/changeset)` still lights the part you can actually see. They
last as long as the filter does, not as long as the prompt.

### Three rows say what is selected, where you are and what you opened

```text
 ▎ 󰢱 more.lua                         +7 -0 ◀
   ├─ M.setup                        +3 -1 •
   └─ Other changes                  +1 -1 ◁
```

The only row highlights the tree has. **Selected** is the row under the sidebar's cursor,
shown only while the sidebar has focus. **You are here** is the row for the file and line
the cursor is in, shown always. **Picked** is the row last opened from the sidebar —
`<CR>`, a split or tab key, or moving into a preview — which stays put as you move around
the file it opened. A row several would mark shows the first of those, so right after a
pick its row shows you are here, and the pick appears once you move off it.

All three tint the whole row toward the theme's keyword colour (`Statement`, mauve in
catppuccin), a hue nothing else on a row carries, so a tinted row reads as a state rather
than as another diff colour, each fainter than the one before. You are here wears the
selection's glyph hollowed out and the pick a dot: `◀` for the selection, `◁` for you, `•`
for the pick, in a two-cell gutter every row leaves at its right edge, past the stat. The
tint is mixed over `Normal`'s
background, or `TabLine`'s when `Normal` is transparent, rather than linked, so every
token keeps its own colour on top. It draws beneath every row mark, so the rail, the row
colours and a filter match stay on top; the glyph draws over the stat's blank tail.

With `'mousemoveevent'` on, the row under the mouse pointer wears a fourth tint,
`ChangesetHover`, mixed toward `DiagnosticInfo` instead: a cool hue that no state, diff
colour or badge carries, so the pointer's row never reads as a state. It draws beneath the
states' tint, since a state says something about the tree and the pointer only says where
it is. It is a highlight and nothing more. A preview would swap the file window's buffer
for every row the pointer crossed. changeset never sets the option, which Neovim warns can
cancel a half-typed mapping when the mouse moves. Without the option Neovim knows the
pointer only from the last click, so nothing is tinted. Every paint reads the row from
`getmousepos()`, so a redraw keeps the tint under the pointer. A `<MouseMove>` repaints only
when it reaches another line, as one arrives for every cell crossed, and the sidebar
scrolling repaints, as the tree moves under a pointer that stays put. No event says the
pointer left the terminal, so the tint stays on the last row it crossed.

The cursor itself is hidden while it is in the sidebar, and the selected row stands in for
it: the cursor would sit on each row's first cell, a block in the margin beside the row.
Only in normal and visual mode, so a prompt on the command line still shows one. It hides
through a `'guicursor'` entry whose group is fully blended, which needs `termguicolors`; a
plugin that appends its own entry on entering a window, as modes.nvim does, has to skip
the `changeset` filetype or its entry wins. mini.cursorword is off in the sidebar, as the
hidden cursor would still underline whatever word a click leaves it on.

A line belongs to the deepest symbol row whose body holds it, else to the file's
`Other changes` row when one of its hunks does, else to the file row. A file shown in
several sections answers from the copy with the deeper match. On a tie in depth, a changed
row beats an unchanged ancestor, so a comment-only class holding a changed method answers
from its Docs row rather than its bare copy. Any other tie, and a line no copy matches, go
to the path section's copy. When the row is off screen — folded, filtered, or inside a
compressed chain — its nearest visible ancestor wears the highlight instead.

Focusing the sidebar, by `:Changeset`, a click or `<C-w>`, puts its cursor on that same
row, and previews it the way moving onto it would. A click from another window only
focuses, landing there too rather than on the row clicked, which would take your row's
place; once the sidebar has focus, a click moves to the row clicked. With
`'mousemoveevent'` on, a click from another window lands on the row clicked, as the
pointer's tint has already named it. A double-click opens the row double-clicked, as `<CR>`
would, from another window too, so its second click moves to that row first. Focused before your
file's symbols are in, it lands on the file row and follows you into your symbol when
they arrive, unless you have moved the cursor or left the sidebar by then. From a file outside the
changeset the cursor stays where you left it. Closing the kind menu is not a new arrival:
you never left the sidebar for it, so the cursor stays on the row you were on.

A terminal or help window is not a file you are in either, so it leaves "you are here"
where it was. Both that and the row the sidebar's cursor is on ride the session, in the
`ChangesetPosition` global, the row with how far down the window it sat: restoring one
puts each back once the rebuilt tree has read its file's symbols (a deleted file has none
to wait for), the row scrolled to where it was, unless you have moved into a file, into
the sidebar, or the sidebar's cursor by then. While the row waits, the cursor waits on its
file's row rather than the top of the tree. A file or row the changeset no longer holds is
let go without a word.

### The kind menu docks against the sidebar, and reuses its rail

`F` opens the list of symbol kinds this branch touched, as a float whose right border
sits on the cell the sidebar starts after:

```text
╭─ Symbol kinds ─────────────╮
│ ▎󰀫 Variable          1052  │
│ ▎󰊕 Function           523  │
│  󰏿 C̶o̶n̶s̶t̶a̶n̶t̶            242  │
│ ▎󰀬 String              17  │
╰─ unsaved changes ──────────╯
```

Docked rather than centred, and beside the tree rather than over it, because `x` redraws
the tree immediately — watching 242 rows leave is how the choice gets made, so the thing
being changed has to stay on screen. A drawer leaves no room beside it, so there the menu
stands on top of it instead.

Column 0 is the same `▎` rail the file rows use, carrying kind colour here where they
carry change type, so the menu reads as part of the tree rather than as a checkbox list.
A hidden kind loses the rail *and* is struck through: the rail's absence alone is a
negative signal, and dimming alone already means "ancestor row". The count is the tree's
own right edge, and it is what makes the list a decision rather than a form — `Variable
1052` is the reason the tree was unreadable.

Rows are ordered by weight, not alphabetically: the kind filling the tree is the one the
cursor starts nearest. Only kinds this branch actually touched are listed, so the menu is
four rows rather than the twenty-six LSP defines.

The border does the labelling. The title names the list; the footer says where the set on
screen is remembered — `set everywhere`, `set for this repo`, `set for this branch`, or
`showing every kind` when nothing has been saved. Once a toggle has drifted from what is
on disk it reads `unsaved changes` instead, because `q` throws that drift away and a
footer naming a scope would read as though it were safe. Keys are not listed there: `?`
answers that, the same way it does in the sidebar.

### A hidden kind is admitted under the tree

```text
 ▎ Makefile                            +2 -0
   └─󰘦 Other changes                   +2 -0

 Hiding variables and fields. F to change.
```

A virtual line, so the cursor cannot land on it and it needs no place among the rows. It
names the kinds while they fit, because *which* ones are missing is what stops a reader
hunting for a symbol that is there; past the width it counts them instead, since a clipped
list answers nothing. Only kinds the tree actually has are named — a set carried in from
another branch can hide things this one never had.

### The review comment window opens under the line it is about

A review comment is written in a float under the buffer line it is about, or the last line
of a range, laid in line with the code: the lines after it move down to make room, so the
line being discussed stays just above the window and the code after it just below, a blank
row apart on either side, all readable while the review comment is drafted:

```text
local function greet(name)

 ╭ 󰍩 Review comment · line 3 ─────────────────────────────────────────────╮
 │ **bold** and a list:                                                   │
 │ - item                                                                 │
 │                                                                        │
 │                                                                        │
 │                                                                        │
 │                                                                        │
 ╰──────────────────────────────────────────────  <C-CR>  save   q  draft ╯

  return "hello " .. name
end
```

Neovim has no window inside a buffer's text, so blank virtual lines (`virt_lines`) as tall
as the float and its border, plus a blank row either side so no text butts against the
border, make the room, and the float lies on them, a column in from the text for the same
reason. It is attached to the window (`relative = "win"`, `bufpos`), so it moves with its
line as the source scrolls, and `row` counts past every screen row of a wrapped line.
Opening scrolls the source the least that shows the line with the box under it, and brings
a cursor waiting below the line, as one parked on a block from under it does, up to the
line: the room would push it down, and Neovim would scroll the line out of view after it.
A floating source has nothing to scroll past, so it grows by the room instead and shrinks back afterwards. While the row the box starts on is scrolled out of the source the float hides, or, with focus in it, as a mouse wheel over the source leaves it, closes, keeping a draft, since a hidden float still takes keys.
Focus never returns to it from the source: leaving it closes it, keeping a draft. Edits to the source never move the room
off the line: it stays on the line number, as the float does.

Its width is the room right of the source window's gutter, less that column and the
border, between 20 and 72 columns, re-fitted as the source is resized. 72 is the most a
review comment's block is inside its border too, so a long review comment's box keeps its
width between editing and reading, as the window collapsed. A review comment is prose,
which reads at a short measure: the text runs to about 70 cells, the long end of the 45 to
75 characters a line of prose reads comfortably at, while 20 keeps a cramped split usable.
A one-cell `'statuscolumn'` keeps the text a cell off the left border, wrapped rows
included, as a block pads its text. The right has no pad: Neovim fills a window's text to
its last column, and a border character is one cell. Six rows are room for a paragraph
without pushing the code after it far away; a longer review comment scrolls.

The buffer is named for the file and lines the review comment is on,
`review-comment://lua/a.lua:4-5` or, for a whole file, `review-comment://lua/a.lua`, so a
statusline says what is being written rather than `[Scratch]`. The scheme keeps Neovim from
expanding the name into a path under the working directory, and it is not `changeset://`,
which a loaded session looks for to find the sidebar. The buffer is `nofile`, so `:w`,
`:w!`, `:update`, `:wall` and `'autowrite'` never put that name on disk.

The buffer is `markdown`, so the formatting is highlighted as it is typed, and it
wraps at word boundaries. `style = "minimal"` drops the number column and sign column,
which describe a file this buffer is not. The filetype is set once the float is open, so a
user's markdown `FileType` settings, such as `spell`, reach it and win over the style.

The border does the labelling, as the kind menu's does. The title names the line or lines,
led by the bubble that marks them in the sign column, `󰍩`, or a draft's `󰍪`, in its colour.
The footer's right end names the first `review_comment.save` key in Neovim's own notation
and the close that keeps a draft (`<C-CR> save  q draft`), since every review comment ends
with one of those two, and they are the ones nobody should have to look up. Each key is a
keycap in `ChangesetKeycap`, which links to the dialogs' button, so it reads as something to
press, not a word of the label. A window too narrow for it drops it: Neovim cuts a footer
from its left, leaving `<CR> save`, a key that doesn't save. The other keys stay off the border: `?` lists them all. However a
review comment's text goes, except the close a taken save makes, it is kept as a draft:
`q` or `<Esc>` in normal mode, focus leaving the float, its line scrolled out of the source, `<S-Esc>` in either mode where the terminal sends it, `:q`,
`<C-w>c`, quitting Neovim. One `BufUnload` hook on the window's buffer catches them all:
every close deletes the buffer, which takes with it any other window showing it, such as a
`:split` made from the float, and the hook takes the room under the line with it. The
float is `winfixbuf`, so an `:e` in it is refused rather than leaving it showing a file. `<Esc>` in insert mode
only leaves it; a second, in normal mode, closes the window as `q` does. Those keys, `<S-Esc>`, a save and `comment draft`, while blocks show, park
the cursor on the review comment's block, so the way out lands on what was just written, selected, ready for `<CR>` or `d`.
A save of only whitespace is no save: it closes the window like `q`, so the blank text
reaches the same hook and the caller discards it, never storing it.

A review comment on a whole file has no line to open under, and a deleted file has no
buffer, so from the sidebar its window opens under a row instead: the file's row, or its
Comments row. The sidebar is the one place every changed file has a line, a deleted one
included, and the row above names the file the comment is about, as the line above names
the code. Being any other source window, the sidebar gets the same room, placement and
closing. Inside a file it opens under the first line: `comment new` with no range there
means the whole file, since a file is read from its top, while a selection of that line
still means the line, so line 1 keeps its own comments. The title names its reach as a
line's names its lines, `Review comment · whole file`, and leads with the file's icon from
the icon plugin, the glyph its sidebar row wears, where a line's leads with its bubble, so
the two kinds of window read apart at a glance. Either glyph's group is recoloured onto
`FloatTitle`'s background as the preview band's glyph is onto the band's, or a
foreground-only group would punch a hole in the title.

Every other row comments the same way, on what it stands for, so a review read row by row
from the preview is written without leaving the sidebar: a symbol's row on the line `<CR>`
opens, a change's row on the change's lines, an "Other changes" row on the line it opens,
and a Comments row opens its review comment. The title names the line or lines as any line
comment's does. The review comment `comment new` would open from the file opens to edit:
on a symbol's or an "Other changes" row, one line, the narrowest covering it, so a range
written over a function in the file is the one its row edits; on a change's row, the one on
exactly its lines. A section header refuses, saying which rows take one, and so does a row
whose file has unsaved edits, as the line verbs do. A deleted file is never read, so its
row is its only one. A subcommand run from a window under a row runs from that row, not
from the comment's line, which is none of the sidebar's.

### Dialogs ask in floats of changeset's own

```text
╭ Delete the review comment ──────────────╮
│                                         │
│  lua/changeset/git.lua:12-13            │
│  ▎ Why read the reflog rather than the  │
│  ▎ config?                              │
│                                         │
│                     Keep      Delete    │
│                                         │
╰─────────────────────────────────────────╯

╭ Submit 3 review comments ───────────────────────────────────────────────╮
│▌ 1  ● claude  idle     parser-fix  fix/parser  Fix the parser           │
│  2  ● codex   working  changeset   main        run the suite            │
│  3  ● claude  blocked  sandbox     trunk       answer its prompt first  │
╰ <CR> or 1-3 submit  q cancel ───────────────────────────────────────────╯
```

The question before a deletion and the choice of agent for `:Changeset review submit` are floats
`changeset.dialog` draws, not `vim.ui.select`: a picker such as mini.pick turns a question
into a fuzzy list under a prompt, which reads as a search rather than a decision. Neovim
0.12's experimental `ui2` gives plugins no dialog to build on, as it only redraws
`confirm()`, `input()` and messages, so the dialogs use plain float features and look the
same with it on or off. Their `zindex`, 150, is above other floats and the popup menu and
below the command line and `ui2`'s message windows, so a message raised while one is open
still shows.

Both are centred on the editor, sized to their content and modal, in `NormalFloat` with a
rounded border, as the kind menu and the review comment window are. The border does the
labelling: the title names the action in the words its button and the notification after
it use, as in "Delete the review comment", Delete, "deleted the review comment".

The question names what goes rather than asking yes or no, so the user recognises it before
it goes. Deleting a review comment quotes it: its place as the Comments row writes it, cut
from the front in a narrow editor since the file name matters most, then up to four lines
of its body behind the marks' `▎` in their green. Abandoning counts what goes. Two buttons
sit bottom right, safe first: Keep, then the verb in `DiagnosticError`'s colour. Each is a
padded pill cut from the editor's own background, where the theme keeps text and its error
colour legible; where the float shares that background, the float's is shaded toward its
text instead. The focused one is reversed and bold, the only bold in a dialog, in the
accent the sidebar's selection uses, or in the error colour for the verb. Focus starts on
Keep, so an Enter typed ahead keeps. Each label's first letter is underlined and presses
it, Keep's as `k` and the verb's only with Shift, `D` or `A`. The verb's letter without
Shift does nothing, silently. `dd` is how a Vim hand deletes a line, and on a Comments row
its second `d` arrives before the question draws: unshifted, it would delete the review
comment unseen, skipping the look the quote exists for.

The picker lines its rows up in columns, a row's last cell running free and cut at the
editor's edge. Each row leads with its number, which a digit presses, and a `●` in its
status's colour: idle and done in `DiagnosticOk`, working in `DiagnosticWarn`, blocked in
`DiagnosticError`, anything else in the meta colour. A row names the agent by its program,
such as `claude-code`. After its name and status it says where the agent works, its
directory's last component and its branch, so two agents in different worktrees of one
repository read apart, and it ends with its pane's label, which Claude Code sets to its
conversation's title, so two of its sessions read apart too; the label goes last, where a
long one runs free. The focused row wears the sidebar's selection tint, mixed over the
float's background rather than Normal's, since no colorscheme checked paints the two alike,
and a `▌` in the accent at its left edge, where a list is read from. An agent at a
prompt is listed dimmed, saying why, and can't be picked.

The cursor is hidden while a dialog has focus: the focus is drawn, and the cursor would only
cover it. It hides through a `'guicursor'` entry of its own, `n:ChangesetNoCursor`, apart
from the sidebar's `n-v` one, so neither removes the other's. Leaving the window any other
way cancels. Every close gives focus back to the window the dialog opened from before the
answer runs, so whatever the answer opens or focuses is not undone by the close.

Other plugins' marks stay off a dialog's text. mini.indentscope would rule a scope line
down its margins and mini.cursorword would underline the focused label under the hidden
cursor, so both are off in its buffer. It scrolls back to its first line whenever its
window scrolls: scrollEOF.nvim scrolls to leave room past a buffer's end, which would push
the quoted place out of a window sized to show every line, and does so even from a move in
the sidebar made just before the dialog opened, its scroll deferred until the dialog has
focus. It answers both ways scrollEOF reaches it. Its own cursor moving covers the tick
it opens in, since Neovim fires no `WinScrolled` for a float scrolled before its first
redraw. `WinScrolled` in any window covers later ticks, since Neovim names only the first
of several windows that scrolled at once. A dialog taller than the editor scrolls as its
focus moves, and is left to.

A dialog is modal, and three things hold it so:

- **Its window keeps its buffer**, through `winfixbuf`. The float takes its opener's
  jumplist, so a reflexive `<C-o>` would otherwise leave a file in it, still open, with the
  cursor hidden everywhere and the answer never coming. A buffer forced in anyway, as `:b!`
  can, cancels the dialog as leaving does.
- **One is open at a time.** A second, from a global key pressed inside the first or an
  agent list arriving late, is refused and answers as cancelled: it would take focus, and
  the first's leave would then cancel both. A dialog whose window is gone holds no claim,
  as one closed under `noautocmd` never runs its leave. A cancel that closes behind a
  newer dialog, as when one batch of keys closes one and opens another, leaves focus with
  the newer one.
- **A resized editor fits and centres it again**, with the sums it opened with. Its text
  keeps the wrap it opened with.

### Stats

Right-aligned virtual text, `+N` in `GitSignsAdd`, `-N` in `GitSignsDelete`. Numbers, not
a bar — a bar would be decoration competing with the rail, and the rail already won.

A symbol's `+N` counts only the changed lines falling inside its own range, so a hunk
running across two symbols gives each one its own share and the lines in the gap between
them to neither. A file's `+N` is git's count for the whole file and can therefore exceed
the sum of its symbols'. A file split across its path section, Tests and Docs shows its own
share on each copy, and the shares sum to git's count. Docs takes the lines of its
comment-only units, Tests its test lines less any Docs units inside them, and the path
copy the rest. Removed lines have no position in the new file to split on, so a hunk's
`-N` goes wholly to the first symbol it reaches.

A change to whitespace alone, a reindent or a blank line, counts nowhere: the diff runs with
`--ignore-all-space` and `--ignore-blank-lines`, and a file with nothing else changed is
left out. Such a sweep moves no logic, and listing it would bury the changes a review is
for. gitsigns' gutter keeps the user's own `diff_opts`.

### Header

```text
  jt/exc-1201-stacked-child…   #412  3/5
  4 files            2 commits  +142 -38

 󰴉  Implementation      2 files      +12 -3
 ▎ 󰛦 session.ts                       +12 -3
```

Two rows on one strip, the strip `TabLine`'s background: what a colorscheme paints its own
chrome with, so the header reads as the panel's frame.

The first row names the branch checked out, after mini.statusline's own branch glyph in
`Directory`'s colour: the panel is about that branch, and once the global statusline gives
way to the sidebar's own, nothing else on screen names it. What the tree is compared against
is the footer's to say. A branch name too long for the width loses its tail, never its head:
stacked branches are told apart by how their names start, which is why the cut is made here
rather than by the statusline's `%<`, which keeps the tail. The branch's open PR sits at the
right edge, one blank cell in, while the tree is measured against the branch that PR merges
into. Beside it, when gh-stack keeps a stack holding the branch, is its layer, `3/5` after the
octicon stack glyph, the PR glyph's sibling, dimmed as the PR is. The count runs from the
bottom and takes in merged layers, so it reads as `gh stack view` lists the stack. gh-stack is
asked once per switch to a branch, not on every move of HEAD, as its answer only changes when
the stack is restructured, which mostly comes with a switch.

The second row counts what the branch holds, the numbers lit and their nouns dimmed: files
on the left, commits at the right beside the line totals, which end in the column the
per-row stats end in, short of the state gutter, so the branch's numbers and each file's
read down one edge instead of two. While symbols are being read, `⋯ reading symbols 12/28`
takes the file count's place and the commits give it their room; Generated files count as
read from the start.

A split has one winbar row, so the second row is a virtual line above the tree's first, with
a blank one under it. Neovim treats lines above the first as filler and leaves them out of
view unless asked, so the sidebar scrolls them back in whenever it returns to its top; they
scroll away with the tree like any row would. Until the first diff is in the row is absent,
rather than claiming that nothing changed.

### Review comments in their files

```text
  7 󰍩 local function find(root)        ● cache this per root?
  8 󰍩 if not ok then                   ● say which ref failed
  9 ▎   return nil
 10 󰍩 end                              ● ok here ● and simplify
```

Each review comment on lines is marked in its file's buffer by three things; one on the
whole file is about no line, so it marks none, and hover leaves it out. Its line numbers, every
line of a range, turn `ChangesetReviewComment`: `DiagnosticOk`'s green, bold, a deliberate
divergence from § Visual system's vocabulary rule, since the config has no "all is well"
green and `GitSignsAdd`, the green it does use, already means added lines. The number
column is the one margin gitsigns leaves alone, so the numbers sit beside the `▎` without
competing for its cell, and lighting every number of a range shows how far the cursor can
be and still reach that review comment. With `'number'` and `'relativenumber'` both off
there is no such column, and a range shows only its first line's bubble and circle. At the
end of its first line sits `●`, the config's own current-item mark, in the same green,
followed by the body's first line in `ChangesetReviewCommentBody`, `Comment` and italic:
the § Three levels "not content" idiom, since the body is not the file's text. Two review
comments on one line show as two circles, each with its own body, in the order the store
lists them; their ranges' number colours merge. Their blocks stack in that order too.

The marks are drawn in every loaded buffer of a repository with review comments, sidebar
or not, once changeset is loaded: `plugin/changeset.lua` requires nothing, so a session
that never uses changeset marks nothing. They are redrawn after every write to the store
and as a file is read, and a redraw reads the store and the branch once for each repository it draws.
When Neovim regains focus, or gitsigns reports a change without a buffer, which it does
when HEAD moves and on every `:cd`, only the buffers whose repository has checked out
another branch since they were drawn are redrawn, since either can follow a branch switch:
a redraw lets go of a parked block, and focus comes back from every trip to the agent's
pane.

The marks are extmarks, so they follow edits as they are made, and writing the file stores
the lines the edits moved each review comment to: it stays on the code it was written
about, however the lines above it changed, by hand or by a formatter on save. The stored
lines are mapped through a diff, never read back off the marks. Neovim applies a replaced
block, as a formatter applies each hunk, a `:%!` filter or a whole-document LSP edit does,
as a delete and an insert, which collapses every mark inside the block onto one line, so
read back they would merge every review comment in a reformatted block. Instead a buffer's
lines are kept whenever its marks are drawn while it is unmodified, which is where the
stored lines sit, and the write diffs them against the lines written, with
`vim.text.diff`'s histogram algorithm, as conform diffs a formatter's output:

- A line outside every change moves by the lines added and removed above it.
- A line inside a rewritten block keeps its place in the block, as far as the new block
  reaches.
- A range maps its first and last lines apart. Its deleted last line goes to the line
  before the deletion, so the range never takes in a line it didn't cover.
- A review comment whose lines were all deleted goes to the line that followed them, or to
  the file's new last line when none did, so it is still drawn.

Review comments that a write still brings onto one range, as deleting a commented line
right above another does, merge into one, their bodies a blank line apart, a draft if any
was: the store holds one a range, which every verb that finds a review comment by its
lines relies on. A merge can't be split again, so it warns, naming the lines and saying
when the result is a draft, which submit holds back. A moved review comment stored before
branches were recorded is filed under the branch, as an edit files it. A draft moves as a
saved one does; a whole file's has no lines and stays. So do the review comments of the
branch's submitted batches, though no mark shows them, so that a restore puts them back on
their code: a buffer's lines are kept for them too. A redraw before the write, such as
one for another file's review comment, draws a modified buffer's marks where the same diff
puts them, not back on the stored lines. Writing the buffer to another file moves nothing,
its own file still holding the stored lines. An edit made outside Neovim moves nothing
either: the buffer reads the file in again, and its lines are kept anew. Until the write
the verbs that act by line refuse in the modified buffer, since the marks and the stored
lines disagree.

The third mark, a comment bubble `󰍩` in the same group, takes the sign column on the first
line, and it is the one that does compete for a cell. It is left at the default extmark
priority, 4096, far above gitsigns' 6 and a diagnostic's 10 and up, so it covers whatever
sign the line had: while a review comment is open, that is what the line is about. It goes
on the first line only. The lit numbers already show how far a range reaches, and a
statuscolumn that draws the bubble in its fold column would lose every fold marker down a
long range. A line gets one bubble however many review comments start on it, so the
bubbles never stack. Under `'signcolumn'` `auto` they never widen the column, but the first
bubble in a buffer with no other sign opens the column and shifts the text two cells.
`auto:2` and wider still widen by one where a bubble shares its line with another sign.
`yes` holds the text still.

A statuscolumn that draws the bubble elsewhere, such as in its fold column, can't leave it
out of `%s`, which draws every plugin's signs or none, so the bubble would show twice and
the second copy would hide the line's `▎`. `review_comment.sign = false` keeps it out of
the sign column. The mark stays, with `sign_hl_group` but no `sign_text`, which takes no
cell and draws nothing. `require("changeset").bubble()` answers from that mark, so it
answers whatever the option is, and from the buffer's marks alone, since a statuscolumn
asks on every screen row of every redraw. The bubbles live in a namespace of their own,
`changeset.review_comment_signs`, so it finds a line's with one lookup. `README.md` states
the function as the contract rather than the namespace's fields, which leaves how a mark
carries its bubble free to change.

A draft's marks keep their places and change shape: the bubble becomes `󰍪`, nerd-font
Material `message-text-outline`, and the circle `◌`, both in `ChangesetReviewCommentDraft`,
which also lights its line numbers. Shape carries the difference, so it survives a
colour-blind eye and a monochrome theme; the colour backs it up. The group is the saved
green mixed halfway toward `Comment`'s colour and not bold: the same note, faded because
it is not committed to yet. It means neither added, removed nor error, which the diff and
diagnostic colours already hold. Hover heads a draft `Draft review comment`, and the
quickfix list prefixes its text with `[draft] `. Like the saved green, `󰍪`, `◌` and the
faded green are a deliberate divergence from § Visual system's vocabulary rule: none is in
use in the config, which has no notion of a note not yet committed to, and borrowing a glyph
it uses for something else would say the wrong thing. When a draft and a saved review
comment start on one line, the line's one bubble is the draft's, whatever the store's
order, since unfinished work is what should stand out; `bubble()` answers the same.

No icon plugin has a category to ask for a comment, so, like the header's branch glyph,
the bubble is borrowed rather than looked up: `󰍩` is nerd-font Material `message-text`, the
glyph the config's which-key spec gives its messages entry. Without a nerd font it draws
as a missing-glyph box, as the header's glyphs do.

### Review comments belong to the branch they were written on

Each review comment records the branch it was written on, and every reader sees only the
branch checked out's: the marks, blocks and hover, the Comments section, the walk, the
quickfix list, yank, submit and abandon. `gh pr checkout` in a shared checkout would
otherwise show one PR's review comments on another's code, on files it doesn't have, and
submit them to the wrong agent. Switching back shows them again. One stored before branches
were recorded has none and shows on every branch, until an edit files it under the branch
it is edited on; abandon deletes those with the branch's own.

The branch is read from git's own files, `HEAD` in the git directory a worktree's `.git`
file points to, not by running git: every redraw reads the store, and hover on every
request. The tree knows the branch only for its own repository and only once a debounced
refresh has noticed the switch, and gitsigns' head only in buffers it attached.

A detached HEAD in a stopped rebase sees the branch the rebase rewrites, which git names in
`rebase-merge` or `rebase-apply`: a rebase stopped on a conflict is still that branch under
review, as § What it remembers treats it. Any other detached HEAD, a bisect or a tag
checked out, files its review comments under its commit. They stay with the code they were
written against, show on no branch, and come back when that commit is checked out again.

A reftable repository's `HEAD` file always reads `ref: refs/heads/.invalid`, the real HEAD
living in the reftable, which only git reads. So it has no branch: its review comments are
filed under none and show on every branch, as they did before branches were recorded.

### A review comment can show as a block

```text
  3 󰍩 local x = compute()
     ╭ Review comment · line 3 ─╮
     │ cache this per root?     │
     ╰──────────────────────────╯
  4    return x

  3 󰍩 local x = compute()
     ╭ Review comment · line 3 ─╮    parked: border green, title a reversed
     │ cache this per root?     │    green pill, the keys in the bottom border
     ╰ <CR> edit · d delete ────╯
```

`:Changeset comment toggle` swaps every review comment's circle and first line for a
block: its whole text in a box drawn as virtual lines under its last line, a range's under
the range's last. It reads as the review comment window collapsed, so it wears that
window's clothes: a rounded border in `FloatBorder`, the title in `FloatTitle`'s colour,
the text on `NormalFloat` with a cell of padding either side. Virtual lines sit on
`Normal`, so the title takes `NormalFloat`'s background itself, or it would show as a hole
in the border. It is as tall as its text and as wide as the longer of its text and its
title, wrapped at word boundaries within the window's measure, 72 columns at most. The
bubble and the lit numbers stay, since the sign is where the eye finds a comment. A
draft's block is titled as hover titles it, "Draft review comment · line 3", and its
dashed border, `┄` and `┆`, and title take the draft marks' colour, so it matches the
draft's bubble, circle and numbers; parked, it looks like any other parked block. While
the review comment window is open on a line, that line's blocks hide, so the window's
room sits directly under the line, and come back as it closes. One switch covers every buffer, now and as files
are read later, because a review is read whole or not at all; `review_comment.blocks`
picks the state a session starts in, read until the first toggle.

Blocks under one line stack top to bottom in the order the store lists them, drawn as one
extmark, so drawing order and stepping order are the same list. Being virtual lines, a
parked block looks parked in every window showing its buffer, though only one window's
cursor is on it.

Virtual lines belong to a buffer, not a window, so a buffer in several windows takes the
measure of the narrowest, recomputed when one of its windows resizes or it enters one. A
wider window shows the block narrower than it could; the narrow one never shows it cut.
Where even the title doesn't fit, the title is cut with `…`, never the box.

A one-line move parks the cursor on a block, as if it were a line between its comment's
last line and the next. The parked block's border turns the green of the comment marks,
which no theme's float border uses, and its title a reversed green pill, so it reads as
selected even on a theme whose floats have no background to tint. Its bottom border lists
`<CR> edit · d delete`. `<CR>` and `c` open it to edit, `d` asks to delete it, `<Esc>` or
any other key lets go. In a modified buffer `<CR>`, `c` and `d` refuse, as the line verbs
do. The cursor is hidden through the dialogs' own `'guicursor'` entry and the window's
local `'cursorline'` dropped, since the block is what the cursor is on and the line it
waits on would otherwise read as focused. Each block of a stack is a stop.

A click parks on the block clicked, leaving the cursor where Neovim puts a click on virtual
lines, on the line under them. A double-click opens it to edit as `<CR>` does, the way a
double-click opens a sidebar row. Where the click landed is read before Neovim moves the
cursor for it, which under `'scrolloff'` can scroll the block out from under the pointer.

### Hover answers with the review comments on a line

```markdown
**Review comment · lines 8-10**

cache this per root?

---

**Review comment · line 9**

and say which ref failed
```

Hover is answered by an in-process language server whose client is named `changeset`, not
by wrapping `vim.lsp.buf.hover()` or mapping `K`. Users bind hover to `K`, to helpers built
on `vim.lsp.buf_request_all`, or to a plugin, and every one of them asks LSP, so a client is
the one place all of them hear from. It also answers on a line, or in a file, that no other
server has hover for. Where its answer lands among other servers' is the hover UI's
business: stock hover stacks each server's answer under a `# <name>` header. The name is
what `README.md` gives a hover UI to sort on, so it is part of the contract.

The answer is every review comment whose lines take in the cursor's line, in the order the
marks draw them, each a bold heading in the review comment window's
title vocabulary and the body as written, with `---` between them, the separator stock hover
puts between servers. A line with none gets `nil`. It is read from the store at request time, so it
follows the marks without re-attaching, and in a modified buffer answers on the lines the
same diff draws them on.

A buffer is attached whenever a redraw marks it, and detached by the redraw that leaves it
unmarked: its last review comment going, or the review abandoned. So only a file with something to say has the client, for as
long as its bubble shows: a file buffer only, never a `buftype` one, and one client per
repository root. Neovim keeps a client with no buffer running, still listed by
`:checkhealth vim.lsp`, so the detach that leaves none stops it, and the next mark starts a
fresh one. The server answers each request at once, reports it no longer pending so the
client does not list it as pending forever, and answers an unknown method with
`MethodNotFound`. It reports its exit on `exit` and on a forced stop alike, since a client
only cleans up once told, and an in-process server has no process to die.

Attaching is visible to the rest of Neovim:

- `LspAttach` fires on those buffers, and `LspDetach` as their marks go, so a user's
  handlers run there: keymaps one sets unconditionally, such as `gd`, reach a markdown file
  no other server attaches to, until its `LspDetach` handler takes them back.
- `:checkhealth vim.lsp` lists `changeset` with its command as a function while a buffer
  is attached, and statusline LSP components list it on those buffers.
- It advertises only `hoverProvider` and no `textDocumentSync`, so nothing sends it
  `didOpen` or `didChange`, and formatting, diagnostics, code actions, completion,
  symbols, inlay hints and semantic tokens pass it over. The symbol walk's wait for a server
  ends only on a client that lists symbols, so `changeset` attaching first, as it does when
  a review comment is written mid-wait, never marks a file as having no server.
- In a file no other server attaches to, Neovim maps `K` to `vim.lsp.buf.hover()` unless
  `'keywordprg'` or a `K` mapping is set, so while it is attached `K` on a line with
  nothing says `No information available` instead of running `'keywordprg'`, and `grr`
  reports that no server supports references where it was silent. Format, code actions and
  definition say what they say with no client. Detaching gives both back. Neovim 0.12 never
  unmaps its own `K`, on a detach or an exit, so the detach unmaps it once no server left on
  the buffer has hover; with no client left, `grr` is silent again.

### Submitting hands the review to an agent

`:Changeset review submit` turns the review into text and pastes it into an AI agent's prompt in
another pane of the same Rex tab, through `changeset.agent`. An agent is a pane whose
foreground program reports its status to Rex, as Claude Code does; once that program exits
the pane is no agent, though Rex keeps its last status. Each review comment
becomes a block: its backticked `path:Lfirst-Llast`, `path:Lline` for one line or the bare
path for a whole file, then `Feedback:` and its body. The path is absolute, because the
agent's pane can run in another directory or worktree than the repository's. The block
quotes no lines: the agent opens the path and range itself, so the paste stays short.
Blocks go in the Comments section's order, a blank line apart, a whole file's ahead of the
blocks on its lines. `review.header` and `review.footer` frame the paste with what every
review repeats, such as a skill to invoke or standing instructions; what this review alone
needs is still typed after the paste. A blank one leaves no blank line behind.

The paste is left unsent and the agent's pane focused. The review is the start of a
conversation, not all of it: the user adds what the comments don't say, such as what to
fix first, and presses Enter. With one agent in the tab it goes there; with several,
the agent picker of § Dialogs asks, so the user never routes a review to an agent they can't
see. Its title counts what goes, "Submit 3 review comments".

The picker ranks its rows so the likely target is the one focused, since a reflexive `<CR>`
takes it, and Rex's own order can put an agent working in another repository first. The
agent this branch's review last went to in this Neovim leads while its pane still works in
the directory it did then, since a pane outlives its agent. Then come agents working in the
repository, inside one of its worktrees, then the rest. A branch name is no evidence:
`main` and `trunk` repeat across repositories. Within each group ready agents lead and
blocked ones trail. Focus starts on the first that can be picked only in the first two
groups; otherwise no row is focused and `<CR>` does nothing until a move or a digit, so a
reflexive `<CR>` never pastes into another repository's agent. `doc/agents/rex.md` has
the fields and the git call behind it.

The review comments are taken out of the review once the paste lands, because the agent now
holds them and a later submit would paste them twice. Only the ones pasted go: one written,
or edited, while the picker was open stays for the next review. A refusal keeps them all. An
agent at a prompt, such as a permission prompt, refuses, since the prompt would drop the
paste without a word, and a review that vanished into a prompt would read as delivered. The picker lists one
but won't pick it, and delivery checks again, since a pick can be minutes old. A cancelled
pick says nothing.

Taking the comments out is also what lets a review run in rounds over a branch's life:
comment, submit, let the agent work, comment again, submit again, each submit sending only
what was saved since the last.

A paste can still be lost after it lands: one `<C-c>` in Claude Code clears the prompt. So
the store keeps each batch it took, with when it went and to which agent, per repository and
branch as the comments themselves are, and `:Changeset review restore` brings one back as
saved review comments. A branch keeps its last 10 batches, newest first: every redraw and
hover reads the store, so it can't grow with every submit, and a round further back than
that is history, not a lost paste. With one batch restore brings it back at once, as submit
pastes straight into a lone agent; with several the chooser of § Dialogs asks, each row
naming when the batch went, the agent, its count and its first review comment, newest
focused. The pick names the batch by its contents, not its row: a submit landing while the
chooser is open, which with one agent can be this Neovim's own, would shift every row, and
a batch restored elsewhere meanwhile is reported gone rather than restored as nothing. Abandon leaves the batches, since its question counts only the comments still
listed and can't promise them away. Restoring brings a batch back and forgets it, except any
review comment whose range holds one written since: the store keeps one a range and the
newer one is what the user means now, so that one stays in its batch, and the notice says
so, for a restore once the newer one is gone. A write moves a batch's review comments as it
moves the listed ones (§ Review comments in their files), merging
any it brings onto one range without a warning, since nothing shows them. The submit's notice keeps the picker's word and names the command, where a user who
just lost a paste looks: "submitted 3 review comments to sb-alpha; :Changeset review restore
brings them back".

### The Comments section lists what you wrote

```text
 󰍩  Comments                     3 comments
 ● 󰢱 reviewing.lua:42  say which ref failed
 ● 󰂺 README.md:12              fix the typo
 ● 󰢱 view.lua:7-9               cache this?

 󰴉  Implementation      2 files      +12 -3
```

The marks in the files show a review comment where you read, but finding the ones you
wrote means visiting every file. So the sidebar lists them in a section of their own, first,
above Implementation: they are what you come back to. It is a section of another kind. It
classifies no file, so its rows are not file rows, and it holds every review comment of the
tree's repository on the branch checked out, one row each, by path, then first line, then
last line. The walk, the quickfix list and the pasted review share that order, from one
comparator, so overlapping ranges come out alike everywhere.

Its header follows § Sections: an icon, the label, and a count of its rows in the meta
colour, taken before any filter, adding the drafts among them when there are any:
`3 comments · 1 draft`. The icon is the marks' bubble, `󰍩`, borrowed as they
borrow it and drawn in `ChangesetReviewComment`. It carries no `+N -N`: a review comment
changes no line, so a stat there would mean nothing. The count takes the stat's place at
the right edge instead, so the column doesn't sit empty.

A row speaks the marks' language. Their circle, `●` in `ChangesetReviewComment`, or a
draft's `◌` in `ChangesetReviewCommentDraft`, stands in the rail's column. The file's icon follows, then its name and the line or range. The
directory is left out, as the preview band and `y` both carry the whole path. The body's
first line comes last, at the right edge as the count above it is, in
`ChangesetReviewCommentBody` like the marks' body, clipped to fit.

The section is read from the store each time the sidebar draws, so it needs no PR and no
wait, and is left out while it lists nothing. It follows every write to the store by
redrawing alone; the diff is never read again for it. A redraw keeps what each row was last
drawn from, so moving the cursor reads nothing from disk. A row's id is its path and range,
so a restored session lands on it as soon as the diff is in.

Being no file, its rows stay out of what counts files. The footer names no file on one,
"you are here" never lands on one, `H` and `L` leave its rows and its fold alone, and the
picker lists none: the picker lists changes, and a review comment is not one. They are rows
for everything else. `h` and `l` fold the section, remembered like any other, `]]` and `[[`
stop on its header, a filter matches a row by its path, moving onto one previews its line,
`y` copies its `path:line`, or `path:first-last` for a range, and opening one marks it as the pick.

A row is for finding what you wrote, so its keys act on that. `<CR>` and the split and tab
keys jump to its line, then open it editable in the review comment window, its title and
keys' descriptions saying edit and update. `d` asks first, in the question of § Dialogs that
`:Changeset review abandon` uses too, then deletes it.

A whole file's review comment has no line, so its row names the file alone and sorts ahead
of the file's lines, where line 0 would. Its keys open it under the row itself, as
`:Changeset comment new` on the file's row does, without opening the file: `<S-CR>` too
keeps the sidebar open, since closing it would take the window's room with it. The steps
of § `<C-g>nn` pass over the row, as they pass over a deleted file's, and so do
`:Changeset comment next`, `prev` and `last`: a jump lands on a line, and this comment is
on none. A row whose file is gone previews a notice that the file was deleted rather than
leaving the last preview standing.

### Footer

```text
 Changeset   comparing to origin/trunk  file 3 of 12  󰈲 sess      <CR> open  f filter  F kinds  ? all keys
```

The sidebar's own `statusline`. With `laststatus=3` a window's own statusline is drawn
only while that window has focus, so it takes the global bar's place exactly when the
sidebar's keys are worth naming, and hands it back the moment you leave. The badge is the
header glyph's `Directory` colour, reversed, standing where the mode badge would.
Right after it, `comparing to` and the ref the tree is compared against, the one question
the rows themselves cannot answer; the header names the branch, so the footer leaves it out.
It sits left of `%<`, so a bar too narrow gives up the keys before it. With focus elsewhere
the bar is the global one, and nothing names the ref: it matters while you read the tree. The
position counts the files on screen — a folded section's files are not — and names no file
while the cursor is on a section header or a comment row. A file shown in more than one section counts
once, at its first row. The filter in force is named, since once its prompt closes the lit
matches are the only other trace of it. Only four actions are offered, each under the key
`keymaps` gives it and left out when set to `false` — `?` lists the rest.

The sidebar turns off `scrollEOF.nvim`, which would otherwise scroll the tree past its end
on opening and push its first row off the top.

### A borrowed window says so

A preview swaps a real window's buffer out from under you, so that window wears a band
across its top for as long as the sidebar holds it:

```text
 Preview  󰛦 session.ts                     SessionStore › refresh › deadline
```

Four runs answering the three questions a borrowed window raises, in the order they are
asked: what is this, what am I looking at, where does `<CR>` put me — the icon and the path
answer the middle one together, under the same glyph the tree files it by. The right edge
carries the destination rather than the file, because the file is on the left and the row
under the cursor is not: a chain is shown the way the tree shows it, joined by ` › `. A
row that names no destination — a file, an orphan hunk — reads `<CR> to open` instead —
or whatever `keymaps.jump` is, and nothing when it is `false`. A deleted file's row reads
`deleted on this branch` there, since `<CR>` opens nothing on it. `%<` sits before the path,
so a window too narrow for all three gives up the part the sidebar is already showing. The
badge is `reverse`d
rather than given a looked-up background, so it pairs the theme's warning colour with
whatever the window is actually drawn on and survives a theme that leaves `Normal`
transparent. The band behind it is `CursorLine`'s background — the faintest tint every
colorscheme gives a window to say "this is the thing you are on", quiet enough to sit over
a file rather than in front of it — and it runs the full width, which is why a band rather
than a border: a split cannot have one, and the sidebar already speaks winbar. The icon
gets a group of its own recoloured onto that background, because an icon plugin's group
carries a foreground only and the glyph would otherwise punch the window's own background
through the band.

The band goes the moment the window stops previewing — `q` puts it back with the buffer,
and a commit clears it — `<CR>`, or simply entering the window — because a file you chose
is not on loan. The window the cursor is in never wears it at all: a `]g` pressed there
previews without a band, and one that came along with a buffer or a split comes off the
moment that window takes focus or a buffer.

`J` and `K` scroll the borrowed window from the sidebar, `preview.scroll` lines at a time as
`<C-e>` and `<C-y>` do, because entering it to read past its edge would take the file.

A row that stands for a span marks the span in the window too. A symbol's body, or a
single hunk outside every symbol, is drawn as a bar down the sign column from its first
line to its last, the first line wearing the row's own icon. The band says which file and
row are on loan; the bar says how far the row reaches, which the band cannot. The
unified diff's tint takes a changed line's background, so the cursor line gives no sign
of where a symbol ends, and the bar is what can. The sign column is the one cell beside
the numbers that the text does not compete for, and the accent is the selection's
`Statement` rather than a change colour, so the bar cannot read as one more added or
removed line. Only spans get a bar: a file has no extent to show, a group is scattered,
and a comment's own marks already light its lines.

The bar sits above gitsigns' signs and the covers the unified diff lays over them, so
the change bars do not hide it. It sits below a review comment's bubble, which says more
about the line than where the preview is, and below diagnostics by default, for the same
reason. Its priority is gitsigns' `sign_priority` plus two, so it stays above the covers
at any setting, and stays below every diagnostic sign only while that is 7 or less.
On a tinted line the bar keeps the tint behind it, as the band's glyph keeps the band's
background.

### `<C-g>nn` opens where `]g` previews

`]g` / `[g` and `<C-g>nn` / `<C-g>np` step over the same rows, in the sidebar's order,
which isn't always line order: a file's "Other changes" sort after its symbols. They
answer different questions. `]g` asks "what's next?" and only previews, so the window
wears a band and `q` takes it back. `<C-g>nn` means "take me there". It opens the row as `<CR>` does, adding a jumplist entry, so walking a branch
feels like moving through your own window rather than through a preview. It keeps focus
where you pressed it. It skips a Comments row's review comment window, because a float on
every step would break the walk. It stops at the ends rather than wrapping, so a run of
`.` can't loop.

Every press has to move you, or it reads as a dropped key. So `<C-g>nn` counts places, not
rows: it steps on past any row that would open the path and line the target window
already stands on. A file's row, its group row and the group's first change often all do.
A press made before the tree is ready isn't dropped either. It waits, and presses made
meanwhile add up. It is taken on the `diff` or `symbols` event that redraws the sidebar,
once the file you are in is decided. Before that, the file's rows are placeholders, and a
step among them can go backwards. It is dropped when the sidebar closes, when the diff
fails, or when you are no longer in the window and buffer you pressed it in, so it never
pulls you back from where you went. `]g` opens a closed sidebar and waits the same way, so
its first press previews a row rather than a placeholder.

From a line between rows, a step on starts just before the file's first row below the
line, and a step back just after its last row above it. Starting from the last row at or
above the line would skip symbols: a file's Other changes follow its symbols, so that row
can be an orphan hunk sorting after every symbol below you. Starting from the nearest
would tie the file's row with the symbol its first change is in. This way the first press
always moves you the way you pressed.

`<C-g>ns` and `<C-g>nf` are the same walk with fewer places: a changed symbol, or a file.
They answer "the next function I touched" and "the next file", which folding the sidebar
for an overview mustn't hide, so they walk the tree as if every fold were open, and unfold
only the rows over the place they reach. A symbol listed only because a change sits inside
it, a class around a changed method, is not a place: it changed nothing, and the method
follows it.

A step from the sidebar hands focus back to it. That return skips two things once: the
landing on your row, which would undo the step, and the preview of the row just opened,
which would put a band over the opened line. A one-shot skip of each, rather than
`'eventignore'`, lets the file window's leave events and other plugins' handlers fire as
usual.

The walking keys, every `<C-g>n` key with `]g`, `[g`, `<C-g>cn` and `<C-g>cp`, are dot-repeatable
because they are exactly the motion you press
again and again. `.` after them repeats the step and not your last edit, which only works
because they leave nothing for `.` to repeat otherwise. The operator is `g@l` after an
`<Esc>`. The `<Esc>` drops the typed count, and the count goes into the `'operatorfunc'`
lambda instead. That is a choice: `.` repeats the first count, and a count given to `.`
itself is lost.

No prefix of the default keys is a key of its own, so which-key waits on `<C-g>c`, `<C-g>n`
and `<C-g>b` for the next key, as on any group, rather than running something once
`'timeoutlen'` passes. Without which-key, a prefix left alone that long falls through to
Neovim's own `<C-g>`.

### Empty and failed states direct, never apologise

| Situation | Text |
| --- | --- |
| On the default branch, with nothing unpushed | `trunk matches origin/trunk. Nothing changed yet.` |
| On a default branch with no remote | `On trunk — nothing to compare. Switch to a branch to see its changes.` |
| Branch with no diff | `<branch> matches origin/trunk. Nothing changed yet.` |
| Symbols still resolving | `⋯ reading symbols` under the file row |
| No LSP for a file | nothing special — the file renders with its orphan-hunk group |
| A filter matching no row | no lines; the footer names the filter, and the branch did change |

The two sentences wrap at the sidebar's edge, which no row does: a row is trimmed to fit.

What an empty subtree means is carried by the row, not inferred from it. A file row
carries its read status — `reading`, `done`, or `skipped` for a deleted or Generated file
— and only a `reading` row gets the placeholder. That keeps three cases apart which all
render childless: still waiting, a skipped file, and a file with genuinely nothing to show
inside it — a 100% rename, a binary change.

## What a branch is compared against

A branch's changes are what it added to the branch it was created from, so that branch,
its parent, is the base. A stacked branch then shows only its own changes from the first
build, before gh answers and whether or not a PR exists. A PR's target is known only once
gh answers, and a branch without a PR has none, so without the parent every stacked
branch would be measured against `origin/HEAD`, the default branch.

git keeps no parent in config: a branch's upstream is its own remote counterpart, and
worktrunk records none. The one record is the creation entry of the branch's reflog,
`branch: Created from <source>`, which names the source as the command was given it.
`Git.parent` resolves that source and drops its remote, so `origin/parent` and
`refs/remotes/origin/parent` both name `parent`.

`git switch -c feature` and `git checkout -b feature` record only `HEAD`. Resolving it
would name the branch checked out now, so the parent is read instead from the checkout
they made, `checkout: moving from parent to feature`, the oldest such entry in the
worktree's HEAD reflog. That entry then passes the same rules as a recorded source.

Any other source names no parent and the base stays as it was, the PR's target else the
default branch:

- A commit, and a detached `HEAD`, whose checkout entry names a commit.
- Another worktree's `HEAD`, as `git worktree add -b feature <path>` records. The new
  worktree's HEAD reflog holds no checkout to `feature`.
- The branch's own remote counterpart, which `git switch feature`, `gh pr checkout` and
  checking out a remote branch in a new worktree write. Taken as the parent, it would
  diff someone else's PR against itself.
- The default branch, so a branch cut from it still moves to its PR's target when that
  is another branch.
- A parent since deleted, and reflogs whose entries for the branch's creation have
  expired or are missing.

The parent is measured by `Git.merge_base`'s rules, origin's ref preferred when both it
and the local branch hold the fork point, so a parent that was never pushed works too.

A parent is stale once the default branch's fork point descends from the parent's, and
the default branch's rule applies instead. That is a branch rebased onto the default branch
past its parent, as after the parent was squash-merged and kept: measured from the parent,
the default branch's newer commits would count as the branch's own. A normal stack keeps
its parent, since there the parent's fork point descends from the default branch's. So
does a parent whose fork point is the default branch's, as before it has commits of its
own.

The PR stays on the tree only while its target is the parent, or while HEAD forks from
its target at the parent's fork point, as it does once the parent is merged into the
target with a merge commit, or while the parent has no commits of its own. The header
names the PR as the diff the sidebar shows, and the two match only when both are measured
from the same commit. A branch whose PR targets a branch forking elsewhere keeps its
parent and loses the PR's number. Retargeting the PR, or deleting a parent that has
merged, brings it back.

A parent guessed from the refs, such as the branch whose tip is nearest, isn't tried. It
costs a merge-base per branch on every build, and any branch sharing that history can
claim it.

The default branch has no parent and is its own default, and its merge base with itself is
HEAD, which would show only uncommitted work. So it is measured against its own remote
alone: what reading `main` before a push needs is what hasn't been pushed. Without a remote
there is nothing else to measure against, and the base is HEAD.

A base set by hand with `:Changeset base` comes before every rule above. Each rule is a
guess with a case it gets wrong, such as an expired reflog, a PR gh can't see, or a release
to compare against a tag, and without the override the user has no way out. It is kept per
repository and branch under `stdpath("state")`, since it is a choice nothing can derive again,
and `measure` reads it, so the tree and the gutter take it from where they take the guess
and can't disagree. A ref that stops sharing history with HEAD, as a deleted branch does, is
skipped rather than forgotten, so fetching it back brings it back. A tree is kept only while
both its fork point and its ref match the point measured, since a ref set by hand can fork
where the guess does and the footer must name the one chosen.

The base pickers, a branch's, a tag's and a commit's, preview the consequence rather than
the ref. `git log` or `git show` of the ref under the cursor, as a git picker usually shows,
answers what the ref is; the question being asked is what the sidebar would hold against it.
So the preview opens with the sidebar's own header strip and its totals row in the same
groups, the first row naming the ref under the cursor where the sidebar names the branch,
then the commits that would count, then the files with their stats: picking a base should
read as turning the sidebar to it. The ref row is drawn at once and
the rest once `diff.collect`, the sidebar's own diff, lands, so the numbers are the ones the
sidebar would show. Commits stop at five with a count of the rest, since the files are the
sidebar's content and a base far back would push them out of view. The list leads each item
with its kind's glyph from the header's family, dims a remote or a hash as the preview's ref
row dims `origin/`, and drops a date that would cover the name. Branches and tags are read before
the picker opens, so one with nothing to offer says so instead of opening empty; commits
stream in as git prints them, since they are HEAD's whole history.

The gutter follows the base as it moves, not only as the branch changes. gitsigns publishes
`GitSignsUpdate` only when a buffer's signs or branch change, and a pull or rebase that
leaves every open file's signs alone publishes none, so HEAD's moves are heard from
gitsigns' gitdir watcher instead. That watcher doesn't see `refs/remotes`, so a push or
fetch, which moves the remote branch `main` is measured against, is caught when Neovim
regains focus. Those re-measures run git only: asking gh as well would ask GitHub about a
branch with no PR, `main` among them, on every commit and every focus regain. gh is asked
for a branch switched to, a sidebar build, and again as HEAD moves once it has named a PR.
Every fork point measured without blocking reaches both the gutter and the tree, which takes
it as its own re-measure would, so the two measure once between them where they can and
never disagree after a push. A measure is taken again when HEAD moves while it runs, so none
answers for a HEAD left behind, nor lands after a newer one with an older fork point; but
three times at most, so a measure doesn't spawn git for as long as another process keeps
moving HEAD, and HEAD's next move measures again through the watcher. While
gh is still being asked, its answer carries the newest measure rather than the one it was
asked with.
A switch of repository or branch holds every gutter move until its measure lands, since
until then the base in hand is the one of the branch left behind. A switch replaced by
another repository's before its measure lands still moves its own repository's buffers
onto that measure's base.

A buffer moves onto a new base only once gitsigns holds its text. gitsigns stores a read's
text even after a move has replaced its base, so a buffer moved mid-read would name the base
and diff the index. The price falls on buffers gitsigns holds no text for: a file loaded but
never shown, and every hidden file after a commit or checkout drops its text. Such a buffer
moves when it is next shown, after one draw against its old base. Moving a buffer gitsigns
has deferred would spare that draw, but gitsigns keeps nothing that tells a deferred buffer
from one whose read is about to start, and one entered during the move could read the old
base and keep that text. The price goes once gitsigns checks a read was not invalidated
before storing it.

## Every file shows its diff inline

While the sidebar is open, every file the tree lists shows gitsigns' unified diff, the view
`:Gitsigns diffthis unified=true` draws: the base's removed lines as virtual lines above
what replaced them, the added lines lit. The sidebar maps where the branch changed, and
this keeps those changes in sight in the file being worked on. A file the tree doesn't list
has no change of the branch's to show, so it is left as gitsigns left it, and a view on a
file the tree stops listing, as after a branch switch, closes once the tree's diff is read.
Not before: a tree built anew lists no file until then. The view compares
against gitsigns' own base, the sidebar's fork point, so the gutter and the inline lines
always agree. The tree's first diff arrives a moment after the sidebar opens, and the views
open as it does.

gitsigns keeps one view per window and drops it when the buffer leaves the window, so
changeset opens one wherever a file comes to be shown: a window taking a buffer, a buffer or
window entered, which covers a split of a window already showing it, and a preview, whose
buffer swap fires no autocommand and so opens its own. Nor does that swap close the view
on the file it swaps out, so changeset closes it then, or gitsigns would hand it back
uncovered when the file returns. A file gitsigns has not read yet
gets its view on its `GitSignsUpdate`, once the base text is in. The same event, and
entering the window, reopen a view whose base gitsigns has since replaced, as the
watcher's own move of the base does. A move that leaves the counts alone
publishes nothing, so its view follows on the next entry.

The tree counts an untracked file as added, but gitsigns leaves one alone unless its
`attach_to_untracked` is set, and a file gitsigns hasn't attached gets no view. So turning
the view on sets that option, and attaches the buffers gitsigns already passed over: those
it gave a status, which it does once it finds a buffer's repository, but no cache. Turning
the view off puts the option back. A file new since the base, untracked or not, has empty
base text, which gitsigns writes into the base's buffer as one blank line with its newline
still on; the view would read that back as a blank line and draw the file's first blank
line unchanged. So the view's base buffer drops 'endofline' when the base text is empty.

It doesn't run `diffthis`. That takes the current window only once it has made the buffer
holding the base, which can wait on git, and from a preview or a `GitSignsUpdate` the
current window by then is the sidebar or another file. changeset makes that buffer and
shows the view in the window it meant, with the two gitsigns functions `diffthis` is built
from, reaching into gitsigns' internals as the gutter's base does. Without gitsigns, or with
one too old to have unified views, nothing happens. Skipping `diffthis` also gives a
conflicted file a view in its own window, instead of the three-way split `diffthis` opens
for one.

A view counts as closed by the user when it is gone as focus leaves its buffer or
window with that buffer still in it: before gitsigns' `BufWinLeave` drops a view on a
buffer leaving its window. A reload (`:e!`) takes the view with the buffer's unload, so an
unload forgets the views still standing on it, or on its base, and they reopen on the
reloaded file. A closed view is gone by the time its base unloads, so that unload doesn't
excuse it. `GitSignsUpdate` can't tell: a buffer being deleted loses its view, then
publishes a last update mid-unload, with its status already cleared and no buffer allowed
to change. So a vanished view is never reopened from there, and a buffer without a status
never gets one.

The view reads as GitHub's diff does: a tinted background behind each added and deleted
line, a stronger one behind the words that changed, and the text in its own syntax colours.
gitsigns draws the view with its preview groups, which many themes give a flat foreground,
catppuccin's transparent mode among them, painting every token on a line one red or green.
Each window changeset opens a view in maps those groups to changeset's background-only
tints through 'winhighlight', beside the window's own entries, so gitsigns' groups keep the
theme's colours everywhere else. The mapping stays with the window after its view closes,
where it only touches gitsigns' inline hunk previews.

gitsigns' signs say again what the view already draws, so a blank sign covers each one,
one priority above gitsigns' and so, by default, under diagnostics'. On an added line it carries the line's tint as both sign and number
highlight, which a 'statuscolumn' takes for its own background, so the tint runs through
the gutter as it does under gitsigns' deleted lines. A fold column takes no highlight from
a mark and stays as it was.

The blank signs follow gitsigns' sign marks, not its hunks. gitsigns signs a file the
moment it has read the base, a beat before the view has diffed it, and after an edit it
signs each line its last hunks name as the line comes into sight, before it diffs again.
Neither comes with an event, but both redraw the window, so on every redraw of a window
whose view is changeset's, open or still to come, a decoration provider covers each of
gitsigns' signs in sight. gitsigns' own provider places those first: providers run in the
order their namespaces were made, and gitsigns' is made as changeset loads it. The marks
live in a namespace of the window's own, since another window can show the file without a
view, and go with the view, whether the user closes it or it was never changeset's.

How a hunk's lines pair up is gitsigns' `diff_opts`, left to the user. Neovim's default
'diffopt', which gitsigns follows, carries `linematch:40`, which interleaves a hunk's
removed and added lines by similarity rather than listing the removed above the added as
GitHub does. Changing it for the view alone would mean changing it for gitsigns' signs and
hunks too.

Review comments draw their virtual lines at column 0, which Neovim draws ahead of gitsigns'
deleted lines under the same line. So the review comment window's room and a line's blocks
stay directly under their line, the deleted lines after them. A parked block's rows are
counted from the head of the filler above the next line rather than its end, since the
deleted lines over the next line sit between the stack and that line.

### The diff follows the sidebar

Opening the sidebar is an implicit request to read the branch, so it turns the diff on
rather than an option doing so; a session that never opens it is left as gitsigns left it.
Closing it ends the request but not always the reading: the user may close it to work in
the files they just opened. So a close only lowers the diff's reach, to `unified_diff.keep`:
no file by default, the entered files, or all of them. It never raises it. A diff turned off
with `:Changeset diff` while the sidebar was open stays off as it closes, since bringing
back views the user just turned off would undo their last word.

An entered file is one the user went to, not one they looked at: a row opened, a preview
moved into, a step, the picker, or a file reached any other way while the sidebar is open.
Previews as the sidebar's cursor moves, and `]g`, are browsing; counting them would keep a
diff on every file the cursor passed over. The set lasts the session, so a file worked in
an hour ago keeps its diff after the next close. It records which files, not when, since
nothing reads a time.

Closing one of changeset's views by hand, with gitsigns' toggle or by switching to its split
diff, is about that file. Its views close in every window showing it, so none is left frozen
there with gitsigns' signs drawn beside it, and they stay closed until the diff next turns
on, by the sidebar or the toggle, each the user asking for the diff again; nothing writes it
down. Turning every file off for it would make one stray toggle cost the session's diff.

A file marked viewed has no diff while its mark holds: the user has read it, so its buffer
goes back to how gitsigns alone draws it. The diff returns when the file's diff changes,
since there is something new to read, or when the mark is cleared. Viewed is its own
condition, apart from the reach and from a view closed by hand.

## What it remembers

The tree is built the first time something asks for it — `:Changeset`, `:Changeset
refresh`, the picker (`:Changeset pick`, or `require("changeset.pick").pick()`),
`:Changeset diff` turning the unified diff on, or a restored session refilling the sidebar
— for the current buffer's repository: the fork point is measured, and the diff and symbols
read, in the background, so none holds the editor up. Reading symbols loads each changed file the cache
can't answer, Generated ones aside, so those buffers and their language servers arrive with that first
ask, and a session that never asks starts none. The picker waits a moment for the fork
point and the diff, which it has no way to fill in behind. The sidebar opens once its fork
point lands, in the tabpage it was asked from; the no-base warning comes before any
window. A tree still waiting on its first diff opens blank rather than claiming nothing
changed. Keys pressed while the fork point is measured act on the editor as it is, so a
second toggle cancels the open it would have closed. Closing the sidebar lets go of the
window only, and opening it again, or the picker asking again, draws the tree it
kept while HEAD stays on its branch, and measures its fork point and refreshes its diff in
the background; a fork point that moved replaces the tree once measured. The tree is rebuilt for a different repository, fork point or branch,
and a build that finds no fork point keeps the tree it had. The tree knows nothing of the
sidebar. The first time the sidebar reads a replaced tree, it starts a fresh View and
Position: the repository's folds and opened chains carry over, and hidden kinds come back
from what is saved for the new branch.

Once built, the tree re-reads the diff whenever the files it diffs can have moved, whether
or not the sidebar is showing: after a write, when a buffer is reloaded because its file
changed outside Neovim, when Neovim regains focus, and when gitsigns sees HEAD move. Its
per-buffer `GitSignsUpdate` is not one of them. It fires on every attach and every hunk
change while typing, none of which moves a diff git reads from disk, and the symbol walk's
own buffer loads would fire it too, restarting the walk they came from. Any of these that
finds HEAD on another branch with a fork point rebuilds the tree for that branch instead,
so the header follows a switch made outside the sidebar. A detached HEAD, as in a stopped rebase or a bisect, only refreshes.

Asking a language server about every changed file is what makes a cold build slow: 28
files took about nine seconds in the config the plugin was extracted from, and the tree
fills a row at a time while it waits. Symbols are cached per file instead, stamped with
the file's size and mtime and the base it was diffed against, so the next build asks a
server only about what has changed since — the same tree comes back complete in under
300ms, which is the `git diff` and nothing else.

The cache is one JSON file per repo under `stdpath("cache")/changeset/`, holding only the
fields the tree reads from a symbol. Every refresh narrows it to the files the current diff
touches, so it stays the size of a branch rather than growing with every branch ever
reviewed, and losing it costs one slow build. An entry also records which symbols the
syntax marked as tests, and each side's comment, directive and blank lines, so a cached file
is never parsed again and its base is never read again. The file name carries a
format number, bumped whenever what an entry holds or how it is derived changes, because an
older entry's stamp would otherwise still match. Folds — a section's as well as a file's — are remembered per
repository for as long as Neovim is running, so reopening looks like you left it; a restart
starts expanded, except Generated, which starts folded. Beside the folds, each viewed file
records the digest it was last folded at, so a viewed file folds once per diff and the
user's unfold sticks. Per repository because a row is
identified by a repo-relative path, which two checkouts can easily both have.

Files marked viewed are kept in `stdpath("state")/changeset/viewed.json`, per repository
root and path, so every copy of a file (its path section, Tests, Docs) shows the mark. Each
mark holds the digest of the diff it was viewed at, not the File's identity: identity is
per tree and per session, while a digest names the exact diff, so a mark stops showing once
the diff changes and shows again if the change is reverted. A patch with no text, as a
binary file's, digests its status and old path, so editing it in place keeps its mark. The
digest is one of the fields `keep_identity` compares, so rewriting a line at the same counts
gives the file a new identity and redraws its row. An unreadable record is never written
over, since its marks can't be derived again.

## Hidden kinds

Which symbol kinds are hidden is not a setting: it is a choice made in the menu and
written to `stdpath("state")/changeset/filters.json`, through a temporary file renamed over
the old one, so an interrupted write leaves the last good copy standing. Three scopes,
narrowest first —
this branch, this repository, everywhere — and a scope counts as set by *having* a record,
not by that record hiding anything, so a branch that hides nothing overrides a repository
that hides something. That is the only way "show me everything, just here" can be said.

Saving at a scope clears the narrower records that would shadow it: saving everywhere from
a repository with its own record would otherwise change nothing in front of you, and the
word would be a lie. Only records shadowing *this* repo and branch go — another
repository's deliberate choice is none of that save's business.

## Behaviour that is easy to get wrong

- **Parking hangs off the movement keys, never `CursorMoved`.** `CursorMoved` can't tell
  `j` from leaving insert or cmdline mode a line away, `:5`, `gg`, `<C-g>cn`, `<C-e>`, a
  Visual `j`, `p` or `u`, and skips moves made under typeahead. So a buffer showing blocks
  maps `j`, `k`, `<Down>`, `<Up>`, `gj` and `gk` in Normal mode, as `expr` maps whose
  motion runs in the real typeahead: run through `:normal`, a failing `j` would no longer
  end the macro or mapping that pressed it. Going down from a line's last screen row with
  blocks under it parks at once, which also reaches a block under the last line, where `j`
  fails. Otherwise the motion runs, and a callback after it parks if it crossed a block.
  While parked the keys move the cursor themselves, so folds, wrapped lines and the first
  and last lines step the same as any other; stepping off restores the column the cursor
  wanted, so a later `j` or `$` keeps it. Stepping up onto a wrapped line lands on its last
  screen row, at the wanted column within that row, worked out rather than reached with
  `gj`, which overshoots onto the next line from a column already on a later row.
- **Only a key the user typed parks, in plain Normal mode.** A count, a macro replaying,
  insert mode's `<C-o>` and a key sent by a mapping, `:normal` or `feedkeys` run the motion
  untouched, or a macro would stop on every block it passed and `<C-o>j` would never get
  past one. `vim.on_key` reports a mapped key only after its `expr` ran, so whether it was
  typed is decided in the callback after the motion, from what `on_key` saw.
- **The movement maps run a `<Plug>` pointed at what the key does without them**, looked
  up as the key is pressed: the buffer's own map from before, else the global one now,
  `expr` and callback included. Looked up then, not once, because LazyVim and the like map
  `j` to `gj` after the first file is read. A copy, not the key: a map whose rhs starts
  with its own lhs doesn't remap that key, so the user's map would be lost. Hiding blocks
  removes only maps still ours and puts the buffer's own back.
- **Stacked blocks are one extmark.** Neovim draws separate extmarks' virtual lines on one
  line newest first, which would walk a stack in the opposite order to the store's.
- **A block is where its extmark is, not its stored line.** Unsaved edits move it, so
  parking reads the extmark, and the parked keys refuse in a modified buffer.
- **A parked block's keys exist only while it is parked**, buffer-local and `nowait`, and
  any buffer-local map they stood in for is put back on letting go, so `c`, `d` and `<CR>`
  are the user's again. Any other key lets go, seen through `vim.on_key`, since `zz`, `mx`
  or `<C-e>` change neither mode nor text. A window split while parked gets back the
  `'cursorline'` parking took, since a split copies the window's local options.
- **`J` can join two blocks' lines,** putting two extmarks on one line; that only happens
  in a modified buffer, where the parked keys refuse anyway.
- **An edit closed without a save keeps a draft.** Closing an existing review comment with
  its text unchanged leaves it alone, so a saved one stays saved. Closing it with changed
  text stores that text as a draft, which submit leaves out until it is saved again. It
  notifies at INFO rather than echoing, because a subcommand run from the window echoes
  straight after the close and would wipe an echo. Closing it
  with only whitespace, by a save key or any other close, asks to delete it instead, since
  an empty review comment is never kept.
- **`comment draft` switches a review comment between saved and draft.** Drafts are how a
  review holds a comment back from a submit, and before it a saved comment could only become
  one by editing its text. It finds its comment as `comment del` does, or from the sidebar
  the one a Comments row lists, read again from the store since the row can predate the
  last switch. In the review comment window it means "draft this" rather than a switch:
  it closes the window and keeps the text as a draft even when unchanged, since `comment
  new` there already saves.
- **The review comment window closes when focus leaves it.** Its `WinLeave` checks once the
  move lands, since a window can't close while focus is leaving it. Two windows don't
  count: a focused `?` help and the delete dialog, which `hold()` marks before they open.
  `hold()` also leaves insert mode first, as the dialog's keys are normal-mode, and the
  return to the float restarts insert mode where it stopped. A `WinEnter` on the float's
  buffer fires for a window `nvim_open_win` is still opening, so it checks the window. The
  command-line window doesn't count either: nothing can close while it is open, and
  leaving it returns to the float.
- **The window's insert-mode save, `<S-Esc>` and `<C-g>` keys leave insert mode in their
  own keys.**
  Each runs `<C-\><C-n>` ahead of its `<Cmd>`, noting the cursor first in a `<Cmd>` of its
  own, since an `<expr>` map reads it before typeahead has moved it. So the save or command
  runs, the window closed or the delete dialog open, before any key typed after it: a `:e`
  or `<C-g>cc` typed straight after a save acts in the file the save returns to, and a
  typed-ahead `D` or `<CR>` answers the dialog, as § Dialogs promises. A blank save of a
  saved review comment opens that dialog at once, as `<C-g>cd` does, rather than from the
  close, which can't open a window while the buffer unloads. Keys typed straight after
  `<S-Esc>` act in the file, never in the float, where a `dd` would empty the draft before
  the close kept it. A save or command
  that leaves the window open, such as a failed save or `comment last` on the comment
  already open, restarts insert mode at that cursor.
  The window skips, in insert mode only, each key `mapcheck()` finds an insert-mode map
  clashing with when it opens, its buffer's markdown maps included. A map made after
  startup counts too: the user's nvim-surround sets its insert `<C-g>s` in a
  `vim.schedule`. The window maps every default key in normal mode on its buffer, so `?`
  describes each as it acts there: save, delete this review comment, keep it as a draft, or
  keep a draft, then the key's own action. A key equal to a `review_comment.save` key is left out in both modes,
  so the save key saves.
- **The draft notice is scheduled.** A subcommand run from the window reports straight
  after the close; notified after it, the draft notice replaces that message on a stock UI
  instead of stacking under it into a hit-enter prompt.
- **A close asked for in insert mode waits for insert mode to end.** A subcommand a user's
  own insert-mode map runs through `<Cmd>` closes the window while it is in insert mode. `stopinsert` only takes effect on the next loop iteration, so the
  window closes on the float's own `InsertLeave`; closing sooner ends insert mode in the
  user's file, nudging its cursor left and firing its `InsertLeave`. Keys typed meanwhile
  still reach the float, which is why the window's own insert-mode keys leave insert mode
  themselves.
- **`<C-s>` saves alongside `<C-CR>`** because many terminals never send `<C-CR>`.
- **A float is never clipped to the window it is anchored to.** Scrolled off its line, the
  review comment window would sit at the source's edge over other text, or past it over
  the status line and the next window, so it hides until the row under its line is back. With
  focus in it, it closes instead, as a hidden float still takes keys.
- **Neovim scrolls any window back to its cursor, current or not.** Scrolling the source
  to show the review comment window's line moves the source's cursor to that line too, or
  the old view comes straight back.
- **`WinScrolled` names only the first window that changed.** The review comment window
  re-places itself on every one, whichever window it names, or a resize that changed
  another window first would leave it misplaced.
- **Replacing every line of a buffer carries its extmarks to the end.** A source redrawn
  that way would carry the review comment window's room with it, so the window puts its
  room back under its line after every change to the source.
- **A file cached before its parser was installed keeps just the name rules** until it
  next changes: its entry was read without the syntax layer, and its stamp still matches.
  Its comment lines are missing too, so its comment-only changes stay out of Docs. A moved
  base re-reads every file, base side included.
- **Preview is non-destructive.** `j`/`k` swap a window's buffer and cursor for real, but
  `q` or closing the sidebar with the toggle puts back every window a preview borrowed,
  buffer *and* cursor. Only a commit — `<CR>` and its split variants, or entering the
  previewed window — keeps the file there and writes a jumplist entry, sending `<C-o>`
  back to where the window stood before the sidebar opened rather than to the last preview
  — previewing must not write one, or `<C-o>` becomes one entry per keypress. Entering
  counts only as an arrival: a preview `]g` made in the window the cursor was already in
  stays a preview however focus leaves and returns, until `<CR>` or `q`.
- **A row previews where `<CR>` opens it.** A file row shows its first change, not line 1,
  so moving onto a row shows what opening it would.
- **Previews follow the window you were last in** — the focused one, or, while the cursor
  is in the sidebar, the one it came from. `winnr("#")` answers 0 once that window has
  been closed, and 0 is an alias for the current window wherever it would then be passed,
  so it has to be dropped rather than carried through. A picker's prompt closing takes
  `winnr("#")` with it, so the last window a file could open in is remembered on leaving
  it and offered first, unless it stands in another tabpage. Nothing usable at all: the
  rest of the tabpage, then a split of its own.
- **A previewed file is highlighted, not opened.** Its buffer stays unlisted until a
  commit promotes it — `<CR>`, or the cursor arriving in its window by any route (mouse,
  `<C-w>`, `:wincmd`, another plugin). A deleted row's preview is the exception: it stands
  in for a file that cannot be opened, so arriving in it chooses nothing. A previewed file
  carries a filetype, so treesitter, syntax and any language server attach to it exactly as they
  would to a file you opened. The filetype has to be named explicitly: previews happen in
  a `CursorMoved` callback, autocommands do not nest, and the read therefore skips the
  `BufRead` chain that would otherwise detect one. gitsigns is attached explicitly for the
  same reason: `BufRead` is what it attaches on. Its own `BufEnter` is run explicitly too,
  and only its own: gitsigns puts off signing a buffer it attached off screen — every file
  the symbol walk loaded — until that buffer is entered, which a preview never does. The
  review comment marks' `BufReadPost` is run explicitly for the same reason, so a
  previewed file shows its marks.
- **A deleted file previews what it held at the base.** git reads it off the main loop, so
  passing over the row never waits on git. An answer that lands after the cursor has left
  the row, or you the window you asked from, is dropped, rather than replace a newer preview
  or the buffer of a window you have since entered. The lines go in a
  scratch buffer, each tinted `ChangesetDiffDelete` as the unified view tints a deleted
  line, with the filetype its path names. That is set before the buffer is shown, as
  `buffers.load` sets a file's, so its `FileType` handlers set nothing on the borrowed
  window; and the buffer being `nofile`, no language server starts on it. When git can't
  read the base, or it holds a NUL byte, git's own sign of a binary file, or is past 1.5 MiB,
  snacks.nvim's bigfile size, a notice that the file was deleted stands in instead: a
  stand-in has no name for a bigfile guard to match, and each pass over the row parses it
  anew. Each stand-in is a
  new buffer, wiped once no window shows it, so no filetype or highlighter carries over.
- **A file that can't be shown previews a notice.** A live file that is binary, by the
  same NUL test on its first 8000 bytes, or past 1.5 MiB previews a notice saying so
  rather than loading it; a row whose file has vanished from disk previews the deleted
  notice. A submodule's row, a directory on disk, previews a notice that it is a submodule,
  never that it was deleted.
- **`?` documents the sidebar, not its buffer.** A buffer collects mappings from whoever
  wants one — a blanket `FileType` autocmd elsewhere in a user's config is all it takes, as
  mkdnflow maps every markdown buffer, the review comment window's among them — and those
  keys are not this sidebar's interface. The sidebar, the kind menu and the review comment
  window record the keys they set as they set them, and the plain float lists only those.
  which-key lists the current buffer's mappings once its popup is up, whichever buffer it
  was handed, so the others are lifted off the buffer while it shows and put back with
  `mapset()` once it closes, or fails. The popup returns only once closed, and a key picked
  in it is typed after, so the key reaches the buffer's own mappings, which-key's trigger
  for a lifted prefix included.
- **The selection is the focused sidebar's cursor.** It moves with the cursor, in step
  rather than a tick behind, and goes when focus leaves the sidebar, for a float opened
  from it too, leaving "you are here". Previews never count as being somewhere: the
  tracker reads focus on the next tick, after a preview's buffer swap inside the borrowed
  window has finished, and ignores the sidebar and floats. It runs whether or not the
  sidebar is showing, and each redraw resolves "you are here" against the rebuilt tree.
- **Only a pick moves the pick.** `gd`, a picker or `:edit` into another changed file moves
  "you are here" and leaves the pick where it was. Each redraw resolves it against the
  rebuilt tree, so a picked row that a rebuild removed is found again from its file and
  line.
- **Landing happens on arrival, not on every move.** It hangs off `WinEnter` on the
  sidebar, never `CursorMoved`, so the cursor moves freely once you are there. It sets
  the cursor, and remembers the row so a rebuild can follow you deeper; only a rebuild
  (new rows) follows, never a fold or filter redraw. The preview comes from the
  sidebar's own `CursorMoved`, which Neovim fires once the cursor is in a new window.
- **Refresh re-anchors by identity, not line.** A rebuild must
  restore the cursor to the same row *identity* and preserve collapse state, including an
  `l`-expanded chain. One key scheme serves all three. Every redraw re-anchors the same
  way; when the cursor's file row is gone from screen — its changes all turned out to be
  tests or comments, or a filter kept only one copy — the cursor moves to the first file
  row with that path. The window scrolls by as many lines as the cursor moved, so its row
  stays where it was on screen while rows arrive or leave above it. A window showing the
  tree's top stays there instead, header rows included, while the row still fits on screen
  with `'scrolloff'` kept, so a section arriving above it, as Comments does with the first review comment, comes into
  view rather than scrolling out of it.
- **A rebuild redraws only what changed, and no faster than it can draw.** Each file's
  rows are kept by the identity of its diff and rebuilt only once its symbols, comments
  or the buffer its captions read move, and a rebuild whose rows draw alike leaves the
  sidebar as drawn: a write or a return of focus that changed nothing costs no redraw.
  Rows are always current, so `rows()` and the kind menu never wait; the redraw is what
  waits. Once a redraw costs more than a frame, the redraw after a symbols answer waits
  twice that cost, so a large walk fills in a few files at a time instead of freezing the
  editor on every answer. A new diff, opening the sidebar and every other redraw draw at
  once.
- **A redraw replaces only the lines that changed.** A file's lines depend on nothing
  around it, so each is kept with the narrowing, hidden kinds, width and folds it was
  drawn under, and a redraw puts back only the runs of lines that drew differently. A
  fold, an answer or a comment touches its own lines, not the whole tree.
- **Opening the sidebar is an ordinary split.** It takes its width with `winfixwidth`
  (a drawer its height, with `winfixheight`) already set and then lets `'equalalways'`
  settle the rest, so the windows that were already open share out what is left instead
  of one of them being squashed.
- **Switching to the drawer moves the window, never reopens it.** Previews, the claim on
  entering one, and the autocmds that watch the sidebar all hold its window id, which
  `nvim_win_set_config` keeps. Neovim will not move the last window, so a sidebar standing
  alone stays where it is.
- **A buffer put in the sidebar's window opens where a preview would.** `:edit`, `<C-o>`,
  a picker or a jump to a definition from the focused sidebar opens in the window you
  were last in, with focus and the cursor the command placed. `winfixbuf` can't do this:
  it refuses the switch before any autocmd fires, and pickers swallow the error. So the
  sidebar lets the buffer in and moves it out on the next `SafeState`, which comes after
  the command has placed its cursor (a picker or an LSP jump does that after the switch)
  and before the screen is drawn. A scheduled move comes after the draw, so the file
  would flash in the sidebar. Anything that redraws before the move shows it there too,
  and `WinEnter` handlers often do (`:redrawstatus` draws the whole screen). So the move
  puts the tree back before it focuses the file's new window, and a mini.pick choice
  moves on `MiniPickStop`, before the picker refocuses the sidebar it started in. The
  tree's `bufhidden` is `hide` so it outlives the switch; a `BufHidden` handler wipes it
  once no window shows it.
- **The sidebar's window options are set as `:setlocal`.** `vim.wo` would set the window's
  global copy too, which the next buffer in it and every split off it would take for the
  user's own. When the sidebar is the last window, closing it shows an empty buffer there
  and gives each option back with `:setlocal {option}<`.
- **From Neovim 0.13 the sidebar's window is `'winpinned'`.** `:only` and `:fclose` then
  leave it standing, while `q`, the toggle and `:q` in it name the window and still close
  it. Closing the sidebar unpins a window it leaves standing, the last one or one another
  buffer took: that window is the user's again, and `:only` must be able to close it.
- **A preview split off a lone sidebar closes with it.** It held nothing of the user's, so
  `q` and the toggle close it, unless a file was opened in it or it is the last window
  left.
- **A redraw the sidebar missed comes on `TabEnter` and on its own `WinResized`.** A
  sidebar in another tabpage misses the redraws made meanwhile, and `winfixwidth` doesn't
  stop a drag or `:resize` changing its width, which its rows are sized to.
- **A session restores the window, not its contents.** `:mksession` records the layout but
  not a scratch buffer's contents, so the sidebar comes back as an empty window. Its
  name is what survives, and it is how the tree finds that window and fills it rather
  than splitting a second sidebar beside it, in whichever tabpage the session left it;
  focus goes back to the tabpage the session left focused. A session read over an open sidebar closes it
  first: the session lays out its windows from the focused one, and the sidebar's would
  otherwise take a file with the sidebar's window options still on it.
- **A cached file is never loaded or parsed.** Reading symbols is what puts a changed file
  in a buffer, so a file answered from the cache has none, and anything the tree needs
  from its text comes off disk instead. The test flag its attributes gave each symbol
  comes back with the symbol, and the file's comment lines come back with its symbols.
- **Stamp a file before asking about it, not after.** A file edited while its symbols are
  being read has to fail the freshness check next time; stamping afterwards would file
  the answer under the content that replaced it. The same stamp is why an answer is filed
  even after a newer refresh has replaced the one that asked: it still describes what the
  server read, so a refresh never throws away a walk's progress.
- **Only an answer is cached.** A server that never attached, and a file whose buffer held
  unwritten edits when it was read, are both left out: a stamp taken off the file on disk
  cannot describe either, and either one filed as fresh would outlive the edit that made
  it wrong — across restarts, until the file next moves. A file no server answers for,
  with unwritten edits in its buffer, has its comment lines left out the same way until it
  is written.
- **A file is read as it stands on disk, from a server that has its text.** `:checktime`
  passes over buffers no window shows, so a file the walk loaded keeps its old text after an
  outside edit, and its symbols would be filed under the new stamp; reading it reloads it
  first, unless unwritten edits or 'noautoread' would make the reload ask. A reload reopens
  the file with each server at the version Neovim last sent, which only an edit made in
  Neovim moves, and vtsls keeps its text for a reopen at a version it has seen. So every
  reload sends the symbol servers the whole text under its current version, from startup
  on, since a stale server answers the first build as wrongly as any later one.
- **No answer is remembered, but only in memory.** A file no server answers for — `go.sum`,
  a `Makefile` — is not asked about again on every refresh, each of which would wait out
  the attach timeout under a `reading symbols` row, and every write refreshes the tree.
  The file is asked about again once it moves, or once a server that lists symbols
  attaches to it, which is how a slow or newly installed server still gets heard. Its
  comment lines live in memory too, so after a restart its first build reads its base and
  parses it again.
- **One line is one row, one level below its parent.** `h` and the cursor anchor both read
  the next line's depth to decide what is showing, so the `⋯ reading symbols` placeholder
  is a row of its own rather than the file's row drawn a second time. A file sits one
  level below its section header though drawn unindented, which is why `h` steps out to it.
- **Hiding a kind promotes its children.** Dropping `Class` still shows the methods that
  changed inside one — the kind you hid is not the thing you were looking for. Same rule
  `symbols.flatten` applies to its own kind filter, for the same reason.
- **A function lists only what it declares.** Servers list a function's locals, parameters
  and object keys as its children, and a hunk is credited to the deepest symbols it lands
  in, so the function that changed would show as a bare ancestor over a `+1` per local.
  Under a function, method or constructor the tree keeps only callables and types —
  functions, methods, constructors, classes, interfaces, structs, enums, modules and
  namespaces, each something a change can land in on its own — and promotes those out of
  anything it drops, so a function declared inside a local still shows. A class declared
  in a function keeps its members, and a data file, whose keys are its structure, keeps
  everything.
  A variable, constant or property counts as a function when its direct children include a
  local, as TypeScript lists an arrow function, a class-field arrow or a getter; an object
  literal's keys are properties and methods, so it keeps them.
- **Counts come off the unfiltered tree.** A hidden kind still has to report its size, or
  the menu could not tell you what putting it back would cost.
- **A float's border is drawn outside the size it is given.** Anchoring the menu by its
  own north-east corner against the sidebar leaves the border unaccounted for and three
  dead cells with it; the position is computed in editor cells instead, so the right
  border lands on the cell the sidebar starts after.
- **The menu reads the row under its own cursor, not the current one.** `?` hands the keys
  to a which-key float, and they have to keep acting on the menu.
- **Compression is view state, not data shape.** The row model always holds the full
  nesting; compression is applied at render and reversed by `l`.
