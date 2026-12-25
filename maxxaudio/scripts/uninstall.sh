#!/usr/bin/env bash
# Safe rollback / uninstaller for Dell Inspiron 13z 5323 Cirrus CS4213 + MaxxAudio 4 DSP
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
            systemctl --user disable --now dell5323-maxxaudio.service dell5323-maxxaudio-tray.service 2>/dev/null || true
    fi
fi

rm -f /lib/firmware/dell-5323-cs4213.fw
rm -f /etc/modprobe.d/dell-5323-cs4213.conf
rm -f /etc/systemd/user/dell5323-maxxaudio.service
rm -f /etc/systemd/user/dell5323-maxxaudio-tray.service
rm -f /usr/local/bin/dell5323-audio-mode
rm -f /usr/local/bin/dell5323-maxxaudio-tray
rm -rf /usr/share/dell5323-maxxaudio

echo "[OK] Removed CS4213 HDA firmware patch, PipeWire presets, systemd user unit, and CLI."
echo "Reboot to restore stock snd-hda-intel behavior."
