#!/bin/sh
# Terminal opacity that matches the colour scheme (glassier with macos liquid). Called by the
# caelestia CLI after every scheme change (postHook in ~/.config/caelestia/cli.json) and by Nexus.
# Values: glass.<flavour>.terminalOpacity in settings.json (Nexus -> Windows & look).
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia"
OUT="$CFG/kitty/glass.conf"

style=$(jq -r 'if .name == "macos" then .flavour else "" end' "$STATE/scheme.json" 2>/dev/null)
case "$style" in
    liquid) def=0.6 ;;
    frosted) def=0.6 ;;
    *) style=default def=0.75 ;;
esac
op=$(jq -r --arg s "$style" --argjson d "$def" '.glass[$s].terminalOpacity // $d' "$CFG/hypr/settings.json" 2>/dev/null)
new="background_opacity ${op:-$def}"

[ "$(cat "$OUT" 2>/dev/null)" = "$new" ] && exit 0
echo "$new" > "$OUT"
pkill -USR1 -x kitty || exit 0
# Reloading resets the scheme colours of open terminals: send them again
sleep 0.4
for pid in $(pgrep -x kitty); do
    for tty in $(ps -o tty= --ppid "$pid" | sort -u); do
        case "$tty" in pts/*) [ -w "/dev/$tty" ] && cat "$STATE/sequences.txt" > "/dev/$tty" ;; esac
    done
done
