#!/bin/sh
# Runs when power saver is switched on or off:
#  - reloads Hyprland, so that decorations.lua picks light or full effects
#  - lowers the laptop screen brightness to powerSaver.maxBrightness and restores it afterwards
# Both are set in Nexus -> Windows & look -> Power saver.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hypr-power-effects.lock"
flock -n 9 || exit 0

CFG="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/settings.json"
SAVED="${XDG_STATE_HOME:-$HOME/.local/state}/hypr/saver-brightness"
mkdir -p "${SAVED%/*}"

state() { [ "$(powerprofilesctl get 2>/dev/null)" = power-saver ] && echo saver || echo normal; }
level() { brightnessctl -m -c backlight 2>/dev/null | head -n1 | cut -d, -f4 | tr -d '%'; }

# Through the shell first, so that its brightness slider stays in sync
set_level() {
    caelestia shell brightness setFor eDP-1 "$1%" >/dev/null 2>&1
    sleep 0.3
    [ "$(level)" = "$1" ] || brightnessctl -q -c backlight set "$1%"
}

dim() {
    max=$(jq -r '.powerSaver.maxBrightness // 35' "$CFG" 2>/dev/null)
    case "$max" in ''|*[!0-9]*) max=35 ;; esac
    cur=$(level)
    [ -n "$cur" ] && [ "$max" -lt 100 ] && [ "$cur" -gt "$max" ] || return 0
    echo "$cur $max" > "$SAVED"
    set_level "$max"
}

# Restores only if the brightness was not changed by hand meanwhile
undim() {
    [ -f "$SAVED" ] || return 0
    read -r old max < "$SAVED"
    rm -f "$SAVED"
    cur=$(level)
    [ -n "$cur" ] && [ "$cur" -ge $((max - 1)) ] && [ "$cur" -le $((max + 1)) ] && set_level "$old"
    return 0
}

last=$(state)
[ "$last" = normal ] && undim
gdbus monitor --system --dest org.freedesktop.UPower.PowerProfiles 9>&- | while read -r line; do
    case "$line" in *ActiveProfile*) ;; *) continue ;; esac
    now=$(state)
    [ "$now" = "$last" ] && continue
    last=$now
    if [ "$now" = saver ]; then dim; else undim; fi
    sleep 0.3 # the daemon saves its state file, which decorations.lua reads
    hyprctl reload >/dev/null 2>&1 || exit 0
done
