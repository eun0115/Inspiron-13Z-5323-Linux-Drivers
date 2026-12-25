#Requires -Version 3.0
<#
.SYNOPSIS
    Performs strictly read-only registry exports of hardware, audio, touchpad,
    ACPI, and Dell driver configuration keys from the Dell Inspiron 13z 5323.
.DESCRIPTION
    Populates 08-Registry-Exports/.
    NEVER modifies registry settings. NEVER exports credentials, SAM/SECURITY,
    browser keys, or personal user data.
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

Assert-Administrator -ScriptName 'Collect-Registry.ps1'
$OutputRoot = Initialize-ReconOutputTree -OutputRoot $OutputRoot
Assert-Dell5323Target -OutputRoot $OutputRoot -Force:$Force

$regDir = Join-Path $OutputRoot '08-Registry-Exports'
$comp = 'Collect-Registry'

if (-not (Test-IsAdministrator)) {
    Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message 'Not running as Administrator: some HKLM\SYSTEM\CurrentControlSet\Enum or MMDevices subkeys may fail with Access Denied.'
}

$exportLog = New-Object System.Collections.Generic.List[object]

function Export-RegKeySafe {
    param(
        [Parameter(Mandatory = $true)][string]$RegPath,
        [Parameter(Mandatory = $true)][string]$FileName
    )
    # Convert reg.exe prefix to PowerShell provider path to verify existence first
    $psPath = $RegPath -replace '^HKLM\\', 'HKLM:\' -replace '^HKCU\\', 'HKCU:\'
    $destFile = Join-Path $regDir $FileName

    if (-not (Test-Path -LiteralPath $psPath)) {
        $script:exportLog.Add([PSCustomObject]@{
            RegistryKey = $RegPath
            FileName    = $FileName
            Status      = 'NotPresent'
            Detail      = 'Key does not exist on this system.'
        })
        Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message ("Skipped (not present): $RegPath")
        return
    }

    try {
        $procOut = & reg.exe export $RegPath $destFile /y 2>&1
        if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $destFile)) {
            $size = (Get-Item -LiteralPath $destFile).Length
            $script:exportLog.Add([PSCustomObject]@{
                RegistryKey = $RegPath
                FileName    = $FileName
                Status      = 'Exported'
                Detail      = "$size bytes"
            })
            Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message ("Exported: $RegPath -> $FileName ($size bytes)")
        } else {
            $detail = ($procOut | Out-String).Trim()
            $script:exportLog.Add([PSCustomObject]@{
                RegistryKey = $RegPath
                FileName    = $FileName
                Status      = 'Failed'
                Detail      = "reg.exe exit $LASTEXITCODE : $detail"
            })
            Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'ERROR' -Message ("Failed exporting $RegPath (exit $LASTEXITCODE): $detail")
        }
    } catch {
        $script:exportLog.Add([PSCustomObject]@{
            RegistryKey = $RegPath
            FileName    = $FileName
            Status      = 'Error'
            Detail      = $_.Exception.Message
        })
        Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'ERROR' -Message ("Exception exporting $RegPath : $($_.Exception.Message)")
    }
}

# 1. Static hardware, ACPI, audio endpoint, and vendor registry keys
$staticKeys = @(
    @{ Key = 'HKLM\HARDWARE\ACPI';                                                                    File = '01-HKLM-HARDWARE-ACPI.reg' },
    @{ Key = 'HKLM\HARDWARE\DESCRIPTION\System';                                                      File = '02-HKLM-HARDWARE-System.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\ACPI';                                               File = '03-HKLM-Enum-ACPI.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\HDAUDIO';                                            File = '04-HKLM-Enum-HDAUDIO.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\PCI';                                                File = '05-HKLM-Enum-PCI.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\HID';                                                File = '06-HKLM-Enum-HID.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\USB';                                                File = '07-HKLM-Enum-USB.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e96c-e325-11ce-bfc1-08002be10318}';    File = '08-HKLM-Class-MEDIA-Audio.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e96f-e325-11ce-bfc1-08002be10318}';    File = '09-HKLM-Class-Mouse-Touchpad.reg' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e96b-e325-11ce-bfc1-08002be10318}';    File = '10-HKLM-Class-Keyboard.reg' },
    @{ Key = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio';                        File = '11-HKLM-MMDevices-Audio-APO.reg' },
    @{ Key = 'HKLM\SOFTWARE\Alps';                                                                    File = '12-HKLM-SOFTWARE-Alps.reg' },
    @{ Key = 'HKLM\SOFTWARE\WOW6432Node\Alps';                                                        File = '13-HKLM-SOFTWARE-WOW6432-Alps.reg' },
    @{ Key = 'HKCU\Software\Alps';                                                                    File = '14-HKCU-Software-Alps.reg' },
    @{ Key = 'HKLM\SOFTWARE\Cirrus Logic';                                                            File = '15-HKLM-SOFTWARE-CirrusLogic.reg' },
    @{ Key = 'HKLM\SOFTWARE\WOW6432Node\Cirrus Logic';                                                File = '16-HKLM-SOFTWARE-WOW6432-CirrusLogic.reg' },
    @{ Key = 'HKLM\SOFTWARE\Waves Audio';                                                             File = '17-HKLM-SOFTWARE-WavesAudio.reg' },
    @{ Key = 'HKLM\SOFTWARE\WOW6432Node\Waves Audio';                                                 File = '18-HKLM-SOFTWARE-WOW6432-WavesAudio.reg' },
    @{ Key = 'HKCU\Software\Waves Audio';                                                             File = '19-HKCU-Software-WavesAudio.reg' },
    @{ Key = 'HKLM\SOFTWARE\Dell';                                                                    File = '20-HKLM-SOFTWARE-Dell.reg' },
    @{ Key = 'HKLM\SOFTWARE\WOW6432Node\Dell';                                                        File = '21-HKLM-SOFTWARE-WOW6432-Dell.reg' },
    @{ Key = 'HKCU\Software\Dell';                                                                    File = '22-HKCU-Software-Dell.reg' }
)

foreach ($item in $staticKeys) {
    Export-RegKeySafe -RegPath $item.Key -FileName $item.File
}

# 2. Dynamically discover and export relevant driver service registry keys
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Export matching driver service keys from CurrentControlSet\Services' -Action {
    $svcRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services'
    $svcPattern = '^(Apfiltr|Apoint|Alps|CSLFDX|CSUFDX|Cirrus|AECL|HDAud|HdAud|i8042prt|mouclass|mouhid|kbdclass|kbdhid|wmiacpi|Waves|Maxx|QuickSet|Dell)'
    $matchingSvcs = Get-ChildItem -LiteralPath $svcRoot -ErrorAction Stop |
        Where-Object { $_.PSChildName -match $svcPattern } |
        Sort-Object PSChildName

    foreach ($svc in $matchingSvcs) {
        $name = $svc.PSChildName
        $safe = $name -replace '[^A-Za-z0-9_-]', '_'
        Export-RegKeySafe -RegPath ("HKLM\SYSTEM\CurrentControlSet\Services\" + $name) -FileName ("SVC-" + $safe + ".reg")
    }
} | Out-Null

# 3. Save registry export status report
$exportLog | Export-Csv -LiteralPath (Join-Path $regDir 'registry-export-summary.csv') -NoTypeInformation -Encoding UTF8
Save-ReconObject -InputObject $exportLog -BasePath (Join-Path $regDir 'registry-export-summary')

Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message 'Collect-Registry finished.'
