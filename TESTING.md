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
| PS/2 `ALPS_PROTO_V5` glide, pressure & tap-to-click | Project A (`alps-touchpad`) | Works with default `psmouse` | Round 1: stiff glide (`25:15`). Round 2: glide fixed (`10:8`), tap-to-click did not activate (`gsettings` missed `XDG_RUNTIME_DIR`) | Passed `XDG_RUNTIME_DIR` to `gsettings`, enabled `tap-and-drag`, lowered `AttrPressureRange=8:5` (`875ab66`) |
| CS4213 HDA codec + MaxxAudio 4 DSP loudness | Project B (`maxxaudio`) | Raw speakers sound thin/harsh | Round 1: quiet until over-amplified. Round 2: loudness & tone improved (`+4.5/+5.5 dB` makeup + unity HW sink) | Confirmed working; retained in unified persistent graph (`2f74b10`) |
| MaxxAudio 4 live profile switching & playback continuity | Project B (`maxxaudio`) | No native switcher | Round 3: live `pw-cli` kept audio running, but full `pw-dump` + `wpctl` mixer touches on every click + tight quantum caused playback lag | Pure-bash hot path (~5 ms) using cached `ctrl_id` + `node.latency=1024/48000` + removed blocking `ExecStartPost` |
| Dedicated Physical Buttons 1, 2 & 3 | Project C (`dedicated-buttons`) | Unbound / unmapped | Round 3: Button 3 (`atkbd 0x60`) worked on click #1 then triggered stuck-key auto-repeat storm (30×/s) freezing desktop while audio kept playing — hardware EC sends NO break/release scancode! | Added `KEYBOARD_KEY_60=!prog3` (`atkbd` `force_release`) + 200 ms `flock -n` cooldown guard in `dell5323-run-button3` + GTK 3 first / `GSK_RENDERER=cairo` fallback |
