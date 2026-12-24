-- Theme switching: Space u t (or :Theme). The choice is remembered.
local M = {}
local state = vim.fn.stdpath("data") .. "/theme.txt"
local scheme_file = vim.fn.expand("~/.local/state/caelestia/scheme.json")

M.list = {
  { "System (desktop colours)", "system" },
  { "Monokai Pro", "monokai-pro" },
  { "Monokai Pro Classic", "monokai-pro-classic" },
  { "Monokai Pro Octagon", "monokai-pro-octagon" },
  { "Monokai Pro Machine", "monokai-pro-machine" },
  { "Monokai Pro Ristretto", "monokai-pro-ristretto" },
  { "Monokai Pro Spectrum", "monokai-pro-spectrum" },
  { "Catppuccin Mocha", "catppuccin-mocha" },
  { "Tokyo Night", "tokyonight-night" },
}

function M.saved()
  local f = io.open(state, "r")
  if not f then return "system" end
  local name = vim.trim(f:read("*a"))
  f:close()
  return name ~= "" and name or "system"
end

-- Palette from Caelestia (~/.local/state/caelestia/scheme.json)
function M.system_palette()
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(scheme_file), "\n"))
  end)
  if not ok or not data or not data.colours then return nil end
  local c = data.colours
  local function h(k, fb) local v = c[k] or c[fb]; return v and ("#" .. v) or nil end
  return {
    rosewater = h("pink"), flamingo = h("pink"), pink = h("pink"), mauve = h("mauve"),
    red = h("red"), maroon = h("red"), peach = h("peach"), yellow = h("yellow"),
    green = h("green"), teal = h("teal"), sky = h("sky"), sapphire = h("sky"),
    blue = h("blue"), lavender = h("lavender"), text = h("text"),
    subtext1 = h("subtext0"), subtext0 = h("subtext0"),
    overlay2 = h("overlay0"), overlay1 = h("overlay0"), overlay0 = h("overlay0"),
    surface2 = h("surface1"), surface1 = h("surface1"), surface0 = h("surface0"),
    base = h("base"), mantle = h("mantle"), crust = h("crust"),
  }, data.mode
end

-- Transparent background (setting "transparent"): the editor has no background of its own, so the terminal's
-- background (with its opacity and blur) shows through, like in a plain terminal. Works with any theme.
-- Floating windows and menus keep the theme's background, they would be unreadable over the text.
local clear_bg = {
  "Normal", "NormalNC", "NormalSB", "SignColumn", "SignColumnSB", "FoldColumn", "LineNr", "CursorLineNr",
  "EndOfBuffer", "MsgArea", "WinSeparator", "VertSplit", "WinBar", "WinBarNC", "TabLineFill",
  "StatusLine", "StatusLineNC",
  "NeoTreeNormal", "NeoTreeNormalNC", "NeoTreeEndOfBuffer", "NeoTreeWinSeparator", "NeoTreeVertSplit",
  "NeoTreeTabInactive", "NeoTreeTabSeparatorInactive", "NeoTreeTabSeparatorActive",
  "DiffviewNormal", "DiffviewEndOfBuffer", "DiffviewWinSeparator", "DiffviewVertSplit",
  "BufferLineFill", "BufferLineBackground", "BufferLineSeparator", "BufferLineOffsetSeparator",
  "TreesitterContext", "TreesitterContextLineNumber",
}
-- groups made by plugins, by name: tabs of bufferline, the middle of lualine (the mode block keeps its colour)
local clear_pat = { "^BufferLine", "^lualine_[bcxy]_", "^lualine_transitional_.*_to_lualine_[bcxy]_", "^TabLine", "^NeoTreeTab",
  "^NeoTreeStatusLine" }
local function clear(name)
  local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
  if ok and hl and (hl.bg or hl.ctermbg) then
    hl.bg, hl.ctermbg = nil, nil
    vim.api.nvim_set_hl(0, name, hl)
  end
