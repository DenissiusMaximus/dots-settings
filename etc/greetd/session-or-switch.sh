#!/bin/sh
# Обгортка запуску сесії з грітера: якщо цей користувач уже має графічну
# сесію на іншому VT, переходимо в неї замість запуску другої.
uid=$(id -u)
for s in $(loginctl list-sessions --no-legend 2>/dev/null | awk -v u="$uid" '$2 == u { print $1 }'); do
    [ "$s" = "${XDG_SESSION_ID:-}" ] && continue
    class=$(loginctl show-session "$s" -p Class --value 2>/dev/null)
    type=$(loginctl show-session "$s" -p Type --value 2>/dev/null)
    vt=$(loginctl show-session "$s" -p VTNr --value 2>/dev/null)
    [ "$class" = user ] || continue
    [ "$type" = wayland ] || [ "$type" = x11 ] || continue
    [ -n "$vt" ] && [ "$vt" != 0 ] && [ "$vt" != "${XDG_VTNR:-}" ] || continue
    if busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 \
        org.freedesktop.login1.Seat SwitchTo u "$vt" >/dev/null 2>&1; then
        # пароль щойно введено в грітері, тож знімаємо блокування тієї сесії
        timeout 3 caelestia shell lock unlock >/dev/null 2>&1 || true
        exit 0
    fi
done
exec "$@"
