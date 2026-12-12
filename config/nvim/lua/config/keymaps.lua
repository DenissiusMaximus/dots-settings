-- VS Code-style shortcuts (on top of LazyVim: Space opens a menu of all commands)
local map = vim.keymap.set
local S = function() return Snacks end

map({ "n", "i", "v" }, "<C-p>", function() S().picker.files() end, { desc = "Find file (Ctrl+P)" })
map({ "n", "i", "v" }, "<C-b>", "<cmd>Neotree toggle<cr>", { desc = "Toggle explorer (Ctrl+B)" })
map({ "n", "i", "v" }, "<C-e>", "<cmd>Neotree focus<cr>", { desc = "Focus explorer" })
map({ "n", "i" }, "<C-f>", function() S().picker.lines() end, { desc = "Search in file" })
map({ "n", "i" }, "<C-S-f>", function() S().picker.grep() end, { desc = "Search in project" })
map("n", "<leader>/", function() S().picker.grep() end, { desc = "Search in project" })
map({ "n", "i" }, "<C-z>", "<cmd>undo<cr>", { desc = "Undo" })
map({ "n", "i" }, "<C-y>", "<cmd>redo<cr>", { desc = "Redo" })
map("v", "<C-c>", '"+y', { desc = "Copy" })
map("i", "<C-v>", "<C-r>+", { desc = "Paste" })
map({ "n", "i" }, "<C-a>", "<esc>ggVG", { desc = "Select all" })
map({ "n", "i" }, "<C-w>", function() S().bufdelete() end, { desc = "Close tab" })
map({ "n", "i" }, "<C-Tab>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next tab" })
map({ "n", "i" }, "<C-S-Tab>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous tab" })
map("n", "<C-_>", "gcc", { remap = true, desc = "Comment line (Ctrl+/)" })
map("n", "<C-/>", "gcc", { remap = true, desc = "Comment line (Ctrl+/)" })
map("v", "<C-_>", "gc", { remap = true, desc = "Comment" })
map("v", "<C-/>", "gc", { remap = true, desc = "Comment" })
map("n", "<C-`>", function() S().terminal() end, { desc = "Terminal (Ctrl+`)" })
map("t", "<C-`>", "<cmd>close<cr>", { desc = "Hide terminal" })
map({ "n", "i" }, "<F2>", vim.lsp.buf.rename, { desc = "Rename symbol" })
map("n", "<F12>", vim.lsp.buf.definition, { desc = "Go to definition" })
map({ "n", "i" }, "<C-.>", vim.lsp.buf.code_action, { desc = "Quick fix" })
map("v", "<Tab>", ">gv", { desc = "Indent" })
map("v", "<S-Tab>", "<gv", { desc = "Unindent" })
-- Diff
map("n", "<leader>gd", "<cmd>DiffviewOpen<cr>", { desc = "Diff: all changes" })
map("n", "<leader>gD", "<cmd>DiffviewClose<cr>", { desc = "Diff: close" })
map("n", "<leader>gf", "<cmd>DiffviewFileHistory %<cr>", { desc = "Історія поточного файлу" })
-- Theme
map("n", "<leader>ut", function() require("theme").pick() end, { desc = "Вибрати тему" })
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

-- Run the current file (F5) / ask Claude Code (F6, same as Space a c)
map({ "n", "i", "t" }, "<F5>", function() require("runner").run() end, { desc = "Запустити проєкт (F5)" })
map({ "n", "i", "t" }, "<S-F5>", function() require("runner").stop() end, { desc = "Зупинити (Shift+F5)" })
map({ "n", "i", "t" }, "<F17>", function() require("runner").stop() end, { desc = "which_key_ignore" })
map("n", "<leader>r", "", { desc = "+запуск" })
map("n", "<leader>rr", function() require("runner").run() end, { desc = "Запустити проєкт" })
map("n", "<leader>rs", function() require("runner").stop() end, { desc = "Зупинити" })
map("n", "<leader>rc", function() require("runner").run({ choose = true }) end, { desc = "Вибрати, що запускати / своя команда" })
map({ "n", "i", "t" }, "<F6>", "<cmd>ClaudeCode<cr>", { desc = "Claude Code (F6)" })

-- Roll back changes (Claude's or your own) – easy-to-find names in the Space g menu
map("n", "<leader>gr", function() require("gitsigns").reset_hunk() end, { desc = "Відкотити шматок під курсором" })
map("n", "<leader>gR", function() require("gitsigns").reset_buffer() end, { desc = "Відкотити весь файл" })
map("n", "<leader>gv", function() require("gitsigns").preview_hunk_inline() end, { desc = "Показати зміну під курсором" })

-- F1: cheat sheet (q / Esc closes)
map({ "n", "i" }, "<F1>", function()
  Snacks.win({
    file = vim.fn.stdpath("config") .. "/CHEATSHEET.md",
    width = 0.7, height = 0.85, border = "rounded", title = " Шпаргалка ",
    wo = { wrap = true, conceallevel = 2, spell = false },
    bo = { modifiable = false, filetype = "markdown" },
    keys = { q = "close", ["<Esc>"] = "close", ["й"] = "close" },
  })
end, { desc = "Шпаргалка (F1)" })

-- Settings menu (like Ctrl+, in VS Code)
map({ "n", "i" }, "<C-,>", function() require("usersettings").menu() end, { desc = "Налаштування (Ctrl+,)" })
map("n", "<leader>o", function() require("usersettings").menu() end, { desc = "Налаштування" })

-- Git like VS Code Source Control
map("n", "<leader>gs", function() require("gitui").panel() end, { desc = "Панель Git (зміни)" })
map("n", "<leader>gc", function() require("gitui").commit() end, { desc = "Коміт (повідомлення пише Claude)" })
map("n", "<leader>gb", function() require("gitui").branches() end, { desc = "Гілки: перейти / створити" })
map("n", "<leader>gP", function() require("gitui").push() end, { desc = "Push" })
map("n", "<leader>gu", function() require("gitui").pull() end, { desc = "Pull (оновити)" })
