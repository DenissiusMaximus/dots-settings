#!/bin/sh
# Precise geolocation on demand.
# NetworkManager stops scanning once connected, so after a few minutes it only knows the
# connected network and browser geolocation falls back to the IP address (several km off).
# This waits for Hyprland window events (no polling) and rescans Wi-Fi once when a maps
# page or app is focused or its title changes. At most one scan per 30 seconds.
SOCK="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
last=0
socat -u "UNIX-CONNECT:$SOCK" - | while IFS= read -r line; do
    case "$line" in
        activewindow\>\>*|windowtitlev2\>\>*) ;;
        *) continue ;;
    esac
    case "$line" in
        *"Google Maps"*|*"Google Карти"*|*"Карти Google"*|*OpenStreetMap*|*org.gnome.Maps*)
            now=$(date +%s)
            if [ $((now - last)) -ge 30 ]; then
                last=$now
                nmcli device wifi rescan >/dev/null 2>&1 &
            fi ;;
    esac
done
