# nvim cheat sheet  (F1 opens, q or Esc closes)

Everything works in both the English and the Ukrainian layout.
Forgot a key → press **Space** and wait: a menu with all commands appears.

## The one rule
- **i** — type text (INSERT at the bottom)
- **Esc** — back to command mode (NORMAL at the bottom)
- Files save themselves (auto save), **Ctrl+S** — save manually
- **Ctrl+Q** — quit,  **Ctrl+Z / Ctrl+Y** — undo / redo
- **Space h** — home: explorer + code, from anywhere
- **Ctrl+,** or **Space o** — settings (suggestions, Copilot, auto save, font, theme…)
- The mouse works everywhere: click, select, scroll, right click — menu

## Font size
- **Ctrl+=** / **Ctrl+-** — bigger / smaller,  **Ctrl+0** — default
- **Ctrl + mouse wheel** — the same
- Only the nvim window changes; the size is remembered

## Open a project and files
- `nvim .` in the project folder — open this folder
- **Space f p** — recent projects
- **Ctrl+P** — find a file by name
- **Space /** (or **Space .**, the same key on the Ukrainian layout) — search text in the whole project,  **Ctrl+F** — in the current file
- **Mouse side buttons** back / forward (or **Ctrl+O** / **Ctrl+I**) — back to the places you were, like VS Code
- **Shift+L / Shift+H** or **Ctrl+Tab** — next / previous tab,  **Alt+1…9** — tab by number,  **Ctrl+W** or wheel click — close tab

## Explorer (left)
- **Enter** — open the file, stay in the explorer;  **Shift+Enter** — open and jump into it
- **Space e** — explorer ⇄ code,  **Ctrl+H / Ctrl+L** — the same,  **Ctrl+B** — hide / show
- Tabs on top: **Files | Git** — click, or **<** / **>** inside the explorer
- **Enter** — open,  **a** — new file (`folder/` — new folder),  **r** — rename
- **d** — delete,  **c** — copy,  **m** — move,  **?** — all keys

## Writing code
- Completion list: **↑ / ↓** — choose, **Enter** or **Tab** — accept, **Esc** — close,
  **Ctrl+Space** — show it manually. Moving through the list does not change the text
- Grey text — Copilot suggestion: **Tab** accept, **Alt+] / Alt+[** other variants
  (first time: `:Copilot auth`)
- **Ctrl+/** — comment line,  **Tab / Shift+Tab** on a selection — indent
- **F12** or **g d** — go to definition,  **K** — info about the thing under the cursor
- **F2** — rename everywhere
- **Shift+Alt+F** — format the file,  **Ctrl+Backspace / Ctrl+Delete** — delete a word
- **Ctrl+.** — fixes and suggestions: simplify, modernize, add using/import
- Long lines wrap on screen (word wrap, the file itself is not changed), also in diffs;
  ↑ / ↓ move by screen lines. Off / on — **Ctrl+,** (Word wrap), in one window — **Space u w**
- Errors are underlined red, warnings yellow, suggestions faintly
  (how many suggestions to show — in settings **Ctrl+,**)
- **Space c f** — format file,  **Space x x** — list of all problems

## Running
- **F5** — run the **project** the file belongs to (not just the file):
  - .NET — the solution (.sln/.slnx): runs the program (Exe/Web/Worker), skips libraries
    and tests; several programs — the one the file belongs to, or asks once and remembers
  - Rust — `cargo run` (from a workspace library — the workspace program)
  - TS/JS — `npm run dev` / `start` (or pnpm/yarn/bun by lock file)
  - Python — `main.py` / `app.py` / Django `runserver` / `__main__` (with .venv if present)
  - otherwise — the file itself
- **Shift+F5** — stop,  **Space r c** — choose something else to run, or a custom command
- **F5** again — restart: the old run is stopped first (with all its child processes)

## Terminal panel (like VS Code)
- One panel at the bottom with tabs: **Run** (where F5 runs) and your terminals
- **Ctrl+'** — show the panel / jump into it / hide it (everything keeps running)
- **Ctrl+Shift+'** — new terminal tab,  **+** on the tab bar does the same
- **Space j** (in the panel **Ctrl+Space j**) — open the link in the browser (the one under the cursor, or the last printed, e.g. localhost from npm run dev);  **Ctrl+click** — open a link
- In the panel: **Ctrl+Tab / Ctrl+Shift+Tab** — next / previous tab, **Alt+1…9** — tab by number,
  or click a tab;  `exit` — close a tab
- **F7** — collapse the panel to a thin bar / expand it; F5 keeps the size you chose

## Claude Code
- **F6** or **Space a c** — open / hide Claude on the right; F6 works from inside Claude too
  (Esc there goes to Claude itself). Hiding keeps the chat running, F6 again brings it back,
  the cursor returns to the code
- Leave Claude open and go back to the code — **click into the code** with the mouse
- Claude's edits are applied right away; review and roll back — see "Changes (diff)"
- **Space a b** — give Claude the current file,  select code and **Space a s** — send selection
- **Space a r** — resume the previous conversation

## Git (like Source Control in VS Code)
- **Git** tab on top of the explorer — click it, or **Space g s**
- In the Git tab (list of changed files):
  - **+** — stage file,  **-** — unstage,  **A** — stage all
  - **Enter** — open file,  **d** — file diff,  **x** — revert file
  - **c** — commit,  **p** — push,  **P** — pull,  **b** — branches
- **Space g c** — commit: Claude writes the message from your changes, you edit it,
  **Ctrl+S** — commit, **Ctrl+P** — commit and push, **Esc** — cancel
  (nothing staged — offers to stage everything; language and Claude are in **Ctrl+,**)
- **Space g b** — branches: switch or "+ New branch…"
- **Space g P** — push,  **Space g u** — pull
- **Space g g** — lazygit (everything: history, rebase, stash…; **q** — quit)

## Changes (diff)
- Bars left of the lines: green — added, blue — changed, red — deleted
- **Space g d** — all project changes side by side (before | after),  **q** or **Space g D** — close
  - in the file list: **X** — revert file,  **-** — stage
- **Space g v** — preview the change under the cursor
- **Space g r** — revert the hunk under the cursor,  **Space g R** — revert the whole file
- **] h / [ h** — next / previous change
- **Space g f** — history of the current file

## Review marks (what Claude flagged as important)
- Claude writes them into `.nvim/review.json` of the repo (format: REVIEW.md); never committed
- **Space g d** — marked files on top (◆ Important), marked changes in a brighter colour,
  ◆ and the note above the marked code;  **K** on it — the note in a window
- **] r / [ r** — next / previous mark,  **Space g m** — list of all marks
- After a commit the marks of the committed files disappear by themselves;
  on / off and where to show them — **Ctrl+,**

## Artifacts (diagrams and dashboards)
- `:Artifact today` — what changed in this repo today;  `:Artifact review-marks` — how review marks work;  `:Artifact` — choose
- It is a tab like a file (`artifact://name`):  **q** — close,  **r** — replay,  **Tab / Enter** or the mouse — click nodes, bars, columns
  (they open a file or a diff). Claude writes `.nvim/artifacts/<name>.lua` (format: ARTIFACTS.md), the tab opens by itself

## Markdown
- .md files are shown pretty right in the editor (headings, tables, checkboxes, code);
  the line under the cursor shows the raw text so you can edit it
- **Space m p** — preview in the browser, like VS Code: updates as you type, scrolls with you
- **Space m v** — reading view: full screen, no line numbers (**Esc** / **q** — close)
- **Space u m** — switch between pretty and raw text
- Spell check and markdownlint style warnings are off — switch them on in **Ctrl+,**

## Theme
- **Space u t**, `:Theme` or in settings — choose a theme (System, Monokai Pro, Catppuccin, Tokyo Night…)
- Settings (**Ctrl+,**) → "Transparent background" — no editor background, the terminal shows through;
  "Darker transparent background" — dimmer than other terminals (kitty only)
- "System" uses the desktop colours and follows them; the choice is remembered

## If something goes wrong
- **Space h** — home: back to the explorer + code from anywhere (diff, terminal, splits,
  pop-ups). In a terminal: **Ctrl+Space h**
- Strange window — **Esc** or **q**
- Stuck in a terminal — **Esc** twice, then **Ctrl+L / Ctrl+H**
- Quit without saving — `:q!` (or `:й!`)
- Update plugins — `:Lazy` → **U**,  language servers — `:Mason`
