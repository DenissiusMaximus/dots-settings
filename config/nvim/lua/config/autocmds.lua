-- Open the explorer on start (without stealing focus from the file)
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    if vim.bo.filetype == "gitcommit" or vim.o.diff or not require("usersettings").get("explorer_on_start") then return end
    vim.schedule(function() vim.cmd("Neotree show") end)
  end,
})

-- In kitty: small padding while nvim is open, the usual one restored afterwards.
-- Needs in kitty.conf: allow_remote_control socket-only + listen_on unix:@kitty-{kitty_pid}
local sock, win = vim.env.KITTY_LISTEN_ON, vim.env.KITTY_WINDOW_ID
if sock and win and vim.fn.executable("kitty") == 1 then
  local function spacing(v)
    vim.fn.jobstart({ "kitty", "@", "--to", sock, "set-spacing", "--match", "id:" .. win, "padding=" .. v }, { detach = true })
  end
  vim.api.nvim_create_autocmd({ "VimEnter", "VimResume" }, { callback = function() spacing(4) end })
  vim.api.nvim_create_autocmd({ "VimLeavePre", "VimSuspend" }, { callback = function() spacing("default") end })
end

-- Auto save (like VS Code "afterDelay" + "onFocusChange"):
-- after leaving insert mode, after changes in normal mode, on switching file/window/app
do
  local timer = (vim.uv or vim.loop).new_timer()
  local function save(buf)
    if not require("usersettings").get("autosave") then return end
    buf = buf or vim.api.nvim_get_current_buf()
    if not vim.api.nvim_buf_is_valid(buf) then return end
    local bo = vim.bo[buf]
    if bo.modified and bo.modifiable and not bo.readonly and bo.buftype == "" and vim.api.nvim_buf_get_name(buf) ~= "" then
      vim.api.nvim_buf_call(buf, function() vim.cmd("silent! lockmarks update") end)
    end
  end
  vim.api.nvim_create_autocmd({ "InsertLeave", "TextChanged" }, {
    callback = function(ev)
      timer:stop()
      timer:start(800, 0, vim.schedule_wrap(function() save(ev.buf) end))
    end,
  })
  vim.api.nvim_create_autocmd({ "BufLeave", "FocusLost", "VimLeavePre" }, {
    callback = function(ev) save(ev.buf) end,
  })
end

-- Close the empty [No Name] tab once a real file is opened
vim.api.nvim_create_autocmd("BufEnter", {
  callback = function(ev)
    if vim.bo[ev.buf].buftype ~= "" or vim.api.nvim_buf_get_name(ev.buf) == "" then return end
    vim.schedule(function()
      for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if b ~= ev.buf and vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted and vim.bo[b].buftype == ""
          and vim.api.nvim_buf_get_name(b) == "" and not vim.bo[b].modified
          and vim.api.nvim_buf_line_count(b) <= 1 and vim.api.nvim_buf_get_lines(b, 0, 1, false)[1] == ""
          and #vim.fn.win_findbuf(b) == 0 then
          pcall(vim.api.nvim_buf_delete, b, {})
        end
      end
    end)
  end,
})

-- Explorer: hide the cursor, the whole line is highlighted instead
do
  local function set_hl()
    vim.api.nvim_set_hl(0, "HiddenCursor", { blend = 100, nocombine = true, fg = "bg", bg = "bg" })
  end
  set_hl()
  vim.api.nvim_create_autocmd("ColorScheme", { callback = set_hl })
  local saved
  vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "FileType" }, {
    callback = function()
      if vim.bo.filetype == "neo-tree" then
        saved = saved or vim.o.guicursor
        vim.o.guicursor = "a:HiddenCursor"
        vim.wo.cursorline = true
      elseif saved then
        vim.o.guicursor = saved
        saved = nil
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "VimLeavePre", "VimSuspend" }, {
    callback = function() if saved then vim.o.guicursor = saved end end,
  })
end

-- Apply settings (Ctrl+,) once plugins are up, and to Copilot when it loads
vim.api.nvim_create_autocmd("User", { pattern = "VeryLazy", callback = function() require("usersettings").apply() end })
vim.api.nvim_create_autocmd("User", {
  pattern = "LazyLoad",
  callback = function(ev)
    if ev.data == "copilot.lua" then vim.schedule(function() require("usersettings").apply("copilot") end) end
  end,
})
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev) pcall(vim.lsp.inlay_hint.enable, require("usersettings").get("inlay_hints"), { bufnr = ev.buf }) end,
})

-- Editor font size (kitty), see lua/fontsize.lua
require("fontsize").setup()

-- Text files: soft wrap always, spell check only if enabled in settings (LazyVim turns it on by default)
pcall(vim.api.nvim_del_augroup_by_name, "lazyvim_wrap_spell")
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "text", "plaintex", "typst", "gitcommit", "markdown" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.spell = require("usersettings").get("spell")
  end,
})
