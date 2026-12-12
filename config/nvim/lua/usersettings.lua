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
    update_in_insert = false,
    float = { border = "rounded", source = true },
  }
end

function M.apply(k)
  if not k or k == "hints" or k == "line_text" then vim.diagnostic.config(M.diagnostic_config()) end
  if not k or k == "inlay_hints" then pcall(vim.lsp.inlay_hint.enable, M.get("inlay_hints")) end
  if (not k or k == "copilot") and package.loaded["copilot"] then
    pcall(vim.cmd, M.get("copilot") and "Copilot enable" or "Copilot disable")
  end
end

-- ---------- menu ----------
local items = {
  { key = "hints", label = "Поради щодо коду («можна коротше / сучасніше»)",
    values = { "off", "normal", "all" },
    names = { off = "вимкнено", normal = "помірно (лише підкреслення)", all = "усі, з текстом" } },
  { key = "line_text", label = "Текст помилок у кінці рядка" },
  { key = "inlay_hints", label = "Підказки типів усередині коду" },
  { key = "copilot", label = "Copilot (сірі підказки)" },
  { key = "completion_auto", label = "Список підказок з'являється сам" },
  { key = "autosave", label = "Автозбереження" },
  { key = "explorer_on_start", label = "Провідник при запуску" },
  { key = "commit_ai", label = "Повідомлення коміту пише", values = { "claude", "off" },
    names = { claude = "Claude", off = "ніхто (пишу сам)" } },
  { key = "commit_lang", label = "Мова повідомлень коміту", values = { "en", "uk" },
    names = { en = "англійська", uk = "українська" } },
  { action = function() require("theme").pick() end, label = "Тема…" },
}

local function show(item)
  if item.action then return "" end
  local v = M.get(item.key)
  if item.values then return item.names[v] or tostring(v) end
  return v and "✓ так" or "✗ ні"
end

function M.menu()
  vim.ui.select(items, {
    prompt = "Налаштування (Enter — змінити)",
    format_item = function(i) return ("%-48s %s"):format(i.label, show(i)) end,
  }, function(item)
    if not item then return end
    if item.action then return item.action() end
    local v = M.get(item.key)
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

vim.api.nvim_create_user_command("Settings", M.menu, { desc = "Налаштування" })
return M
