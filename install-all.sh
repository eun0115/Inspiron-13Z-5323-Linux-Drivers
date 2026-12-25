#!/usr/bin/env bash
# Unified installer for Dell Inspiron 13z 5323 Linux Hardware Drivers
# Installs Project A (Alps Touchpad), Project B (CS4213 + MaxxAudio 4 DSP),
# and Project C (Three Dedicated Physical Buttons) with centralized manifest
# backup tracking (/var/lib/dell5323-drivers/manifest.json).
#
# Usage:
#   sudo bash install-all.sh              # Install all 3 components (default)
#   sudo bash install-all.sh --touchpad   # Install Project A only
#   sudo bash install-all.sh --audio      # Install Project B only
#   sudo bash install-all.sh --buttons    # Install Project C only
#   sudo bash install-all.sh --status     # Inspect installation manifest
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib-dell5323-installer.sh
source "$ROOT_DIR/scripts/lib-dell5323-installer.sh"

DO_TOUCHPAD=0
DO_AUDIO=0
DO_BUTTONS=0
DO_STATUS=0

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
            --status)   DO_STATUS=1 ;;
            -h|--help)
                echo "Usage: sudo bash $0 [--all | --touchpad | --audio | --buttons | --status]"
                exit 0
                ;;
            *)
                echo "ERROR: Unknown option '$arg'. Use --all, --touchpad, --audio, --buttons, or --status." >&2
                exit 1
                ;;
        esac
    done
fi

if [ "$DO_STATUS" -eq 1 ]; then
    dell5323_manifest status
    exit 0
fi

dell5323_require_root
dell5323_check_platform

echo "================================================================"
echo "Dell Inspiron 13z 5323 — Unified Linux Driver Installer"
dell5323_check_hardware
echo "================================================================"

dell5323_manifest init
INSTALLED_LIST=()

if [ "$DO_TOUCHPAD" -eq 1 ]; then
    echo ""
    echo ">>> [1/3] Installing Project A: Alps Touchpad (ACPI\\DLL055B) <<<"
    bash "$ROOT_DIR/alps-touchpad/scripts/install.sh"
    INSTALLED_LIST+=("touchpad")
fi

if [ "$DO_AUDIO" -eq 1 ]; then
    echo ""
    echo ">>> [2/3] Installing Project B: Cirrus CS4213 + MaxxAudio 4 DSP <<<"
    bash "$ROOT_DIR/maxxaudio/scripts/install.sh"
    INSTALLED_LIST+=("audio")
fi

if [ "$DO_BUTTONS" -eq 1 ]; then
    echo ""
    echo ">>> [3/3] Installing Project C: Three Dedicated Physical Buttons <<<"
    bash "$ROOT_DIR/dedicated-buttons/scripts/install.sh"
    INSTALLED_LIST+=("buttons")
fi

echo ""
echo "================================================================"
echo "Installation Summary (components: ${INSTALLED_LIST[*]})"
dell5323_manifest status
echo "----------------------------------------------------------------"
echo "  - First-time install : reboot once so CS4213 firmware, libinput"
echo "                         quirks, and systemd-journal membership apply."
echo "  - Re-install / update: audio & buttons reload live; log out/in"
echo "                         once if touchpad quirks changed."
echo "  - Check audio status : dell5323-audio-mode status"
echo "  - Safe full rollback : sudo bash uninstall-all.sh"
echo "================================================================"
