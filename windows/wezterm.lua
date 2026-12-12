-- WezTerm for the Neovim setup on Windows (written by windows/setup-nvim.ps1)
local wezterm = require("wezterm")
local act = wezterm.action
local config = wezterm.config_builder()

config.default_prog = { "pwsh.exe", "-NoLogo" }
config.font = wezterm.font("JetBrainsMono Nerd Font")
config.font_size = 11
-- no ligatures: != !== => -> stay as separate characters
config.harfbuzz_features = { "calt=0", "clig=0", "liga=0" }
config.color_scheme = "Catppuccin Mocha"
config.window_padding = { left = 4, right = 4, top = 4, bottom = 0 }
config.hide_tab_bar_if_only_one_tab = true

-- all key combos reach nvim exactly (Ctrl+Tab, Ctrl+', Ctrl+Shift+', Ctrl+Backspace, Shift+Alt+F, …),
-- like kitty on Linux
config.enable_kitty_keyboard = true
config.keys = {
  { key = "Tab", mods = "CTRL", action = act.DisableDefaultAssignment },
  { key = "Tab", mods = "CTRL|SHIFT", action = act.DisableDefaultAssignment },
  -- WezTerm's own tabs: Ctrl+Shift+T new, Ctrl+Shift+PageUp/Down switch (defaults)
}

-- editor font size: Ctrl+= / Ctrl+- / Ctrl+0 (WezTerm defaults) and Ctrl+mouse wheel
config.mouse_bindings = {
  { event = { Down = { streak = 1, button = { WheelUp = 1 } } }, mods = "CTRL", action = act.IncreaseFontSize },
  { event = { Down = { streak = 1, button = { WheelDown = 1 } } }, mods = "CTRL", action = act.DecreaseFontSize },
}

return config
