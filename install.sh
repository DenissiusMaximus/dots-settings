#!/usr/bin/env bash
# Відновлює налаштування на CachyOS.
# Можна запускати і на свіжій, і на вже налаштованій системі: ставить лише те,
# чого бракує, однакові файли пропускає, а змінені замінює, зберігаючи старі
# версії в ~/.config-backup/<дата>.
set -euo pipefail
cd "$(dirname "$0")"

BACKUP="$HOME/.config-backup/$(date +%F_%H%M%S)"

echo "==> Оновлення системи"
sudo pacman -Syu --noconfirm

echo "==> Пакети з репозиторіїв"
command -v paru  >/dev/null || sudo pacman -S --needed --noconfirm paru
command -v rsync >/dev/null || sudo pacman -S --needed --noconfirm rsync
# лише ті, що є в репо і ще не встановлені
missing="$(comm -12 <(sort -u packages/repo.txt) <(pacman -Slq | sort -u) \
    | comm -23 - <(pacman -Qq | sort -u))"
if [ -n "$missing" ]; then
    echo "$missing" | sudo pacman -S --needed --noconfirm - || echo "   (деякі пакети не встановились, пропускаю)"
else
    echo "   усе вже встановлено"
fi

echo "==> Пакети з AUR"
if [ -s packages/aur.txt ]; then
    missing="$(comm -23 <(sort -u packages/aur.txt) <(pacman -Qq | sort -u))"
    if [ -n "$missing" ]; then
        echo "$missing" | paru -S --needed --noconfirm - || echo "   (деякі AUR-пакети не встановились, пропускаю)"
    else
        echo "   усе вже встановлено"
    fi
fi

# Копіює вміст $1 у $2: додає відсутні файли, однакові пропускає, змінені
# замінює (стара версія — у $3). Зайві файли в $2 не чіпає.
sync_dir() {
    local src="$1" dst="$2" bak="$3" sudo="${4:-}" own=()
    # системні файли мають належати root, а не власнику репозиторію
    [ -n "$sudo" ] && own=(--no-owner --no-group)
    $sudo mkdir -p "$dst"
    $sudo rsync -a "${own[@]}" --checksum --backup --backup-dir="$bak" "$src/" "$dst/"
}

echo "==> Конфіги (змінені файли збережено в $BACKUP)"
sync_dir config "$HOME/.config" "$BACKUP/config"
sync_dir home   "$HOME"         "$BACKUP/home"
[ -d etc ] && sync_dir etc /etc "$BACKUP/etc" sudo

echo "==> Git: .nvim/ (позначки рев'ю з nvim) ніколи не потрапляє в коміти"
# у глобальний файл винятків: core.excludesFile, якщо задано, інакше типовий для git
# ${XDG_CONFIG_HOME:-~/.config}/git/ignore; рядок додається один раз
ignore="$(git config --global core.excludesFile || true)"
ignore="${ignore/#\~/$HOME}"
[ -n "$ignore" ] || ignore="${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore"
mkdir -p "$(dirname "$ignore")"
touch "$ignore"
if ! grep -qxF '.nvim/' "$ignore"; then
    # файл без переносу в кінці: спершу перенос, щоб не дописати до останнього рядка
    [ -s "$ignore" ] && [ -n "$(tail -c1 "$ignore")" ] && echo >> "$ignore"
    echo '.nvim/' >> "$ignore"
fi

