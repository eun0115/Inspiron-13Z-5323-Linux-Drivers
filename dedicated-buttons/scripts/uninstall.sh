#!/usr/bin/env bash
# Safe rollback / uninstaller for Dell Inspiron 13z 5323 Dedicated Physical Buttons
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo $0" >&2
    exit 1
fi

if [ -n "${SUDO_USER:-}" ]; then
    USER_UID="$(id -u "$SUDO_USER")"
    if [ -S "/run/user/$USER_UID/bus" ]; then
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user disable --now dell5323-buttons.service dell5323-osd.service 2>/dev/null || true
    fi
fi

rm -f /etc/udev/hwdb.d/90-dell5323-buttons.hwdb
rm -f /etc/udev/rules.d/99-dell5323-buttons-input.rules
rm -f /etc/systemd/user/dell5323-buttons.service
rm -f /etc/systemd/user/dell5323-osd.service
rm -f /usr/local/bin/dell5323-buttons-daemon
rm -f /usr/local/bin/dell5323-button-config
rm -f /usr/local/bin/dell5323-run-button3
rm -f /usr/local/bin/dell5323-osd
rm -f /etc/dell5323-buttons.conf

systemd-hwdb update 2>/dev/null || true
udevadm control --reload-rules 2>/dev/null || true
udevadm trigger --subsystem-match=input 2>/dev/null || true
echo "[OK] Completely removed Dell 5323 button hwdb, udev rules, daemon, and Instant Launch GUI."
