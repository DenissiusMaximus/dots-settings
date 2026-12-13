-- VS Code-style shortcuts (on top of LazyVim: Space opens a menu of all commands)
local map = vim.keymap.set
local S = function() return Snacks end
-- editing shortcuts do nothing in read-only buffers (explorer, terminal, help, Lazy, the F1 sheet…)
-- instead of failing with "E21: Cannot make changes, 'modifiable' is off"
local function editable() return vim.bo.modifiable end
local function if_editable(keys) return function() return editable() and keys or "" end end

map({ "n", "i", "v" }, "<C-p>", function() S().picker.files() end, { desc = "Find file (Ctrl+P)" })
map({ "n", "i", "v" }, "<C-b>", "<cmd>Neotree toggle<cr>", { desc = "Toggle explorer (Ctrl+B)" })
map({ "n", "i", "v" }, "<C-e>", "<cmd>Neotree focus<cr>", { desc = "Focus explorer" })
map({ "n", "i" }, "<C-f>", function() S().picker.lines() end, { desc = "Search in file" })
map({ "n", "i" }, "<C-S-f>", function() S().picker.grep() end, { desc = "Search in project" })
map("n", "<leader>/", function() S().picker.grep() end, { desc = "Search in project" })
-- on the Ukrainian layout the "/" key types ".", so Space . is the same search (the scratch buffer stays on Space S)
map("n", "<leader>.", function() S().picker.grep() end, { desc = "Search in project" })
map({ "n", "i" }, "<C-z>", function()
  if editable() then return vim.cmd("undo") end
  if vim.bo.filetype == "neo-tree" then
    vim.notify("The explorer cannot undo a delete (d deletes for good; T moves to the trash, u undoes that)",
      vim.log.levels.INFO, { title = "Explorer" })
  end
end, { desc = "Undo" })
map({ "n", "i" }, "<C-y>", function() if editable() then vim.cmd("redo") end end, { desc = "Redo" })
map("v", "<C-c>", '"+y', { desc = "Copy" })
map("i", "<C-v>", "<C-r>+", { desc = "Paste" })
map({ "n", "i" }, "<C-a>", "<esc>ggVG", { desc = "Select all" })
map({ "n", "i" }, "<C-w>", function() S().bufdelete() end, { desc = "Close tab" })
map({ "n", "i" }, "<C-Tab>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next tab" })
map({ "n", "i" }, "<C-S-Tab>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous tab" })
map("n", "<C-_>", if_editable("gcc"), { expr = true, remap = true, desc = "Comment line (Ctrl+/)" })
map("n", "<C-/>", if_editable("gcc"), { expr = true, remap = true, desc = "Comment line (Ctrl+/)" })
map("v", "<C-_>", if_editable("gc"), { expr = true, remap = true, desc = "Comment" })
map("v", "<C-/>", if_editable("gc"), { expr = true, remap = true, desc = "Comment" })
-- Ctrl+' (or Ctrl+`): the terminal panel, like VS Code (F5 runs in its Run tab)
for _, k in ipairs({ "<C-`>", "<C-'>" }) do
  map({ "n", "i", "t" }, k, function() require("runner").panel_toggle() end, { desc = "Terminal panel (Ctrl+')" })
end
for _, k in ipairs({ "<C-S-'>", '<C-">', "<C-S-`>", "<C-~>" }) do
  map({ "n", "i", "t" }, k, function() require("runner").new_terminal() end, { desc = "New terminal tab (Ctrl+Shift+')" })
end
map("t", "<C-PageDown>", function() require("runner").next_tab(1) end, { desc = "Next terminal tab" })
map("t", "<C-PageUp>", function() require("runner").next_tab(-1) end, { desc = "Previous terminal tab" })
map({ "n", "i" }, "<F2>", vim.lsp.buf.rename, { desc = "Rename symbol" })
map("n", "<F12>", vim.lsp.buf.definition, { desc = "Go to definition" })
map({ "n", "i" }, "<C-.>", vim.lsp.buf.code_action, { desc = "Quick fix" })
-- with word wrap the arrows in insert mode move by screen lines too (LazyVim does it for normal / visual)
map("i", "<Down>", "<Cmd>normal! gj<CR>", { desc = "Down (screen line)" })
map("i", "<Up>", "<Cmd>normal! gk<CR>", { desc = "Up (screen line)" })
map("v", "<Tab>", if_editable(">gv"), { expr = true, desc = "Indent" })
map("v", "<S-Tab>", if_editable("<gv"), { expr = true, desc = "Unindent" })
-- Diff
-- one diff at a time: Space g d opens it or jumps to the open one; Space g D / q closes all
local function diff_tabs()
  local tabs = {}
  for _, tp in ipairs(vim.api.nvim_list_tabpages()) do
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tp)) do
      if vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w)):match("^diffview://") then
        table.insert(tabs, tp)
        break
      end
    end
  end
  return tabs
