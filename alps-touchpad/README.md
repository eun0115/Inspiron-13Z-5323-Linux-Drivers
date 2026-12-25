# Project A — Dell Alps Touchpad (`ACPI\DLL055B`) Linux Restoration

## Confirmed Hardware Profile (from Phase 0 Windows Dump)

- **Target:** Dell Inspiron 13z 5323 (`Dell Inc.` / `Inspiron 5323`)
- **Bus / ACPI Node:** PS/2 (`i8042`), `\_SB.PCI0.LPCB.PS2M`, Hardware ID `ACPI\DLL055B` (`*PNP0F13`)
- **Windows Reference Driver:** `Apfiltr.sys` `8.1200.101.214` (`A02`), INF section `MouFilter_Inst_W8_Dell_M13_05.ntamd64`
- **Physical Active Area:** **79 mm × 42 mm** (`ActiveAreaLength = 0x002A004F`)
- **Resolution:** `1120 × 544` (`0x460 × 0x220`)
- **Alps Family (Confirmed on Ubuntu 26.04 Kernel 7.0):** `AlpsPS/2 ALPS GlidePoint`, `Version=0500` (**`ALPS_PROTO_V5` Dolphin**), `PROP=9` (semi-MT), `BTN_TOOL_DOUBLETAP` + `TRIPLETAP` + `QUADTAP`
- **Important DMI Match Note:** Dell BIOS A18 pads `sys_vendor` with trailing spaces (`Dell Inc.         `), so `local-overrides.quirks` uses wildcard globs (`dmi:*svnDell*Inc.*:pnInspiron*5323*`).

## What This Package Provides

1. **`configs/local-overrides.quirks`** — Upstream-compatible `libinput` DMI-scoped quirks setting the verified `79x42` mm physical dimensions, pressure thresholds, palm detection thresholds, and internal PS/2 keyboard pairing for reliable Disable-While-Typing (DWT).
2. **`configs/99-dell5323-touchpad.conf`** — Optional Xorg `libinput` configuration (ignored under Wayland).
3. **`scripts/probe-alps.sh`** — Read-only Linux probe capturing exact `psmouse`/`alps.c` E7/EC hardware signature, `libinput list-devices`, and active quirks.
4. **`scripts/install.sh` & `scripts/uninstall.sh`** — Safe, DMI-guarded install and clean rollback.

## Usage on Ubuntu (Dell Inspiron 13z 5323)

### 1. Capture Baseline Hardware Probe First
```bash
sudo bash scripts/probe-alps.sh
```
Send the generated `alps-probe-*.txt` back to the ASUS FX506HC workstation so we can verify the exact Alps PS/2 protocol version (v3 Pinnacle vs v5 Dolphin) and determine whether any `drivers/input/mouse/alps.c` kernel patch is needed in `patches/`.

### 2. Install & Validate
```bash
sudo bash scripts/install.sh
```
Log out and log back in, then test tap-to-click, 2-finger scrolling, palm rejection while typing, and 2-finger/3-finger gestures.

### 3. Rollback
```bash
sudo bash scripts/uninstall.sh
```

## Minimum Kernel / Dependencies
- Linux kernel `5.15+` (standard upstream `psmouse` with `CONFIG_MOUSE_PS2_ALPS=y`)
- `libinput` `1.19+` (`libinput-tools` recommended for diagnostics)
