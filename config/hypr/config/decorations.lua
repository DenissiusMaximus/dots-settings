-- Look and feel configuration
-- Values with S(...) are edited in Nexus (SUPER + Z -> Windows & look) / settings.json

-- Light effects while the power saver profile is on: opaque windows, no shadows, and blur
-- taken from the cached wallpaper instead of being redrawn every frame.
-- scripts/power-effects.sh reloads the config when the profile changes.
local function powerSaver()
    local f = io.open("/var/lib/power-profiles-daemon/state.ini", "r")
    if not f then return false end
    local text = f:read("a")
    f:close()
    return text:find("\nProfile=power-saver", 1, true) ~= nil
end
local light = S("powerSaver.lightEffects", true) and powerSaver()

-- Window borders: a colour scheme may bring its own (borderActive / borderInactive in its .txt,
-- e.g. the grey macos scheme); the other schemes keep the Cachy green ones.
local okScheme, scheme = pcall(require, "scheme.current")
if not okScheme or type(scheme) ~= "table" then scheme = {} end
local function border(key, default)
    local c = scheme[key]
    return c and ("rgba(" .. c .. "ff)") or default
end
local activeBorder   = border("borderActive")
local inactiveBorder = border("borderInactive", CACHYGRAY)

hl.config({
    general = {
        gaps_in = S("general.gapsIn", 2),
        gaps_out = S("general.gapsOut", 4),
        border_size = S("general.borderSize", 1),
        extend_border_grab_area = 10,
        resize_on_border = S("general.resizeOnBorder", true),
        col = {
            active_border = {
                colors = { activeBorder or CACHYLGREEN, border("borderInactive", CACHYDGREEN) },
                angle = 45,
            },
            inactive_border = inactiveBorder,
        },
    },
    group = {
        col = {
            border_active = activeBorder or CACHYLBLUE,
            border_inactive = inactiveBorder,
            border_locked_active = CACHYDBLUE,
            border_locked_inactive = CACHYGRAY,
        },
        groupbar = {
            col = {
                active = activeBorder or CACHYLGREEN,
                inactive = inactiveBorder,
                locked_active = CACHYDBLUE,
                locked_inactive = CACHYGRAY,
            },
        },
    },
    decoration = {
        dim_special = S("decoration.dimSpecial", 0.3),
        rounding = S("decoration.rounding", 10),
        active_opacity = light and 1 or S("decoration.activeOpacity", 0.95),
        inactive_opacity = light and 1 or S("decoration.inactiveOpacity", 0.85),
        fullscreen_opacity = 1,
        shadow = { enabled = not light },
        blur = {
            enabled = S("decoration.blur.enabled", true),
            size = S("decoration.blur.size", 5),
            passes = light and math.min(2, S("decoration.blur.passes", 4)) or S("decoration.blur.passes", 4),
            xray = light,
            -- macOS-like "vibrancy": keep the colours behind the glass vivid instead of dull
            vibrancy = S("decoration.blur.vibrancy", 0.5),
            brightness = S("decoration.blur.brightness", 0.95),
            contrast = 1.05,
            special = true,
        },
    },
})
