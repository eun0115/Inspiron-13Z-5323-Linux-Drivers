#!/usr/bin/env bash
# Unified safe rollback script for Dell Inspiron 13z 5323 Linux Hardware Drivers
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo bash $0" >&2
    exit 1
fi

echo "================================================================"
echo "Dell Inspiron 13z 5323 — Unified Linux Driver Uninstaller"
echo "================================================================"

echo ""
echo ">>> [1/3] Removing Project C: Dedicated Physical Buttons <<<"
bash "$ROOT_DIR/dedicated-buttons/scripts/uninstall.sh" || true

echo ""
echo ">>> [2/3] Removing Project B: Cirrus CS4213 + MaxxAudio 4 DSP <<<"
bash "$ROOT_DIR/maxxaudio/scripts/uninstall.sh" || true

echo ""
echo ">>> [3/3] Removing Project A: Alps Touchpad Quirks <<<"
bash "$ROOT_DIR/alps-touchpad/scripts/uninstall.sh" || true

echo ""
echo "Rollback complete. Reboot to restore default Ubuntu drivers and settings."
