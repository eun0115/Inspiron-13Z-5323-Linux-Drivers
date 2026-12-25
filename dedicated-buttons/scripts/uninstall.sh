#!/usr/bin/env bash
# Safe, manifest-driven rollback for Dell Inspiron 13z 5323 Dedicated Physical Buttons
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"
REPO_ROOT="$(dirname "$PROJ_DIR")"
# shellcheck source=../../scripts/lib-dell5323-installer.sh
source "$REPO_ROOT/scripts/lib-dell5323-installer.sh"

dell5323_require_root

if [ -f "$DELL5323_STATE_DIR/manifest.json" ]; then
    dell5323_rollback_component "buttons"
fi

# Legacy safety cleanup in case installed before centralized manifest existed
if [ -n "${SUDO_USER:-}" ] && dell5323_user_bus_available "$SUDO_USER"; then
    dell5323_run_as_user "$SUDO_USER" systemctl --user disable --now dell5323-buttons.service 2>/dev/null || true
    dell5323_run_as_user "$SUDO_USER" systemctl --user daemon-reload 2>/dev/null || true

    # Ensure GNOME custom keybinding slot is removed even on legacy pre-manifest installs
    if command -v gsettings >/dev/null 2>&1; then
        dell5323_run_as_user "$SUDO_USER" python3 - <<'PYEOF'
import ast, subprocess
SLOT = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dell5323-button3/"
BASE = "org.gnome.settings-daemon.plugins.media-keys"
SCHEMA = f"{BASE}.custom-keybinding:{SLOT}"
try:
    cur = subprocess.check_output(["gsettings", "get", BASE, "custom-keybindings"], text=True).strip()
    if cur.startswith("@as "):
        cur = cur[4:].strip()
    slots = list(ast.literal_eval(cur)) if cur else []
    if SLOT in slots:
        new_slots = [s for s in slots if s != SLOT]
        val = "@as []" if not new_slots else "[" + ", ".join(repr(s) for s in new_slots) + "]"
        subprocess.run(["gsettings", "set", BASE, "custom-keybindings", val], check=False)
        subprocess.run(["gsettings", "reset-recursively", SCHEMA], check=False)
except Exception:
    pass
PYEOF
    fi
fi

rm -f /etc/udev/hwdb.d/90-dell5323-buttons.hwdb
rm -f /etc/udev/rules.d/99-dell5323-buttons-input.rules
rm -f /etc/systemd/user/dell5323-buttons.service
rm -f /usr/local/bin/dell5323-buttons-daemon
rm -f /usr/local/bin/dell5323-button-config
rm -f /usr/local/bin/dell5323-run-button3
if [ -f /etc/dell5323-buttons.conf ] && [ ! -f "$DELL5323_STATE_DIR/manifest.json" ]; then
    rm -f /etc/dell5323-buttons.conf
fi

systemd-hwdb update 2>/dev/null || true
udevadm control --reload-rules 2>/dev/null || true
udevadm trigger --subsystem-match=input --sysname-match="event*" 2>/dev/null || true

echo "[OK] Project C rollback complete."
echo "Note: User button config ~/.config/dell5323-buttons.conf was preserved (remove manually if desired)."
echo "      Reboot to fully clear atkbd force_release state and any reverted group membership."
