#!/usr/bin/env bash
# Safe, idempotent installer for Dell Inspiron 13z 5323 Alps Touchpad (ACPI\DLL055B)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"
REPO_ROOT="$(dirname "$PROJ_DIR")"
# shellcheck source=../../scripts/lib-dell5323-installer.sh
source "$REPO_ROOT/scripts/lib-dell5323-installer.sh"

QUIRK_SRC="$PROJ_DIR/configs/local-overrides.quirks"
XORG_SRC="$PROJ_DIR/configs/99-dell5323-touchpad.conf"
QUIRK_DST="/etc/libinput/local-overrides.quirks"
XORG_DST="/etc/X11/xorg.conf.d/99-dell5323-touchpad.conf"
MARKER_BEGIN="# >>> DELL-5323-ALPS-BEGIN >>>"
MARKER_END="# <<< DELL-5323-ALPS-END <<<"

dell5323_require_root
dell5323_check_platform
dell5323_check_hardware
dell5323_check_deps "awk,install,python3" "gsettings,libinput"
dell5323_manifest init

# 1. Install DMI-scoped libinput local-overrides.quirks (idempotent managed block, manifest-backed)
dell5323_install_managed_block "touchpad" "$QUIRK_DST" "$MARKER_BEGIN" "$MARKER_END" "$QUIRK_SRC"
echo "[OK] Installed DMI-scoped libinput quirks -> $QUIRK_DST"

# 2. Install optional Xorg libinput fallback (manifest-backed)
dell5323_install_file "touchpad" 0644 "$XORG_SRC" "$XORG_DST"
echo "[OK] Installed Xorg touchpad fallback -> $XORG_DST"

# 3. Apply GNOME user defaults (recording original values on first install for exact rollback)
if [ -n "${SUDO_USER:-}" ] && dell5323_user_bus_available "$SUDO_USER" && command -v gsettings >/dev/null 2>&1; then
    echo "[INFO] Applying GNOME touchpad defaults for $SUDO_USER (saving originals in manifest)..."
    dell5323_set_gsetting "touchpad" "$SUDO_USER" org.gnome.desktop.peripherals.touchpad tap-to-click true
    dell5323_set_gsetting "touchpad" "$SUDO_USER" org.gnome.desktop.peripherals.touchpad tap-and-drag true
    dell5323_set_gsetting "touchpad" "$SUDO_USER" org.gnome.desktop.peripherals.touchpad two-finger-scrolling-enabled true
    dell5323_set_gsetting "touchpad" "$SUDO_USER" org.gnome.desktop.peripherals.touchpad disable-while-typing true
    dell5323_set_gsetting "touchpad" "$SUDO_USER" org.gnome.desktop.peripherals.touchpad click-method "'areas'"
    dell5323_set_gsetting "touchpad" "$SUDO_USER" org.gnome.desktop.peripherals.touchpad speed 0.35
    echo "[OK] Verified GNOME tap-to-click: $(dell5323_run_as_user "$SUDO_USER" gsettings get org.gnome.desktop.peripherals.touchpad tap-to-click 2>/dev/null || echo unknown)"
fi

dell5323_manifest mark-component "touchpad" "$(date -Is)"

echo ""
echo "Project A installation complete. Log out and back in for libinput quirks to take full effect."
echo "  - Verify   : sudo bash $SCRIPT_DIR/probe-alps.sh"
echo "  - Rollback : sudo bash $SCRIPT_DIR/uninstall.sh"
