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
local ua = [[йцукенгшщзхїфівапролджєячсмитьбю]]
local en = [[qwertyuiop[]asdfghjkl;'zxcvbnm,.]]
local UA = [[ЙЦУКЕНГШЩЗХЇФІВАПРОЛДЖЄЯЧСМИТЬБЮ]]
local EN = [[QWERTYUIOP{}ASDFGHJKL:"ZXCVBNM<>]]
local function esc(s) return (s:gsub("([;,\\\"])", "\\%1")) end
o.langmap = esc(UA) .. ";" .. esc(EN) .. "," .. esc(ua) .. ";" .. esc(en)
