#!/bin/sh
# Reloads Hyprland when power saver is switched on or off, so that decorations.lua
# can pick light or full effects (Nexus -> Windows & look -> Power saver).
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hypr-power-effects.lock"
flock -n 9 || exit 0

state() { [ "$(powerprofilesctl get 2>/dev/null)" = power-saver ] && echo saver || echo normal; }

last=$(state)
gdbus monitor --system --dest org.freedesktop.UPower.PowerProfiles 9>&- | while read -r line; do
    case "$line" in *ActiveProfile*) ;; *) continue ;; esac
    now=$(state)
    [ "$now" = "$last" ] && continue
    last=$now
    sleep 0.3 # the daemon saves its state file, which decorations.lua reads
    hyprctl reload >/dev/null 2>&1 || exit 0
done
