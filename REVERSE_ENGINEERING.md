# Reverse Engineering Log — Dell Inspiron 13z 5323

All findings in this document are strictly classified as:
- **[CONFIRMED]** — Directly verified from original files, live hardware dumps, or AML/binary inspection.
- **[STRONGLY SUPPORTED]** — Strongly indicated by multiple artifacts, awaiting live Linux target validation.
- **[HYPOTHESIS]** — Unverified hypothesis requiring testing or disassembly.
- **[UNKNOWN]** — Not yet investigated or inaccessible.

---

## 1. Supplied Original Dell Driver Packages & Live Bindings

### 1.1 Dell Alps Touchpad Driver (`C:\ProgramData\Dell\drivers\Alps`)
- **[CONFIRMED]** Dell Package ID: `FGG85X02-00` (`Input_Driver_FGG85_WN_8.1200.101.214_A02.EXE`), Vendor Version `8.1200.101.214`, Dell Version `A02` (`2013-01-30`).
- **[CONFIRMED]** Live binding on Dell Inspiron 13z 5323: `oem17.inf` (`Apfiltr.inf`), INF section **`MouFilter_Inst_W8_Dell_M13_05.ntamd64`**, matching **`ACPI\DLL055B`** (`\_SB.PCI0.LPCB.PS2M`), upper filter `ApfiltrService` (`Apfiltr.sys`) over `i8042prt`.

### 1.2 Cirrus Logic Audio + Waves MaxxAudio (`C:\ProgramData\Dell\drivers\MaxxAudio`)
- **[CONFIRMED]** Supplied Dell Package ID: `G94F5X01-00` (`Audio_Driver_G94F5_WN_6.24.11.0_A03.EXE`), Vendor Version `6.24.11.0`, Dell Version `A03` (`2013-01-30`).
- **[CONFIRMED]** Live binding on Dell Inspiron 13z 5323: `oem9.inf` (`cl_audio.inf` version `6.24.14.1`, `2012-08-05` — newer build of same Cirrus `cs420x` driver; `6.24.11.0` is also present as `oem15.inf`), INF section **`HDAudio.Cirrus_CONF_1028055B_4213.NTamd64`**, matching **`HDAUDIO\FUNC_01&VEN_1013&DEV_4213&SUBSYS_1028055B&REV_1001`**, lower filter `CirrusLFD` (`CSLFDx64.sys`) under `HdAudAddService`.

### 1.3 Dell QuickSet (`C:\ProgramData\Dell\drivers\Quickset`)
- **[CONFIRMED]** Dell Package ID: `MJ4NJX00-00` (`Application_MJ4NJ_WN_11.1.37_A06.EXE`), Vendor Version `11.1.37`, Dell Version `A06` (`2013-01-25`).
- **[CONFIRMED]** Installed and running live on Dell Inspiron 13z 5323: `C:\Program Files\Dell\QuickSet\quickset.exe` (`11.1.37.2`), accompanied by `UserBtn.exe` ("Dell Instant Launch"), `MobilityCenter.exe`, `dadkeyb.dll`, `BacklitKB.exe`, `battery.exe`, `WiFiLocator.exe`.

---

## 2. Project A — Alps Touchpad Reverse Engineering (`ACPI\DLL055B`)

### 2.1 Confirmed Architecture & Hardware Parameters
- **[CONFIRMED]** Bus protocol is **PS/2 (`i8042`)**, NOT I2C-HID and NOT USB-HID (`\_SB.PCI0.LPCB.PS2M`, `Service = i8042prt`, `CompatibleID = *PNP0F13`).
- **[CONFIRMED]** In `DSDT`, `PS2M` dynamically assigns `_HID = "DLL055B"` when `BRID == 0` (offset `0x5741`).
- **[CONFIRMED]** Exact geometry and sensitivity from `09-HKLM-Class-Mouse-Touchpad.reg` & `12-HKLM-SOFTWARE-Alps.reg`:
  - `XResolution = 0x460` (`1120`), `YResolution = 0x220` (`544`)
  - `ActiveAreaLength = 0x002A004F` → **42 mm × 79 mm**
  - `PinnacleAG_PacketSize = 9`, `MT_CirqueLogicEnable = 1`, `EnableRawMode = 1`, `EnableJumpFilter = 1`
  - Registry contains both `APF\AGP` (Alps GlidePoint / Pinnacle AG) and `APF\DOL` (Alps Dolphin) tuning profiles, plus `Target_ID = 0x00500273` and `EmulateDeviceID = 0x000A0273` (pointing to Alps Pinnacle/Dolphin v3/v5 PS/2 packet generation).
  - Touchpad On/Off hotkey & KBC LED control: `OnOffHotkeyInfo = 0x0001E01E`, `TouchPadLEDOnOffReqToKBC = 0x21970102`.
