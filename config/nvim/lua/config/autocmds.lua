-- Open the explorer on start (without stealing focus from the file)
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    if vim.bo.filetype == "gitcommit" or vim.bo.filetype == "artifact" or vim.o.diff or not require("usersettings").get("explorer_on_start") then return end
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

-- Explorer and diff file lists: hide the cursor, the whole line is highlighted instead
do
  local function set_hl()
    -- "bg" is not a valid colour when Normal has no background (transparent theme)
    if not pcall(vim.api.nvim_set_hl, 0, "HiddenCursor", { blend = 100, nocombine = true, fg = "bg", bg = "bg" }) then
      vim.api.nvim_set_hl(0, "HiddenCursor", { blend = 100, nocombine = true })
    end
  end
  set_hl()
  vim.api.nvim_create_autocmd("ColorScheme", { callback = set_hl })
  local saved
  local lists = { ["neo-tree"] = true, DiffviewFiles = true, DiffviewFileHistory = true }
  local function check()
    if lists[vim.bo.filetype] then
      if vim.o.guicursor == "a:HiddenCursor" then return end
      saved = saved or vim.o.guicursor
      vim.o.guicursor = "a:HiddenCursor"
      vim.wo.cursorline = true
    elseif saved then
      vim.o.guicursor = saved
      saved = nil
    end
  end
  _G.HiddenCursorCheck = check
  vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "FileType", "CursorMoved" }, { callback = check })
  -- diffview moves focus without window events: check again once it has settled
  vim.api.nvim_create_autocmd("User", {
    pattern = { "DiffviewViewEnter", "DiffviewViewOpened", "DiffviewViewPostLayout" },
    callback = function() for _, ms in ipairs({ 50, 300, 800 }) do vim.defer_fn(check, ms) end end,
  })
  vim.api.nvim_create_autocmd({ "VimLeavePre", "VimSuspend" }, {
    callback = function() if saved then vim.o.guicursor = saved end end,
  })
end

-- Apply settings (Ctrl+,) now, and to Copilot when it loads. Not on VeryLazy: without file
-- arguments LazyVim loads this file from VeryLazy itself, so such an autocmd never ran
vim.schedule(function() require("usersettings").apply() end)
vim.api.nvim_create_autocmd("User", {
  pattern = "LazyLoad",
  callback = function(ev)
    if ev.data == "copilot.lua" then vim.schedule(function() require("usersettings").apply("copilot") end) end
  end,
})

-- Editor font size (kitty), see lua/fontsize.lua
require("fontsize").setup()

-- Text files: spell check only if enabled in settings (LazyVim turns it on by default)
pcall(vim.api.nvim_del_augroup_by_name, "lazyvim_wrap_spell")
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "text", "plaintex", "typst", "gitcommit", "markdown" },
  callback = function() vim.opt_local.spell = require("usersettings").get("spell") end,
})

-- Word wrap (setting in Ctrl+,): on in every window except the explorer, terminals and fixed-layout
-- plugin UIs, see usersettings.wrap_win. Not on WinEnter, so Space u w in a window is kept
do
  local function wrap_buf(ev)
    for _, w in ipairs(vim.fn.win_findbuf(ev.buf)) do require("usersettings").wrap_win(w) end
  end
  vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType", "TermOpen" }, { callback = wrap_buf })
  -- entering diff mode (diffview, :diffthis) turned wrap off in older setups; both sides wrap
  vim.api.nvim_create_autocmd("OptionSet", {
    pattern = "diff",
    callback = function() require("usersettings").wrap_win() end,
  })
  vim.api.nvim_create_autocmd("User", {
    pattern = { "DiffviewViewOpened", "DiffviewViewPostLayout" },
    callback = function()
      vim.schedule(function()
        for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do require("usersettings").wrap_win(w) end
      end)
    end,
  })
end

-- Diff colours like VS Code: clear red for removed, green for added, no underlines; works with any theme
do
  local function blend(fg, bg, a)
    local function ch(c, s) return tonumber(c:sub(s, s + 1), 16) end
    local r = {}
    for _, s in ipairs({ 2, 4, 6 }) do r[#r + 1] = math.floor(ch(fg, s) * a + ch(bg, s) * (1 - a) + 0.5) end
    return string.format("#%02x%02x%02x", r[1], r[2], r[3])
  end
  local function set()
    local n = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
    local bg = n.bg and string.format("#%06x", n.bg) or "#1e1e2e"
    local red, green = "#f14c4c", "#4ec96a"
    local hl = vim.api.nvim_set_hl
    hl(0, "DiffAdd", { bg = blend(green, bg, 0.18) })
    hl(0, "DiffDelete", { bg = blend(red, bg, 0.22), fg = blend(red, bg, 0.45) })
    hl(0, "DiffChange", { bg = blend(red, bg, 0.12) })
    hl(0, "DiffText", { bg = blend(red, bg, 0.35) })
    hl(0, "DiffviewDiffAdd", { bg = blend(green, bg, 0.18) })
    hl(0, "DiffviewDiffAddAsDelete", { bg = blend(red, bg, 0.22) })
    hl(0, "DiffviewDiffDelete", { bg = blend(red, bg, 0.10), fg = blend(red, bg, 0.35) })
    hl(0, "DiffviewDiffDeleteDim", { fg = blend(red, bg, 0.35) })
    hl(0, "DiffviewDiffChange", { bg = blend(red, bg, 0.12) })
    hl(0, "DiffviewDiffText", { bg = blend(red, bg, 0.35) })
  end
  set()
  vim.api.nvim_create_autocmd("ColorScheme", { callback = function() vim.schedule(set) end })
  -- in diff windows only the line number marks the cursor line (no underline / bar over the changes);
  -- the usual cursor line comes back when the window leaves diff mode
  local function diff_cursorline()
    if vim.wo.diff then
      if not vim.w.diff_clo then vim.w.diff_clo = vim.wo.cursorlineopt end
      vim.wo.cursorlineopt = "number"
      vim.b.snacks_indent = false
    elseif vim.w.diff_clo then
      vim.wo.cursorlineopt = vim.w.diff_clo
      vim.w.diff_clo = nil
    end
  end
  vim.api.nvim_create_autocmd({ "WinEnter", "BufWinEnter" }, { callback = diff_cursorline })
  -- OptionSet only for 'diff': without a pattern it ran on every option change of every plugin
  vim.api.nvim_create_autocmd("OptionSet", { pattern = "diff", callback = diff_cursorline })
end

-- Review marks (.nvim/review.json, see REVIEW.md): lua/review is loaded only for files of a repository
-- that has such a file; BufReadPost places the marks again when the file was re-read
vim.api.nvim_create_autocmd({ "BufReadPost", "BufWinEnter" }, {
  callback = function(ev)
    if package.loaded["review.buf"] then return require("review.buf").attach(ev.buf, ev.event == "BufReadPost") end
    if vim.bo[ev.buf].buftype ~= "" then return end
    local name = vim.api.nvim_buf_get_name(ev.buf)
    local root = name ~= "" and vim.fs.root(name, ".git")
    if root and (vim.uv or vim.loop).fs_stat(root .. "/.nvim/review.json") then require("review.buf").attach(ev.buf) end
  end,
})
