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

-- Windows: PowerShell 7 as the shell (terminal panel, F5), if installed
if vim.fn.has("win32") == 1 and vim.fn.executable("pwsh") == 1 then
  pcall(function() LazyVim.terminal.setup("pwsh") end)
end