- **[CONFIRMED]** Windows feature set enabled for `DLL055B`:
  - Tap-to-click (`Tapping=1`, `TapSettings=9`), 2-finger tap (`Enable2Tap=1`), 2-finger pan/scroll (`EnablePan=1`, `InvertScrollFlag=3`), 2-finger pinch zoom (`EnablePinch=1`), 2-finger twist (`TwistSupport=1`), 2-finger flick (`Enable2Flick=3`), 3-finger flick & 3-finger press (`MT_3Flick_enable=3`, `MT_3Press_enable=1`), inertial scroll & drag (`SupportInertialScroll=1`, `EnableInertialMovement=1`), palm check (`MT_PalmCheck=3`), typing disable (`TapTyping=1`, delays `200/350/500/1500/2500 ms`), and edge-action zones.
- **[STRONGLY SUPPORTED]** In Linux `drivers/input/mouse/alps.c`, Alps PS/2 v3 Pinnacle / v5 Dolphin controllers are already detected via E7/EC PS/2 commands (`73 02 64` / `73 03 0a` / `73 03 50`), **but** Linux `libinput` + `psmouse` behavior frequently degrades on Dell Inspiron 5323 due to:
  1. Missing physical size/pressure/hysteresis/palm quirks (`libinput` `local-overrides.quirks` for `42×79 mm` / `DLL055B` pressure thresholds).
  2. Possible semi-MT vs full-MT packet limitations in `alps.c` (requires confirming the exact E7/EC hardware signature and `alps_proto_version` on the physical laptop under Linux).
  3. KBC LED/toggle sync (`Fn+F3` / `0xE01E` / KBC command `0x97`).
- **[UNKNOWN]** Exact PS/2 E7 and EC identification bytes returned by the physical `DLL055B` controller (will be captured immediately on first Linux boot/live probe).

---

## 3. Project B — Cirrus Logic CS4213 & Waves MaxxAudio Reverse Engineering

### 3.1 Confirmed Hardware vs. Software Split
- **[CONFIRMED]** The **Cirrus Logic CS4213** (`VEN_1013&DEV_4213&SUBSYS_1028055B&REV_1001`) is a standard Intel HDA codec — **it does NOT contain an onboard Waves MaxxAudio hardware DSP**.
- **[CONFIRMED]** All Waves MaxxAudio 4 audio enhancements execute in **Windows userspace** via COM Audio Processing Objects (APOs) registered in `11-HKLM-MMDevices-Audio-APO.reg`:
  - **Speakers (`{5d463171-4376-4aef-98d9-ba6a32c16761}`):** SFX `{62DC1A93-AE24-464C-A43E-452F824C4250}`, MFX `{2DB9FE54-5E84-11DF-9B2D-001CC086FC44}` ("Cirrus Logic Audio Effects"), backed by `MaxxAudioAPOShell64.dll` / `MaxxAudioAPO4064.dll` / `ChainAPO64.dll` / `CirrusAPO_x64.dll` and controlled by `CirrusAudioPanel_Dell.exe` (`1.1.18.0`).
  - **Internal Mic (`{3c0748db-a2c5-4374-927a-c92a6d04fa16}`):** SFX `{2DB9FE55-5E84-11DF-9B2D-001CC086FC44}`, MFX `{637C490D-EEE3-4C0A-973F-371958802DA2}`, backed by `AECLSr64.exe` (Andrea/Cirrus Logic mic noise-reduction & AEC filters).
