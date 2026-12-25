#!/usr/bin/env bash
# Unified safe rollback script for Dell Inspiron 13z 5323 Linux Hardware Drivers
# Uses /var/lib/dell5323-drivers/manifest.json to restore original files,
# GNOME gsettings, custom keybindings, group memberships, and systemd units.
#
# Usage:
#   sudo bash uninstall-all.sh              # Roll back all 3 components (default)
#   sudo bash uninstall-all.sh --touchpad   # Roll back Project A only
#   sudo bash uninstall-all.sh --audio      # Roll back Project B only
#   sudo bash uninstall-all.sh --buttons    # Roll back Project C only
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib-dell5323-installer.sh
source "$ROOT_DIR/scripts/lib-dell5323-installer.sh"

dell5323_require_root

DO_TOUCHPAD=0
DO_AUDIO=0
DO_BUTTONS=0

if [ $# -eq 0 ]; then
    DO_TOUCHPAD=1
    DO_AUDIO=1
    DO_BUTTONS=1
else
    for arg in "$@"; do
        case "$arg" in
            --all)      DO_TOUCHPAD=1; DO_AUDIO=1; DO_BUTTONS=1 ;;
            --touchpad) DO_TOUCHPAD=1 ;;
            --audio)    DO_AUDIO=1 ;;
            --buttons)  DO_BUTTONS=1 ;;
            -h|--help)
                echo "Usage: sudo bash $0 [--all | --touchpad | --audio | --buttons]"
                exit 0
                ;;
            *)
                echo "ERROR: Unknown option '$arg'. Use --all, --touchpad, --audio, or --buttons." >&2
                exit 1
                ;;
        esac
    done
fi

echo "================================================================"
echo "Dell Inspiron 13z 5323 — Unified Linux Driver Rollback"
echo "================================================================"

if [ "$DO_BUTTONS" -eq 1 ]; then
    echo ""
    echo ">>> [1/3] Rolling back Project C: Dedicated Physical Buttons <<<"
    bash "$ROOT_DIR/dedicated-buttons/scripts/uninstall.sh"
fi

if [ "$DO_AUDIO" -eq 1 ]; then
    echo ""
    echo ">>> [2/3] Rolling back Project B: Cirrus CS4213 + MaxxAudio 4 DSP <<<"
    bash "$ROOT_DIR/maxxaudio/scripts/uninstall.sh"
fi

if [ "$DO_TOUCHPAD" -eq 1 ]; then
    echo ""
    echo ">>> [3/3] Rolling back Project A: Alps Touchpad Quirks <<<"
    bash "$ROOT_DIR/alps-touchpad/scripts/uninstall.sh"
fi

echo ""
echo "================================================================"
echo "Rollback complete."
dell5323_manifest status
echo "Note: Reboot to restore stock snd-hda-intel codec init, atkbd"
echo "      force_release state, and any reverted group memberships."
echo "================================================================"
