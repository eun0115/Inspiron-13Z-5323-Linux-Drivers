# Hardware Reference Database — Dell Inspiron 13z 5323

> [!NOTE]
> All confirmed entries below were extracted directly from the live **Dell Inspiron 13z 5323** Windows hardware reconnaissance dump (`Inspiron-13Z-5323-Hardware-Dump_20261225-085111`).

---

## 1. System & Firmware Summary

| Field | Confirmed Value | Source |
| :--- | :--- | :--- |
| Manufacturer | `Dell Inc.` | `01-System-Information/computer-system.txt` |
| Model | `Inspiron 5323` | `01-System-Information/computer-system.txt` |
| Motherboard / Baseboard | `Dell Inc. 0J4MPR`, Version `A00` | `01-System-Information/baseboard.txt` |
| Dell Subsystem ID | `1028:055B` (`SUBSYS_055B1028`) | `06-ACPI-WMI-EC/pci-devices.txt` |
| BIOS Version | `A18` (`DELL - 2`), Release Date `2013-09-25` | `01-System-Information/bios.txt` |
| SMBIOS Version | `2.7` | `01-System-Information/bios.txt` |
| CPU | `Intel(R) Core(TM) i3-3217U @ 1.80GHz` (Family 6, Model 58, Ivy Bridge) | `05-Dedicated-Buttons/buttons-hid-keyboard-properties.txt` |
| GPU | `Intel(R) HD Graphics 4000` (`PCI\VEN_8086&DEV_0166&SUBSYS_055B1028&REV_09`) | `06-ACPI-WMI-EC/pci-devices.txt` |
| RAM | `17,032,015,872` bytes (~16 GB) | `01-System-Information/computer-system.txt` |
| Reference Windows OS | `Microsoft Windows 10 IoT Enterprise LTSC` (`10.0.19044`, 64-bit) | `01-System-Information/operating-system.txt` |

---

## 2. Project A — Alps Touchpad Subsystem

