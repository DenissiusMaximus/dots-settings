#!/usr/bin/env bash
# SUPER + Q on a game: ask before closing, so a slip of the finger does not end the match.
# Called from binds.lua only for game windows (Nexus -> Displays & system, games.confirmClose).
win=$(hyprctl activewindow -j 2>/dev/null) || exit 0
addr=$(jq -r '.address // empty' <<<"$win")
[ -n "$addr" ] || exit 0
title=$(jq -r '.title // .class // "гру"' <<<"$win" | cut -c1-40)

# one dialog at a time
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hypr-close-window.lock"
flock -n 9 || exit 0

answer=$(printf '%s\n' "Ні, лишитись" "Так, закрити" |
    fuzzel --dmenu --only-match --lines 2 --width 30 --prompt "Закрити «$title»? ") || exit 0
[ "$answer" = "Так, закрити" ] || exit 0

# close only if the same window is still focused
[ "$(hyprctl activewindow -j | jq -r '.address // empty')" = "$addr" ] || exit 0
hyprctl dispatch 'hl.dsp.window.close()'
