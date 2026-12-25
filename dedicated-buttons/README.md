# Project C — Three Dedicated Physical Buttons (Dell Inspiron 13z 5323)

## Confirmed Hardware & Reverse-Engineering Findings (from `DSDT` + Live Windows)

1. **ACPI Direct Application Launch Buttons (`PNP0C32`):**
   - `\_SB.PCI0.LPCB.MBT1` (`GHID = 0x01`, EC `_Q70`): fires `Notify(MBT1, 0x80)` + `Notify(AMW0, 0xD0)` with WMI event `(Type=0x0000, Code=0xE0F0, Sub=0x0001)`
   - `\_SB.PCI0.LPCB.MBT_` (`GHID = 0x02`, EC `_QAF`): fires `Notify(MBT_, 0x80)` + `Notify(AMW0, 0xD0)` with WMI event `(Type=0x0000, Code=0xE0F0, Sub=0x0002)`
2. **Dell WMI Hotkeys (`\_SB.AMW0`, `PNP0C14`):**
   - Event GUID `{9DBB5994-A997-11DA-B012-B622A1EF5492}` (`Notify 0xD0`), handled by upstream `dell-wmi`.
3. **Target Button Actions (Matching Original Windows QuickSet Behavior):**
   - **Button 1 (Leftmost — Settings icon):** Opens native Linux **Instant Launch Settings GUI** (`dell5323-button-config`, GTK 3 with Zenity fallback) to remap Button 3 — matching Dell QuickSet `UserBtn.exe`
   - **Button 2 (Middle — MaxxAudio icon):** Cycles native MaxxAudio 4 PipeWire DSP presets (`dell5323-audio-mode cycle`) + OSD
   - **Button 3 (Rightmost — Dell Instant Launch):** Executes the action configured in Button 1's GUI (default: **Toggle Microphone Mute** via `wpctl`/`pactl` + OSD)

## Architecture & Safety

- **`src/dell5323_buttons.c` (DKMS Kernel Module):** Standalone GPL-2.0 ACPI driver strictly DMI-gated to `Dell Inc.` / `Inspiron 5323`. Binds to `PNP0C32` (`MBT1` / `MBT_`) without modifying or replacing Ubuntu's stock `dell-wmi` driver.
- **`src/dell5323-buttons-daemon.py`:** Zero-dependency Python 3 systemd user daemon listening to `"Dell Inspiron 13z 5323 Dedicated Buttons"` and `"Dell WMI hotkeys"` via a scoped `uaccess` udev rule.
- **Experimental Kernel Module Risk Notice:** `dell5323_buttons.ko` is an out-of-tree DKMS kernel module that has not yet been compiled and run on the physical Dell Inspiron 13z 5323 under Ubuntu. If it ever causes an issue, it can be unloaded immediately with `sudo modprobe -r dell5323_buttons` or removed cleanly via `sudo bash scripts/uninstall.sh`.

## Usage on Ubuntu (Dell Inspiron 13z 5323)

### 1. Capture Live Button Event Probe First (Recommended)
```bash
sudo bash scripts/probe-buttons.sh
```
Press Buttons 1, 2, and 3 in order during the 20-second capture and share `buttons-probe-*.txt` so we can verify the exact 1-to-1 physical button mapping (especially for Button 3's WMI code).

### 2. Install DKMS Driver & Userspace Daemon
```bash
sudo apt update && sudo apt install -y dkms build-essential linux-headers-$(uname -r) libnotify-bin
sudo bash scripts/install.sh
```

### 3. Customize Actions (Optional)
Create `~/.config/dell5323-buttons.conf` (see `configs/dell5323-buttons.conf` for options). Changes take effect on the next button press without restarting the daemon.

### 4. Safe Rollback
```bash
sudo bash scripts/uninstall.sh
```

## Minimum Kernel Compatibility
- Linux kernel `5.15+` through `6.12+` (handles the kernel `6.2+` `acpi_driver.ops.remove` `void` API change automatically).
