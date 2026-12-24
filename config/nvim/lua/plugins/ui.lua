return {
  -- Themes (switch with Space u t or :Theme). Lazy: lazy.nvim loads a theme plugin
  -- when its colorscheme is set (colors/system.lua loads catppuccin by require)
  {
    "catppuccin/nvim",
    name = "catppuccin",
    lazy = true,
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
  { "loctvl842/monokai-pro.nvim", lazy = true, opts = {} },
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
    opts = {
      enhanced_diff_hl = true,
      -- q closes the diff from anywhere (diff, file list, history)
      keymaps = {
        view = { { "n", "q", function() DiffCloseAll() end, { desc = "Close diff" } } },
        file_panel = { { "n", "q", function() DiffCloseAll() end, { desc = "Close diff" } } },
        file_history_panel = { { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close history" } } },
      },
      -- review marks (.nvim/review.json, see REVIEW.md) on the staged versions and fresh after commits
      hooks = {
        diff_buf_read = function(buf, ctx) require("review.buf").attach_diff(buf, ctx) end,
        view_opened = function(view)
          local root = view.adapter and view.adapter.ctx and view.adapter.ctx.toplevel
          if root then require("review").check(root) end
        end,
      },
    },
    config = function(_, opts)
      require("diffview").setup(opts)
      -- review marks: their own group on top of the file list (lua/review/diffview.lua)
      require("review.diffview").patch()
    end,
  },

  -- Suggestions like in VS Code:
  --   arrows choose, Enter / Tab accept, Esc closes, Ctrl+Space shows;
  --   the text does not change while you move through the list.
  --   Tab with no list open accepts the grey Copilot hint.
  {
    "saghen/blink.cmp",
    opts = function(_, opts)
      local function menu_accept(cmp)
        if cmp.is_menu_visible() then return cmp.select_and_accept() end
      end
      opts.keymap = {
        preset = "none",
        ["<C-space>"] = { "show", "show_documentation", "hide_documentation" },
        ["<Up>"] = { "select_prev", "fallback" },
        ["<Down>"] = { "select_next", "fallback" },
        ["<CR>"] = { "accept", "fallback" },
        ["<Tab>"] = { menu_accept, LazyVim.cmp.map({ "snippet_forward", "ai_accept" }), "fallback" },
        ["<S-Tab>"] = { "snippet_backward", "fallback" },
        ["<Esc>"] = { "cancel", "fallback" },
        ["<C-e>"] = { "cancel", "fallback" },
        ["<PageUp>"] = { "scroll_documentation_up", "fallback" },
        ["<PageDown>"] = { "scroll_documentation_down", "fallback" },
      }
      opts.completion = vim.tbl_deep_extend("force", opts.completion or {}, {
        list = { selection = { preselect = true, auto_insert = false } },
        documentation = { auto_show = true, auto_show_delay_ms = 200 },
      })
      -- command line (after : / Shift+Ж)
      opts.cmdline = vim.tbl_deep_extend("force", opts.cmdline or {}, {
        keymap = {
          preset = "none",
          ["<Up>"] = { "select_prev", "fallback" },
          ["<Down>"] = { "select_next", "fallback" },
          ["<Tab>"] = { "show_and_insert_or_accept_single", "select_next" },
          ["<S-Tab>"] = { "select_prev", "fallback" },
          ["<CR>"] = { "accept_and_enter", "fallback" },
          ["<C-space>"] = { "show", "fallback" },
          ["<Esc>"] = { "cancel", "fallback" },
        },
        completion = {
          list = { selection = { preselect = false, auto_insert = false } },
          menu = { auto_show = function() return vim.fn.getcmdtype() == ":" end },
          ghost_text = { enabled = false },
        },
      })
    end,
  },

  -- Explorer: wider, follows the current file, shows hidden files
  {
    "nvim-neo-tree/neo-tree.nvim",
    keys = {
      -- Space e: jump between the code and the explorer (opens it if hidden).
      -- Here and not in keymaps.lua: neo-tree loading later would put LazyVim's Space e back
      {
        "<leader>e",
        function() vim.cmd(vim.bo.filetype == "neo-tree" and "wincmd p" or "Neotree focus") end,
        desc = "Explorer ⇄ code",
      },
    },
    opts = {
      -- Space e / Ctrl+E / Ctrl+B / Space h bring the explorer back on the tab it was on (Files or Git)
      default_source = "last",
      window = {
        width = 32,
        mappings = {
          -- Enter: open the file but stay in the explorer; Shift+Enter: open and jump into it
          ["<cr>"] = {
            function(state)
              local win = vim.api.nvim_get_current_win()
              state.commands.open(state)
              if vim.api.nvim_win_is_valid(win) then vim.api.nvim_set_current_win(win) end
            end,
            desc = "open (stay here)",
          },
          ["<S-CR>"] = "open",
        },
      },
      -- clickable tabs on top: Files | Git
      source_selector = {
        winbar = true,
        sources = {
          { source = "filesystem", display_name = " 󰉓 Files " },
          { source = "git_status", display_name = " 󰊢 Git " },
        },
      },
      git_status = {
        -- review marks next to the git status (Ctrl+, → "in the explorer Git tab"; off by default)
        components = {
          git_status = function(config, node, state)
            local orig = require("neo-tree.sources.git_status.components").git_status
            return require("review").neotree_status(orig, config, node, state)
          end,
        },
        window = {
          mappings = {
            ["+"] = "git_add_file",
            ["-"] = "git_unstage_file",
            ["A"] = "git_add_all",
            ["u"] = "git_unstage_file",
            ["x"] = "git_revert_file",
            ["c"] = function() require("gitui").commit() end,
            ["p"] = function() require("gitui").push() end,
            ["P"] = function() require("gitui").pull() end,
            ["b"] = function() require("gitui").branches() end,
            ["d"] = function(state)
              local node = state.tree:get_node()
              if node and node.type == "file" then vim.cmd("DiffviewOpen -- " .. vim.fn.fnameescape(node.path)) end
            end,
          },
        },
      },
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

  -- Status line: "◆ 3" when the repository has review marks (shown once lua/review is loaded)
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      -- transparent background (Ctrl+,): the middle of the status line has no background either
      opts.options.theme = function() return require("theme").lualine() end
      table.insert(opts.sections.lualine_x, 1, {
        function() return require("review").status() end,
        cond = function() return package.loaded["review"] ~= nil and require("review").status() ~= "" end,
        color = function()
          local l = package.loaded["review"] and require("review").status_level
          return l and { fg = Snacks.util.color(l.hl .. "Sign") } or nil
        end,
      })
    end,
  },

  -- K: on a review-marked line the whole note (lua/review), elsewhere LSP hover as before.
  -- LazyVim maps K per buffer when the language server starts, so it is changed there
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ["*"] = {
          keys = {
            {
              "K",
              function()
                if package.loaded["review.buf"] and require("review.buf").hover() then return end
                return vim.lsp.buf.hover()
              end,
              desc = "Hover / review note",
            },
          },
        },
      },
    },
  },

  -- Tab bar always visible (even with one file)
  {
    "akinsho/bufferline.nvim",
    opts = {
      options = {
        always_show_bufferline = true,
        show_tab_indicators = false,
        -- middle click (wheel press) on a tab closes it, like in VS Code
        middle_mouse_command = function(n) Snacks.bufdelete(n) end,
      },
    },
  },

  -- Hint menu pops up quickly
  {
    "folke/which-key.nvim",
    opts = function(_, opts)
      opts.delay = 200
      -- Space w: only safe window actions (LazyVim forwards every Ctrl+W command there,
      -- including "swap windows" that scrambles the diff view)
      local function strip(spec)
        if type(spec) ~= "table" then return end
        for i = #spec, 1, -1 do
          local item = spec[i]
          if type(item) == "table" then
            if item[1] == "<leader>w" and item.proxy then table.remove(spec, i) else strip(item) end
          end
        end
      end
      strip(opts.spec)
      table.insert(opts.spec, { "<leader>w", group = "windows" })
    end,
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
  -- Space . is the project search (on the Ukrainian layout the "/" key types "."); scratch stays on Space S
  {
    "folke/snacks.nvim",
    keys = { { "<leader>.", false } },
  },
}