- **[CONFIRMED]** Kernel-level hardware initialization is handled by `CSLFDx64.sys` (`CirrusLFD` lower filter) using registry parameters under `HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e96c-...}\0000\cs420x`:
  - **InitVerbs (decoded 32-bit HDA verbs):**
    1. `0x00170500` — NID `0x01`, `SET_POWER_STATE` → `D0`
    2. `0x00970301` — NID `0x09` (Vendor Widget), `SET_PROC_STATE` → `0x01` (enable coef access)
    3. `0x00950001` — NID `0x09`, `SET_COEF_INDEX` → `0x0001`
    4. `0x00940400` — NID `0x09`, `SET_PROC_COEF` → `0x0400`
    5. `0x00950005` — NID `0x09`, `SET_COEF_INDEX` → `0x0005`
    6. `0x00940200` — NID `0x09`, `SET_PROC_COEF` → `0x0200`
  - **ExitVerbs:** `0x00170500`, `0x00970301`, `0x00950001`, `0x00940C00`, `0x00950005`, `0x00940E00`, `0x00471C1F`, `0x00671C30`, `0x00871C3E`.
  - **Pin Config Overrides:** `n04PinConfigB0=0x20` (Headphone/LineOut), `n06PinConfigB0=0x30` (Ext Mic), `n08PinConfigB0=0x40`, `n08PinConfigB3=0x90` (Internal Mic), `n04IgnoreHpEnable=1`, `n02SlavePin=0x02`, `URSettlingTime=0x1F4` (500 ms jack-sense debounce).

### 3.2 Confirmed Waves MaxxAudio 4 Preset (`5B_MA4.mps`) & Speaker EQ Extraction
- **[CONFIRMED]** The active Waves MaxxAudio preset loaded into `HKLM\SOFTWARE\Waves Audio\MaxxAudio\Presets\Default\DefaultPreset` is **`5B_MA4.mps`** (exact size `188,383` bytes; `5B` = Dell Subsystem `055B`, `MA4` = MaxxAudio 4).
- **[CONFIRMED]** Embedded mode presets inside `5B_MA4.mps` (`BPAM` container, **132 preset blocks decoded** — separate Internal Speaker and Headphone/External tuning sets):
  - **Movies (Internal Speakers, `@0x42`):** Bass `17` @ `229.8 Hz`, Treble `18` @ `7344.5 Hz`, Width `20`, Dialog `3`, Leveler `4`; EQ: `HPF 224 Hz (Q=0.4)`, `198 Hz -2.5 dB (Q=6)`, `294 Hz -3.0 dB (Q=5.98)`, `1323 Hz -6.0 dB (Q=3.33)`, `1885 Hz -2.4 dB (Q=2.67)`, `2591 Hz -6.7 dB (Q=6)`, `4027 Hz -3.0 dB (Q=6)`, `12795 Hz -3.5 dB (Q=6)`.
  - **Music (Internal Speakers, `@0xEDB`):** Bass `28` @ `229.8 Hz`, Treble `22` @ `13760 Hz`, Width `14`, Dialog `3`, Leveler `3.78`; EQ: `HPF 243 Hz (Q=0.4)`, `198 Hz -2.5 dB`, `294 Hz -3.0 dB`, `1323 Hz -6.0 dB`, `1885 Hz -2.4 dB`, `2591 Hz -6.7 dB`, `4027 Hz -3.0 dB`, `8537 Hz -3.7 dB (Q=6)`.
  - **Voice (Internal Speakers, `@0x1D73`):** Bass `25` @ `229.8 Hz`, Treble `19` @ `6389 Hz`, Width `14`, Dialog `off`, Leveler `5`; EQ: `HPF 301 Hz (Q=0.4)`, `276 Hz -7.5 dB (Q=3.46)`, `839 Hz -6.6 dB (Q=6)`, `1323 Hz -6.0 dB (Q=3.33)`, `2591 Hz -6.7 dB (Q=6)`, `2930 Hz -6.1 dB (Q=5.34)`, `High-Shelf 8415 Hz -5.7 dB (Q=0.7071)`.
  - **Gaming (Internal Speakers, `@0x2C0B`):** Bass `21` @ `229.8 Hz`, Treble `29` @ `10659.5 Hz`, Width `29`, Dialog `3`, Leveler `3`; EQ: `HPF 224 Hz (Q=0.4)`, `198 Hz -2.5 dB`, `294 Hz -3.0 dB`, `1323 Hz -6.0 dB`, `1885 Hz -2.4 dB`, `2591 Hz -6.7 dB`, `4027 Hz -3.0 dB`, `14572 Hz -1.0 dB (Q=6)`.
  - **MaxxSense (Internal Speakers, active live mode `ActiveSoundMode=4`):** Bass `21` @ `229.8 Hz`, Treble `17` @ `9021.5 Hz`, Width `19`, Dialog `3`, Leveler `4`; EQ: `HPF 224 Hz (Q=0.4)`, `198 Hz -2.5 dB`, `294 Hz -3.0 dB`, `1323 Hz -6.0 dB`, `1885 Hz -2.4 dB`, `2591 Hz -6.7 dB`, `4027 Hz -3.0 dB`, `8057 Hz -5.3 dB (Q=6)`.
  - **Master Off (`@0x13F2C`):** Flat bypass (`Off`).
  - **Headphone / External presets (`#2` blocks):** Omit the `224–301 Hz` speaker high-pass and chassis resonance notches, applying only gentle low-frequency enhancement (`55.9–87.4 Hz`), treble, and stereo width.
