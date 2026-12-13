# Terminal artifacts — `.nvim/artifacts/<name>.lua`

An **artifact** is a small Lua file that draws a diagram or a dashboard in a Neovim tab: how a program or
a flow works, what changed, some metrics. It is a normal buffer `artifact://<name>` in the main editor
window (a tab in the buffer line next to the code files), drawn in the colours of the user's theme.
Nodes, bars and columns can be clicked (mouse, or Tab / Enter) to open a file or run anything.

Use it when a picture explains better than text. Ask the user first (see the agent instructions).

## Where the file goes

`<git root>/.nvim/artifacts/<name>.lua` (create the folders if missing). `.nvim/` is in the global git
excludes: never commit it. Names: lowercase, `-` between words (`checkout-flow.lua`).

Neovim watches that folder. When the user has Neovim open in the project, a new file opens by itself as a
tab (a notification `Artifact: <name>`) and a changed file is reloaded in place, so you can iterate by
rewriting the file. If env var `NVIM` is set, you run inside the user's Neovim and it is certainly open.
Without it Neovim may be closed: the file still works later, tell the user once to run `:Artifact <name>`
(`nvim -c "Artifact <name>"` from a shell). A file that fails to load is retried once, then the error is
shown; a runtime error is drawn on the canvas.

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

| member | meaning |
|---|---|
| `ui.canvas` | the canvas: `w`, `h` (cells = window size), `set(x, y, ch, hl)`, `text(x, y, s, hl)` (returns the next x), `fill(x, y, w, h, ch, hl)`, `fill_bg(x, y, w, h, color)`, `region(...)`, `hint(default)`, `restart()` |
| `ui.p` | palette (below), always the current theme |
| `ui.hl(fg, bg, bold)` | highlight group for `"#rrggbb"` colours (for `canvas:set` / `text`) |
| `ui.mix(a, b, t)`, `ui.tint(color, amount)`, `ui.color(name)` | colour helpers: `mix` = a→b by t (0..1); `tint` = `amount` of a colour over the background; `color` turns a palette name into `"#rrggbb"` |
| `ui.ease(t)`, `ui.t(frame, delay, duration)` | ease-out curve; progress 0..1 of something starting at frame `delay` |
| `ui.trunc(s, w, from_start)`, `ui.wrap(s, w)`, `ui.len(s)` | cut with `…`, word wrap (list of lines), length in characters |
| `ui.text/box/stat/bars/columns/progress(opts)` | widgets (below) |
| `ui.flow(spec)` | creates a flow object (below) |
| `ui.region(x, y, w, h, opts)` | clickable area (below) |
| `ui.hint(default)` | bottom line: label of the hovered / focused region, else `default` text |
| `ui.map(lhs, fn)` | extra buffer-local normal-mode key (never Space: it is the leader key, such maps are refused) |
| `ui.open(file, line)` | open a file in the artifact's window (relative paths from the project root); the artifact stays as a tab |
| `ui.close()`, `ui.restart()` | close / replay |
| `ui.root`, `ui.git(args)` | project root; stdout of `git <args>` run there (`""` on failure) |
| `ui.state` | an empty table for your data (set it in `setup`) |

Palette names (colour options accept these or `"#rrggbb"`): `bg fg dim surface border green red blue violet
yellow peach cyan`. Use `green` / `red` for added / removed. If the theme has a transparent background
nothing is painted behind the cells.

Coordinates are 1-based cells: `x` column, `y` row. The last row (`ui.canvas.h`) is for `ui.hint()`.

## Widgets

Every widget is `ui.<name>(opts)`; unspecified options have defaults. Animated ones take `frame`
(the current frame; without it they are drawn finished), `delay` and `duration` in frames.

- **text** `{ x, y, text, w, max_lines, wrap, trunc, align, color, bold, hl }`: text (`\n` allowed). Cut with
  `…` to `w` (`trunc = "start"` keeps the end, good for paths), or word-wrapped with `wrap = true`.
  `align` = `left|center|right` inside `w`. Returns the next free row and the longest line.
- **box** `{ x, y, w, h, title, color, title_color, fill, tint, bold, on_click, label }`: rounded box;
  `fill = "violet"` tints the inside (`tint` 0..1, default 0.12). Returns `y + h, ix, iy, iw, ih` (the inner area).
- **stat** `{ x, y, w=18, h=4, label, value, color, frame, delay, duration=45, fmt, suffix, on_click, hint }`:
  card with a number that counts up. Returns `y + h, x + w`.
- **bars** `{ x, y, w, rows, max, max_rows, label_w, trunc, frame, delay, stagger=2, duration=30, empty }`:
  one row per item, `row = { label, segments = { { value, color } }, text, hint, on_click, dim }`;
  `text` is a string or `{ { "+3", "green" }, { " " } }`. Hovering shows `hint` (default: the full label).
  Returns the next free row and the number of rows that did not fit.
- **columns** `{ x, y, w, h, items, max, gap=1, col_w=1, frame, delay, stagger=1, duration=30, tip_y, default_tip }`:
  vertical columns with 1/8 cell precision, `item = { value, color, tip, on_click }`. The `tip` of the hovered
  or focused column goes to the hint line and, with `tip_y`, also to that row. Returns the next free row.
- **progress** `{ x, y, w, value (0..1), color, label, percent }`: one-row bar. Returns `y + 1`.
- **flow**: `local f = ui.flow(spec)` once (in `setup`, or before `draw` in a file that returns a plain draw),
  then `f:draw(frame, area)` in every frame; `area = { x, y, w, h }` (default: the whole canvas below the first
  two rows and above the caption); returns `false` when the flow has finished. Spec (all but `nodes` optional):
  - `nodes`: `{ id, col, row, title, lines, color, open, x, y, w, h }`. `col` / `row` place a node on a small
    grid (fractions allowed, `row = 1.5` = between rows 1 and 2); the grid is scaled to the window, you do not
    compute positions. Size comes from the text; explicit `x, y, w, h` (cells) override. `open = { file, line }`
    makes the node clickable.
  - `steps`: `{ from, to, text, color }` – each lights one connection, runs a packet along it and shows `text`
    as caption under a progress bar. `edges`: `{ from, to, color }` extra arrows without a step.
  - `cols`, `rows` (grid size; default: the biggest used), `travel` (frames the packet runs, 28), `hold` (frames a
    step stays, 70), `auto` (go on by itself, default true), `loop` (default true).
  - Keys: Right / `l` next step, Left / `h` previous, `r` replay. In the declarative form (`flow = ...`
    in the file) the title row and the hint line are drawn for you.

## Regions and clicks

`ui.region(x, y, w, h, opts)` makes an area clickable; call it in every frame, in the same order. `opts`:
`on_click(ctx)` (`ctx.source` is `"mouse"` or `"key"`), `label` (hint line text when hovered / focused), `id` (a
fixed id when the order of regions can change), `hover_hl` (palette colour, `"#rrggbb"` or a highlight group for
the tint; `false` = no tint). It returns `"hover"`, `"focus"` or `nil` so you can draw the area differently.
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
- Built-ins: `:Artifact today` (what changed in this repo today) and `:Artifact review-marks`.

## Opening

`:Artifact` (choose from a list), `:Artifact <name>` (project file, else built-in), `:Artifact path/to/file.lua`,
or `nvim -c "Artifact <name>"` from a shell (then `q` quits Neovim when no other file is open).
Lua: `require("artifacts").open(spec_or_path_or_name)`.
