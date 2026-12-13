# Terminal artifacts — `.nvim/artifacts/<name>.lua`

An **artifact** is a small Lua file that draws a diagram or a dashboard in a Neovim tab: how a program or
a flow works, what changed, some metrics. It is a normal buffer `artifact://<name>` in the main editor
window (a tab in the buffer line next to the code files), drawn in the colours of the user's theme.
Nodes, bars and columns can be clicked (mouse, or Tab / Enter) to open a file or run anything.

Use it when a picture explains better than text. Ask the user first (see the agent instructions).

## Check your artifact

**Always run the check after you write or change an artifact, and fix every `ERROR` before you tell the user it
is ready** (fix the `WARN` lines too unless you have a reason). It needs no running Neovim and takes about a second.
Run it from the project root:

```powershell
# Windows, PowerShell (config dir %LOCALAPPDATA%\nvim)
nvim --headless -l "$env:LOCALAPPDATA\nvim\lua\artifacts\check.lua" .nvim\artifacts\<name>.lua
```
```bash
# Windows, Git Bash
nvim --headless -l "$LOCALAPPDATA/nvim/lua/artifacts/check.lua" .nvim/artifacts/<name>.lua
# Linux / macOS (config dir ~/.config/nvim)
nvim --headless -l ~/.config/nvim/lua/artifacts/check.lua .nvim/artifacts/<name>.lua
```

Several files can follow; the exit code is 1 when any file has an `ERROR`. Output, per file, warnings first:

```
WARN D:/proj/.nvim/artifacts/x.lua:5: text has a character that is not 1 cell wide (U+1F600 ...)
ERROR D:/proj/.nvim/artifacts/x.lua:30: ui.git: args must be a list { "diff", "HEAD" } or a string ..., got number
```
or `OK <file>`. It checks: the file loads and returns a table; the types of the spec (title, fps, flow nodes /
steps / edges with their references, colour names, `open`); then it runs `setup` and `draw` off-screen at 130x36
and 80x24 for frames 0, 1, 10, 40, 120, 400 and clicks every region (`vim.cmd`, opening files, jobs and git
commands that write are stubbed, so nothing opens or changes). Warnings: unknown option names (typos), wide
characters / emoji, Space / `<leader>` maps, drawing far outside the canvas, a file in `open` / `ui.open` that does
not exist, a failing `ui.git`, a `draw` slower than 30 ms per frame.

In Neovim the same report is `:ArtifactCheck [name|path]` (without an argument: all artifacts of the project;
errors and warnings also go to the quickfix list).

## Where the file goes

`<git root>/.nvim/artifacts/<name>.lua` (create the folders if missing). `.nvim/` is in the global git
excludes: never commit it. Names: lowercase, `-` between words (`checkout-flow.lua`).

Neovim watches that folder. When the user has Neovim open in the project, a new file opens by itself as a
tab (a notification `Artifact: <name>`) and a changed file is reloaded in place, so you can iterate by
rewriting the file. If env var `NVIM` is set, you run inside the user's Neovim and it is certainly open.
Without it Neovim may be closed: the file still works later, tell the user once to run `:Artifact <name>`
(`nvim -c "Artifact <name>"` from a shell). A file that fails to load is retried once, then the error is
shown as `Artifact <name>: <message>` with the `file:line` in the artifact; a runtime error is drawn on the canvas
with the same text (and notified once).

Files starting with `.` are ignored (`.no-ask` is a marker file, see the agent instructions).

## Spec

The file returns a table. Two forms.

**1. Declarative flow** (diagram with a story):

```lua
return {
  title = "Checkout",
  flow = {
    nodes = {
      { id = "web", col = 1, row = 1, title = "Web", lines = { "cart page" }, color = "blue",
        open = { file = "src/Cart.jsx", line = 12 } },          -- clickable: opens the file at the line
      { id = "api", col = 2, row = 1, title = "API", lines = { "POST /orders" }, color = "violet",
        open = { file = "src/api/orders.js" } },
      { id = "db", col = 3, row = 1, title = "DB", lines = { "orders table" }, color = "green" },
    },
    steps = {
      { from = "web", to = "api", text = "The cart posts the order." },
      { from = "api", to = "db", text = "The API validates it and inserts a row.", color = "green" },
    },
  },
}
```

