# Phase 0 Windows Hardware Reconnaissance Toolkit (`windows-tools`)

This read-only PowerShell toolkit collects the complete hardware reference database, ACPI/WMI tables, registry bindings, and original Windows drivers from the **Dell Inspiron 13z 5323** before installing Ubuntu.

> [!CAUTION]
> **Run this toolkit ONLY on the Dell Inspiron 13z 5323 under Windows.**
> A built-in hardware guard (`Assert-Dell5323Target`) checks `Win32_ComputerSystem` and aborts automatically if accidentally launched on the ASUS TUF Gaming F15 FX506HC.

## Scripts Included

> [!IMPORTANT]
> **Administrator privileges are strictly enforced before any collection starts.**
> - `Collect-All.ps1` automatically requests UAC elevation (`RunAs`) if launched from a standard prompt, and aborts immediately without writing anything if elevation is declined (or if `-NoElevate` is passed).
> - All five individual `Collect-*.ps1` scripts call `Assert-Administrator` at startup and exit with code `1` if not running elevated.

| Script | Purpose | Requires Admin? |
| :--- | :--- | :--- |
| `Collect-All.ps1` | Master runner: verifies Admin (auto-prompts UAC if needed), executes all 5 scripts, generates SHA-256 checksums, and builds `Inspiron-13Z-5323-Hardware-Dump.zip` | **Yes (Enforced + Auto-UAC)** |
| `Collect-SystemInfo.ps1` | System, motherboard, BIOS (A18), CPU, raw binary ACPI tables (`DSDT`/`SSDT`/`FADT`/etc.), and `root\WMI` schemas | **Yes (Enforced)** |
| `Collect-DeviceIDs.ps1` | Complete PnP device IDs, Hardware IDs, Compatible IDs, `Get-PnpDeviceProperty`, filtered for Alps, Cirrus, Buttons, ACPI/EC/PCI/USB/SMBus | **Yes (Enforced)** |
| `Collect-Hardware.ps1` | `Win32_SystemDriver`, services, running Alps/MaxxAudio/QuickSet processes, installed runtime inventories, `.mps` presets, hardware Event Viewer logs | **Yes (Enforced)** |
| `Collect-Drivers.ps1` | `pnputil` driver export (with Windows 7/8 `DriverStore` fallback), copies local Dell driver directories preserving filenames/structure, records versions & digital signatures | **Yes (Enforced)** |
| `Collect-Registry.ps1` | Strictly read-only `reg export` of ACPI, Enum, Audio/Mouse/Keyboard Class, `MMDevices\Audio` (APO/MaxxAudio bindings), Alps, Cirrus, Waves, Dell, and driver Services | **Yes (Enforced)** |
| `Recon-Common.ps1` | Shared read-only helper library sourced by the scripts above | N/A |

## Safety & Privacy Guarantees

- **Strictly read-only:** Never modifies installed drivers, Windows services, or registry keys.
- **No personal data:** Does not collect passwords, credentials, SAM/SECURITY hives, browser profiles, or personal documents.
- **Explicit error reporting:** Any failed command or inaccessible key is logged visibly to `09-Reports-and-Logs\collection-errors.log` instead of being silently skipped.

## Step-by-Step Instructions (On the Dell Inspiron 13z 5323)

### 1. Copy `windows-tools` to the Dell
Copy the entire `windows-tools\` folder from the ASUS FX506HC workstation onto a USB flash drive, then copy it to a clean folder on the Dell Inspiron 13z 5323 (for example, `C:\Dell5323-Recon\windows-tools`).

### 2. Open an Elevated PowerShell Window on the Dell
1. Click **Start**, type `PowerShell`.
2. Right-click **Windows PowerShell** and select **Run as administrator**.
3. Navigate to the copied folder:
   ```powershell
   cd C:\Dell5323-Recon\windows-tools
   ```

### 3. Run the Master Collection Script
Run the toolkit with process-scoped execution policy bypass (does not permanently change system PowerShell policy):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Collect-All.ps1 -OutputBaseDir C:\Dell5323-Recon
```

*(Optional)* If you also have original downloaded Dell `.exe` driver installers stored in another folder (for example `C:\Users\<you>\Downloads\Dell5323Drivers`), include them so they are preserved and checksummed automatically:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Collect-All.ps1 -OutputBaseDir C:\Dell5323-Recon -AdditionalDriverPaths "C:\Path\To\ExtraDrivers"
```

### 4. Observe the Three Dedicated Physical Buttons Live Under Windows
Before shutting down Windows, test each of the **three dedicated physical buttons** one by one on the Dell and note:
1. Each button's physical position (left, middle, right) and icon.
2. Exactly what opens, toggles, or changes in Windows on a single press (including any Dell QuickSet On-Screen Display, Windows Mobility Center, MaxxAudio/Dell Audio profile switch, or Instant Launch action).
3. Whether pressing them changes anything in the Waves MaxxAudio / Dell Audio UI.

You can record these notes in `05-Dedicated-Buttons\MANUAL-BUTTON-OBSERVATIONS.txt` or share them directly alongside the ZIP dump.

### 5. Verify & Transfer to the ASUS FX506HC Workstation
1. Confirm `C:\Dell5323-Recon\Inspiron-13Z-5323-Hardware-Dump.zip` and `Inspiron-13Z-5323-Hardware-Dump.zip.sha256.txt` were created.
2. Review `09-Reports-and-Logs\collection-errors.log` (if present) for any permission warnings.
3. Copy `Inspiron-13Z-5323-Hardware-Dump.zip` (and its `.sha256.txt`) to your USB drive and transfer it to the **ASUS TUF Gaming F15 FX506HC**.
4. **Keep Windows intact on the Dell** until we verify the dump is complete and readable on the ASUS workstation!

## Output Archive Structure

```text
Inspiron-13Z-5323-Hardware-Dump_<YYYYMMDD-HHMMSS>/
├── 01-System-Information/
├── 02-Alps-Touchpad/
├── 03-Cirrus-Audio/
├── 04-MaxxAudio/
├── 05-Dedicated-Buttons/
├── 06-ACPI-WMI-EC/
├── 07-Original-Drivers/
├── 08-Registry-Exports/
├── 09-Reports-and-Logs/
└── 10-Checksums/
```

## Running Individual Scripts Standalone

Each collector can also be executed individually against an existing output folder:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Collect-SystemInfo.ps1 -OutputRoot C:\Dell5323-Recon\MyDump
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Collect-DeviceIDs.ps1  -OutputRoot C:\Dell5323-Recon\MyDump
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Collect-Hardware.ps1   -OutputRoot C:\Dell5323-Recon\MyDump
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Collect-Drivers.ps1    -OutputRoot C:\Dell5323-Recon\MyDump
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Collect-Registry.ps1   -OutputRoot C:\Dell5323-Recon\MyDump
```