| Field | Confirmed Value |
| :--- | :--- |
| Device Description | `Dell Touchpad` (Manufacturer: `Alps Electric`) |
| Bus / Interface | **PS/2 (`i8042`)** — ACPI `\_SB.PCI0.LPCB.PS2M` under Intel HM77 LPC (`PCI\VEN_8086&DEV_1E57`) |
| Device Instance ID | `ACPI\DLL055B\4&49F8E50&0` |
| Hardware IDs | `ACPI\VEN_DLL&DEV_055B`, `ACPI\DLL055B`, `*DLL055B` |
| Compatible ID | `*PNP0F13` |
| Active Windows Driver Stack | `\Driver\mouclass` → `\Driver\ApfiltrService` (`Apfiltr.sys`) → `\Driver\i8042prt` → `\Driver\ACPI` |
| Active Driver Version / INF | `8.1200.101.214` (`09/20/2012`), `oem17.inf` (`Apfiltr.inf`), Section: **`MouFilter_Inst_W8_Dell_M13_05.ntamd64`** |
| Active Userspace Daemons | `Apoint.exe` (`8.0.101.155`), `ApMsgFwd.exe`, `Apntex.exe`, `HidFind.exe` (`C:\Program Files\DellTPad\`) |
| Confirmed Geometry & Resolution | `XResolution = 0x460` (1120), `YResolution = 0x220` (544), `ActiveAreaLength = 0x002A004F` (**42 mm × 79 mm**) |
| Alps Protocol Indicators (Registry) | `PinnacleAG_PacketSize = 9`, `MT_CirqueLogicEnable = 1`, `APF\AGP` (Pinnacle AG) + `APF\DOL` (Dolphin), `Target_ID = 0x00500273`, `EmulateDeviceID = 0x000A0273` |
| Touchpad Toggle Hotkey & LED | `OnOffHotkeyInfo = 0x0001E01E`, `TouchPadLEDOnOffReqToKBC = 0x21970102` |
| Confirmed Linux Protocol (`psmouse`) | **`AlpsPS/2 ALPS GlidePoint`**, `Vendor=0002 Product=0008 Version=0500` (**`ALPS_PROTO_V5` Dolphin**), `PROP=9` (`INPUT_PROP_POINTER` + `INPUT_PROP_SEMI_MT`), `BTN_TOOL_DOUBLETAP` + `TRIPLETAP` + `QUADTAP` |

---

## 3. Project B — Cirrus Logic Audio & Waves MaxxAudio Subsystem

| Field | Confirmed Value |
| :--- | :--- |
| PCI HDA Controller | `PCI\VEN_8086&DEV_1E20&SUBSYS_055B1028&REV_04` (Intel 7 Series / C216 Panther Point HDA, `\_SB.PCI0.HDEF`, bus 0 dev 27 fn 0) |
| Primary Audio Codec | **Cirrus Logic CS4213** (`HDAUDIO\FUNC_01&VEN_1013&DEV_4213&SUBSYS_1028055B&REV_1001`) |
| HDMI Display Audio Codec | Intel PantherPoint HDMI (`HDAUDIO\FUNC_01&VEN_8086&DEV_2806&SUBSYS_80860101&REV_1000`) |
| Active Windows Driver Stack | `\Driver\ksthunk` → `\Driver\HdAudAddService` (`HdAudio.sys`) → `\Driver\CirrusLFD` (`CSLFDx64.sys`) → `\Driver\HDAudBus` |
| Active Driver Version / INF | `6.24.14.1` (`08/05/2012`), `oem9.inf` (`cl_audio.inf`), Section: **`HDAudio.Cirrus_CONF_1028055B_4213.NTamd64`** *(also installed in store: `6.24.11.0`, `oem15.inf`)* |
| Active Audio Endpoints | Speakers: `SWD\MMDEVAPI\{0.0.0.00000000}.{5D463171-4376-4AEF-98D9-BA6A32C16761}`<br>Internal Mic: `SWD\MMDEVAPI\{0.0.1.00000000}.{3C0748DB-A2C5-4374-927A-C92A6D04FA16}` |
| Active Audio APO CLSIDs | Speakers SFX: `{62DC1A93-AE24-464C-A43E-452F824C4250}`, Speakers MFX: `{2DB9FE54-5E84-11DF-9B2D-001CC086FC44}`<br>Internal Mic SFX: `{2DB9FE55-5E84-11DF-9B2D-001CC086FC44}`, MFX: `{637C490D-EEE3-4C0A-973F-371958802DA2}` |
| Running Audio Services / UI | `AECLSr64.exe` (`AECLFilters`, `1.0.64.2`), `Cirrvus.exe` (`CirrusAudioService`), `CirrusAudioPanel_Dell.exe` (`1.1.18.0`), `MaxxAudioAPOShell64.dll` |
| Active Waves MaxxAudio Preset | **`5B_MA4.mps`** (Waves MaxxAudio 4, **188,383 bytes**, byte-size match to `HKLM\SOFTWARE\Waves Audio\MaxxAudio\Presets\Default\DefaultPreset` `BPAM` blob) |
| Confirmed CS4213 InitVerbs | `0x00170500`, `0x00970301`, `0x00950001`, `0x00940400`, `0x00950005`, `0x00940200` |
| Confirmed CS4213 ExitVerbs | `0x00170500`, `0x00970301`, `0x00950001`, `0x00940C00`, `0x00950005`, `0x00940E00`, `0x00471C1F`, `0x00671C30`, `0x00871C3E` |
| Confirmed CS4213 Pin Overrides | `n04PinConfigB0=0x20` (HP/LineOut), `n06PinConfigB0=0x30` (Ext Mic), `n08PinConfigB0=0x40`, `n08PinConfigB3=0x90` (Int Mic), `n04IgnoreHpEnable=1`, `n02SlavePin=0x02`, `URSettlingTime=500ms` |

---

## 4. Project C — Three Dedicated Physical Laptop Buttons & Hotkey Interfaces

| Component | Confirmed ACPI / PnP Identifier | BIOS Path | Notes |
| :--- | :--- | :--- | :--- |
| Direct Application Launch Button 1 | `ACPI\PNP0C32\1` (`GHID = 0x01`) | `\_SB.PCI0.LPCB.MBT1` | Triggered by EC `_Q70`: `Notify(MBT1, 0x80)` + `Notify(AMW0, 0xD0)` with WMI `(0x0000, 0xE0F0, 0x0001)` |
| Direct Application Launch Button 2 | `ACPI\PNP0C32\4&49F8E50&0` (`GHID = 0x02`) | `\_SB.PCI0.LPCB.MBT_` | Triggered by EC `_QAF`: `Notify(MBT_, 0x80)` + `Notify(AMW0, 0xD0)` with WMI `(0x0000, 0xE0F0, 0x0002)` |
| Dell ACPI-WMI Interface | `ACPI\PNP0C14\0` (`WmiAcpi`) | `\_SB.AMW0` | Event GUID `{9DBB5994-A997-11DA-B012-B622A1EF5492}` (`Notify 0xD0`), 24+ EC `_Qxx` event emitters |
| Embedded Controller | `ACPI\PNP0C09\4&49f8e50&0` | `\_SB.PCI0.LPCB.EC0_` | I/O ports `0x62` / `0x66`, 71 `_Qxx` query methods |
| Standard PS/2 Keyboard | `ACPI\MSFT0001\4&49F8E50&0` (`*PNP0303`) | `\_SB.PCI0.LPCB.PS2K` | `i8042prt` + `kbdclass` |
| Windows Hotkey Software | `Dell QuickSet 11.1.37` (`C:\Program Files\Dell\QuickSet\`) | N/A | `quickset.exe`, `UserBtn.exe` (Dell Instant Launch), `MobilityCenter.exe`, `dadkeyb.dll` |
| Physical Button 1 (Leftmost — Settings / Gears icon) | Opens Dell QuickSet / Instant Launch (`UserBtn.exe`) settings to configure/map Button 3 *(note: UI does not pop up under Win10 IoT LTSC)* | **CONFIRMED:** Upstream `Quickstart Button 1` (`PNP0C32:00`, `\_SB_.PCI0.LPCB.MBT1`, `KEY_UNKNOWN=240`) + `dell_wmi` `0x0000 / 0xe0f0` | Opens `dell5323-button-config` Instant Launch GUI to map Button 3 |
| Physical Button 2 (Middle — MaxxAudio icon) | Cycles Waves MaxxAudio 4 audio mode (`Movies` / `Music` / `Voice` / `Gaming` / `MaxxSense` / `Off`) | **CONFIRMED:** `dell_wmi` `0x0000 / 0xe02a` (press) + `0x0000 / 0xe02b` (release) via `\_SB_.AMW0` | Cycles `dell5323-audio-mode` PipeWire DSP preset + OSD |
| Physical Button 3 (Rightmost — Dell Instant Launch / User button) | User-configured via Button 1 (`UserBtn.exe`) as **Microphone Mute toggle** | **CONFIRMED:** PS/2 `atkbd serio0` (`isa0060/serio0`) translated set 2 scancode **`0x60`** (`setkeycodes 60` / `udev` `hwdb`) | Runs action configured by Button 1 GUI (default: Toggle Microphone Mute + OSD) |

---

## 5. ACPI Tables & Dell WMI (`\_SB.AMW0._WDG`)

Extracted from `08-Registry-Exports/01-HKLM-HARDWARE-ACPI.reg` and `06-ACPI-WMI-EC/ACPI-Tables-Binary/`:
- **`DSDT`**: `DELL__ / IVB-CPT` (`41,052` bytes)
- **`FACP` (FADT)**: `DELL__ / QA09___` (`268` bytes)
- **`SSDT`s**: `PmRef/Cpu0Ist` (2,276 B), `PmRef/CpuPm` (2,706 B), `DELL__/PtidDevc` (358 B), plus `SSDT.aml`, `SSDT_1.aml`, `SSDT_2.aml`
- **Other tables**: `APIC`, `ASF_`, `DBG2`, `FACS`, `FPDT`, `HPET`, `MCFG`, `MSDM`, `SLIC`, `UEFI` (×3), `XSDT`

### Confirmed `\_SB.AMW0._WDG` WMI GUIDs (8 Entries)

| WMI GUID | ObjectId / Notify | Instances | Flags | Role |
| :--- | :--- | :---: | :---: | :--- |
| `{8D9DDCBC-A997-11DA-B012-B622A1EF5492}` | `AA` | 1 | `0x00` | Dell WMI Descriptor data block |
| `{A80593CE-A997-11DA-B012-B622A1EF5492}` | `BA` | 1 | `0x02` | Dell SMBIOS over WMI method |
| `{DD8C7670-1CB5-11DB-A98B-669A0C200008}` | `BC` | 1 | `0x02` | Dell WMI method |
| `{9DBB5994-A997-11DA-B012-B622A1EF5492}` | `Notify=0xD0` | 1 | `0x08` | **Dell WMI Hotkey / Button Event** (`dell-wmi`) |
| `{A3776CE0-1E88-11DB-A98B-0800200C9A66}` | `BC` | 1 | `0x00` | Dell WMI event data buffer |
| `{05901221-D566-11D1-B2F0-00A0C9062910}` | `MO` | 1 | `0x00` | Embedded Binary MOF (`WQMO`) |
| `{72E6BB2F-8380-46B2-9A9F-6D3F513223E7}` | `S1` | 1 | `0x02` | OEM WMI method `S1` |
| `{2FAE25E0-C342-4F49-AD2F-0F06A958721A}` | `S2` | 1 | `0x00` | OEM WMI data block `S2` |

---

## 6. Complete PCI & USB Hardware Inventory

### PCI / PCIe Devices (`06-ACPI-WMI-EC/pci-devices.txt`)

| PCI ID | Subsystem ID | Device | Windows Driver |
| :--- | :--- | :--- | :--- |
| `8086:0154` (rev `09`) | `1028:055B` | 3rd Gen Core DRAM Controller | — |
| `8086:0166` (rev `09`) | `1028:055B` | Intel HD Graphics 4000 | `igfx` (`10.18.10.5161`) |
| `8086:1E31` (rev `04`) | `1028:055B` | Intel 7 Series USB 3.0 xHCI Controller | `USBXHCI` |
| `8086:1E3A` (rev `04`) | `1028:055B` | Intel Management Engine Interface | `MEIx64` (`11.0.0.1157`) |
| `8086:1E2D` (rev `04`) | `1028:055B` | Intel 7 Series USB 2.0 EHCI #2 | `usbehci` |
| `8086:1E20` (rev `04`) | `1028:055B` | Intel 7 Series High Definition Audio Controller | `HDAudBus` |
| `8086:1E10` (rev `C4`) | `1028:055B` | Intel 7 Series PCIe Root Port 1 | `pci` |
| `8086:1E18` (rev `C4`) | `1028:055B` | Intel 7 Series PCIe Root Port 5 | `pci` |
| `8086:1E26` (rev `04`) | `1028:055B` | Intel 7 Series USB 2.0 EHCI #1 | `usbehci` |
| `8086:1E57` (rev `04`) | `1028:055B` | Intel HM77 Express Chipset LPC Controller | `msisadrv` |
| `8086:1E03` (rev `04`) | `1028:055B` | Intel 7 Series SATA AHCI Controller | `storahci` |
| `8086:1E22` (rev `04`) | `1028:055B` | Intel 7 Series SMBus Host Controller | — |
| `8086:0887` (rev `C4`) | `8086:4462` | Intel Centrino Wireless-N 2230 | `NETwNe64` (`15.18.0.1`) |
| `1969:1090` (rev `10`) | `1028:055B` | Qualcomm Atheros AR8162 Fast Ethernet | `L1C` (`2.1.0.12`) |

### USB Devices (`06-ACPI-WMI-EC/usb-devices.txt`)

| USB VID:PID | Device | Windows Driver |
| :--- | :--- | :--- |
| `8087:07DA` (rev `7869`) | Intel Wireless Bluetooth | `BTHUSB` |
| `0C45:644B` (rev `2806`) | Integrated Webcam (Microdia / Sonix) | `usbvideo` |
| `8087:0024` (×2) | Intel Integrated Rate Matching Hubs | `usbhub` |
| *(Installed driver)* | Realtek USB 2.0 Card Reader (`rtsuer.inf` / `rtsuvstor.inf`) | `rtsuer` |