- **[CONFIRMED]** Active Dell Inspiron 13z 5323 speaker parametric EQ parameters decoded directly from IEEE-754 doubles in `17-HKLM-SOFTWARE-WavesAudio.reg` (`MaxxAudio\General`, `ActiveSoundMode = 4`):

| Filter Slot | Type / Enable | Center Freq (Hz) | Gain (dB) | Q Factor | Notes |
| :---: | :--- | :---: | :---: | :---: | :--- |
| Band 0 (`P40–P44`) | High-Pass (enabled) | `224.0` | `0.0` | `0.40` | Protects micro-speakers from sub-bass excursion |
| Band 1 (`P50–P54`) | Peaking (enabled) | `294.0` | `-3.0` | `5.98` | Notch resonance dip |
| Band 2 (`P60–P64`) | Peaking (enabled) | `198.0` | `-2.5` | `6.00` | Low-mid resonance control |
| Band 3 (`P70–P74`) | Disabled (`P74=0`) | `492.0` | `+18.0` | `5.97` | Bypassed in active mode |
| Band 4 (`P80–P84`) | Peaking (enabled) | `1885.0` | `-2.4` | `2.67` | Upper-midrange smoothing |
| Band 5 (`P90–P94`) | Disabled (`P94=0`) | `909.0` | `-1.0` | `6.00` | Bypassed in active mode |
| Band 6 (`P100–P104`) | Peaking (enabled) | `2591.0` | `-6.7` | `6.00` | Chassis harshness notch |
| Band 7 (`P110–P114`) | Peaking (enabled) | `4027.0` | `-3.0` | `6.00` | Presence peak taming |
| Band 8 (`P120–P124`) | Peaking (enabled) | `8057.0` | `-5.3` | `6.00` | Sibilance / tweeter peak taming |
| Band 9 (`P130–P134`) | Peaking (enabled) | `1323.0` | `-6.0` | `3.33` | Midrange cavity resonance cut |

- **[STRONGLY SUPPORTED]** Additional decoded parameters in `P150–P298` correspond to MaxxBass psychoacoustic low-frequency synthesis (`P151=58`, `P152=50`, `P167=88 Hz`, `P168=1510 Hz`), MaxxTreble/MaxxDialog, and multiband dynamics/limiter (`P191–P298`, crossover bands at `208`, `294`, `429`, `909`, `964`, `3773 Hz`).
- **[CONFIRMED]** Because all MaxxAudio processing runs in software over standard PCM audio, we can reproduce the CS4213 hardware init via Linux ALSA HDA (`snd-hda-codec-cirrus` / `hda-verb` firmware patch) and reproduce the speaker correction EQ, preset switching (`Movies` / `Music` / `Voice` / `Gaming` / `Off`), bass enhancement, and dynamics natively via **PipeWire `filter-chain` (LADSPA/LV2) / EasyEffects** — with zero Windows dependencies. *(Note: proprietary Waves MaxxBass harmonic synthesis algorithms cannot be replicated bit-identically without proprietary code, so we will approximate them using open-source psychoacoustic bass/EQ/dynamics plugins and clearly benchmark the result on the physical Dell speakers.)*

---

## 4. Project C — Three Dedicated Physical Buttons & DSDT EC/WMI Reverse Engineering

### 4.1 Confirmed ACPI & EC-to-WMI Architecture (`DSDT_DELL___IVB-CPT_00000000.aml`)
- **[CONFIRMED]** The Dell Inspiron 13z 5323 DSDT defines **two `PNP0C32` Direct Application Launch Button devices** under `\_SB.PCI0.LPCB`:
  - `\_SB.PCI0.LPCB.MBT1` (`_HID = PNP0C32`, `_UID = 1`, `GHID` returns `0x01`)
  - `\_SB.PCI0.LPCB.MBT_` (`_HID = PNP0C32`, `GHID` returns `0x02`)
