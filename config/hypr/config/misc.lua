hl.config({
    dwindle = {
        preserve_split = true,
    },
    general = {
        -- Allows tearing only for games that have the rule in windowrules.lua
        allow_tearing = S("games.tearing", false),
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
    misc = {
        col = {
            splash = CACHYLGREEN,
        },
        middle_click_paste = S("misc.middleClickPaste", false),
        enable_swallow = S("misc.swallow", true),
        swallow_regex = "(kitty|ghostty|[Kk]onsole|Alacritty|gnome-terminal|xfce[0-9]?-terminal)",
        vrr = S("misc.vrr", 3),
    },
    render = {
        direct_scanout = 2,
        -- Extra frame buffering when the GPU is too slow for the refresh rate (Nexus -> Windows & look)
        new_render_scheduling = S("render.newScheduling", true),
        -- Use the option below if you find games constantly black screening for a couple seconds whenever direct scanout enables/disables
        -- non_shader_cm = 0,
    },
    xwayland = {
        force_zero_scaling = true
    },
})
