#!/usr/bin/env bash
# Unified read-only Linux baseline diagnostic probe for the Dell Inspiron 13z 5323
# Captures ALL THREE subsystems in one pass before installing any project branch:
#   1. Alps Touchpad (ACPI\DLL055B, PS/2 psmouse/alps.c, libinput)
#   2. Cirrus Logic CS4213 Audio (HDA codec#0, ALSA, PipeWire/WirePlumber)
#   3. Three Dedicated Physical Buttons (PNP0C32 MBT1/MBT_, AMW0 WMI, live 20s press capture)
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run with sudo: sudo bash $0" >&2
    exit 1
fi

OUT="dell5323-linux-baseline-$(date +%Y%m%d-%H%M%S).txt"

{
    echo "================================================================"
    echo "Dell Inspiron 13z 5323 - Unified Linux Baseline Hardware Probe"
    echo "Date   : $(date -Is)"
    echo "Kernel : $(uname -a)"
    if [ -r /etc/os-release ]; then
        grep -E '^(PRETTY_NAME|VERSION_ID)=' /etc/os-release || true
    fi
    echo "================================================================"
    echo ""

    echo "=== [SYSTEM] DMI Identity ==="
    for f in sys_vendor product_name bios_version bios_date board_name; do
        p="/sys/class/dmi/id/$f"
        [ -r "$p" ] && echo "  $f: $(cat "$p")"
    done
    echo ""

    echo "=== [PROJECT A] Alps Touchpad (ACPI\DLL055B / PS/2) ==="
    for d in /sys/bus/acpi/devices/DLL055B*; do
        [ -d "$d" ] || continue
        echo "  ACPI Node: $d"
        for a in hid path status modalias; do
            [ -r "$d/$a" ] && echo "    $a: $(cat "$d/$a")"
        done
    done
    echo "--- dmesg (alps / psmouse / serio / i8042) ---"
    dmesg | grep -iE 'alps|psmouse|serio|i8042|dll055b|touchpad' || true
    echo "--- serio bus ---"
    for s in /sys/bus/serio/devices/serio*; do
        [ -d "$s" ] || continue
        echo "  $s:"
        for a in description protocol modalias resolution rate; do
            [ -r "$s/$a" ] && echo "    $a: $(cat "$s/$a")"
        done
    done
    echo "--- /proc/bus/input/devices (Touchpad / Keyboard / Dell / WMI) ---"
    awk 'BEGIN{RS="\n\n"} /Alps|Touchpad|GlidePoint|DualPoint|AT Translated|Dell|WMI|Quickstart/ {print $0 "\n"}' /proc/bus/input/devices
    echo "--- libinput list-devices ---"
    if command -v libinput >/dev/null 2>&1; then
        libinput list-devices 2>&1 || true
    else
        echo "  (libinput-tools not installed; optional: sudo apt install libinput-tools)"
    fi
    echo ""

    echo "=== [PROJECT B] Cirrus Logic CS4213 Audio & PipeWire ==="
    lspci -nnk -d 8086:1e20 2>&1 || true
    echo "--- /proc/asound/cards ---"
    cat /proc/asound/cards 2>&1 || true
    echo "--- aplay -l / arecord -l ---"
    aplay -l 2>&1 || true
    arecord -l 2>&1 || true
    echo "--- dmesg (snd / hda / cirrus / cs42) ---"
    dmesg | grep -iE 'snd|hda|cirrus|cs4213|cs420|audio' || true
    echo "--- /proc/asound/card*/codec#* ---"
    for c in /proc/asound/card*/codec#*; do
        [ -r "$c" ] || continue
        echo ">>> $c <<<"
        cat "$c"
        echo ""
    done
    echo "--- PipeWire / PulseAudio status ---"
    if [ -n "${SUDO_USER:-}" ]; then
        USER_UID="$(id -u "$SUDO_USER")"
        if command -v wpctl >/dev/null 2>&1; then
            sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$USER_UID" wpctl status 2>&1 || true
        fi
    fi
    echo ""

    echo "=== [PROJECT C] Dedicated Physical Buttons (ACPI PNP0C32 & WMI) ==="
    for d in /sys/bus/acpi/devices/PNP0C32* /sys/bus/acpi/devices/PNP0C14*; do
        [ -d "$d" ] || continue
        echo "  $d:"
        for a in hid uid path status modalias; do
            [ -r "$d/$a" ] && echo "    $a: $(cat "$d/$a")"
        done
    done
    echo "--- lsmod (dell / wmi / quickstart / button) ---"
    lsmod | grep -iE 'dell|wmi|quickstart|button' || true
    echo ""
} > "$OUT"

echo "Static hardware snapshot written to: $OUT"
echo ""
echo "Now we will run a 20-second LIVE capture for your three dedicated physical buttons."
echo "When capture starts, press in order (wait ~3 seconds between each):"
echo "  1) Button 1 (Leftmost  - Settings icon)"
echo "  2) Button 2 (Middle    - MaxxAudio icon)"
echo "  3) Button 3 (Rightmost - Instant Launch / Mic Mute button)"
echo ""
read -rp "Press Enter to start the 20-second live capture..."

echo "=== [PROJECT C] Live 20s dmesg Capture (Button 1 -> Button 2 -> Button 3) ===" >> "$OUT"
timeout 20s dmesg -wT 2>&1 | grep --line-buffered -iE 'dell|wmi|acpi|pnp0c32|5323|unknown key|atkbd|i8042' >> "$OUT" &
DMESG_PID=$!

if command -v acpi_listen >/dev/null 2>&1; then
    echo "=== [PROJECT C] Live 20s acpi_listen Capture ===" > "${OUT}.acpi"
    timeout 20s acpi_listen >> "${OUT}.acpi" 2>&1 &
    ACPI_PID=$!
fi

echo ">>> CAPTURING NOW (20s) — Press Button 1, wait 3s, Button 2, wait 3s, Button 3! <<<"
wait "$DMESG_PID" || true
if [ -n "${ACPI_PID:-}" ]; then
    wait "$ACPI_PID" || true
    echo "" >> "$OUT"
    cat "${OUT}.acpi" >> "$OUT"
    rm -f "${OUT}.acpi"
fi

echo ""
echo "Done! Saved complete baseline probe to: $OUT"
echo "Copy $OUT back to the ASUS FX506HC workstation and share it for analysis."
