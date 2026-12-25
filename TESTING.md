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

## 3. Linux Validation Matrix (Planned)

| Feature Area | Subproject | Baseline Ubuntu Behavior | Patched Behavior | Verified Kernel(s) |
| :--- | :--- | :--- | :--- | :--- |
| PS/2 E7/EC detection & multi-touch | Project A (`alps-touchpad`) | `TBD` | `TBD` | `TBD` |
| Palm rejection, tapping, 2F/3F gestures | Project A (`alps-touchpad`) | `TBD` | `TBD` | `TBD` |
| CS4213 speakers, mic & jack detection | Project B (`maxxaudio`) | `TBD` | `TBD` | `TBD` |
| MaxxAudio 4 (`5B_MA4`) EQ & profile switching | Project B (`maxxaudio`) | `TBD` | `TBD` | `TBD` |
| Dedicated Physical Button 1 | Project C (`dedicated-buttons`) | `TBD` | `TBD` | `TBD` |
| Dedicated Physical Button 2 | Project C (`dedicated-buttons`) | `TBD` | `TBD` | `TBD` |
| Dedicated Physical Button 3 | Project C (`dedicated-buttons`) | `TBD` | `TBD` | `TBD` |
