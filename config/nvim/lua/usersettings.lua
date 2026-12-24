-- User settings (Ctrl+, or Space o): stored in ~/.config/nvim/settings.json
local M = {}
local file = vim.fn.stdpath("config") .. "/settings.json"

M.defaults = {
  hints = "normal",          -- code suggestions: "off" | "normal" | "all"
  line_text = true,          -- error/warning text at the end of the line
  inlay_hints = false,       -- grey type/parameter hints inside the code
  copilot = true,            -- grey Copilot suggestions
  completion_auto = true,    -- completion list pops up by itself while typing
  autosave = true,           -- save files automatically
  explorer_on_start = true,  -- open the explorer on start
  commit_ai = "claude",      -- who writes commit messages: "claude" | "off"
  commit_lang = "en",        -- commit message language: "en" | "uk"
  spell = false,             -- spell check in text / markdown / commit messages
  markdown_lint = false,     -- markdownlint style warnings in .md files
  font_delta = 0,            -- editor font size change in pt (Ctrl+= / Ctrl+- / Ctrl+0)
  transparent = false,       -- no editor background: the terminal's one (with its opacity) shows through
  dim = "off",               -- with transparent: background darker than the terminal's: "off" | "light" | "medium" | "strong" (kitty)
  wrap = true,               -- soft wrap: long lines continue below (on screen only, like VS Code "word wrap")
}

local cache
function M.all()
  if cache then return cache end
  local ok, data = pcall(function() return vim.json.decode(table.concat(vim.fn.readfile(file), "\n")) end)
  cache = vim.tbl_extend("force", vim.deepcopy(M.defaults), ok and type(data) == "table" and data or {})
  return cache