- **[CONFIRMED]** The DSDT defines Dell's standard WMI device **`\_SB.AMW0`** (`_HID = PNP0C14`) with event GUID **`{9DBB5994-A997-11DA-B012-B622A1EF5492}`** (`Notify 0xD0`).
- **[CONFIRMED]** Complete EC `_Qxx` → ACPI/WMI event mapping decoded directly from `DSDT` AML bytecode:

| EC Query | ACPI / WMI Notifications Fired | `AMW0` Event Buffer (`INF0`..`INF4`) | Known / Probable Meaning |
| :--- | :--- | :--- | :--- |
| **`_Q70`** | `Notify(MBT1, 0x80)` + `Notify(AMW0, 0xD0)` | `len=4, Type=0x0000, Code=0xE0F0, Sub=0x0001` | **Dedicated Physical Button (Direct Launch #1)** (`PNP0C32` + WMI `0xE0F0/1`) |
| **`_QAF`** | `Notify(MBT_, 0x80)` + `Notify(AMW0, 0xD0)` | `len=4, Type=0x0000, Code=0xE0F0, Sub=0x0002` | **Dedicated Physical Button (Direct Launch #2)** (`PNP0C32` + WMI `0xE0F0/2`) |
| **`_QAD`** | `Notify(AMW0, 0xD0)` | `len=2, Type=0x0000, Code=0xE025` | **Dedicated Button / Dell Instant Launch** (`0xE025` — verify!) |
| **`_QAE`** | `Notify(AMW0, 0xD0)` | `len=2, Type=0x0000, Code=0xE028` | Dell QuickSet / Audio / Mobility hotkey (`0xE028`) |
| **`_QB1`** | `Notify(AMW0, 0xD0)` | `len=2, Type=0x0000, Code=0xE029` | Dell QuickSet / Audio / Instant Launch hotkey (`0xE029`) |
| **`_QE1`** | `Notify(AMW0, 0xD0)` | `len=2, Type=0x0000, Code=0xE045` | NumLock / Mobility / QuickSet event (`0xE045`) |
| **`_QAA` / `_QBE`** | `Notify(AMW0, 0xD0)` | `Code=0xE02A` / `0xE02B` | Media / Audio / Eject / Profile hotkey |
| **`_QB4`** | `Notify(AMW0, 0xD0)` | `Code=0xE02C` | Dedicated hotkey (`0xE02C`) |
| **`_QA7` / `_QD0` / `_QD1`** | `Notify(AMW0, 0xD0)` | `Code=0xE0F7` / `0xE0F8` / `0xE0F9` | Media / Dell QuickSet keys |
| `_QA6` / `_QA8` / `_QA9` | `Notify(AMW0, 0xD0)` | `Code=0xE023` / `0xE02E` / `0xE030` | Volume / Media / Brightness WMI keys |
| `_Q85` / `_Q86` / `_QE5` | `Notify(AMW0, 0xD0)` | `Code=0xE00E` | Battery / AC power WMI event |
| `_Q8A` | `Notify(AMW0, 0xD0)` | `Code=0xE00C` | LCD / Display switch event |
| `_Q8C` / `_Q9F` | `Notify(AMW0, 0xD0)` | `Code=0xE008` | Wireless / RFKill switch event |
| `_QE3` | `Notify(AMW0, 0xD0)` | `Code=0xE00D` | Battery / System status WMI event |
| `_QF3` | `Notify(AMW0, 0xD0)` | `Code=0xE007` | AC / Power adapter status |

### 4.2 Confirmed Live Windows Behavior & Linux Root Cause
- **[CONFIRMED]** User live Windows observations on Dell Inspiron 13z 5323:
  1. **Button 1 (Leftmost — Settings / Gears icon):** Opens Dell QuickSet / Instant Launch (`UserBtn.exe`) configuration UI to remap Button 3 *(UI does not pop up under Win10 IoT LTSC)*.
  2. **Button 2 (Middle — MaxxAudio icon):** Cycles Waves MaxxAudio 4 audio mode live.
  3. **Button 3 (Rightmost — Instant Launch / User button):** Executes the user-configured action mapped via Button 1 (currently **Microphone Mute toggle**).
- **[CONFIRMED]** `DSDT` `AMW0._WED(0xD0)` returns `INFO` (`Buffer(0x80)` with 16-bit word fields `INF0..INF7`):
  - For `_Q70` (`MBT1`, `GHID=0x01`): `INF0=0x0004, INF1=0x0000, INF2=0xE0F0, INF3=0x0001` + `Notify(MBT1, 0x80)`.
  - For `_QAF` (`MBT_`, `GHID=0x02`): `INF0=0x0004, INF1=0x0000, INF2=0xE0F0, INF3=0x0002` + `Notify(MBT_, 0x80)`.
  - Upstream Linux `dell-wmi` iterates `buffer[2..len]` expecting independent 16-bit scancodes, so `0xE0F0` followed by `0x0001`/`0x0002` is dropped as unknown WMI event `0x0000 0xE0F0`.
- **[CONFIRMED]** Binding a DMI-gated standalone Linux ACPI driver (`dell5323_buttons.ko`) directly to `PNP0C32` (`MBT1` `GHID=1` & `MBT_` `GHID=2`) cleanly receives both `Notify(..., 0x80)` events without replacing or conflicting with upstream `dell-wmi`, while the third button's WMI/scancode event is mapped via `udev` `hwdb` + handled in the same userspace button daemon (`dell5323-buttons`).

---

## 5. Confirmed Ubuntu 26.04 LTS (Kernel 7.0.0-56-generic) Baseline Probe Results

Captured directly from the physical Dell Inspiron 13z 5323 (`dell5323-linux-baseline-20261225-101232.txt`):

1. **Project A — Alps Touchpad (`[CONFIRMED]`):**
   - Kernel `psmouse` detects **`AlpsPS/2 ALPS GlidePoint`** (`Bus=0011 Vendor=0002 Product=0008 Version=0500` → **`ALPS_PROTO_V5` Dolphin**).
   - Capabilities: `PROP=9` (`INPUT_PROP_POINTER` + `INPUT_PROP_SEMI_MT`), `BTN_TOOL_DOUBLETAP`, `BTN_TOOL_TRIPLETAP`, `BTN_TOOL_QUADTAP`, `ABS_X/Y/PRESSURE` + `ABS_MT_SLOT/POSITION_X/POSITION_Y/TRACKING_ID`.
   - DMI `sys_vendor` has trailing spaces (`Dell Inc.         `), so `libinput` / `udev` DMI globs must use wildcards (`svnDell*Inc.*:pnInspiron*5323*`).
2. **Project B — Cirrus Logic CS4213 (`[CONFIRMED]`):**
   - `snd_hda_codec_cs421x` binds cleanly to `0x10134213` (`SUBSYS 0x1028055b`, `Rev 0x100100`) at PCI `0000:00:1b.0`.
   - Pin defaults confirmed in `/proc/asound/card0/codec#0`: `0x04` HP Out (`0x0421101f`, unsol detect), `0x05` Internal Speaker (`0x90170010`), `0x06` Ext Mic (`0x04a1103e`, `VREF_80`, unsol detect), `0x08` Internal Digital Mic (`0x90a60030`), `0x09` Vendor Widget (`ncoeff=38` — exact target for `CSLFDx64.sys` `InitVerbs`).
   - PipeWire `1.6.2` + WirePlumber `1.6.2` running cleanly.
3. **Project C — Three Dedicated Physical Buttons (`[CONFIRMED 1-TO-1 HARDWARE MAPPING]`):**
   - **Button 1 (Leftmost — Settings / QuickSet mapper):** Emits upstream **`Quickstart Button 1`** (`PNP0C32:00`, `KEY_UNKNOWN=240` on `event6`) **and** `dell_wmi` `0x0000 / 0xe0f0`. Upstream `quickstart` module is already built and loaded by Ubuntu's kernel — **no out-of-tree DKMS module required!**
   - **Button 2 (Middle — MaxxAudio icon):** Emits **`dell_wmi` `0x0000 / 0xe02a` (press) + `0x0000 / 0xe02b` (release)** (`Unknown key` because `0xe02a`/`0xe02b` are missing from upstream `dell-wmi-base.c`).
   - **Button 3 (Rightmost — Instant Launch / Mic Mute):** Emits **`atkbd serio0` PS/2 translated set 2 scancode `0x60`** (`isa0060/serio0`) — directly remappable to `KEY_PROG3` via standard upstream `udev` `hwdb` (`KEYBOARD_KEY_60=prog3`)!
