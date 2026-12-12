vim.g.ai_cmp = false            -- Copilot as ghost text (like VS Code), not in the menu
vim.g.lazyvim_picker = "snacks"
vim.g.lazyvim_explorer = "neo-tree"
local o = vim.opt
o.mouse = "a"                   -- mouse everywhere
o.mousemodel = "popup_setpos"   -- right click = context menu
o.clipboard = "unnamedplus"     -- shared system clipboard
o.relativenumber = false        -- plain line numbers
o.wrap = false
o.scrolloff = 6
o.confirm = true

-- Commands also work in the Ukrainian layout (й = q, ш = i, ...)
o.langmap = require("ualayout").langmap()

-- No swap-file warnings: files are saved automatically instead (see autocmds.lua)
o.swapfile = false

-- arrows / Backspace at the start or end of a line move to the previous / next line (like VS Code)
o.whichwrap = "b,s,<,>,[,]"

-- Windows: PowerShell as the shell (terminal panel, F5 sends PowerShell syntax), pwsh 7 if installed.
-- Set by hand: LazyVim.terminal.setup is not loaded yet here and failed silently, leaving cmd.exe
if vim.fn.has("win32") == 1 then
  local pwsh7 = "C:/Program Files/PowerShell/7/pwsh.exe" -- the Store alias of pwsh is not seen by nvim
  o.shell = vim.fn.executable("pwsh") == 1 and "pwsh" or vim.fn.executable(pwsh7) == 1 and pwsh7 or "powershell"
  o.shellcmdflag = "-NoLogo -NoProfile -ExecutionPolicy RemoteSigned -Command "
    .. "[Console]::InputEncoding=[Console]::OutputEncoding=[System.Text.UTF8Encoding]::new();"
    .. "$PSDefaultParameterValues['Out-File:Encoding']='utf8';"
  o.shellredir = '2>&1 | %%{ "$_" } | Out-File %s; exit $LastExitCode'
  o.shellpipe = '2>&1 | %%{ "$_" } | Tee-Object %s; exit $LastExitCode'
  o.shellquote = ""
  o.shellxquote = ""
end
