#!/bin/sh
# Перемикання користувача: перейти на інший VT входу (1 <-> 2).
# З аргументом "lock" спершу блокує поточну сесію.
if [ "${1:-}" = lock ]; then
    caelestia shell lock lock >/dev/null 2>&1 || noctalia msg session lock >/dev/null 2>&1 || true
fi
case "$(cat /sys/class/tty/tty0/active 2>/dev/null)" in
    tty1) target=2 ;;
    *)    target=1 ;;
esac
exec busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 \
    org.freedesktop.login1.Seat SwitchTo u "$target"