end
function M.transparent()
  if not require("usersettings").get("transparent") then return end
  for _, name in ipairs(clear_bg) do clear(name) end
  for _, name in ipairs(vim.fn.getcompletion("", "highlight")) do
    for _, pat in ipairs(clear_pat) do
      if name:match(pat) then clear(name) break end
    end
  end
  -- window borders: themes draw them almost in the background colour, which is a black line here
  local dim = vim.api.nvim_get_hl(0, { name = "LineNr", link = false }).fg
  if dim then
    for _, name in ipairs({ "WinSeparator", "VertSplit", "NeoTreeWinSeparator", "NeoTreeVertSplit", "DiffviewWinSeparator" }) do
      vim.api.nvim_set_hl(0, name, { fg = dim })
    end
  end
  -- lualine's arrows between sections are coloured with the section background, black when there is none
  local arrow = dim
  for _, name in ipairs(vim.fn.getcompletion("lualine_transitional_", "highlight")) do
    local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
    if hl.fg == 0 then
      hl.fg = arrow
      vim.api.nvim_set_hl(0, name, hl)
    end
  end
end
-- Darker than the other terminals (setting "dim"): this kitty window gets a higher background opacity while nvim is
-- open (kitty @ set-background-opacity, needs dynamic_background_opacity yes), padding included, so no edges show.
M.dim = { light = 0.84, medium = 0.9, strong = 0.95 }
local sock, kwin = vim.env.KITTY_LISTEN_ON, vim.env.KITTY_WINDOW_ID
local dimmed = false
function M.kitty_opacity(leaving)
  if not sock or not kwin or vim.fn.executable("kitty") == 0 then return end
  local st = require("usersettings")
  local v = not leaving and st.get("transparent") and M.dim[st.get("dim")] or nil
  if not v and not dimmed then return end
  dimmed = v ~= nil
  vim.fn.jobstart({ "kitty", "@", "--to", sock, "set-background-opacity", "--match", "id:" .. kwin, v and tostring(v) or "default" },
    { detach = true })
end

-- lualine theme: "auto", and with a transparent background the same without backgrounds in the middle sections
-- (lualine builds the groups of its components from the theme at any time, so they cannot be cleared afterwards)
function M.lualine()
  if not require("usersettings").get("transparent") then return "auto" end
  package.loaded["lualine.themes.auto"] = nil
  local t = vim.deepcopy(require("lualine.themes.auto"))
  for _, mode in pairs(t) do
    for _, sec in ipairs({ "b", "c", "x", "y" }) do
      if mode[sec] then mode[sec].bg = "None" end
    end
  end
  return t
end

-- after the setting changed: load the theme again (its ColorScheme event calls M.transparent)
function M.apply_transparent()
  if vim.g.colors_name then pcall(vim.cmd.colorscheme, vim.g.colors_name) end
end

function M.pick()
  local items = vim.list_extend(vim.deepcopy(M.list), { { "All themes… (with preview)", "__all" } })
  vim.ui.select(items, {
    prompt = "Theme",
    format_item = function(i) return (vim.g.colors_name == i[2] and "● " or "  ") .. i[1] end,
  }, function(choice)
    if not choice then return end
    if choice[2] == "__all" then return Snacks.picker.colorschemes() end
    vim.cmd.colorscheme(choice[2])
  end)
end

function M.setup()
  -- remember every theme change (including from Space u C)
  vim.api.nvim_create_autocmd("ColorScheme", {
    callback = function(ev)
      if ev.match and ev.match ~= "" then vim.fn.writefile({ ev.match }, state) end
      M.transparent()
      -- again after plugins that set their groups later (bufferline, neo-tree, lualine rebuilds its own on this event)
      vim.schedule(M.transparent)
      vim.defer_fn(M.transparent, 120)
      vim.defer_fn(M.kitty_opacity, 120)
    end,
  })
  -- the system theme follows desktop colour changes live
  -- (only where Caelestia is installed: on Windows the folder does not exist)
  local dir = vim.fn.fnamemodify(scheme_file, ":h")
  local w = vim.fn.isdirectory(dir) == 1 and (vim.uv or vim.loop).new_fs_event()
  if w then
    w:start(dir, {}, vim.schedule_wrap(function(_, fname)
      if fname == "scheme.json" and vim.g.colors_name == "system" then
        vim.defer_fn(function() vim.cmd.colorscheme("system") end, 150)
      end
    end))
  end
  -- kitty forgets the opacity when its config is reloaded (the desktop scheme changed)
  vim.api.nvim_create_autocmd({ "FocusGained", "VimResume" }, { callback = function() dimmed = true; M.kitty_opacity() end })
  vim.api.nvim_create_autocmd({ "VimLeavePre", "VimSuspend" }, { callback = function() M.kitty_opacity(true) end })
  vim.api.nvim_create_user_command("Theme", M.pick, { desc = "Choose theme" })
end

return M
