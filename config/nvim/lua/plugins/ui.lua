return {
  -- Themes (switch with Space u t or :Theme)
  {
    "catppuccin/nvim",
    name = "catppuccin",
    lazy = false,
    priority = 1000,
    opts = { flavour = "mocha" },
    config = function(_, opts)
      require("catppuccin").setup(opts)
      -- regular catppuccin without the desktop palette
      vim.api.nvim_create_autocmd("ColorSchemePre", {
        callback = function(ev)
          if ev.match:match("^catppuccin") and not vim.g.system_theme_loading then
            require("catppuccin").setup(opts)
          end
        end,
      })
    end,
  },
  { "loctvl842/monokai-pro.nvim", lazy = false, priority = 1000, opts = {} },
  {
    "LazyVim/LazyVim",
    opts = function(_, opts)
      require("theme").setup()
      opts.colorscheme = function()
        local ok = pcall(vim.cmd.colorscheme, require("theme").saved())
        if not ok then vim.cmd.colorscheme("system") end
      end
    end,
  },

  -- Diff of files / commits, like VS Code's Source Control
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory" },
    opts = { enhanced_diff_hl = true },
  },

  -- Ctrl+Space = show suggestions, Enter = accept
  {
    "saghen/blink.cmp",
    opts = {
      keymap = {
        preset = "enter",
        ["<C-space>"] = { "show", "show_documentation", "hide_documentation" },
      },
      completion = { documentation = { auto_show = true } },
    },
  },

  -- Explorer: wider, follows the current file, shows hidden files
  {
    "nvim-neo-tree/neo-tree.nvim",
    opts = {
      window = { width = 32 },
      filesystem = {
        follow_current_file = { enabled = true },
        filtered_items = { visible = true, hide_dotfiles = false, hide_gitignored = false },
      },
    },
  },

  -- Copilot: accept with Tab, next/previous with Alt+] / Alt+[
  {
    "zbirenbaum/copilot.lua",
    opts = {
      suggestion = {
        auto_trigger = true,
        keymap = { accept = false, next = "<M-]>", prev = "<M-[>", dismiss = "<C-]>" },
      },
    },
  },

  -- Hint menu pops up quickly
  {
    "folke/which-key.nvim",
    opts = { delay = 200 },
    config = function(_, opts)
      require("which-key").setup(opts)
      -- which-key reads keys itself (bypassing langmap): translate the Ukrainian layout
      local State = require("which-key.state")
      local getchar, tr = State.getchar, require("ualayout").map
      State.getchar = function()
        local ok, ch = getchar()
        if ok and type(ch) == "string" and tr[ch] then ch = tr[ch] end
        return ok, ch
      end
    end,
  },
}
