# Development Log — Dell Inspiron 13z 5323 Linux Drivers

## 1. Workflow & Branching Policy

- **Workstation:** ASUS TUF Gaming F15 FX506HC (development, analysis, builds)
- **Target Hardware:** Dell Inspiron 13z 5323 (data collection, testing, validation)
- **Branch Isolation:**
  - `main` — Core documentation, Phase 0 reconnaissance toolkit, hardware database
  - `project-a/alps-touchpad` — Alps `DLL055B` PS/2 touchpad Linux implementation
  - `project-b/maxxaudio-cirrus` — Cirrus Logic `CS4213` (`1028:055B`) & MaxxAudio 4 (`5B_MA4`) Linux restoration
  - `project-c/dedicated-buttons` — Three dedicated physical buttons (`PNP0C32` `MBT1`/`MBT_` + `AMW0` WMI `0xE0F0` / `0xE0xx`)

## 2. Milestones & Progress

### Phase 0: Windows Hardware Reconnaissance & Driver Preservation (Complete — Awaiting Manual Button Notes)
- [x] Initialize repository structure and core documentation
- [x] Inventory supplied Dell packages (`Alps 8.1200.101.214 A02`, `MaxxAudio/Cirrus 6.24.11.0 A03`, `QuickSet 11.1.37 A06`)
- [x] Build & validate read-only elevated PowerShell reconnaissance toolkit (`windows-tools/`)
- [x] Run Phase 0 toolkit on the live Dell Inspiron 13z 5323 (`Inspiron-13Z-5323-Hardware-Dump_20261225-085111`)
- [x] Extract raw binary `DSDT` (`DELL__ / IVB-CPT`, 41,052 B) and decode all 8 `AMW0` WMI GUIDs and 24 EC-to-WMI `_Qxx` handlers
- [x] Confirm exact hardware IDs (`ACPI\DLL055B`, `VEN_1013&DEV_4213&SUBSYS_1028055B`, `ACPI\PNP0C32` `MBT1`/`MBT_`, `ACPI\PNP0C14` `AMW0`)
- [x] Extract CS4213 HDA `InitVerbs`/`ExitVerbs`, pin overrides, and Waves MaxxAudio 4 (`5B_MA4.mps`) 10-band speaker EQ parameters
- [x] Populate `HARDWARE.md` and `REVERSE_ENGINEERING.md`
- [ ] Record user's live Windows observations of the 3 dedicated physical buttons (`MANUAL-BUTTON-OBSERVATIONS.txt`)

### Phase 1: Deep Reverse Engineering & Evidence-Based Linux Architecture (Next)
- [ ] **Project A (`alps-touchpad`):** Inspect `Apfiltr.inf` (`MouFilter_Inst_W8_Dell_M13_05.ntamd64`) & `Apfiltr.sys` KBC/gesture flags; prepare `libinput` quirk + Linux `psmouse`/`alps.c` probe script
- [ ] **Project B (`maxxaudio`):** Parse all presets (`Movies`, `Music`, `Voice`, `Gaming`, `MaxxSense`, `Off`) from `5B_MA4.mps` (`BPAM`) and build PipeWire `filter-chain` DSP profiles + CS4213 ALSA HDA firmware/verb patch
- [ ] **Project C (`dedicated-buttons`):** Extract `Quickset64.msi` (`quickset.exe`, `UserBtn.exe`, `MobilityCenter.exe`) to verify exact WMI `0xE0F0`/`0xE0xx` mappings; design upstream-compatible `dell-wmi` kernel patch (DKMS) + userspace button daemon

### Phase 2: Ubuntu Installation & Real-Hardware Validation (Pending Phase 1 Readiness)
- [ ] Confirm any optional backups from Windows (`6.24.14.1` `CL_Audio` DriverStore + manual button notes)
- [ ] Install Ubuntu on Dell Inspiron 13z 5323
- [ ] Capture baseline Linux diagnostics (`dmesg`, `codec#0`, `evtest`, `libinput list-devices`, `wmi` events)
- [ ] Deploy, test, and iterate on Projects A, B, and C independently
