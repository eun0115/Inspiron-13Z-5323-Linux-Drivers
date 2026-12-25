#!/usr/bin/env bash
# Safe installer for Dell Inspiron 13z 5323 Cirrus Logic CS4213 + Native MaxxAudio 4 DSP
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"

FW_SRC="$PROJ_DIR/configs/dell-5323-cs4213.fw"
MODPROBE_SRC="$PROJ_DIR/configs/dell-5323-cs4213.conf"
PW_SRC_DIR="$PROJ_DIR/configs/pipewire"
SVC_SRC="$PROJ_DIR/configs/dell5323-maxxaudio.service"
BIN_SRC="$PROJ_DIR/src/dell5323-audio-mode"
OSD_BIN_SRC="$(dirname "$PROJ_DIR")/dedicated-buttons/src/dell5323-osd.py"
OSD_SVC_SRC="$(dirname "$PROJ_DIR")/dedicated-buttons/configs/dell5323-osd.service"

FW_DST="/lib/firmware/dell-5323-cs4213.fw"
MODPROBE_DST="/etc/modprobe.d/dell-5323-cs4213.conf"
PRESET_DST="/usr/share/dell5323-maxxaudio/pipewire"
SVC_DST="/etc/systemd/user/dell5323-maxxaudio.service"
BIN_DST="/usr/local/bin/dell5323-audio-mode"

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

# 1. Install CS4213 HDA codec early-patch firmware + modprobe config
install -D -m 0644 "$FW_SRC" "$FW_DST"
install -D -m 0644 "$MODPROBE_SRC" "$MODPROBE_DST"
echo "[OK] Installed CS4213 HDA early-patch firmware -> $FW_DST"
echo "[OK] Installed modprobe config -> $MODPROBE_DST"

# 2. Install PipeWire filter-chain presets + systemd user unit + CLI switcher (+ shared floating OSD)
mkdir -p "$PRESET_DST"
install -m 0644 "$PW_SRC_DIR"/*.conf "$PRESET_DST/"
install -D -m 0644 "$SVC_SRC" "$SVC_DST"
install -D -m 0755 "$BIN_SRC" "$BIN_DST"
if [ -r "$OSD_BIN_SRC" ] && [ -r "$OSD_SVC_SRC" ]; then
    install -D -m 0755 "$OSD_BIN_SRC" /usr/local/bin/dell5323-osd
    install -D -m 0644 "$OSD_SVC_SRC" /etc/systemd/user/dell5323-osd.service
fi
echo "[OK] Installed PipeWire MaxxAudio 4 presets -> $PRESET_DST"
echo "[OK] Installed mode switcher CLI -> $BIN_DST"

# 3. Enable & restart persistent MaxxAudio filter-chain + shared floating OSD (disable legacy tray icon)
if [ -n "${SUDO_USER:-}" ]; then
    USER_UID="$(id -u "$SUDO_USER")"
    if [ -S "/run/user/$USER_UID/bus" ]; then
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user disable --now dell5323-maxxaudio-tray.service 2>/dev/null || true
        rm -f /etc/systemd/user/dell5323-maxxaudio-tray.service /usr/local/bin/dell5323-maxxaudio-tray
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user daemon-reload || true
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user enable dell5323-maxxaudio.service || true
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            systemctl --user restart dell5323-maxxaudio.service || true
        if [ -f /etc/systemd/user/dell5323-osd.service ]; then
            sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
                DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
                systemctl --user enable dell5323-osd.service || true
            sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
                DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
                systemctl --user restart dell5323-osd.service || true
        fi
        sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_UID/bus" \
            "$BIN_DST" set maxxsense || true
    fi
fi

echo ""
echo "Installation complete!"
echo "  - Reboot once so snd-hda-intel loads the CS4213 early-patch firmware."
echo "  - Switch audio modes anytime with: dell5323-audio-mode {maxxsense|music|movies|voice|gaming|off|cycle}"
echo "  - To rollback completely: sudo bash $SCRIPT_DIR/uninstall.sh"
