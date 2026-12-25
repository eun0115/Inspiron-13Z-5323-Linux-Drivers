#!/usr/bin/env bash
# Read-only Linux diagnostic probe for Dell Inspiron 13z 5323 Cirrus Logic CS4213 Audio
set -euo pipefail

OUT="audio-probe-$(date +%Y%m%d-%H%M%S).txt"

{
    echo "================================================================"
    echo "Dell Inspiron 13z 5323 - Cirrus Logic CS4213 Linux Audio Probe"
    echo "Date   : $(date -Is)"
    echo "Kernel : $(uname -a)"
    echo "================================================================"
    echo ""

    echo "=== 1. PCI Audio Device ==="
    lspci -nnk -d 8086:1e20 2>&1 || true
    echo ""

    echo "=== 2. ALSA Cards & Devices ==="
    cat /proc/asound/cards 2>&1 || true
    echo ""
    aplay -l 2>&1 || true
    echo ""
    arecord -l 2>&1 || true
    echo ""

    echo "=== 3. Kernel Messages (snd / hda / cirrus / cs42) ==="
    if dmesg >/dev/null 2>&1; then
        dmesg | grep -iE 'snd|hda|cirrus|cs4213|cs420|audio' || true
    else
        echo "  (Run with sudo to capture full dmesg output)"
    fi
    echo ""

    echo "=== 4. Full HDA Codec Dumps (/proc/asound/card*/codec#*) ==="
    for c in /proc/asound/card*/codec#*; do
        [ -r "$c" ] || continue
        echo "--- $c ---"
        cat "$c"
        echo ""
    done

    echo "=== 5. PipeWire / WirePlumber / PulseAudio Status ==="
    if command -v wpctl >/dev/null 2>&1; then
        wpctl status 2>&1 || true
    elif command -v pactl >/dev/null 2>&1; then
        pactl info 2>&1 || true
        pactl list short sinks 2>&1 || true
        pactl list short sources 2>&1 || true
    else
        echo "  Neither wpctl nor pactl found."
    fi
} | tee "$OUT"

echo ""
echo "Saved audio diagnostic report to: $OUT"
echo "Transfer $OUT back to the ASUS FX506HC workstation for analysis."
