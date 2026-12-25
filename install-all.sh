#!/usr/bin/env bash
# Unified installer for Dell Inspiron 13z 5323 Linux Hardware Drivers
# Installs Project A (Alps Touchpad), Project B (CS4213 + MaxxAudio 4 DSP),
# and Project C (Three Dedicated Physical Buttons) in one command.
#
# Usage:
#   sudo bash install-all.sh              # Install all 3 components (default)
#   sudo bash install-all.sh --touchpad   # Install Project A only
#   sudo bash install-all.sh --audio      # Install Project B only
#   sudo bash install-all.sh --buttons    # Install Project C only
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo bash $0" >&2
    exit 1
fi

SYS_VENDOR="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || echo unknown)"
PROD_NAME="$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo unknown)"
echo "================================================================"
echo "Dell Inspiron 13z 5323 — Unified Linux Driver Installer"
echo "Detected hardware: $SYS_VENDOR / $PROD_NAME"
echo "================================================================"

if [[ "$PROD_NAME" != *"5323"* && "${FORCE_INSTALL:-0}" != "1" ]]; then
    echo "ERROR: Hardware guard triggered — this installer targets Dell Inspiron 13z 5323 only." >&2
    echo "Set FORCE_INSTALL=1 only if intentionally testing on another machine." >&2
    exit 1
fi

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

if [ "$DO_TOUCHPAD" -eq 1 ]; then
    echo ""
    echo ">>> [1/3] Installing Project A: Alps Touchpad (ACPI\\DLL055B) <<<"
    bash "$ROOT_DIR/alps-touchpad/scripts/install.sh"
fi

if [ "$DO_AUDIO" -eq 1 ]; then
    echo ""
    echo ">>> [2/3] Installing Project B: Cirrus CS4213 + MaxxAudio 4 DSP <<<"
    bash "$ROOT_DIR/maxxaudio/scripts/install.sh"
fi

if [ "$DO_BUTTONS" -eq 1 ]; then
    echo ""
    echo ">>> [3/3] Installing Project C: Three Dedicated Physical Buttons <<<"
    bash "$ROOT_DIR/dedicated-buttons/scripts/install.sh"
fi

echo ""
echo "================================================================"
echo "All selected Dell Inspiron 13z 5323 components installed!"
echo "  - First-time install: reboot once so CS4213 firmware, libinput"
echo "    quirks, and systemd-journal group membership take full effect."
echo "  - Re-install/update : audio & buttons reload live; log out/in"
echo "    once if touchpad quirks changed."
echo "  - Check audio status: dell5323-audio-mode status"
echo "  - Rollback all      : sudo bash uninstall-all.sh"
echo "================================================================"
