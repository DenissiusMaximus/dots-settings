# Review marks — `.nvim/review.json`

A short list of the places in the uncommitted changes that a human reviewer **must** look at.
An AI agent that changes code writes it; the user may edit it by hand too. Neovim shows the
marked files in their own group on top of the diff file list (Space g d) and the marked lines
with a stronger diff colour, a sign and the note. Nothing is written into the source files.

## Where

`<git root>/.nvim/review.json` — one file per repository, never committed (`.nvim/` is in the
global git excludes file). Create the `.nvim` folder if it is missing.

## Format

```json
{
  "focus": ["payments", "user permissions"],
  "marks": [
    { "path": "src/App.jsx", "level": "important", "lines": [[10, 25], 40], "text": "if (!user.isAdmin)", "note": "auth check changed: admins only" },
    { "path": "src/api/client.js", "level": "important", "note": "new retry logic, retries POST requests too" }
  ]
}
```

| field   | required | meaning |
|---------|----------|---------|
| `path`  | yes | file path relative to the git root, forward slashes (`src/api/client.js`) |
| `level` | no  | `"important"` (the default). Unknown levels are ignored |
| `lines` | no  | list of single lines (`40`) and ranges (`[10, 25]`), 1-based, in the current working-tree file. **No `lines` = the whole file** |
| `text`  | no  | the first marked line (trimmed, or a distinctive part of it). If the code moved, the mark follows it (searched ±50 lines); if it is gone, the mark is shown as outdated (◇) |
| `note`  | yes, in practice | one short sentence: what changed and why the reviewer should look. Shown above the marked code, wrapped to the window, and in a float on K |

Top level:

- `marks` — the list above.
- `focus` — optional list of short topics the user asked to always mark (kept between chat
  sessions). Read it before marking; add a topic only when the user asks for it. Neovim only shows it.

Several marks may point to the same file (different ranges, different notes).

## Levels

| level | meaning |
|-------|---------|
| (no mark) | normal change, nothing to write |
| `important` | the reviewer must look at it before committing |

More levels may be added later (e.g. `critical`); use only levels listed here.

## What to mark

Mark only what a reviewer must look at — usually 0–5 marks for a task, not every change:

- money and prices: calculations, rounding, currencies, discounts, billing;
- access and permissions: who can see / change what, auth, roles, tokens;
- security: input validation, secrets, crypto, injection, CORS, file paths;
- data deletion and migrations: deleting / overwriting data, schema changes, irreversible operations;
- public API / contract changes: endpoints, request / response shapes, events, config formats,
  anything other code or other teams depend on;
- behaviour you decided on your own without being asked (an assumption, a default, a fallback);
- anything matching a `focus` topic.

Do not mark formatting, renames, tests, comments or mechanical changes.

## Rules

- Write the file **after** making the code changes, with line numbers of the files as they are now.
- Paths relative to the git root; no `lines` means the whole file.
- Keep the existing marks of earlier steps that are still valid; update their lines if you moved
  the code, remove the ones that are no longer relevant. Keep `focus` as it is.
- Valid JSON only (no comments, no trailing commas). A broken file is ignored until fixed.
- Marks disappear by themselves: when a file has no uncommitted changes any more (committed or
  reverted), Neovim removes its marks and deletes the file once it is empty.

## In Neovim

- **Space g d** — the diff: marked files on top (◆ Important), marked hunks in a stronger colour on
  both sides, ◆ on the first marked line, coloured line numbers, the note above the marked code.
- **]r / [r** — next / previous mark (continues into the next marked file).
- **K** on a marked line (either side of the diff) — the whole note.
- **Space g m** — list of all marks with preview; `:ReviewQuickfix` — the same into quickfix.
- **Ctrl+,** — per level: on / off, the group on top of the diff, marks also in the editor,
  the explorer Git tab (`none` / `mark` / `top`).
- Committing (Space g c) reminds you how many marks the staged files have; it never blocks.
- Adding a level: one entry in `M.levels` in `lua/review/init.lua`.
