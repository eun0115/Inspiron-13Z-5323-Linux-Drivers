#!/usr/bin/env bash
# Safe installer for Dell Inspiron 13z 5323 Alps Touchpad (ACPI\DLL055B) Linux config
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"
QUIRK_SRC="$PROJ_DIR/configs/local-overrides.quirks"
XORG_SRC="$PROJ_DIR/configs/99-dell5323-touchpad.conf"

QUIRK_DST="/etc/libinput/local-overrides.quirks"
XORG_DST="/etc/X11/xorg.conf.d/99-dell5323-touchpad.conf"
MARKER_BEGIN="# >>> DELL-5323-ALPS-BEGIN >>>"
MARKER_END="# <<< DELL-5323-ALPS-END <<<"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo $0" >&2
    exit 1
fi

# Verify target hardware (unless FORCE_INSTALL=1)
SYS_VENDOR="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || echo unknown)"
PROD_NAME="$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo unknown)"
echo "Detected hardware: $SYS_VENDOR / $PROD_NAME"
if [[ "$PROD_NAME" != *"5323"* && "${FORCE_INSTALL:-0}" != "1" ]]; then
    echo "ERROR: Hardware guard triggered — this installer targets Dell Inspiron 13z 5323 only." >&2
    echo "Set FORCE_INSTALL=1 only if intentionally testing on another machine." >&2
    exit 1
fi

# 1. Install libinput local-overrides.quirks safely (preserve existing user quirks)
mkdir -p /etc/libinput
if [ -f "$QUIRK_DST" ]; then
    cp -a "$QUIRK_DST" "${QUIRK_DST}.bak.$(date +%Y%m%d-%H%M%S)"
    # Strip previous managed block if re-installing
    awk -v b="$MARKER_BEGIN" -v e="$MARKER_END" '
        $0 == b { skip=1; next }
        $0 == e { skip=0; next }
        !skip { print }
    ' "$QUIRK_DST" > "${QUIRK_DST}.tmp"
    mv "${QUIRK_DST}.tmp" "$QUIRK_DST"
fi

{
    echo "$MARKER_BEGIN"
    cat "$QUIRK_SRC"
    echo "$MARKER_END"
} >> "$QUIRK_DST"
chmod 0644 "$QUIRK_DST"
echo "[OK] Installed libinput quirks into $QUIRK_DST"

# 2. Install optional Xorg libinput configuration
mkdir -p /etc/X11/xorg.conf.d
cp -f "$XORG_SRC" "$XORG_DST"
chmod 0644 "$XORG_DST"
echo "[OK] Installed Xorg touchpad config at $XORG_DST"

# 3. Apply matching GNOME user defaults if invoked via sudo by a desktop user
if [ -n "${SUDO_USER:-}" ] && command -v gsettings >/dev/null 2>&1; then
    USER_UID="$(id -u "$SUDO_USER")"
    if [ -S "/run/user/$USER_UID/bus" ]; then
        echo "[INFO] Applying GNOME touchpad defaults for user $SUDO_USER (tap-to-click, tap-and-drag, 2F scroll, DWT)..."
        run_gsettings() {
            sudo -u "$SUDO_USER" \
                XDG_RUNTIME_DIR="/run/user/$USER_UID" \
                DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
                gsettings "$@"
        }
        run_gsettings set org.gnome.desktop.peripherals.touchpad tap-to-click true || true
        run_gsettings set org.gnome.desktop.peripherals.touchpad tap-and-drag true || true
        run_gsettings set org.gnome.desktop.peripherals.touchpad two-finger-scrolling-enabled true || true
        run_gsettings set org.gnome.desktop.peripherals.touchpad disable-while-typing true || true
        run_gsettings set org.gnome.desktop.peripherals.touchpad click-method 'areas' || true
        run_gsettings set org.gnome.desktop.peripherals.touchpad speed 0.35 || true
        echo "[OK] Verified GNOME tap-to-click: $(run_gsettings get org.gnome.desktop.peripherals.touchpad tap-to-click 2>/dev/null || echo unknown)"
    fi
fi

echo ""
echo "Installation complete. Log out and back in (or reboot) for libinput quirks to take full effect."
echo "To verify: sudo bash $SCRIPT_DIR/probe-alps.sh"
echo "To rollback: sudo bash $SCRIPT_DIR/uninstall.sh"
