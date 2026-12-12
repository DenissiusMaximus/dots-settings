-- Errors / warnings / "can be written more modern" suggestions, like VS Code
return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      diagnostics = require("usersettings").diagnostic_config(),
      inlay_hints = { enabled = require("usersettings").get("inlay_hints") },
      codelens = { enabled = false },
      servers = {
        -- Python: besides errors, suggest modern syntax (pyupgrade), simplifications and likely bugs
        ruff = {
          init_options = {
            settings = { lint = { extendSelect = { "UP", "SIM", "B" } } },
          },
        },
        -- TS/JS: also show "can be simplified/converted" suggestions
        vtsls = {
          settings = {
            typescript = { suggest = { completeFunctionCalls = true } },
          },
        },
      },
    },
  },
  -- Rust: clippy instead of plain check (style + modern idioms)
  {
    "mrcjkb/rustaceanvim",
    optional = true,
    opts = {
      server = { default_settings = { ["rust-analyzer"] = { check = { command = "clippy" }, checkOnSave = true } } },
    },
  },
  -- Suggestions: language server first, then snippets, words from the file last
  {
    "saghen/blink.cmp",
    opts = {
      sources = {
        providers = {
          lsp = { score_offset = 10 },
          path = { score_offset = 3 },
          snippets = { score_offset = -5 },
          buffer = { score_offset = -10, min_keyword_length = 3 },
        },
      },
      completion = { menu = { auto_show = function() return require("usersettings").get("completion_auto") end } },
    },
  },
  -- markdownlint only when enabled in settings (Ctrl+,)
  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = {
      linters = {
        ["markdownlint-cli2"] = { condition = function() return require("usersettings").get("markdown_lint") end },
      },
    },
  },
}