**2. Custom drawing** (dashboards, charts):

```lua
return {
  title = "Tests",
  fps = 30, -- default 25, 0 = draw once
  setup = function(ui) ui.state.data = { { "a.js", 40, 3 }, { "b.js", 12, 9 } } end, -- optional, runs once
  draw = function(ui, frame)
    local data = ui.state.data
    ui.text({ x = 3, y = 1, text = "Tests", color = "violet", bold = true })
    ui.stat({ x = 3, y = 3, label = "files", value = #data, color = "blue", frame = frame })
    ui.stat({ x = 23, y = 3, label = "failed", value = 12, color = "red", frame = frame })
    local rows = {}
    for _, d in ipairs(data) do
      rows[#rows + 1] = {
        label = d[1],
        segments = { { value = d[2], color = "green" }, { value = d[3], color = "red" } },
        text = { { "+" .. d[2], "green" }, { " " }, { "-" .. d[3], "red" } },
        on_click = function() ui.open(d[1]) end, -- the row is clickable
      }
    end
    local y = ui.bars({ x = 3, y = 8, w = ui.canvas.w - 4, rows = rows, frame = frame })
    ui.columns({ x = 3, y = y + 1, w = ui.canvas.w - 4, h = 4, frame = frame, tip_y = y + 6,
      items = { { value = 3, tip = "run 1: 3 failed" }, { value = 9, color = "red", tip = "run 2: 9 failed" } } })
    ui.hint()
    return frame < 90 -- return false to stop the animation (static pictures: stop at once)
  end,
}
```

`draw(ui, frame)` is called for every frame (`frame` = 0, 1, 2, …); the canvas is cleared before each one,
so draw everything every time. Keep a frame cheap (no file or git access in `draw`; load data in `setup`
or at the top of the file). Return `false` when the animation is done; hovering and focusing redraw the
last frame. Errors in `setup` / `draw` are shown on the canvas.

## `ui`

Types: `number`, `string`, `boolean`, `function`, `table`; `color` = a palette name, `"#rrggbb"` or `"#rgb"` (see below);
`x?` = optional. A wrong type fails with a message like `ui.box: opts.w must be a number, got nil` and the line
of your file.

| member | arguments -> result |
|---|---|
| `ui.canvas` | the canvas: `w`, `h` (number, cells = window size), `set(x, y, ch, hl)`, `text(x, y, s, hl) -> number` (next x), `fill(x, y, w, h, ch, hl)`, `fill_bg(x, y, w, h, color)`, `region(...)`, `hint(default)`, `restart()`; `hl` = highlight group name from `ui.hl` |
| `ui.p` | table palette name -> `"#rrggbb"`, always the current theme |
| `ui.hl(fg?, bg?, bold?)` | `color`, `color`, `boolean` -> highlight group name (string) for `canvas:set` / `text` |
| `ui.mix(a, b, t)` | `color`, `color`, `number` 0..1 -> `"#rrggbb"` (a at 0, b at 1) |
| `ui.tint(color, amount)` | `color`, `number` 0..1 -> `"#rrggbb"`: `amount` of the colour over the background |
| `ui.color(name)` | `color` -> `"#rrggbb"` |
| `ui.ease(t)` | `number` 0..1 -> number (ease-out curve) |
| `ui.t(frame?, delay?, duration?)` | `number` (nil frame = finished), `number`, `number` frames -> number 0..1: progress of something starting at `delay` |
| `ui.trunc(s, w, from_start?)` | `string`, `number`, `boolean` -> string cut to `w` characters with `…` (`from_start`: keep the end) |
| `ui.wrap(s, w)` | `string`, `number` -> list of strings (word wrap) |
| `ui.len(s)` | `string` -> number of characters |
| `ui.text` `box` `stat` `bars` `columns` `progress` | `(opts: table)` widgets, see below |
| `ui.flow(spec)` | `(spec: table)` -> flow object, see below |
| `ui.region(x, y, w, h, opts?)` | `number` x4, `table` -> `"hover"` / `"focus"` / `nil`, see Regions |
| `ui.hint(default?)` | `string` -> string: draws the bottom line, the label of the hovered / focused region else `default` |
| `ui.map(lhs, fn, desc?)` | `string`, `function` (or a `string` rhs), `string`: extra buffer-local normal-mode key (never Space: it is the leader key, such maps are refused) |
| `ui.open(file, line?)` | `string` (relative to the project root), `number`; also `ui.open("a.js:12")` and `ui.open({ file = "a.js", line = 12 })`; opens the file in the artifact's window, the artifact stays as a tab |
| `ui.close()`, `ui.restart()` | close / replay |
| `ui.root` | string: project root |
| `ui.git(args)` | `args`: **list** `{ "diff", "HEAD", "--numstat" }` or **string** `"diff HEAD --numstat"` -> stdout of `git <args>` run in the project root (`""` on failure). A string is split on whitespace (a leading `git` is dropped; `"..."` / `'...'` keep spaces in one argument); for any other argument with spaces use the list form. Only call it in `setup`, not in `draw` |
| `ui.state` | table for your data (set it in `setup`) |

