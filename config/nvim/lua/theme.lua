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
  -- darker than the terminal (setting "dim"): Normal gets one of these fixed colours, and kitty draws exactly these
  -- colours half-transparent (transparent_background_colors in kitty.conf, same list there)
  local level = M.dim[require("usersettings").get("dim")]
  if level then
    local hl = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
    hl.bg = level[vim.o.background == "light" and 2 or 1]
    vim.api.nvim_set_hl(0, "Normal", hl)
  end
  -- lualine's arrows between sections are coloured with the section background, black when there is none
  local arrow = level and level[vim.o.background == "light" and 2 or 1] or dim
  for _, name in ipairs(vim.fn.getcompletion("lualine_transitional_", "highlight")) do
    local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
    if hl.fg == 0 then
      hl.fg = arrow
      vim.api.nvim_set_hl(0, name, hl)
    end
  end
end
M.dim = {
  light = { "#0b0b0c", "#f4f4f5" },
  medium = { "#0b0b0d", "#f4f4f6" },
  strong = { "#0b0b0e", "#f4f4f7" },
}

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
  vim.api.nvim_create_user_command("Theme", M.pick, { desc = "Choose theme" })
end

return M