end
function M.get(k) return M.all()[k] end
function M.set(k, v)
  M.all()[k] = v
  local keys = vim.tbl_keys(cache)
  table.sort(keys)
  local lines = { "{" }
  for i, key in ipairs(keys) do
    table.insert(lines, ("  %s: %s%s"):format(vim.json.encode(key), vim.json.encode(cache[key]), i < #keys and "," or ""))
  end
  table.insert(lines, "}")
  vim.fn.writefile(lines, file)
  M.apply(k)
end

-- ---------- word wrap ----------
-- everywhere (code, diffs on both sides, git views, lists) except UIs with a fixed layout and terminals;
-- floating windows keep their own setting (hover docs wrap already)
local nowrap_ft = {
  ["neo-tree"] = true, DiffviewFiles = true, DiffviewFileHistory = true, lazy = true, mason = true,
  which_key = true, snacks_dashboard = true, snacks_picker_list = true, snacks_picker_input = true,
  snacks_layout_box = true,
}
local text_ft = { text = true, plaintex = true, typst = true, gitcommit = true, markdown = true }
function M.wrap_win(win)
  win = win or vim.api.nvim_get_current_win()
  if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_config(win).relative ~= "" then return end
  local buf = vim.api.nvim_win_get_buf(win)
  local ft = vim.bo[buf].filetype
  local on = vim.bo[buf].buftype ~= "terminal" and not nowrap_ft[ft] and (M.get("wrap") or text_ft[ft] == true)
  vim.wo[win].wrap = on
end

-- ---------- applying ----------
local S = vim.diagnostic.severity
function M.diagnostic_config()
  local h, text = M.get("hints"), M.get("line_text")
  local min = (h == "all") and S.HINT or S.WARN
  return {
    underline = { severity = { min = h == "off" and S.WARN or S.HINT } },
    virtual_text = text and { spacing = 2, source = "if_many", prefix = "●", severity = { min = min } } or false,
    signs = { severity = { min = h == "all" and S.HINT or S.WARN } },
    severity_sort = true,
    update_in_insert = true, -- like VS Code: a fixed error disappears while you type, not after Esc
    float = { border = "rounded", source = true },
  }
end

function M.apply(k)
  if not k or k == "hints" or k == "line_text" then vim.diagnostic.config(M.diagnostic_config()) end
  if not k or k == "wrap" then
    vim.o.wrap = M.get("wrap")
    for _, w in ipairs(vim.api.nvim_list_wins()) do M.wrap_win(w) end
  end
  if k == "transparent" or k == "dim" then require("theme").apply_transparent() end
  if not k or k == "inlay_hints" then pcall(vim.lsp.inlay_hint.enable, M.get("inlay_hints")) end
  if not k or k == "spell" then
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local ft = vim.bo[vim.api.nvim_win_get_buf(w)].filetype
      if vim.tbl_contains({ "text", "plaintex", "typst", "gitcommit", "markdown" }, ft) then vim.wo[w].spell = M.get("spell") end
    end
  end
  if k == "markdown_lint" then
    local ok, lint = pcall(require, "lint")
    if ok then
      if M.get("markdown_lint") then
        for _, b in ipairs(vim.api.nvim_list_bufs()) do
          if vim.bo[b].filetype == "markdown" then
            vim.api.nvim_buf_call(b, function() lint.try_lint("markdownlint-cli2") end)
          end
        end
      else
        vim.diagnostic.reset(lint.get_namespace("markdownlint-cli2"))
      end
    end
  end
  if k and k:match("^review_") and package.loaded["review"] then require("review").refresh_all() end
  if (not k or k == "copilot") and package.loaded["copilot"] then
    pcall(vim.cmd, M.get("copilot") and "Copilot enable" or "Copilot disable")
  end
end

-- ---------- menu ----------
local items = {
  { key = "hints", label = "Code suggestions (simplify / modernize)",
    values = { "off", "normal", "all" },
    names = { off = "off", normal = "moderate (underline only)", all = "all, with text" } },
  { key = "line_text", label = "Error text at end of line" },
  { key = "inlay_hints", label = "Inlay type hints" },
  { key = "copilot", label = "Copilot (grey suggestions)" },
  { key = "completion_auto", label = "Completion list pops up automatically" },
  { key = "wrap", label = "Word wrap (long lines continue below)" },
  { key = "autosave", label = "Auto save" },
  { key = "explorer_on_start", label = "Explorer on start" },
  { key = "spell", label = "Spell check in text / markdown" },
  { key = "markdown_lint", label = "Markdown style warnings (markdownlint)" },
  { key = "commit_ai", label = "Commit messages written by", values = { "claude", "off" },
    names = { claude = "Claude", off = "nobody (I write them)" } },
  { key = "commit_lang", label = "Commit message language", values = { "en", "uk" },
    names = { en = "English", uk = "Ukrainian" } },
  { action = function()
      vim.ui.select({ "Bigger  (Ctrl+= / Ctrl+wheel up)", "Smaller (Ctrl+- / Ctrl+wheel down)", "Default (Ctrl+0)" }, { prompt = "Editor font size" }, function(_, i)
        if i == 1 then require("fontsize").change(1) elseif i == 2 then require("fontsize").change(-1) elseif i == 3 then require("fontsize").reset() end
        if i then vim.schedule(M.menu) end
      end)
    end,
    label = "Editor font size…", value = function() local d = M.get("font_delta") or 0; return (d >= 0 and "+" or "") .. d .. " pt" end },
  { action = function() require("theme").pick() end, label = "Theme…" },
  { key = "transparent", label = "Transparent background (like the terminal)" },
  { key = "dim", label = "Darker transparent background (kitty)", values = { "off", "light", "medium", "strong" },
    names = { off = "off (same as the terminal)", light = "a little", medium = "medium", strong = "strong" } },
  -- + review marks settings per level, from lua/review (menu_items)
}

-- a setting that is not saved yet shows its default (review marks: the defaults are in lua/review)
local function value(item)
  local v = M.get(item.key)
  if v == nil then v = item.default end
  return v
end

local function show(item)
  if item.action then return item.value and item.value() or "" end
  local v = value(item)
  if item.values then return item.names[v] or tostring(v) end
  return v and "✓ on" or "✗ off"
end

function M.menu()
  local all = vim.list_extend(vim.list_slice(items), require("review").menu_items())
  vim.ui.select(all, {
    prompt = "Settings (Enter — change)",
    format_item = function(i) return ("%-48s %s"):format(i.label, show(i)) end,
  }, function(item)
    if not item then return end
    if item.action then return item.action() end
    local v = value(item)
    if item.values then
      local idx = 1
      for n, val in ipairs(item.values) do if val == v then idx = n end end
      v = item.values[idx % #item.values + 1]
    else
      v = not v
    end
    M.set(item.key, v)
    vim.schedule(M.menu) -- reopen so you can see / change more
  end)
end

vim.api.nvim_create_user_command("Settings", M.menu, { desc = "Settings" })
return M