Palette names: `bg fg dim surface border green red blue violet yellow peach cyan`. Also accepted: `orange` (peach),
`purple` / `magenta` / `pink` (violet), `gray` / `grey` / `muted` (dim), `white` (fg), `teal` (cyan). Any other word is an error that
lists the palette. Use `green` / `red` for added / removed. If the theme has a transparent background nothing is
painted behind the cells.

Coordinates are 1-based cells: `x` column, `y` row (numbers). The last row (`ui.canvas.h`) is for `ui.hint()`.

## Widgets

Every widget is `ui.<name>(opts)` with a **table**; call it with a dot (`ui.text({ ... })`, not `ui:text(...)`).
Unspecified options have defaults; an unknown option name is a warning in the check (typo). `frame` is the number of
the current frame (without it the animation is drawn finished), `delay` and `duration` are numbers of frames.

- **text** `{ x, y, text, w, max_lines, wrap, trunc, align, color, bold, hl }`: `x y w max_lines` number, `text`
  string or number (`\n` allowed), `wrap bold` boolean, `trunc` `"end"|"start"`, `align` `"left"|"center"|"right"`,
  `color` color, `hl` string (a highlight group instead of `color` / `bold`). Cut with `…` to `w` (`trunc = "start"`
  keeps the end, good for paths) or word-wrapped. Returns the next free row and the longest line (numbers).
- **box** `{ x, y, w, h, title, color, title_color, fill, tint, bold, on_click, label }`: `x y w h` number
  (required), `title` string, `color title_color fill` color, `tint` number 0..1 (default 0.12), `bold` boolean,
  `on_click` `function(ctx)`, `label` string. Rounded box; `fill = "violet"` tints the inside. Returns
  `y + h, ix, iy, iw, ih` (numbers; the inner area).
- **stat** `{ x, y, w=18, h=4, label, value, color, frame, delay, duration=45, fmt, suffix, on_click, hint }`: `x y`
  required numbers, `w h value frame delay duration` number, `label suffix hint` string, `color` color,
  `fmt` `function(number) -> string`, `on_click` `function(ctx)`. A card with a number that counts up.
  Returns `y + h, x + w`.
- **bars** `{ x, y, w, rows, max, max_rows, label_w, trunc, frame, delay, stagger=2, duration=30, empty }`:
  `x y w` required numbers, `rows` list of rows, the other numbers, `trunc` `"end"|"start"`, `empty` string.
  `row = { label, segments, text, hint, on_click, dim }`: `label` string, `segments` list of
  `{ value = number, color = color }`, `text` a string or a list of chunks `{ "+3", "green" }` / `{ " " }`
  (string, optional color), `hint` string (shown on hover, default: the full label), `on_click` function, `dim` boolean.
  Returns the next free row and the number of rows that did not fit.
- **columns** `{ x, y, w, h, items, max, gap=1, col_w=1, frame, delay, stagger=1, duration=30, tip_y, default_tip }`:
  `x y w h` required numbers, `items` list of `{ value = number (required), color = color, tip = string,
  on_click = function }`, `tip_y` number, `default_tip` `"last"` or `false`. Vertical columns with 1/8 cell precision.
  The `tip` of the hovered or focused column goes to the hint line and, with `tip_y`, also to that row.
  Returns the next free row and the number of items that did not fit.
