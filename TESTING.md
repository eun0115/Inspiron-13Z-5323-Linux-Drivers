# Testing & Hardware Validation Log — Dell Inspiron 13z 5323

## 1. Test Environment Matrix

| Environment | OS / Version | Kernel Version | Status | Notes |
| :--- | :--- | :--- | :--- | :--- |
| Reference Baseline | Windows (Dell Inspiron 13z 5323) | N/A | Active (Phase 0) | Original factory/installed Windows reference |
| Linux Target 1 | Ubuntu *(version TBD)* | `TBD` | Not Started | Do not install until Phase 0 dump is verified |

## 2. Phase 0 Windows Pre-Flight Checklist

Before installing Ubuntu on the Dell Inspiron 13z 5323, confirm all of the following have been collected and verified via SHA-256 checksums:

- [ ] `Inspiron-13Z-5323-Hardware-Dump.zip` generated on the Dell Inspiron 13z 5323
- [ ] `01-System-Information/` confirms Dell Inspiron 13z 5323 and BIOS A18
- [ ] `02-Alps-Touchpad/` captures exact touchpad hardware IDs and active driver properties
- [ ] `03-Cirrus-Audio/` and `04-MaxxAudio/` capture exact HDA codec IDs, endpoints, and active MaxxAudio profiles
- [ ] `05-Dedicated-Buttons/` plus manual button behavior notes cover all 3 dedicated physical buttons
- [ ] `06-ACPI-WMI-EC/` includes exported ACPI tables (`DSDT`/`SSDT`) and WMI classes
- [ ] `07-Original-Drivers/` includes `pnputil` driver export and preserved Dell driver packages
- [ ] `08-Registry-Exports/` includes `MMDevices\Audio`, Alps, Cirrus, Waves, Dell, and Enum exports
- [ ] `10-Checksums/SHA256SUMS.txt` verified intact after transfer to ASUS FX506HC

## 3. Linux Validation Matrix (Future)

| Feature Area | Subproject | Baseline Ubuntu Behavior | Patched Behavior | Verified Kernel(s) |
| :--- | :--- | :--- | :--- | :--- |
| Multi-touch & gestures | Project A (`alps-touchpad`) | `TBD` | `TBD` | `TBD` |
| Palm rejection & edge scroll | Project A (`alps-touchpad`) | `TBD` | `TBD` | `TBD` |
| Cirrus Logic speakers/mic/jack | Project B (`maxxaudio`) | `TBD` | `TBD` | `TBD` |
| MaxxAudio EQ / DSP profiles | Project B (`maxxaudio`) | `TBD` | `TBD` | `TBD` |
| Dedicated Physical Button 1 | Project C (`dedicated-buttons`) | `TBD` | `TBD` | `TBD` |
| Dedicated Physical Button 2 | Project C (`dedicated-buttons`) | `TBD` | `TBD` | `TBD` |
| Dedicated Physical Button 3 | Project C (`dedicated-buttons`) | `TBD` | `TBD` | `TBD` |