# Кладе блок config/agents/nvim.md (разом з маркерами) в інструкції агента $1: старий блок між маркерами
# замінюється, або блок дописується в кінець; решта файлу, його кінці рядків і порожній файл не чіпаються.
agent_block() {
    local file="$1" blk="$2" b='<!-- dots-settings:nvim:begin -->' e='<!-- dots-settings:nvim:end -->'
    local tmp nl=$'\n' crlf=
    mkdir -p "$(dirname "$file")"
    tmp="$(mktemp)"
    if [ -s "$file" ] && [ -n "$(head -n1 "$file" | tr -cd '\r')" ]; then crlf=1; nl=$'\r\n'; fi
    # блок із кінцями рядків файлу
    if [ -n "$crlf" ]; then sed 's/\r$//; s/$/\r/' "$blk" > "$tmp"; else sed 's/\r$//' "$blk" > "$tmp"; fi
    if [ -s "$file" ] && grep -qF "$b" "$file" && grep -qF "$e" "$file"; then
        local out; out="$(mktemp)"
        awk -v b="$b" -v e="$e" -v blk="$tmp" '
            BEGIN { while ((getline l < blk) > 0) block = block l "\n" }
            { line = $0; sub(/\r$/, "", line) }
            skip { if (index(line, e)) skip = 0; next }
            !done && index(line, b) { printf "%s", block; done = 1; if (!index(line, e)) skip = 1; next }
            { print }
        ' "$file" > "$out"
        cat "$out" > "$file"; rm -f "$out"
    else
        if [ -s "$file" ]; then
            [ -n "$(tail -c1 "$file")" ] && printf '%s' "$nl" >> "$file"
            [ -n "$(tail -n1 "$file" | tr -d '\r')" ] && printf '%s' "$nl" >> "$file"
        fi
        cat "$tmp" >> "$file"
    fi
    rm -f "$tmp"
}

echo "==> Агенти: як користуватись позначками рев'ю та артефактами (Claude Code, Codex, Copilot CLI)"
targets=("$HOME/.claude/CLAUDE.md")
[ -n "${CLAUDE_CONFIG_DIR:-}" ] && targets+=("$CLAUDE_CONFIG_DIR/CLAUDE.md")
targets+=("${CODEX_HOME:-$HOME/.codex}/AGENTS.md" "$HOME/.copilot/copilot-instructions.md" "$HOME/.agents/AGENTS.md")
declare -A seen=()
for t in "${targets[@]}"; do
    [ -n "${seen[$t]:-}" ] && continue
    seen[$t]=1
    agent_block "$t" config/agents/nvim.md
    echo "   $t"
done

echo "==> Патчі caelestia (далі pacman-хук застосовує їх сам після оновлень)"
[ -x /etc/caelestia-patches/apply.sh ] && sudo /etc/caelestia-patches/apply.sh || true
[ -x "$HOME/.config/quickshell/nexus-lite/build.sh" ] && "$HOME/.config/quickshell/nexus-lite/build.sh" || true

echo "==> Перемикання користувача (другий екран входу на VT2)"
if [ -f /etc/systemd/system/greetd-vt2.service ]; then
    sudo systemctl mask getty@tty2.service autovt@tty2.service 2>/dev/null || true
    sudo systemctl daemon-reload
    sudo systemctl enable greetd-vt2.service 2>/dev/null || true
    # грітер: уже відкриту сесію користувача показуємо замість запуску другої
    auth=/etc/xdg/quickshell/caelestia-greeter/services/AuthService.qml
    if [ -f "$auth" ] && ! grep -q session-or-switch "$auth"; then
        sudo sed -i 's|Greetd.launch(root.launchCommand, \[\], true);|Greetd.launch(["/etc/greetd/session-or-switch.sh"].concat(root.launchCommand), [], true);|' "$auth"
    fi
fi

echo "==> Сервіси"
while read -r s; do [ -n "$s" ] && sudo systemctl enable "$s" 2>/dev/null || true; done < packages/services.txt
while read -r s; do [ -n "$s" ] && systemctl --user enable "$s" 2>/dev/null || true; done < packages/user-services.txt

SH="$(cat packages/shell.txt 2>/dev/null || true)"
if [ -n "$SH" ] && command -v "$SH" >/dev/null && [ "$(basename "$SHELL")" != "$SH" ]; then
    chsh -s "$(command -v "$SH")" || echo "   (не вдалося змінити shell, пропускаю)"
fi

echo "==> Готово! Перезавантаж комп'ютер."