end
_G.DiffCloseAll = function()
  for _, tp in ipairs(diff_tabs()) do
    if vim.api.nvim_tabpage_is_valid(tp) then
      vim.api.nvim_set_current_tabpage(tp)
      vim.cmd("DiffviewClose")
    end
  end
end
-- diffview works in the repo of the working folder and fails with an error popup outside one:
-- take the repo of the current file (or of the folder) and only a short note when there is none
local function diffview(cmd)
  local r = require("gitui").root()
  if r then vim.cmd(cmd .. " -C" .. vim.fn.fnameescape(r)) end
  return r
end
map("n", "<leader>gd", function()
  local tabs = diff_tabs()
  if #tabs > 0 then
    vim.api.nvim_set_current_tabpage(tabs[1])
  elseif not diffview("DiffviewOpen") then
    return
  end
  for _, ms in ipairs({ 200, 600, 1500, 3000 }) do
    vim.defer_fn(function() if _G.HiddenCursorCheck then HiddenCursorCheck() end end, ms)
  end
end, { desc = "Diff: all changes" })
map("n", "<leader>gD", function() DiffCloseAll() end, { desc = "Diff: close" })
map("n", "<leader>gf", function() diffview("DiffviewFileHistory " .. vim.fn.fnameescape(vim.fn.expand("%:p"))) end, { desc = "File history" })
-- Review marks: important parts of the changes, from .nvim/review.json (see REVIEW.md)
map("n", "]r", function() require("review.buf").jump(1) end, { desc = "Next review mark" })
map("n", "[r", function() require("review.buf").jump(-1) end, { desc = "Previous review mark" })
map("n", "<leader>gm", function() require("review").picker() end, { desc = "Review marks (list)" })
vim.api.nvim_create_user_command("ReviewMarks", function() require("review").picker() end, { desc = "Review marks" })
vim.api.nvim_create_user_command("ReviewQuickfix", function() require("review").quickfix() end, { desc = "Review marks to quickfix" })
-- Theme
map("n", "<leader>ut", function() require("theme").pick() end, { desc = "Choose theme" })
-- Quit like in VS Code (asks whether to save unsaved files)
map({ "n", "i", "v" }, "<C-q>", "<cmd>qa<cr>", { desc = "Quit (Ctrl+Q)" })
-- Commands after : in the Ukrainian layout: :й = :q, :ц = :w, :цй = :wq
for ua, en in pairs({ ["й"] = "q", ["ц"] = "w", ["цй"] = "wq", ["цйф"] = "wqa", ["йф"] = "qa", ["ч"] = "x" }) do
  vim.cmd(("cnoreabbrev <expr> %s getcmdtype() == ':' && getcmdline() ==# '%s' ? '%s' : '%s'"):format(ua, ua, en, ua))
end

