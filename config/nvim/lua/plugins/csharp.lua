-- C#: Roslyn (the same language server VS Code uses) instead of OmniSharp
return {
  {
    "neovim/nvim-lspconfig",
    opts = { servers = { omnisharp = { enabled = false, mason = false }, roslyn_ls = { enabled = false, mason = false } } },
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = vim.tbl_filter(function(p) return p ~= "omnisharp" end, opts.ensure_installed or {})
      table.insert(opts.ensure_installed, "roslyn-language-server")
    end,
  },
  {
    "seblyng/roslyn.nvim",
    ft = { "cs", "razor" },
    opts = {},
    config = function(_, opts)
      vim.lsp.config("roslyn", {
        settings = {
          -- errors for the whole solution, style suggestions (IDE…) for open files – like VS Code
          ["csharp|background_analysis"] = {
            dotnet_analyzer_diagnostics_scope = "openFiles",
            dotnet_compiler_diagnostics_scope = "fullSolution",
          },
          ["csharp|completion"] = {
            dotnet_show_completion_items_from_unimported_namespaces = true,
            dotnet_show_name_completion_suggestions = true,
          },
          ["csharp|inlay_hints"] = {
            csharp_enable_inlay_hints_for_implicit_object_creation = true,
            csharp_enable_inlay_hints_for_implicit_variable_types = true,
            csharp_enable_inlay_hints_for_lambda_parameter_types = true,
            dotnet_enable_inlay_hints_for_parameters = true,
          },
          ["csharp|code_lens"] = { dotnet_enable_references_code_lens = true },
          ["csharp|symbol_search"] = { dotnet_search_reference_assemblies = true },
        },
      })
      require("roslyn").setup(opts)

      -- Roslyn announces pull diagnostics only after attaching, so ask it ourselves
      -- (on open, after edits, on save) and show the result as usual
      local timers = {}
      local function pull(buf, cb)
        local client = vim.lsp.get_clients({ bufnr = buf, name = "roslyn" })[1]
        if not client or not vim.api.nvim_buf_is_valid(buf) then return end
        local params = { textDocument = vim.lsp.util.make_text_document_params(buf) }
        client:request("textDocument/diagnostic", params, function(err, result, ctx)
          if err or not result then return end
          vim.lsp.diagnostic.on_diagnostic(err, result, ctx)
          if cb then cb(result) end
        end, buf)
      end
      -- one reusable timer per buffer (a new defer_fn per keystroke leaked a stopped timer each time)
      local function schedule(buf, delay)
        local t = timers[buf]
        if not t then
          t = vim.uv.new_timer()
          timers[buf] = t
        end
        t:stop()
        t:start(delay, 0, vim.schedule_wrap(function()
          if not vim.api.nvim_buf_is_valid(buf) then
            if not t:is_closing() then t:close() end
            timers[buf] = nil
            return
          end
          pull(buf)
        end))
      end
      local function pull_all()
        for _, b in ipairs(vim.api.nvim_list_bufs()) do
          if vim.api.nvim_buf_is_loaded(b) and #vim.lsp.get_clients({ bufnr = b, name = "roslyn" }) > 0 then schedule(b, 200) end
        end
      end
      local group = vim.api.nvim_create_augroup("roslyn_pull_diagnostics", { clear = true })
      vim.api.nvim_create_autocmd("LspAttach", {
        group = group,
        callback = function(ev)
          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          if not client or client.name ~= "roslyn" then return end
          client.handlers["workspace/diagnostic/refresh"] = function() pull_all(); return vim.NIL end
          -- the solution takes a while to load: ask every 3 s until results come (max ~3 min)
          local tries = 0
          local function retry()
            tries = tries + 1
            pull(ev.buf, function(res)
              if #(res.items or {}) == 0 and tries < 60 then vim.defer_fn(retry, 3000) end
            end)
          end
          vim.defer_fn(retry, 1500)
          -- TextChangedI too: diagnostics follow typing (update_in_insert), debounced by schedule();
          -- the buffer's old autocmds are dropped first so a restarted Roslyn does not add a second set
          vim.api.nvim_clear_autocmds({ group = group, buffer = ev.buf })
          vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "InsertLeave", "BufWritePost", "BufEnter" }, {
            group = group,
            buffer = ev.buf,
            callback = function(e) schedule(e.buf, 400) end,
          })
        end,
      })
    end,
  },
}
