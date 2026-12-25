#!/usr/bin/env bash
# Safe rollback / uninstaller for Dell Inspiron 13z 5323 Dedicated Physical Buttons
set -euo pipefail

PKG_NAME="dell5323-buttons"
PKG_VER="0.1.0"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo $0" >&2
    exit 1
fi

if [ -n "${SUDO_USER:-}" ]; then
    USER_UID="$(id -u "$SUDO_USER")"
    if [ -S "/run/user/$USER_UID/bus" ]; then
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            systemctl --user disable --now dell5323-buttons.service 2>/dev/null || true
    fi
fi

modprobe -r dell5323_buttons 2>/dev/null || true
if command -v dkms >/dev/null 2>&1; then
    dkms remove "${PKG_NAME}/${PKG_VER}" --all 2>/dev/null || true
fi

rm -rf "/usr/src/${PKG_NAME}-${PKG_VER}"
rm -f /etc/modules-load.d/dell5323-buttons.conf
rm -f /etc/udev/rules.d/99-dell5323-buttons-input.rules
rm -f /etc/systemd/user/dell5323-buttons.service
rm -f /usr/local/bin/dell5323-buttons-daemon
rm -f /usr/local/bin/dell5323-button-config
rm -f /etc/dell5323-buttons.conf

udevadm control --reload-rules 2>/dev/null || true
echo "[OK] Completely removed dell5323_buttons DKMS module, udev rule, and userspace daemon."
