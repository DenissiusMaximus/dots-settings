-- Claude Code inside nvim: its edits are accepted right away (no diff prompt).
-- Review / roll back afterwards with git: Space g d (all changes), Space g h r (roll back a chunk), Space g h R (the whole file).
return {
  {
    "coder/claudecode.nvim",
    cmd = { "ClaudeCode", "ClaudeCodeFocus", "ClaudeCodeAdd", "ClaudeCodeSend", "ClaudeCodeTreeAdd", "ClaudeCodeDiffAccept", "ClaudeCodeDiffDeny" },
    opts = { terminal = { split_side = "right", split_width_percentage = 0.38 } },
    config = function(_, opts)
      require("claudecode").setup(opts)
      vim.api.nvim_create_autocmd("User", {
        pattern = "ClaudeCodeDiffOpened",
        callback = function(ev)
          local tab = ev.data and ev.data.tab_name
          if not tab then return end
          for _, b in ipairs(vim.api.nvim_list_bufs()) do
            if vim.b[b].claudecode_diff_tab_name == tab then
              require("claudecode.diff")._resolve_diff_as_saved(tab, b)
              return
            end
          end
        end,
      })
    end,
  },
}