- **progress** `{ x, y, w, value, color, label, percent }`: `x y w` required numbers, `value` number 0..1, `color`
  color, `label` string, `percent` boolean (default true). One-row bar. Returns `y + 1`.
- **flow**: `local f = ui.flow(spec)` once (in `setup`, or before `draw` in a file that returns a plain draw),
  then `f:draw(frame, area)` in every frame (`frame` number, `area = { x, y, w, h }` numbers, default: the whole
  canvas below the first two rows and above the caption); returns `false` when the flow has finished. Spec (a table;
  all but `nodes` optional, the same table as `flow = { ... }` in the declarative form):
  - `nodes`: list of `{ id, col, row, title, lines, color, open, x, y, w, h }`. `id` string (required, unique),
    `col row x y w h` numbers, `title` string, `lines` list of strings (or one string), `color` color,
    `open` = `{ file = "src/a.js", line = 12 }` (strings / number) or the string `"src/a.js:12"`: makes the node
    clickable. `col` / `row` place a node on a small grid (fractions allowed, `row = 1.5` = between rows 1 and 2);
    the grid is scaled to the window, you do not compute positions. Nodes with the same `col` and `row` overlap
    (the check warns). Size comes from the text; explicit `x, y, w, h` (cells) override.
  - `steps`: list of `{ from, to, text, color }` – `from` / `to` are node ids (must exist), `text` string, `color`
    color. Each step lights one connection, runs a packet along it and shows `text` as caption under a progress bar.
    `edges`: list of `{ from, to, color }`, extra arrows without a step.
  - `cols`, `rows` (grid size; default: the biggest used), `travel` (frames the packet runs, 28), `hold` (frames a
    step stays, 70) numbers; `auto` (go on by itself, default true), `loop` (default true) booleans.
  - Keys: Right / `l` next step, Left / `h` previous, `r` replay. In the declarative form (`flow = ...`
    in the file) the title row and the hint line are drawn for you.

## Regions and clicks

`ui.region(x, y, w, h, opts)` makes an area clickable; call it in every frame, in the same order. `x y w h` numbers,
`opts` a table: `on_click` `function(ctx)` (`ctx.source` is `"mouse"` or `"key"`), `label` string (hint line text when
hovered / focused), `id` string (a fixed id when the order of regions can change), `hover_hl` string (palette
colour, `"#rrggbb"` or a highlight group for the tint) or `false` (no tint). It returns `"hover"`, `"focus"` or `nil` so you can draw the area differently.
Widgets with `on_click` (`box`, `stat`, `bars` rows, `columns` items, flow nodes) do this for you.

Mouse: click runs `on_click`, moving over a region tints it. Keys: Tab / Shift+Tab (or `j` / `k`) move the focus
in reading order, Enter runs the focused region. `q` or Esc closes the artifact, `r` replays the animation.
To open a diff in a new tab: `on_click = function() vim.cmd("DiffviewOpen HEAD~1 -- " .. path) end`.

## Limits

- Do not use Space for anything in an artifact (stepping, toggles): Space is the leader key of the whole config.
  Use arrows / `h` `l` / Enter / letters instead.

- One character = one cell. Wide characters and emoji (and combining marks) break the alignment: avoid them;
  box drawing, block and arrow characters are fine.
- The canvas is the size of its window and is redrawn on resize; do not assume a size, use `ui.canvas.w` / `h`.
- Frames must be cheap; animations that are done should return `false`. The timer runs only while the tab is
  visible.
- The artifact file runs with the user's rights: no destructive actions in `draw` or `on_click`.
- Errors in `setup` / `draw` / `on_click` are reported as `Artifact <name>: <message>` and `at <file>:<line>` (the
  line of your artifact that caused it, also when the error is raised inside Neovim); the animation stops on an
  error. `ui` functions validate their arguments, so read the message literally.
- Built-ins: `:Artifact today` (what changed in this repo today) and `:Artifact review-marks`.

## Opening

`:Artifact` (choose from a list), `:Artifact <name>` (project file, else built-in), `:Artifact path/to/file.lua`,
or `nvim -c "Artifact <name>"` from a shell (then `q` quits Neovim when no other file is open).
Lua: `require("artifacts").open(spec_or_path_or_name)`.
