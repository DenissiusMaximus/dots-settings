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
