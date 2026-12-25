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
| PS/2 `ALPS_PROTO_V5` glide & pressure | Project A (`alps-touchpad`) | Works with default `psmouse` | `AttrPressureRange=25:15` + `AttrThumbPressureThreshold=85` felt stiff and required hard pressing | Lowered to `AttrPressureRange=10:8`, raised `AttrPalmPressureThreshold=120`, removed thumb clamp, set GNOME `speed=0.35` (`beed6e3`) |
| CS4213 HDA codec + MaxxAudio 4 DSP loudness | Project B (`maxxaudio`) | Raw speakers sound thin/harsh | EQ sounds noticeably better than default when over-amplified, but started quiet (HW sink stuck at `40%` + missing makeup gain) | Added `+4.5 dB` (`+5.5 dB` Voice) flat makeup gain + sets underlying CS4213 sink to unity `100%` (`4452908`) |
| MaxxAudio 4 live profile switching & OSD | Project B (`maxxaudio`) | No native switcher | Mode switch did not apply cleanly until popup closed (`wpctl` box-drawing `│` broke `$1` ID parsing; blocking `notify-send` with no `-t`) | Fixed `wpctl` numeric ID regex, added `flock` + 40 ms fast polling + async `-t 800` transient OSD (`4452908`) |
| Dedicated Physical Button 1 (Settings / QuickSet GUI) | Project C (`dedicated-buttons`) | Unbound (`Quickstart Button 1` `KEY_UNKNOWN`) | Works after reboot | Added native GTK 4 UI + `graphical-session.target` env propagation (`05dda59`) |
| Dedicated Physical Button 2 (MaxxAudio cycle) | Project C (`dedicated-buttons`) | Unmapped `dell_wmi 0xe02a` | Works after reboot | Lowered debounce to `0.18s` for snappy cycling (`05dda59`) |
| Dedicated Physical Button 3 (Instant Launch / Mic Mute) | Project C (`dedicated-buttons`) | Unmapped `atkbd 0x60` | Toggles mic mute after reboot, but OSD notification did not appear | Made `notify-send` synchronous (`timeout=1.5`, `-t 900`, `transient:true`) + `gdbus` fallback so GNOME doesn't reap child process (`05dda59`) |
