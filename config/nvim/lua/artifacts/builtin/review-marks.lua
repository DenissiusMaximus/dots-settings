-- Built-in explainer: how review marks travel from the agent to the diff (see REVIEW.md).
-- Nodes open the files of the nvim config that implement each part.
local cfg = vim.fn.stdpath("config")

return {
  title = "How review marks reach the diff",
  flow = {
    nodes = {
      { id = "agent", col = 1, row = 1, title = "Agent", color = "violet",
        lines = { "changes the code", "and sets marks" } },
      { id = "you", col = 1, row = 2, title = "You", color = "peach",
        lines = { "edit by hand", "whenever you want" } },
      { id = "json", col = 2, row = 1.5, title = ".nvim/review.json", color = "blue",
        open = { file = cfg .. "/REVIEW.md" },
        lines = { '{ "focus": ["prices"],', '  "marks": [', '   { "path": "src/pay.js",', '     "lines": [[12, 18]],',
          '     "note": "rounding" }', " ]}" } },
      { id = "nvim", col = 3, row = 1, title = "nvim", color = "blue",
        open = { file = cfg .. "/lua/review/init.lua" },
        lines = { "lua/review/", "reads and watches" } },
      { id = "diff", col = 3, row = 2, title = "Diff", color = "violet",
        open = { file = cfg .. "/lua/review/diffview.lua" },
        lines = { "◆ Important (1)", "  pay.js 1 ◆", "  rounding…", "Changes (4)" } },
      { id = "commit", col = 2, row = 3, title = "git commit", color = "green",
        lines = { "cleans the marks" } },
    },
    steps = {
      { from = "agent", to = "json", color = "violet",
        text = "The agent changes the code and appends to .nvim/review.json what you should look at: money, access, deletions, topics from focus." },
      { from = "you", to = "json", color = "peach",
        text = "You can add or remove a mark by hand too: it is plain JSON and it never goes into git." },
      { from = "json", to = "nvim", color = "blue",
        text = "nvim sees the file in the repo root and turns the marks module on. No file, nothing is loaded." },
      { from = "nvim", to = "diff", color = "violet",
        text = "In the diff (Space g d): an ◆ Important group on top, violet line background, ◆ next to the line number, the note above the code." },
      { from = "commit", to = "json", color = "green",
        text = "After a commit the marks of the committed files are removed by themselves. Only what is not committed yet stays." },
    },
  },
}
