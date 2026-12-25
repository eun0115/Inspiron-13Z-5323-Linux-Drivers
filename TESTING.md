# Testing & Hardware Validation Log — Dell Inspiron 13z 5323

## 1. Test Environment Matrix

| Environment | OS / Version | Kernel Version | Status | Notes |
| :--- | :--- | :--- | :--- | :--- |
| Reference Baseline | Windows 10 IoT Enterprise LTSC (`10.0.19044`, 64-bit) | N/A | Captured (`2026-12-25`) | Dump `Inspiron-13Z-5323-Hardware-Dump_20261225-085111` verified |
| Linux Target 1 | Ubuntu 26.04.1 LTS | `7.0.0-56-generic` | Baseline Probed (`2026-12-25`) | PipeWire `1.6.2`, WirePlumber `1.6.2`, `dell5323-linux-baseline-20261225-101232.txt` |

## 2. Phase 0 Windows Pre-Flight Checklist

- [x] `Inspiron-13Z-5323-Hardware-Dump_20261225-085111` collected on Dell Inspiron 13z 5323 (all 5 scripts `OK`)
- [x] `01-System-Information/` confirms `Dell Inc. Inspiron 5323`, Baseboard `0J4MPR A00`, BIOS `A18` (`2013-09-25`)
- [x] `02-Alps-Touchpad/` confirms `ACPI\DLL055B` (`\_SB.PCI0.LPCB.PS2M`), `Apfiltr.sys` `8.1200.101.214`, `MouFilter_Inst_W8_Dell_M13_05.ntamd64`
- [x] `03-Cirrus-Audio/` & `08-Registry-Exports/` confirm `CS4213` (`VEN_1013&DEV_4213&SUBSYS_1028055B&REV_1001`), `CSLFDx64.sys`, `InitVerbs`, and `5B_MA4.mps` MaxxAudio 4 DSP parameters
- [x] `05-Dedicated-Buttons/` & `01-HKLM-HARDWARE-ACPI.reg` confirm `DSDT` (`41,052` B), `MBT1`/`MBT_` (`PNP0C32`), `AMW0` (`PNP0C14`), and 24 EC-to-WMI `_Qxx` handlers
- [x] `08-Registry-Exports/` captured `MMDevices\Audio`, `Class\MEDIA`, `Class\Mouse`, `Waves Audio`, `Alps`, and driver Services
- [ ] Manual observation of all 3 dedicated physical buttons in Windows (`MANUAL-BUTTON-OBSERVATIONS.txt` currently blank)
- [ ] *(Optional)* Copy `C:\Windows\System32\DriverStore\FileRepository\cl_audio.inf_amd64_*` (`6.24.14.1`) from a short path to avoid Windows 260-char `MAX_PATH` truncation encountered during `Collect-Drivers.ps1`

## 3. Linux Validation Matrix (Ubuntu 26.04.1 LTS, Kernel `7.0.0-56-generic`)

| Feature Area | Subproject | Baseline Ubuntu Behavior | Round 1 Live Test (`2026-12-25`) | Round 2 Fixes Queued |
| :--- | :--- | :--- | :--- | :--- |
| PS/2 `ALPS_PROTO_V5` glide, pressure & tap-to-click | Project A (`alps-touchpad`) | Works with default `psmouse` | **CONFIRMED WORKING (on par with Windows)** — smooth glide, light `8:5` pressure/tap-to-click, 2F scroll, DWT | Complete |
| CS4213 HDA codec + MaxxAudio 4 DSP loudness | Project B (`maxxaudio`) | Raw speakers sound thin/harsh | **CONFIRMED PERFECT** — `InitVerbs` + `5B_MA4.mps` biquads + `+4.5/+5.5 dB` makeup + unity HW sink | Complete |
| MaxxAudio 4 live profile switching & floating icon OSD | Project B (`maxxaudio`) | No native switcher | **CONFIRMED PERFECT** — zero-interruption live `pw-cli` switching + shared taskbar-free bottom-center floating icon OSD (`dell5323-osd`) | Complete |
| Dedicated Physical Buttons 1, 2 & 3 | Project C (`dedicated-buttons`) | Unbound / unmapped | **CONFIRMED WORKING** — all 3 buttons + `!prog3` `force_release` + taskbar-free bottom-center Instant Launch floating icon OSD (`dell5323-osd`) + hardened reconnect/security/manifest verified | Complete (`v0.1.0`) |

## 4. Automated Static & Physical Re-Validation (`v0.1.0` / `feature/stability-and-optimization`)

- **Workstation Static & Integration Suite (ASUS TUF Gaming F15 FX506HC):**
  - Command: `py -3 -u tests/run-audit-tests.py`
  - Result: **197 passed, 0 failed** (Unix LF checks, Python 3.15 AST & security checks, GNU `bash -n` syntax & security checks, systemd unit validation, PipeWire client/gain-budget checks, DMI/udev/hwdb/firmware checks, and sandboxed `manifest_helper.py` install/reinstall/partial-rollback/full-rollback test).
- **Physical Hardware Validation (Dell Inspiron 13z 5323, Ubuntu 26.04.1 LTS, Kernel `7.0.0-56-generic`):**
  - **CONFIRMED WORKING (`2026-12-25`):** Owner verified `feature/stability-and-optimization` end-to-end on the physical Dell Inspiron 13z 5323 (`install-all.sh`, manifest tracking, Project A touchpad, Project B hardened PipeWire client + conservative gain/preamp + 1.5 s floating OSD, and Project C hardened button daemon + `!prog3` + 1.5 s floating OSD all confirmed working).

