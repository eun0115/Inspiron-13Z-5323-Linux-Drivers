# Reverse Engineering Log — Dell Inspiron 13z 5323

All findings in this document are strictly classified as:
- **[CONFIRMED]** — Directly verified from original files, live hardware dumps, or disassembly.
- **[STRONGLY SUPPORTED]** — Strongly indicated by multiple artifacts, awaiting live target confirmation.
- **[HYPOTHESIS]** — Unverified hypothesis requiring testing or deeper analysis.
- **[UNKNOWN]** — Not yet investigated or inaccessible.

---

## 1. Supplied Original Dell Driver Packages (Initial Inventory)

The following extracted Dell Update Packages were supplied on the development workstation under `C:\ProgramData\Dell\drivers\`:

### 1.1 Dell Alps Touchpad Driver (`C:\ProgramData\Dell\drivers\Alps`)
- **[CONFIRMED]** Dell Package ID: `FGG85X02-00` (`Input_Driver_FGG85_WN_8.1200.101.214_A02.EXE`)
- **[CONFIRMED]** Vendor Version: `8.1200.101.214`, Dell Version: `A02`, Release Date: January 30, 2013
- **[CONFIRMED]** Key components observed:
  - Kernel driver: `Vi64\Apfiltr.sys` (447,864 bytes), `Vi32\Apfiltr.sys` (373,112 bytes)
  - INF & catalog: `Vi64\Apfiltr.inf`, `Vi64\apfiltr.cat` (plus `Vi32\` equivalents)
  - Userspace daemon / libraries / UI: `Apoint.exe`, `Apoint.dll`, `ApMsgFwd.exe`, `ApntEx.exe`, `ApMouCpl.dll`, `Vxdif.dll`, `DellTouchpad.exe`, `DellTPad.exe`, `hidfind.exe`
- **[UNKNOWN]** Exact hardware ID matched on the physical Dell Inspiron 13z 5323 (pending Phase 0 live dump).

### 1.2 Cirrus Logic Audio + Waves MaxxAudio (`C:\ProgramData\Dell\drivers\MaxxAudio`)
- **[CONFIRMED]** Dell Package ID: `G94F5X01-00` (`Audio_Driver_G94F5_WN_6.24.11.0_A03.EXE`)
- **[CONFIRMED]** Vendor Version: `6.24.11.0`, Dell Version: `A03`, Release Date: January 30, 2013
- **[CONFIRMED]** Key components observed:
  - Kernel filter drivers: `Drivers\CSLFDX64.sys` (lower filter?), `Drivers\CSUFDX64.sys` (upper filter?) + x86 equivalents
  - INF & catalogs: `Drivers\CL_Audio.inf` (2.56 MB), `Drivers\cs420x64.cat`, `Drivers\cs420x86.cat`
  - Audio Processing Objects (APOs): `ChainAPO64.dll`, `CirrusAPO_x64.dll`, `CRAPO64.dll`, `FFMicAPO64.dll`, `MaxxAudioAPO30x64.dll`, `MaxxAudioAPO4064.dll`, `MaxxAudioAPOShell64.dll`, `MaxxVoiceAPO64.dll`, `AECL*` modules & `AECLSr64.exe`
  - MaxxAudio/MaxxVoice preset files (`.mps`): `5354_MA3.mps`, `55_MA3.mps`, `5657_MVP_*.mps`, `58_MVP_*.mps`, `5B_MA4.mps`, `5C_MVP_*.mps`, `MA3_SKDY.mps`, `MA4_SKDY.mps`, `MVP_SKDY.mps`
  - Installers: `Drivers\Cirrus Logic Audio x64.msi`, `GUI\Setup_x64.msi` (+ x86 equivalents)
- **[UNKNOWN]** Exact HDA codec ID, Subsystem ID, active `.mps` preset, and Windows Audio Endpoint APO chain on the physical Dell Inspiron 13z 5323 (pending Phase 0 live dump).

### 1.3 Dell QuickSet (`C:\ProgramData\Dell\drivers\Quickset`)
- **[CONFIRMED]** Dell Package ID: `MJ4NJX00-00` (`Application_MJ4NJ_WN_11.1.37_A06.EXE`)
- **[CONFIRMED]** Vendor Version: `11.1.37`, Dell Version: `A06`, Release Date: January 25, 2013
- **[CONFIRMED]** Key components observed:
  - `Quickset64.msi` (6,152,704 bytes), `QuickSet32.msi` (5,461,504 bytes), `Setup.exe`
- **[HYPOTHESIS]** Dell QuickSet likely handles WMI/ACPI events or OSD/launch actions for one or more of the three dedicated physical buttons (to be verified via Phase 0 dump + MSI extraction & disassembly).

---

## 2. Detailed Component Analysis

*(Populated after Phase 0 live Windows reconnaissance dump is received so analysis is anchored to confirmed hardware IDs and active registry/ACPI bindings.)*

### 2.1 Alps Touchpad Analysis
- Pending Phase 0 hardware ID & registry binding confirmation.

### 2.2 Cirrus Logic + MaxxAudio Analysis
- Pending Phase 0 HDA codec ID, subsystem ID, and `MMDevices` registry confirmation.

### 2.3 Dedicated Physical Buttons & ACPI/WMI Analysis
- Pending Phase 0 ACPI table dump (`DSDT`/`SSDT`), WMI enumeration, and live button behavior observations.

---

## 3. Open Questions

1. What is the exact PNP/Hardware ID and bus of the Alps touchpad on the Dell Inspiron 13z 5323?
2. What is the exact HDA Vendor/Device/Subsystem ID of the Cirrus Logic codec, and which `.mps` tuning file(s) are bound to it in Windows?
3. What exact actions do each of the three dedicated physical buttons perform in Windows, and what events (ACPI/WMI/EC/keyboard scan codes) do they emit?
4. Are there additional Dell chipset/ACPI/system drivers installed on the Dell beyond `Alps`, `MaxxAudio`, and `Quickset`?
