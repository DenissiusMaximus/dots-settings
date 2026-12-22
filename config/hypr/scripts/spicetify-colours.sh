#!/bin/sh
# Gives the Spotify "text" theme the colours of the current scheme. Called by the caelestia CLI
# after every scheme change (postHook in ~/.config/caelestia/cli.json).
# An open Spotify window picks them up after a restart.
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/spicetify"
SRC="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/theme/spicetify-text.ini"
SPICETIFY=$(command -v spicetify || echo "$HOME/.spicetify/spicetify")

[ -f "$SRC" ] && [ -d "$CFG/Themes/text" ] || exit 0
sed 's/#//g' "$SRC" > "$CFG/Themes/text/color.ini"
grep -Eq '^current_theme *= *text$' "$CFG/config-xpui.ini" || exit 0
[ -x "$SPICETIFY" ] && "$SPICETIFY" refresh -s >/dev/null 2>&1
exit 0
