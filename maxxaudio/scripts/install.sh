#!/usr/bin/env bash
# Safe, idempotent installer for Dell Inspiron 13z 5323 Cirrus Logic CS4213 + MaxxAudio 4 DSP
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"
REPO_ROOT="$(dirname "$PROJ_DIR")"
# shellcheck source=../../scripts/lib-dell5323-installer.sh
source "$REPO_ROOT/scripts/lib-dell5323-installer.sh"

FW_SRC="$PROJ_DIR/configs/dell-5323-cs4213.fw"
MODPROBE_SRC="$PROJ_DIR/configs/dell-5323-cs4213.conf"
PW_MAIN_SRC="$PROJ_DIR/configs/pipewire/dell5323-maxxaudio.conf"
SVC_SRC="$PROJ_DIR/configs/dell5323-maxxaudio.service"
BIN_SRC="$PROJ_DIR/src/dell5323-audio-mode"
OSD_BIN_SRC="$REPO_ROOT/dedicated-buttons/src/dell5323-osd.py"
OSD_SVC_SRC="$REPO_ROOT/dedicated-buttons/configs/dell5323-osd.service"

FW_DST="/lib/firmware/dell-5323-cs4213.fw"
MODPROBE_DST="/etc/modprobe.d/dell-5323-cs4213.conf"
PW_MAIN_DST="/usr/share/dell5323-maxxaudio/pipewire/dell5323-maxxaudio.conf"
SVC_DST="/etc/systemd/user/dell5323-maxxaudio.service"
BIN_DST="/usr/local/bin/dell5323-audio-mode"
OSD_BIN_DST="/usr/local/bin/dell5323-osd"
OSD_SVC_DST="/etc/systemd/user/dell5323-osd.service"

dell5323_require_root
dell5323_check_platform
dell5323_check_hardware
dell5323_check_deps "install,pipewire,pw-cli,pw-dump,python3" "wpctl,pactl,flock,notify-send,gdbus"
dell5323_manifest init

# Warn if another modprobe.d file already configures snd-hda-intel options
if grep -rEl '^[[:space:]]*options[[:space:]]+snd[-_]hda[-_]intel' /etc/modprobe.d/ 2>/dev/null | grep -vqF "$MODPROBE_DST"; then
    echo "[WARN] Another file in /etc/modprobe.d/ already defines snd-hda-intel options:" >&2
    grep -rnE '^[[:space:]]*options[[:space:]]+snd[-_]hda[-_]intel' /etc/modprobe.d/ 2>/dev/null | grep -vF "$MODPROBE_DST" >&2 || true
    echo "       Verify options do not conflict with patch=dell-5323-cs4213.fw." >&2
fi

# 1. Install CS4213 HDA codec early-patch firmware + modprobe config (manifest-backed)
dell5323_install_file "audio" 0644 "$FW_SRC" "$FW_DST"
dell5323_install_file "audio" 0644 "$MODPROBE_SRC" "$MODPROBE_DST"
echo "[OK] Installed CS4213 HDA early-patch firmware -> $FW_DST"
echo "[OK] Installed modprobe config -> $MODPROBE_DST"

# 2. Install unified persistent PipeWire filter-chain + service + CLI + shared floating OSD
# Clean up legacy unused static preset files from earlier releases if present
rm -f /usr/share/dell5323-maxxaudio/pipewire/{maxxsense,music,movies,voice,gaming}.conf 2>/dev/null || true
dell5323_install_file "audio" 0644 "$PW_MAIN_SRC" "$PW_MAIN_DST"
dell5323_install_file "audio" 0644 "$SVC_SRC" "$SVC_DST"
dell5323_install_file "audio" 0755 "$BIN_SRC" "$BIN_DST"
if [ -r "$OSD_BIN_SRC" ] && [ -r "$OSD_SVC_SRC" ]; then
    dell5323_install_file "audio" 0755 "$OSD_BIN_SRC" "$OSD_BIN_DST"
    dell5323_install_file "audio" 0644 "$OSD_SVC_SRC" "$OSD_SVC_DST"
fi
echo "[OK] Installed persistent PipeWire MaxxAudio 4 filter-chain -> $PW_MAIN_DST"
echo "[OK] Installed live mode switcher CLI -> $BIN_DST"

# 3. Enable & restart persistent MaxxAudio filter-chain + shared floating OSD
if [ -n "${SUDO_USER:-}" ] && dell5323_user_bus_available "$SUDO_USER"; then
    # Clean up legacy top-bar tray from earlier releases if present
    dell5323_run_as_user "$SUDO_USER" systemctl --user disable --now dell5323-maxxaudio-tray.service 2>/dev/null || true
    rm -f /etc/systemd/user/dell5323-maxxaudio-tray.service /usr/local/bin/dell5323-maxxaudio-tray

    dell5323_enable_user_service "audio" "$SUDO_USER" "dell5323-maxxaudio.service"
    if [ -f "$OSD_SVC_DST" ]; then
        dell5323_enable_user_service "audio" "$SUDO_USER" "dell5323-osd.service"
    fi

    # Apply saved mode (or default maxxsense) live
    CUR_MODE="$(dell5323_run_as_user "$SUDO_USER" "$BIN_DST" get 2>/dev/null | awk '{print $1}' || echo maxxsense)"
    dell5323_run_as_user "$SUDO_USER" "$BIN_DST" set "${CUR_MODE:-maxxsense}" || true
fi

dell5323_manifest mark-component "audio" "$(date -Is)"

echo ""
echo "Project B installation complete!"
echo "  - First-time install : reboot once so snd-hda-intel loads $FW_DST."
echo "  - Switch modes live  : dell5323-audio-mode {maxxsense|music|movies|voice|gaming|off|cycle}"
echo "  - Tune DSP preamp    : dell5323-audio-mode preamp [dB]  (e.g. -2.0 to +3.0)"
echo "  - Rollback           : sudo bash $SCRIPT_DIR/uninstall.sh"
