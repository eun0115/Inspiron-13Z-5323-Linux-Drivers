#!/usr/bin/env bash
# Read-only Linux diagnostic probe for Dell Inspiron 13z 5323 Alps Touchpad (ACPI\DLL055B)
set -euo pipefail

OUT="alps-probe-$(date +%Y%m%d-%H%M%S).txt"

{
    echo "================================================================"
    echo "Dell Inspiron 13z 5323 - Alps Touchpad Linux Diagnostic Probe"
    echo "Date   : $(date -Is)"
    echo "Kernel : $(uname -a)"
    echo "================================================================"
    echo ""

    echo "=== 1. DMI Identity ==="
    for f in sys_vendor product_name bios_version bios_date board_name; do
        p="/sys/class/dmi/id/$f"
        [ -r "$p" ] && echo "  $f: $(cat "$p")"
    done
    echo ""

    echo "=== 2. ACPI Touchpad Node (DLL055B) ==="
    for d in /sys/bus/acpi/devices/DLL055B*; do
        if [ -d "$d" ]; then
            echo "  Node: $d"
            for attr in hid path status uid modalias; do
                [ -r "$d/$attr" ] && echo "    $attr: $(cat "$d/$attr")"
            done
        fi
    done
    echo ""

    echo "=== 3. Kernel Messages (psmouse / alps / serio / i8042) ==="
    if dmesg >/dev/null 2>&1; then
        dmesg | grep -iE 'alps|psmouse|serio|i8042|dll055b|touchpad' || true
    else
        echo "  (Run with sudo to capture full dmesg output)"
    fi
    echo ""

    echo "=== 4. Serio Bus Devices & Protocol ==="
    for s in /sys/bus/serio/devices/serio*; do
        [ -d "$s" ] || continue
        echo "  $s:"
        for a in description protocol modalias bind_mode resolution rate resetafter; do
            [ -r "$s/$a" ] && echo "    $a: $(cat "$s/$a")"
        done
    done
    echo ""

    echo "=== 5. /proc/bus/input/devices (Touchpad & Keyboard) ==="
    awk 'BEGIN{RS="\n\n"} /Alps|Touchpad|GlidePoint|DualPoint|AT Translated/ {print $0 "\n"}' /proc/bus/input/devices
    echo ""

    echo "=== 6. libinput list-devices ==="
    if command -v libinput >/dev/null 2>&1; then
        libinput list-devices 2>&1 || true
    else
        echo "  libinput-tools not installed (install via: sudo apt install libinput-tools)"
    fi
    echo ""

    echo "=== 7. Active libinput quirks ==="
    if command -v libinput >/dev/null 2>&1; then
        for ev in /dev/input/event*; do
            name_file="/sys/class/input/$(basename "$ev")/device/name"
            if [ -r "$name_file" ] && grep -qiE 'alps|touchpad|glidepoint|dualpoint' "$name_file"; then
                echo "  Quirks for $ev ($(cat "$name_file")):"
                libinput quirks list "$ev" 2>&1 || true
            fi
        done
    fi
} | tee "$OUT"

echo ""
echo "Saved diagnostic report to: $OUT"
echo "Transfer $OUT back to the ASUS FX506HC workstation for analysis."
