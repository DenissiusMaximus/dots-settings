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

-- Glass material of the scheme (glassStyle in its .txt): 000001 = macos liquid, 000002 = macos frosted.
-- Other schemes use the plain blur below. Edited in Nexus -> Windows & look -> Liquid / Frosted glass.
local glass = ({ ["000001"] = "liquid", ["000002"] = "frosted" })[scheme.glassStyle or ""]

local activeColours = { activeBorder or CACHYLGREEN, border("borderInactive", CACHYDGREEN) }
local shadow = { enabled = not light }
local blur = {
    enabled = S("decoration.blur.enabled", true),
    size = S("decoration.blur.size", 5),
    passes = S("decoration.blur.passes", 4),
    -- macOS-like "vibrancy": keep the colours behind the glass vivid instead of dull
    vibrancy = S("decoration.blur.vibrancy", 0.5),
    brightness = S("decoration.blur.brightness", 0.95),
    contrast = 1.05,
    variant = "kawase",
}

if glass == "liquid" then
    -- Lens: the backdrop bends at the window edges, with a specular rim lit from the top left
    activeColours = { "rgba(ffffffcc)", "rgba(ffffff30)", "rgba(ffffff85)" }
    inactiveBorder = "rgba(ffffff38)"
    shadow = { enabled = not light, range = 24, render_power = 3, color = "rgba(00000059)" }
    blur.size = S("glass.liquid.blurSize", 4)
    blur.passes = 3
    blur.vibrancy = 0.6
    blur.brightness = S("glass.liquid.brightness", 0.65)
    if not light then
        blur.variant = "acrylic"
        blur.acrylic = {
            refraction = S("glass.liquid.refraction", 40),
            bulb = S("glass.liquid.edge", 44),
            clarity = S("glass.liquid.clarity", 0.1),
            aberration = S("glass.liquid.aberration", 0.12),
            tint = "rgba(e8e8ed14)",
        }
    end
elseif glass == "frosted" then
    -- No lens: only a soft wide blur, dimmed so that text stays easy to read
    activeColours = { "rgba(ffffff3d)" }
    inactiveBorder = "rgba(ffffff1f)"
    shadow = { enabled = not light, range = 18, render_power = 3, color = "rgba(00000066)" }
    blur.size = S("glass.frosted.blurSize", 9)
    blur.vibrancy = 0.35
    blur.brightness = 1 - S("glass.frosted.dim", 0.3)
    blur.contrast = 0.95
end

-- Dimming is meant for the dark variants: on a light background it only looks dirty
local lightScheme = (tonumber((scheme.background or "00"):sub(1, 2), 16) or 0) > 127
if glass and lightScheme then blur.brightness = 1.05 end
if light then blur.passes = math.min(2, blur.passes) end
blur.xray = light
blur.special = true

hl.config({
    general = {
        gaps_in = S("general.gapsIn", 2),
        gaps_out = S("general.gapsOut", 4),
        border_size = S("general.borderSize", 1),
        extend_border_grab_area = 10,
        resize_on_border = S("general.resizeOnBorder", true),
        col = {
            active_border = {
                colors = activeColours,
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
        shadow = shadow,
        blur = blur,
    },
})
