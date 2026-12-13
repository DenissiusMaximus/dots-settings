<!-- dots-settings:nvim:begin -->
## Neovim setup of this user (dots-settings)

The user works in Neovim with a custom config (config dir: `%LOCALAPPDATA%\nvim` on Windows, `~/.config/nvim` on
Linux). It has two features that agents can use: review marks and artifacts.

### Review marks (apply in any git repo on this machine)

When you change code in a git repo, mark in `<repo root>/.nvim/review.json` (level `important`) the changes the user
must look at in the diff: critical business decisions – money/prices, access and permissions, security, data
deletion or migration, public API/contract changes, behaviour the user did not ask for explicitly and you decided
yourself; and everything about topics in the `focus` list of that file. When the user says in chat "mark everything
about X", add X to `focus` (array of short strings) so it holds in later sessions; remove the topic when told.
Paths are relative to the repo root, `lines` = lines or ranges `[from, to]` in the current file, no `lines` = whole
file, `note` = short why. Add to existing marks, never wipe others'. Mark only what is truly important: up to 5-7
marks per diff and 1-3 per file; a whole-file mark only as an exception (new file with business logic, migration).
`note` is mandatory and explains the risk, not a retelling. For deletions mark lines next to the deleted chunk.
Format and levels: `REVIEW.md` in the nvim config dir. `.nvim/` is in the global gitignore; never commit it.

### Artifacts (diagrams and dashboards in Neovim)

When an explanation, summary or overview would be clearer as a diagram or chart (how a program or flow works, what
changed, metrics), you can create an artifact: a Lua file `<repo root>/.nvim/artifacts/<name>.lua`. Read
`ARTIFACTS.md` in the nvim config dir first: it has the format, the widgets and complete examples.

- Ask the user before creating one ("show this as a diagram in nvim?"), unless the project already has 3 or more
  files in `.nvim/artifacts/` or the file `.nvim/artifacts/.no-ask` exists. Create `.no-ask` when the user says not
  to ask anymore.
- You only write the file; there is nothing to call. Neovim watches that folder: if the user has Neovim open in the
  project, the artifact opens by itself as a tab, and rewriting the file updates it in place. If the env var `NVIM`
  is set you run inside the user's Neovim, so it is certainly open. Without `NVIM` it may be open or not; the file
  works later as well: tell the user once that `:Artifact <name>` opens it (or `nvim -c "Artifact <name>"`).
- After writing or changing an artifact, run the check from `ARTIFACTS.md` ("Check your artifact": `nvim --headless -l <config dir>/lua/artifacts/check.lua <file>`) and fix every ERROR before telling the user.
- `.nvim/` is globally git-ignored; never commit artifacts.
<!-- dots-settings:nvim:end -->
