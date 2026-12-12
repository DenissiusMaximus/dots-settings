-- "System" theme: catppuccin with the desktop palette from Caelestia
local palette, mode = require("theme").system_palette()
local flavour = mode == "light" and "latte" or "mocha"
vim.g.system_theme_loading = true
require("catppuccin").setup({
  flavour = flavour,
  color_overrides = palette and { [flavour] = palette } or {},
  integrations = { neotree = true, blink_cmp = true, which_key = true, diffview = true },
})
require("catppuccin").load(flavour)
vim.g.system_theme_loading = false
vim.g.colors_name = "system"
