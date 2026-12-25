#Requires -Version 3.0
<#
.SYNOPSIS
    Collects system, motherboard, BIOS, CPU, ACPI firmware tables, and WMI
    namespace information from the Dell Inspiron 13z 5323.
.DESCRIPTION
    Strictly read-only. Populates 01-System-Information/ and 06-ACPI-WMI-EC/.
    Dumps raw binary ACPI tables (DSDT, SSDT, FADT, MCFG, ECDT, etc.) via
    Win32 EnumSystemFirmwareTables / GetSystemFirmwareTable for offline Linux
    IASL disassembly on the development workstation.
.PARAMETER OutputRoot
    Target dump root folder. If omitted, a timestamped directory is created.
.PARAMETER Force
    Bypass the Dell Inspiron 13z 5323 hardware guard (for dry-run testing only).
#>
[CmdletBinding()]
param(
    [string]$OutputRoot,
    [switch]$Force
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Recon-Common.ps1')

Assert-Administrator -ScriptName 'Collect-SystemInfo.ps1'
$OutputRoot = Initialize-ReconOutputTree -OutputRoot $OutputRoot
Assert-Dell5323Target -OutputRoot $OutputRoot -Force:$Force

$sysDir = Join-Path $OutputRoot '01-System-Information'
$acpiDir = Join-Path $OutputRoot '06-ACPI-WMI-EC'
$acpiBinDir = Join-Path $acpiDir 'ACPI-Tables-Binary'
if (-not (Test-Path -LiteralPath $acpiBinDir)) {
    New-Item -ItemType Directory -Path $acpiBinDir -Force | Out-Null
}

$comp = 'Collect-SystemInfo'

# 1. Collection environment metadata (non-sensitive)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Collection environment metadata' -Action {
    $envMeta = [PSCustomObject]@{
        TimestampUtc      = (Get-Date).ToUniversalTime().ToString('o')
        IsAdministrator   = (Test-IsAdministrator)
        PowerShellVersion = $PSVersionTable.PSVersion.ToString()
        OSArchitecture    = [Environment]::Is64BitOperatingSystem
        ProcessIs64Bit    = [Environment]::Is64BitProcess
    }
    Save-ReconObject -InputObject $envMeta -BasePath (Join-Path $sysDir 'collection-environment')
} | Out-Null

# 2. Core hardware CIM/WMI classes (filtered to avoid personal/license fields)
$wmiQueries = @(
    @{ Name = 'computer-system';         Class = 'Win32_ComputerSystem';        Props = @('Manufacturer','Model','SystemType','NumberOfProcessors','NumberOfLogicalProcessors','TotalPhysicalMemory','PCSystemType','ThermalState','BootupState') },
    @{ Name = 'computer-system-product'; Class = 'Win32_ComputerSystemProduct'; Props = @('Vendor','Name','Version','SKUNumber','IdentifyingNumber','Caption') },
    @{ Name = 'baseboard';               Class = 'Win32_BaseBoard';             Props = @('Manufacturer','Product','Version','Model','ConfigOptions','HostingBoard','Status') },
    @{ Name = 'bios';                    Class = 'Win32_BIOS';                  Props = @('Manufacturer','Name','SMBIOSBIOSVersion','BIOSVersion','ReleaseDate','SMBIOSMajorVersion','SMBIOSMinorVersion','EmbeddedControllerMajorVersion','EmbeddedControllerMinorVersion','SystemBiosMajorVersion','SystemBiosMinorVersion') },
    @{ Name = 'processor';               Class = 'Win32_Processor';             Props = @('Name','Manufacturer','Description','Architecture','NumberOfCores','NumberOfLogicalProcessors','MaxClockSpeed','ProcessorId','Stepping','Family','Level','Revision') },
    @{ Name = 'operating-system';        Class = 'Win32_OperatingSystem';       Props = @('Caption','Version','BuildNumber','OSArchitecture','CSDVersion','ServicePackMajorVersion','ServicePackMinorVersion','LastBootUpTime','InstallDate') },
    @{ Name = 'system-enclosure';        Class = 'Win32_SystemEnclosure';       Props = @('Manufacturer','ChassisTypes','Version','Model','SMBIOSAssetTag') },
    @{ Name = 'physical-memory';         Class = 'Win32_PhysicalMemory';        Props = @('DeviceLocator','BankLabel','Capacity','Speed','Manufacturer','PartNumber','MemoryType','FormFactor') },
    @{ Name = 'video-controller';        Class = 'Win32_VideoController';       Props = @('Name','AdapterCompatibility','PNPDeviceID','DriverVersion','DriverDate','VideoProcessor','AdapterRAM') },
    @{ Name = 'network-adapters';        Class = 'Win32_NetworkAdapter';        Props = @('Name','Manufacturer','PNPDeviceID','ServiceName','AdapterType','Speed','PhysicalAdapter','NetEnabled') },
    @{ Name = 'battery';                 Class = 'Win32_Battery';               Props = @('Name','DeviceID','Chemistry','DesignVoltage','EstimatedChargeRemaining','Status') }
)

