#!/bin/sh
# Keeps the list of nearby Wi-Fi networks fresh while a browser or maps app is open.
# NetworkManager stops scanning once connected, so after a few minutes it only knows
# the connected network and geolocation falls back to the IP address (several km off).
while :; do
    if pgrep -x 'firefox|gnome-maps' >/dev/null 2>&1; then
        nmcli device wifi rescan >/dev/null 2>&1
        sleep 45
    else
        sleep 10
    fi
done
