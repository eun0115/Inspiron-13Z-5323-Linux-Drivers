#!/usr/bin/env bash
# Read-only interactive Linux probe for Dell Inspiron 13z 5323's three dedicated physical buttons.
# Captures dmesg (dell_wmi / dell5323_buttons / acpi), ACPI PNP0C32 status, and live events
# while you press Button 1 (Settings), Button 2 (MaxxAudio), and Button 3 (Instant Launch).
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo so kernel WMI/ACPI and input events can be captured: sudo $0" >&2
    exit 1
fi

OUT="buttons-probe-$(date +%Y%m%d-%H%M%S).txt"

{
    echo "================================================================"
    echo "Dell Inspiron 13z 5323 - Dedicated Physical Buttons Linux Probe"
    echo "Date   : $(date -Is)"
    echo "Kernel : $(uname -a)"
    echo "================================================================"
    echo ""

    echo "=== 1. ACPI PNP0C32 & PNP0C14 Devices ==="
    for d in /sys/bus/acpi/devices/PNP0C32* /sys/bus/acpi/devices/PNP0C14*; do
        [ -d "$d" ] || continue
        echo "  $d:"
        for a in hid uid path status modalias; do
            [ -r "$d/$a" ] && echo "    $a: $(cat "$d/$a")"
        done
    done
    echo ""

    echo "=== 2. Loaded Dell / WMI / Quickstart Kernel Modules ==="
    lsmod | grep -iE 'dell|wmi|quickstart|button' || true
    echo ""

    echo "=== 3. Relevant Input Devices ==="
    awk 'BEGIN{RS="\n\n"} /Dell|WMI|AT Translated|Button|Quickstart/ {print $0 "\n"}' /proc/bus/input/devices
    echo ""
} > "$OUT"

echo "Static device snapshot written to $OUT."
echo ""
echo "Now we will capture LIVE kernel (dmesg) + ACPI events for 20 seconds."
echo "When the countdown starts, please press in order (wait ~3 seconds between each):"
echo "  1) Button 1 (Leftmost - Settings icon)"
echo "  2) Button 2 (Middle   - MaxxAudio icon)"
echo "  3) Button 3 (Rightmost - Instant Launch / Mic Mute button)"
echo ""
read -rp "Press Enter to start the 20-second live capture..."

{
    echo "=== 4. Live 20s dmesg Capture (press Button 1, Button 2, Button 3) ==="
} >> "$OUT"

# Start dmesg follower in background
timeout 20s dmesg -wT 2>&1 | grep --line-buffered -iE 'dell|wmi|acpi|pnp0c32|5323|unknown key|atkbd|i8042' >> "$OUT" &
DMESG_PID=$!

# Also capture acpi_listen if installed
if command -v acpi_listen >/dev/null 2>&1; then
    echo "=== 5. Live 20s acpi_listen Capture ===" > "${OUT}.acpi"
    timeout 20s acpi_listen >> "${OUT}.acpi" 2>&1 &
    ACPI_PID=$!
fi

echo ">>> CAPTURING NOW (20 seconds) — Press Button 1, wait 3s, Button 2, wait 3s, Button 3! <<<"
wait "$DMESG_PID" || true
if [ -n "${ACPI_PID:-}" ]; then
    wait "$ACPI_PID" || true
    echo "" >> "$OUT"
    cat "${OUT}.acpi" >> "$OUT"
    rm -f "${OUT}.acpi"
fi

echo ""
echo "Capture complete! Report saved to: $OUT"
echo "Transfer $OUT back to the ASUS FX506HC workstation to finalize exact 1-to-1 button mappings."