foreach ($q in $wmiQueries) {
    Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description ("Query " + $q.Class) -Action {
        $data = Get-SafeCimOrWmi -ClassName $q.Class | Select-Object -Property $q.Props
        Save-ReconObject -InputObject $data -BasePath (Join-Path $sysDir $q.Name)
    } | Out-Null
}

# 3. Dump raw binary ACPI firmware tables via kernel32.dll (read-only)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Dump raw ACPI firmware tables (DSDT/SSDT/FADT/MCFG/ECDT)' -Action {
    if (-not ('AcpiNativeDumper' -as [type])) {
        $csharp = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class AcpiNativeDumper {
    public const uint ACPI_SIG = 0x41435049; // 'ACPI'

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern uint EnumSystemFirmwareTables(uint FirmwareTableProviderSignature, IntPtr pFirmwareTableBuffer, uint BufferSize);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern uint GetSystemFirmwareTable(uint FirmwareTableProviderSignature, uint FirmwareTableID, IntPtr pFirmwareTableBuffer, uint BufferSize);

    public static uint[] ListAcpiTableIds() {
        uint needed = EnumSystemFirmwareTables(ACPI_SIG, IntPtr.Zero, 0);
        if (needed == 0) return new uint[0];
        IntPtr buf = Marshal.AllocHGlobal((int)needed);
        try {
            uint written = EnumSystemFirmwareTables(ACPI_SIG, buf, needed);
            int count = (int)(written / 4);
            uint[] ids = new uint[count];
            for (int i = 0; i < count; i++) {
                ids[i] = (uint)Marshal.ReadInt32(buf, i * 4);
            }
            return ids;
        } finally {
            Marshal.FreeHGlobal(buf);
        }
    }

    public static byte[] ReadAcpiTable(uint tableId) {
        uint needed = GetSystemFirmwareTable(ACPI_SIG, tableId, IntPtr.Zero, 0);
        if (needed == 0) return null;
        IntPtr buf = Marshal.AllocHGlobal((int)needed);
        try {
            uint written = GetSystemFirmwareTable(ACPI_SIG, tableId, buf, needed);
            if (written == 0) return null;
            byte[] data = new byte[written];
            Marshal.Copy(buf, data, 0, (int)written);
            return data;
        } finally {
            Marshal.FreeHGlobal(buf);
        }
    }
}
"@
        Add-Type -TypeDefinition $csharp -Language CSharp -ErrorAction Stop
    }

    $tableIds = [AcpiNativeDumper]::ListAcpiTableIds()
    if (-not $tableIds -or $tableIds.Count -eq 0) {
        throw 'EnumSystemFirmwareTables returned no ACPI tables.'
    }

    $tableSummary = New-Object System.Collections.Generic.List[object]
    $seenCounts = @{}
    foreach ($tid in $tableIds) {
        $bytes = [BitConverter]::GetBytes([uint32]$tid)
        $sig = -join ($bytes | ForEach-Object { if ($_ -ge 32 -and $_ -le 126) { [char]$_ } else { '_' } })
        $safeSig = $sig -replace '[^A-Za-z0-9_-]', '_'
        if (-not $seenCounts.ContainsKey($safeSig)) { $seenCounts[$safeSig] = 0 }
        $idx = $seenCounts[$safeSig]
        $seenCounts[$safeSig]++

        $raw = [AcpiNativeDumper]::ReadAcpiTable($tid)
        if ($raw -and $raw.Length -gt 0) {
            $suffix = if ($idx -eq 0) { '' } else { "_$idx" }
            $fileName = "${safeSig}${suffix}.aml"
            $outFile = Join-Path $acpiBinDir $fileName
            [System.IO.File]::WriteAllBytes($outFile, $raw)

            # Parse standard 36-byte ACPI SDT header when available
            $oemId = ''
            $oemTableId = ''
            if ($raw.Length -ge 24) {
                $oemId = ([System.Text.Encoding]::ASCII.GetString($raw, 10, 6)).Trim([char]0, ' ')
                $oemTableId = ([System.Text.Encoding]::ASCII.GetString($raw, 16, 8)).Trim([char]0, ' ')
            }
            $tableSummary.Add([PSCustomObject]@{
                Signature   = $sig
                TableIdHex  = ('0x{0:X8}' -f $tid)
                FileName    = $fileName
                SizeBytes   = $raw.Length
                OemId       = $oemId
                OemTableId  = $oemTableId
            })
        } else {
            Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message ("Could not read ACPI table '$sig' (0x{0:X8}); note duplicate SSDT signatures may require registry HKLM\HARDWARE\ACPI fallback." -f $tid)
        }
    }
    Save-ReconObject -InputObject $tableSummary -BasePath (Join-Path $acpiDir 'acpi-tables-index')
} | Out-Null

