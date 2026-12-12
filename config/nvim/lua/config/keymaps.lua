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
map("n", "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", { desc = "Diff: file history" })
-- Theme
map("n", "<leader>ut", function() require("theme").pick() end, { desc = "Вибрати тему" })
-- Quit like in VS Code (asks whether to save unsaved files)
map({ "n", "i", "v" }, "<C-q>", "<cmd>qa<cr>", { desc = "Quit (Ctrl+Q)" })
-- Commands after : in the Ukrainian layout: :й = :q, :ц = :w, :цй = :wq
for ua, en in pairs({ ["й"] = "q", ["ц"] = "w", ["цй"] = "wq", ["цйф"] = "wqa", ["йф"] = "qa", ["ч"] = "x" }) do
  vim.cmd(("cnoreabbrev <expr> %s getcmdtype() == ':' && getcmdline() ==# '%s' ? '%s' : '%s'"):format(ua, ua, en, ua))
end

-- Ctrl/Alt shortcuts also work in the Ukrainian layout (Ctrl+і = Ctrl+S, Alt+х = Alt+[ ...)
do
  local ua = vim.fn.split("йцукенгшщзхїфівапролджєячсмитьбю", "\\zs")
  local en = vim.fn.split("qwertyuiop[]asdfghjkl;'zxcvbnm,.", "\\zs")
  local modes = { "n", "i", "v", "o", "t", "c" }
  for i, u in ipairs(ua) do
    local e = en[i]
    if e:match("%a") then
      map(modes, "<C-" .. u .. ">", "<C-" .. e .. ">", { remap = true, desc = "which_key_ignore" })
    end
    map(modes, "<M-" .. u .. ">", "<M-" .. e .. ">", { remap = true, desc = "which_key_ignore" })
  end
end
