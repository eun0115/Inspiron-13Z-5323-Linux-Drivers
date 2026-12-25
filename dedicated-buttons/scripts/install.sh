#!/usr/bin/env bash
# Safe installer for Dell Inspiron 13z 5323 Dedicated Physical Buttons (DKMS module + daemon)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"
PKG_NAME="dell5323-buttons"
PKG_VER="0.1.0"
DKMS_SRC="/usr/src/${PKG_NAME}-${PKG_VER}"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo $0" >&2
    exit 1
fi

SYS_VENDOR="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || echo unknown)"
PROD_NAME="$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo unknown)"
echo "Detected hardware: $SYS_VENDOR / $PROD_NAME"
if [[ "$PROD_NAME" != *"5323"* && "${FORCE_INSTALL:-0}" != "1" ]]; then
    echo "ERROR: Hardware guard triggered — this installer targets Dell Inspiron 13z 5323 only." >&2
    exit 1
fi

if ! command -v dkms >/dev/null 2>&1; then
    echo "ERROR: dkms is not installed. Install build prerequisites first:" >&2
    echo "  sudo apt update && sudo apt install -y dkms build-essential linux-headers-\$(uname -r)" >&2
    exit 1
fi

echo "=== 1. Installing experimental DKMS ACPI PNP0C32 driver (${PKG_NAME}/${PKG_VER}) ==="
echo "Note: This standalone module does NOT modify Ubuntu's stock dell-wmi kernel driver."
if dkms status "${PKG_NAME}/${PKG_VER}" 2>/dev/null | grep -q "${PKG_NAME}"; then
    dkms remove "${PKG_NAME}/${PKG_VER}" --all || true
fi
rm -rf "$DKMS_SRC"
mkdir -p "$DKMS_SRC"
cp -f "$PROJ_DIR/src/dell5323_buttons.c" "$PROJ_DIR/src/Makefile" "$PROJ_DIR/src/dkms.conf" "$DKMS_SRC/"

dkms add -m "$PKG_NAME" -v "$PKG_VER"
dkms build -m "$PKG_NAME" -v "$PKG_VER"
dkms install -m "$PKG_NAME" -v "$PKG_VER"

echo "dell5323_buttons" > /etc/modules-load.d/dell5323-buttons.conf
modprobe dell5323_buttons || echo "[WARN] modprobe returned non-zero; check dmesg | grep dell5323"

echo "=== 2. Installing udev uaccess rule, config, daemon, and systemd user service ==="
install -D -m 0644 "$PROJ_DIR/configs/99-dell5323-buttons-input.rules" /etc/udev/rules.d/99-dell5323-buttons-input.rules
udevadm control --reload-rules
udevadm trigger --subsystem-match=input || true

if [ ! -f /etc/dell5323-buttons.conf ]; then
    install -D -m 0644 "$PROJ_DIR/configs/dell5323-buttons.conf" /etc/dell5323-buttons.conf
fi
install -D -m 0755 "$PROJ_DIR/src/dell5323-buttons-daemon.py" /usr/local/bin/dell5323-buttons-daemon
install -D -m 0755 "$PROJ_DIR/src/dell5323-button-config.py" /usr/local/bin/dell5323-button-config
install -D -m 0644 "$PROJ_DIR/configs/dell5323-buttons.service" /etc/systemd/user/dell5323-buttons.service

if [ -n "${SUDO_USER:-}" ]; then
    USER_UID="$(id -u "$SUDO_USER")"
    if [ -S "/run/user/$USER_UID/bus" ]; then
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            systemctl --user daemon-reload || true
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            systemctl --user enable --now dell5323-buttons.service || true
    fi
fi

echo ""
echo "Installation complete!"
echo "  - Inspect kernel log : dmesg | grep -i dell5323"
echo "  - Inspect daemon log : journalctl --user -u dell5323-buttons.service -f"
echo "  - Customize actions  : ~/.config/dell5323-buttons.conf"
echo "  - Full safe rollback : sudo bash $SCRIPT_DIR/uninstall.sh"
