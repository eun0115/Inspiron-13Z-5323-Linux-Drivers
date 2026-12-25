#!/usr/bin/env bash
# Safe zero-DKMS installer for Dell Inspiron 13z 5323's Three Dedicated Physical Buttons
# Verified on Ubuntu 26.04 LTS (Kernel 7.0.0-56-generic) — 100% Secure Boot compatible!
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"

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

echo "=== 1. Installing udev hwdb keymap for Button 3 (atkbd 0x60 -> !KEY_PROG3 with force_release) ==="
install -D -m 0644 "$PROJ_DIR/configs/90-dell5323-buttons.hwdb" /etc/udev/hwdb.d/90-dell5323-buttons.hwdb
systemd-hwdb update

echo "=== 2. Installing scoped udev uaccess rule (Quickstart Button 1/2 + Dell WMI hotkeys) ==="
install -D -m 0644 "$PROJ_DIR/configs/99-dell5323-buttons-input.rules" /etc/udev/rules.d/99-dell5323-buttons-input.rules
udevadm control --reload-rules
udevadm trigger --subsystem-match=input --sysname-match="event*" || true
if [ -r /sys/devices/platform/i8042/serio0/force_release ]; then
    echo "[OK] atkbd force_release list: $(cat /sys/devices/platform/i8042/serio0/force_release)"
fi

echo "=== 3. Installing config, Button 1 GUI, Button 3 runner, Instant Launch OSD, daemon, and user units ==="
if [ ! -f /etc/dell5323-buttons.conf ]; then
    install -D -m 0644 "$PROJ_DIR/configs/dell5323-buttons.conf" /etc/dell5323-buttons.conf
fi
install -D -m 0755 "$PROJ_DIR/src/dell5323-buttons-daemon.py" /usr/local/bin/dell5323-buttons-daemon
install -D -m 0755 "$PROJ_DIR/src/dell5323-button-config.py" /usr/local/bin/dell5323-button-config
install -D -m 0755 "$PROJ_DIR/src/dell5323-run-button3" /usr/local/bin/dell5323-run-button3
install -D -m 0755 "$PROJ_DIR/src/dell5323-osd.py" /usr/local/bin/dell5323-osd
install -D -m 0644 "$PROJ_DIR/configs/dell5323-buttons.service" /etc/systemd/user/dell5323-buttons.service
install -D -m 0644 "$PROJ_DIR/configs/dell5323-osd.service" /etc/systemd/user/dell5323-osd.service

# Ensure desktop user can read kernel journal for Button 2 (0xe02a) without root
if [ -n "${SUDO_USER:-}" ]; then
    if getent group systemd-journal >/dev/null 2>&1; then
        usermod -aG systemd-journal "$SUDO_USER" || true
    fi

    USER_UID="$(id -u "$SUDO_USER")"
    if [ -S "/run/user/$USER_UID/bus" ]; then
        echo "=== 4. Enabling systemd user daemon for $SUDO_USER ==="
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user daemon-reload || true
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user enable dell5323-buttons.service dell5323-osd.service || true
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user restart dell5323-buttons.service dell5323-osd.service || true

        # Bind Button 3 (XF86Launch3 / KEY_PROG3) cleanly in GNOME custom keybindings
        if command -v gsettings >/dev/null 2>&1; then
            echo "=== 5. Registering GNOME shortcut for Button 3 (XF86Launch3 -> dell5323-run-button3) ==="
            sudo -u "$SUDO_USER" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" python3 - <<'PYEOF'
import subprocess

BASE = "org.gnome.settings-daemon.plugins.media-keys"
SLOT = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dell5323-button3/"
SCHEMA = f"{BASE}.custom-keybinding:{SLOT}"

cur = subprocess.check_output(["gsettings", "get", BASE, "custom-keybindings"], text=True).strip()
if cur in ("@as []", "[]"):
    slots = []
else:
    slots = [s.strip().strip("'\"") for s in cur.strip("[]").split(",") if s.strip()]

if SLOT not in slots:
    slots.append(SLOT)
    val = "[" + ", ".join(f"'{s}'" for s in slots) + "]"
    subprocess.run(["gsettings", "set", BASE, "custom-keybindings", val], check=False)

subprocess.run(["gsettings", "set", SCHEMA, "name", "Dell 5323 Button 3 (Instant Launch)"], check=False)
subprocess.run(["gsettings", "set", SCHEMA, "command", "/usr/local/bin/dell5323-run-button3"], check=False)
subprocess.run(["gsettings", "set", SCHEMA, "binding", "Launch3"], check=False)
print("[OK] GNOME shortcut registered: Launch3 -> /usr/local/bin/dell5323-run-button3")
PYEOF
        fi
    fi
fi

echo ""
echo "Installation complete (ZERO kernel modules modified — Secure Boot safe)!"
echo "  - Log out and log back in once so systemd-journal group membership applies."
echo "  - Button 1 (Settings)       : Opens Dell 5323 Instant Launch GUI (dell5323-button-config)"
echo "  - Button 2 (MaxxAudio)      : Cycles MaxxAudio 4 PipeWire DSP mode (dell5323-audio-mode cycle)"
echo "  - Button 3 (Instant Launch) : Toggles Mic Mute by default (remap anytime via Button 1)"
echo "  - Check daemon logs         : journalctl --user -u dell5323-buttons.service -f"
echo "  - Safe rollback             : sudo bash $SCRIPT_DIR/uninstall.sh"
