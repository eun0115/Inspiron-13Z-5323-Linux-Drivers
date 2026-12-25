#!/usr/bin/env bash
# Safe rollback / uninstaller for Dell Inspiron 13z 5323 Alps Touchpad config
set -euo pipefail

QUIRK_DST="/etc/libinput/local-overrides.quirks"
XORG_DST="/etc/X11/xorg.conf.d/99-dell5323-touchpad.conf"
MARKER_BEGIN="# >>> DELL-5323-ALPS-BEGIN >>>"
MARKER_END="# <<< DELL-5323-ALPS-END <<<"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo $0" >&2
    exit 1
fi

if [ -f "$QUIRK_DST" ]; then
    awk -v b="$MARKER_BEGIN" -v e="$MARKER_END" '
        $0 == b { skip=1; next }
        $0 == e { skip=0; next }
        !skip { print }
    ' "$QUIRK_DST" > "${QUIRK_DST}.tmp"
    if [ ! -s "${QUIRK_DST}.tmp" ] || ! grep -q '[^[:space:]]' "${QUIRK_DST}.tmp"; then
        rm -f "$QUIRK_DST" "${QUIRK_DST}.tmp"
        echo "[OK] Removed $QUIRK_DST (was empty after stripping Dell 5323 block)"
    else
        mv "${QUIRK_DST}.tmp" "$QUIRK_DST"
        chmod 0644 "$QUIRK_DST"
        echo "[OK] Stripped Dell 5323 block from $QUIRK_DST"
    fi
fi

if [ -f "$XORG_DST" ]; then
    rm -f "$XORG_DST"
    echo "[OK] Removed $XORG_DST"
fi

echo "Rollback complete. Log out and back in to restore default libinput behavior."