-- Ctrl/Alt shortcuts also work in the Ukrainian layout (Ctrl+і = Ctrl+S, Alt+х = Alt+[ ...).
-- The key is swapped before nvim looks up mappings, so built-in Ctrl commands work too.
do
  local tr = require("ualayout").map
  local ns = vim.api.nvim_create_namespace("ua_ctrl")
  vim.on_key(function(_, typed)
    if not typed or typed == "" then return end
    local k = vim.fn.keytrans(typed)
    local mods, ch = k:match("^<([CMAS%-]+%-)(.+)>$")
    if not mods or not tr[ch] then return end
    local e = tr[ch]
    if e == "<" then e = "lt" end
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<" .. mods .. e .. ">", true, true, true), "m", false)
    return ""
  end, ns)
end

-- Run the current file (F5) / Claude Code panel (F6, same as Space a c)
map({ "n", "i", "t" }, "<F5>", function() require("runner").run() end, { desc = "Run project (F5)" })
map({ "n", "i", "t" }, "<S-F5>", function() require("runner").stop() end, { desc = "Stop (Shift+F5)" })
map({ "n", "i", "t" }, "<F17>", function() require("runner").stop() end, { desc = "which_key_ignore" })
map("n", "<leader>r", "", { desc = "+run" })
map("n", "<leader>rr", function() require("runner").run() end, { desc = "Run project" })
map({ "n", "i", "t" }, "<F7>", function() require("runner").toggle() end, { desc = "Run output: collapse / expand (F7)" })
map("n", "<leader>rt", function() require("runner").toggle() end, { desc = "Output: collapse / expand" })
map("n", "<leader>rs", function() require("runner").stop() end, { desc = "Stop" })
map("n", "<leader>rc", function() require("runner").run({ choose = true }) end, { desc = "Choose what to run / custom command" })
-- F6 shows / hides the Claude panel from anywhere, also from inside Claude (Esc belongs to Claude there).
-- Hiding keeps the session running (F6 again returns to the same chat) and puts the cursor back in the code;
-- to leave the panel open, click into the code
map({ "n", "i", "t" }, "<F6>", function()
  local cbuf
  if package.loaded["claudecode"] then
    local ok, b = pcall(function() return require("claudecode.terminal").get_active_terminal_bufnr() end)
    cbuf = ok and b or nil
  end
  local hiding = cbuf and #vim.fn.win_findbuf(cbuf) > 0
  local prev = vim.fn.win_getid(vim.fn.winnr("#"))
  vim.cmd("ClaudeCode")
  if not hiding then return end
  local function is_code(w)
    return w ~= 0 and vim.api.nvim_win_is_valid(w) and vim.api.nvim_win_get_config(w).relative == ""
      and vim.bo[vim.api.nvim_win_get_buf(w)].buftype == ""
  end
  if is_code(vim.api.nvim_get_current_win()) then return end
  for _, w in ipairs({ prev, unpack(vim.api.nvim_tabpage_list_wins(0)) }) do
    if is_code(w) then
      vim.cmd("stopinsert")
      return vim.api.nvim_set_current_win(w)
    end
  end
end, { desc = "Claude Code: show / hide (F6)" })

-- Roll back changes (Claude's or your own) – easy-to-find names in the Space g menu
map("n", "<leader>gr", function() if editable() then require("gitsigns").reset_hunk() end end, { desc = "Revert hunk under cursor" })
map("n", "<leader>gR", function() if editable() then require("gitsigns").reset_buffer() end end, { desc = "Revert whole file" })
map("n", "<leader>gv", function() require("gitsigns").preview_hunk_inline() end, { desc = "Preview change under cursor" })

-- F1: cheat sheet (q / Esc closes)
map({ "n", "i" }, "<F1>", function()
  Snacks.win({
    file = vim.fn.stdpath("config") .. "/CHEATSHEET.md",
    width = 0.7, height = 0.85, border = "rounded", title = " Cheat sheet ",
    wo = { wrap = true, conceallevel = 2, spell = false },
    bo = { modifiable = false, filetype = "markdown" },
    keys = { q = "close", ["<Esc>"] = "close", ["й"] = "close" },
  })
end, { desc = "Cheat sheet (F1)" })

-- Settings menu (like Ctrl+, in VS Code)
map({ "n", "i" }, "<C-,>", function() require("usersettings").menu() end, { desc = "Settings (Ctrl+,)" })
map("n", "<leader>o", function() require("usersettings").menu() end, { desc = "Settings" })

-- Git like VS Code Source Control
map("n", "<leader>gs", function() require("gitui").panel() end, { desc = "Git panel (changes)" })
map("n", "<leader>gc", function() require("gitui").commit() end, { desc = "Commit (message by Claude)" })
map("n", "<leader>gb", function() require("gitui").branches() end, { desc = "Branches: switch / create" })
map("n", "<leader>gP", function() require("gitui").push() end, { desc = "Push" })
map("n", "<leader>gu", function() require("gitui").pull() end, { desc = "Pull" })

-- Editor font size (like VS Code): Ctrl+= / Ctrl+- / Ctrl+0 and Ctrl+mouse wheel
do
  local fs = function() return require("fontsize") end
  local modes = { "n", "i", "v", "t" }
  for _, k in ipairs({ "<C-=>", "<C-+>", "<C-S-=>", "<C-ScrollWheelUp>" }) do
    map(modes, k, function() fs().change(1) end, { desc = "Font bigger" })
  end
  for _, k in ipairs({ "<C-->", "<C-ScrollWheelDown>" }) do
    map(modes, k, function() fs().change(-1) end, { desc = "Font smaller" })
  end
  map(modes, "<C-0>", function() fs().reset() end, { desc = "Font default size" })
end

-- Markdown: reading view (full screen, pretty) and browser preview
map("n", "<leader>m", "", { desc = "+markdown" })
map("n", "<leader>mv", function()
  pcall(function() require("render-markdown").set(true) end)
  Snacks.zen({ win = { width = 110 }, toggles = { dim = false, git_signs = false, diagnostics = false, line_number = false } })
end, { desc = "Reading view (Esc/q — close)" })
map("n", "<leader>mp", "<cmd>MarkdownPreviewToggle<cr>", { desc = "Preview in browser" })

-- q only closes windows (diff, help, menus); it no longer starts macro recording by accident.
-- Macros: Shift+Q
map("n", "q", "<Nop>", { desc = "which_key_ignore" })
map("n", "Q", "q", { desc = "Record macro (Q, then a letter)" })

-- Ctrl+Up / Ctrl+Down: change the height only when there is a split above or below;
-- with a single window LazyVim's resize just grew an empty command line at the bottom
for key, d in pairs({ ["<C-Up>"] = "+2", ["<C-Down>"] = "-2" }) do
  map("n", key, function()
    if vim.fn.winnr("j") ~= vim.fn.winnr() or vim.fn.winnr("k") ~= vim.fn.winnr() then
      vim.cmd("resize " .. d)
    end
  end, { desc = d == "+2" and "Increase window height" or "Decrease window height" })
end

-- Links: Ctrl+click opens the link under the mouse (like VS Code);
-- Space j opens the link under the cursor, or else the last one printed in the terminal panel / this buffer
-- (e.g. http://localhost:5173 from "npm run dev")
local url_pat = "https?://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+"
local function url_at(line, col)
  local s, e = 1, nil
  while true do
    s, e = line:find(url_pat, s)
    if not s then return nil end
    if col >= s and col <= e then return (line:sub(s, e):gsub("[%.,;:'%)%]]+$", "")) end
    s = e + 1
  end
end
local function last_url(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  for i = #lines, 1, -1 do
    local found
    for u in lines[i]:gmatch(url_pat) do found = u end
    if found then return (found:gsub("[%.,;:'%)%]]+$", "")) end
  end
end
local function open_url(u)
  if not u then return vim.notify("No link found", vim.log.levels.WARN) end
  vim.ui.open(u)
  vim.notify("Opening " .. u, vim.log.levels.INFO, { title = "Link", timeout = 1500 })
end
local function open_link()
  local u = url_at(vim.api.nvim_get_current_line(), vim.fn.col("."))
  if not u then
    -- terminal panel first (that is where dev servers print their address), then the current buffer
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].buftype == "terminal" then u = last_url(b) if u then break end end
    end
    u = u or last_url(0)
  end
  open_url(u)
end
-- Mouse side buttons: back / forward through the places you were (jump list), like VS Code.
-- From the explorer / a terminal it acts in the code window you came from.
local function jump(key)
  return function()
    if vim.bo.buftype ~= "" and vim.bo.buftype ~= "help" then vim.cmd("wincmd p") end
    if vim.fn.mode() ~= "n" then vim.cmd("stopinsert") end
    pcall(vim.cmd, vim.api.nvim_replace_termcodes("normal! " .. vim.v.count1 .. key, true, false, true))
  end
end
map({ "n", "i", "v", "t" }, "<X1Mouse>", jump("<C-o>"), { desc = "Back (mouse side button)" })
map({ "n", "i", "v", "t" }, "<X2Mouse>", jump("<C-i>"), { desc = "Forward (mouse side button)" })

map("n", "<leader>j", open_link, { desc = "Open link in the browser" })
map("t", "<C-Space>j", open_link, { desc = "Open link in the browser" })
map({ "n", "i", "t" }, "<C-LeftMouse>", function()
  local m = vim.fn.getmousepos()
  if m.winid == 0 or m.line == 0 then return end
  local buf = vim.api.nvim_win_get_buf(m.winid)
  local line = vim.api.nvim_buf_get_lines(buf, m.line - 1, m.line, false)[1] or ""
  local u = url_at(line, m.column)
  if u then open_url(u) end
end, { desc = "Open link under the mouse" })

-- Space w: safe window actions only
map("n", "<leader>wh", "<C-w>h", { desc = "Go to the left window" })
map("n", "<leader>wj", "<C-w>j", { desc = "Go to the window below" })
map("n", "<leader>wk", "<C-w>k", { desc = "Go to the window above" })
map("n", "<leader>wl", "<C-w>l", { desc = "Go to the right window" })
map("n", "<leader>wv", "<C-w>v", { desc = "Split right" })
map("n", "<leader>ws", "<C-w>s", { desc = "Split below" })
map("n", "<leader>wd", "<C-w>c", { desc = "Close this window" })
map("n", "<leader>wo", "<C-w>o", { desc = "Keep only this window" })
map("n", "<leader>w=", "<C-w>=", { desc = "Equal sizes" })

-- Space h (or Ctrl+Space h from insert/terminal): back "home" from anywhere —
-- closes diff / terminals / Claude panel / splits / pop-ups, leaves the explorer + one code window
local function home()
  if vim.fn.mode() ~= "n" then vim.cmd("stopinsert") end
  pcall(function() DiffCloseAll() end)
  if #vim.api.nvim_list_tabpages() > 1 then pcall(vim.cmd, "tabfirst | tabonly") end
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(w).relative ~= "" then pcall(vim.api.nvim_win_close, w, false) end
  end
  local function is_code(b)
    return vim.api.nvim_buf_is_valid(b) and vim.bo[b].buftype == "" and vim.bo[b].buflisted
      and vim.api.nvim_buf_get_name(b) ~= ""
  end
  local code_win
  local cur = vim.api.nvim_get_current_win()
  if is_code(vim.api.nvim_win_get_buf(cur)) then code_win = cur end
  if not code_win then
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if is_code(vim.api.nvim_win_get_buf(w)) then code_win = w break end
    end
  end
  if code_win then
    vim.api.nvim_set_current_win(code_win)
  else
    -- no file on screen: take a normal window and show the last file
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.bo[vim.api.nvim_win_get_buf(w)].filetype ~= "neo-tree" then vim.api.nvim_set_current_win(w) break end
    end
    local alt = vim.fn.bufnr("#")
    local target = is_code(alt) and alt or nil
    if not target then
      for _, b in ipairs(vim.api.nvim_list_bufs()) do if is_code(b) then target = b break end end
    end
    if target then vim.api.nvim_win_set_buf(0, target) elseif vim.bo.buftype ~= "" then vim.cmd("enew") end
  end
  pcall(vim.cmd, "only")
  pcall(vim.cmd, "Neotree show")
end
map({ "n", "v" }, "<leader>h", home, { desc = "Home: explorer + code" })
map("t", "<C-Space>h", home, { desc = "Home: explorer + code" })

-- Ctrl+Backspace deletes the word before the cursor, Ctrl+Delete the word after it (like VS Code)
map({ "i", "c" }, "<C-BS>", "<C-w>", { desc = "Delete word before" })
map({ "i", "c" }, "<C-h>", "<C-w>", { desc = "Delete word before" }) -- terminals often send Ctrl+BS as Ctrl+H
map("i", "<C-Del>", "<C-o>dw", { desc = "Delete word after" })

-- Shift+Alt+F: format the file (or the selection), like VS Code
local function format() if editable() then LazyVim.format({ force = true }) end end
map({ "n", "v", "i" }, "<M-F>", format, { desc = "Format code" })
map({ "n", "v", "i" }, "<M-S-f>", format, { desc = "Format code" })
map({ "n", "v", "i" }, "<M-S-F>", format, { desc = "Format code" })

-- terminal panel tabs without PageUp/PageDown: inside the panel Ctrl+Tab / Ctrl+Shift+Tab switch
-- terminal tabs (in the code they switch file tabs), Alt+1…9 jump to a tab
map("t", "<C-Tab>", function() require("runner").next_tab(1) end, { desc = "Next terminal tab" })
map("t", "<C-S-Tab>", function() require("runner").next_tab(-1) end, { desc = "Previous terminal tab" })
for i = 1, 9 do
  map("t", "<M-" .. i .. ">", function() require("runner").select(i, true) end, { desc = "Terminal tab " .. i })
  -- in the code Alt+1…9 jump to a file tab by number (Alt+9 = the last one, like VS Code)
  map({ "n", "i", "v" }, "<M-" .. i .. ">", function()
    if vim.bo.filetype == "neo-tree" then vim.cmd("wincmd p") end
    vim.cmd(i == 9 and "BufferLineGoToBuffer -1" or ("BufferLineGoToBuffer " .. i))
  end, { desc = "File tab " .. i })
end
