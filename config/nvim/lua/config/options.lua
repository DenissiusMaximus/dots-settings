vim.g.ai_cmp = false            -- Copilot as ghost text (like VS Code), not in the menu
vim.g.lazyvim_picker = "snacks"
-- (mouse = "a", wrap off and confirm are LazyVim defaults already)
local o = vim.opt
o.mousemodel = "popup_setpos"   -- right click = context menu
o.clipboard = "unnamedplus"     -- shared system clipboard (LazyVim turns it off over SSH)
o.relativenumber = false        -- plain line numbers
o.scrolloff = 6

-- Soft wrap like VS Code "word wrap: on": long lines continue below on screen only (no line breaks
-- are inserted), split at word boundaries, the continuation keeps the indent and starts with ↪.
-- Switch in Ctrl+, (Word wrap) or per window with Space u w; diff mode keeps it (followwrap).
o.wrap = require("usersettings").get("wrap")
o.linebreak = true
o.breakindent = true
o.showbreak = "↪ "
o.diffopt:append("followwrap")

-- Commands also work in the Ukrainian layout (й = q, ш = i, ...)
o.langmap = require("ualayout").langmap()

-- No swap-file warnings: files are saved automatically instead (see autocmds.lua)
o.swapfile = false

-- arrows / Backspace at the start or end of a line move to the previous / next line (like VS Code)
o.whichwrap = "b,s,<,>,[,]"

-- Back / forward (mouse side buttons, Ctrl+O / Ctrl+I) like VS Code: going back and then jumping somewhere
-- new drops the "forward" places, and the view (scroll position) comes back too
o.jumpoptions = "stack,view"

-- Windows: PowerShell as the shell (terminal panel, F5 sends PowerShell syntax), pwsh 7 if installed.
-- Set by hand: LazyVim.terminal.setup is not loaded yet here and failed silently, leaving cmd.exe
if vim.fn.has("win32") == 1 then
  -- the Store alias of pwsh is not seen by nvim. The fixed path is checked first: a PATH search
  -- (executable("pwsh")) costs ~10 ms of every start
  local pwsh7 = "C:/Program Files/PowerShell/7/pwsh.exe"
  o.shell = (vim.uv.fs_stat(pwsh7) and pwsh7) or (vim.fn.executable("pwsh") == 1 and "pwsh") or "powershell"
  o.shellcmdflag = "-NoLogo -NoProfile -ExecutionPolicy RemoteSigned -Command "
    .. "[Console]::InputEncoding=[Console]::OutputEncoding=[System.Text.UTF8Encoding]::new();"
    .. "$PSDefaultParameterValues['Out-File:Encoding']='utf8';"
  o.shellredir = '2>&1 | %%{ "$_" } | Out-File %s; exit $LastExitCode'
  o.shellpipe = '2>&1 | %%{ "$_" } | Tee-Object %s; exit $LastExitCode'
  o.shellquote = ""
  o.shellxquote = ""
end
