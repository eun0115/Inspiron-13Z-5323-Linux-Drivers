#!/usr/bin/env bash
# Safe, manifest-driven rollback for Dell Inspiron 13z 5323 Cirrus CS4213 + MaxxAudio 4 DSP
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ_DIR="$(dirname "$SCRIPT_DIR")"
REPO_ROOT="$(dirname "$PROJ_DIR")"
# shellcheck source=../../scripts/lib-dell5323-installer.sh
source "$REPO_ROOT/scripts/lib-dell5323-installer.sh"

dell5323_require_root

# Restore hardware CS4213 sink as default before tearing down the virtual sink
if [ -n "${SUDO_USER:-}" ] && dell5323_user_bus_available "$SUDO_USER"; then
    if command -v pactl >/dev/null 2>&1; then
        dell5323_run_as_user "$SUDO_USER" pactl set-default-sink alsa_output.pci-0000_00_1b.0.analog-stereo 2>/dev/null || true
    fi
fi

if [ -f "$DELL5323_STATE_DIR/manifest.json" ]; then
    dell5323_rollback_component "audio"
fi

# Legacy safety cleanup in case installed before centralized manifest existed
if [ -n "${SUDO_USER:-}" ] && dell5323_user_bus_available "$SUDO_USER"; then
    dell5323_run_as_user "$SUDO_USER" systemctl --user disable --now dell5323-maxxaudio.service dell5323-maxxaudio-tray.service 2>/dev/null || true
    dell5323_run_as_user "$SUDO_USER" systemctl --user daemon-reload 2>/dev/null || true
fi

rm -f /lib/firmware/dell-5323-cs4213.fw
rm -f /etc/modprobe.d/dell-5323-cs4213.conf
rm -f /etc/systemd/user/dell5323-maxxaudio.service
rm -f /etc/systemd/user/dell5323-maxxaudio-tray.service
rm -f /usr/local/bin/dell5323-audio-mode
rm -f /usr/local/bin/dell5323-maxxaudio-tray
rm -rf /usr/share/dell5323-maxxaudio

echo "[OK] Project B rollback complete."
echo "Note: User preferences in ~/.config/dell5323-maxxaudio/ were preserved (remove manually if desired)."
echo "      Reboot to restore stock snd-hda-intel codec initialization."