# 4. Enumerate WMI namespaces and root\WMI classes (Dell WMI, ACPI, WMIEvent, BDat)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Enumerate root\WMI classes and Dell/ACPI WMI objects' -Action {
    $wmiClasses = Get-WmiObject -Namespace 'root\WMI' -List -ErrorAction Stop |
        Select-Object Name | Sort-Object Name
    $wmiClasses | Out-String -Width 256 | Set-Content -LiteralPath (Join-Path $acpiDir 'root-wmi-all-classes.txt') -Encoding UTF8

    $interestingPatterns = 'Dell|WMIEvent|MSAcpi|BDat|QuickSet|Alps|Cirrus|Audio|Hotkey|Button|EC|WmiMonitor'
    $filtered = $wmiClasses | Where-Object { $_.Name -match $interestingPatterns }
    $filtered | Out-String -Width 256 | Set-Content -LiteralPath (Join-Path $acpiDir 'root-wmi-filtered-classes.txt') -Encoding UTF8

    # Try enumerating root\dcim or root\dell if present
    $namespaces = Get-WmiObject -Namespace 'root' -Class '__NAMESPACE' -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty Name | Sort-Object
    $namespaces | Set-Content -LiteralPath (Join-Path $acpiDir 'root-wmi-namespaces.txt') -Encoding UTF8

    # Query instances of safe Dell/MSAcpi WMI classes (read-only)
    $wmiDumpLines = New-Object System.Collections.Generic.List[string]
    foreach ($cls in $filtered) {
        if ($cls.Name -match '^__') { continue }
        $wmiDumpLines.Add("==========================================")
        $wmiDumpLines.Add("CLASS: root\WMI:$($cls.Name)")
        try {
            $mc = [wmiclass]"root\WMI:$($cls.Name)"
            $props = ($mc.Properties | ForEach-Object { "$($_.Name) ($($_.Type))" }) -join ', '
            $methods = ($mc.Methods | ForEach-Object { $_.Name }) -join ', '
            $wmiDumpLines.Add("Properties: $props")
            $wmiDumpLines.Add("Methods: $methods")
        } catch {
            $wmiDumpLines.Add("Schema inspection note: $($_.Exception.Message)")
        }
    }
    Set-Content -LiteralPath (Join-Path $acpiDir 'root-wmi-filtered-schema.txt') -Value $wmiDumpLines -Encoding UTF8
} | Out-Null

Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message 'Collect-SystemInfo finished.'
