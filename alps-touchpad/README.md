# Project A — Dell Alps Touchpad (`ACPI\DLL055B`) Linux Restoration

## Confirmed Hardware Profile

- **Target:** Dell Inspiron 13z 5323 (`Dell Inc.` / `Inspiron 5323`)
- **Bus / ACPI Node:** PS/2 (`i8042`), `\_SB.PCI0.LPCB.PS2M`, Hardware ID `ACPI\DLL055B` (`*PNP0F13`)
- **Windows Reference Driver:** `Apfiltr.sys` `8.1200.101.214` (`A02`), INF section `MouFilter_Inst_W8_Dell_M13_05.ntamd64`
- **Physical Active Area:** **79 mm × 42 mm** (`ActiveAreaLength = 0x002A004F`)
- **Resolution:** `1120 × 544` (`0x460 × 0x220`)
- **Confirmed Linux Protocol (`psmouse`):** `AlpsPS/2 ALPS GlidePoint`, `Version=0500` (**`ALPS_PROTO_V5` Dolphin**), `PROP=9` (`INPUT_PROP_POINTER` + `INPUT_PROP_SEMI_MT`), `BTN_TOOL_DOUBLETAP` + `TRIPLETAP` + `QUADTAP`
- **DMI Quirk Note:** Dell BIOS A18 pads `sys_vendor` with trailing spaces (`Dell Inc.         `), so `local-overrides.quirks` uses wildcard globs (`dmi:*svnDell*Inc.*:pnInspiron*5323*`).

## What This Package Provides

1. **`configs/local-overrides.quirks`** — Upstream-compatible, DMI-scoped `libinput` quirk setting `AttrSizeHint=79x42`, light ALPS V5 activation `AttrPressureRange=8:5`, `AttrPalmPressureThreshold=120`, and internal PS/2 keyboard pairing (`AttrKeyboardIntegration=internal`) for reliable Disable-While-Typing (DWT).
2. **`configs/99-dell5323-touchpad.conf`** — Optional Xorg `libinput` fallback (ignored under Wayland; only installed on DMI-verified Dell 5323 hardware and tracked in the installation manifest).
3. **`scripts/install.sh` & `scripts/uninstall.sh`** — Idempotent, manifest-backed install and exact rollback (restores pre-existing quirks/Xorg files and original GNOME touchpad `gsettings`).
4. **`scripts/probe-alps.sh`** — Read-only diagnostic probe for `psmouse`, `libinput list-devices`, and active quirks.

## Verified Features & Hardware Boundaries

- **Confirmed working on Dell Inspiron 13z 5323 (Ubuntu 26.04.1 LTS):** Smooth cursor glide, tap-to-click, tap-and-drag, two-finger scrolling, Disable-While-Typing, and palm rejection (reported on par with Windows).
- **Hardware limitation (`INPUT_PROP_SEMI_MT`):** Because `ALPS_PROTO_V5` reports semi-MT bounding boxes rather than independent multi-finger tracking coordinates, continuous 3-finger swipe/pinch precision is hardware-limited under `libinput`.

## Usage

```bash
sudo bash scripts/install.sh     # Or from repo root: sudo bash install-all.sh --touchpad
sudo bash scripts/uninstall.sh   # Exact manifest-driven rollback
```
