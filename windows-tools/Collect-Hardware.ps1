#Requires -Version 3.0
<#
.SYNOPSIS
    Collects driver services, MaxxAudio/Alps/Cirrus/QuickSet runtime component
    inventories, installed vendor packages, and hardware-related Windows Event Logs.
.DESCRIPTION
    Strictly read-only. Does NOT collect passwords, browser data, or personal files.
    Populates 02-Alps-Touchpad/, 03-Cirrus-Audio/, 04-MaxxAudio/,
    05-Dedicated-Buttons/, and 09-Reports-and-Logs/.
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

Assert-Administrator -ScriptName 'Collect-Hardware.ps1'
$OutputRoot = Initialize-ReconOutputTree -OutputRoot $OutputRoot
Assert-Dell5323Target -OutputRoot $OutputRoot -Force:$Force

$touchDir  = Join-Path $OutputRoot '02-Alps-Touchpad'
$audioDir  = Join-Path $OutputRoot '03-Cirrus-Audio'
$maxxDir   = Join-Path $OutputRoot '04-MaxxAudio'
$btnDir    = Join-Path $OutputRoot '05-Dedicated-Buttons'
$reportDir = Join-Path $OutputRoot '09-Reports-and-Logs'

$comp = 'Collect-Hardware'

# 1. Kernel & System Drivers (Win32_SystemDriver)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Enumerate Win32_SystemDriver' -Action {
    $sysDrivers = Get-SafeCimOrWmi -ClassName 'Win32_SystemDriver' |
        Select-Object Name, DisplayName, State, Status, StartMode, ServiceType, PathName, Description |
        Sort-Object Name
    Save-ReconObject -InputObject $sysDrivers -BasePath (Join-Path $reportDir 'win32-system-drivers')
    $sysDrivers | Export-Csv -LiteralPath (Join-Path $reportDir 'win32-system-drivers.csv') -NoTypeInformation -Encoding UTF8

    $targetedDrivers = $sysDrivers | Where-Object {
        $_.Name -match 'Apfiltr|Apoint|CSLFDX|CSUFDX|Cirrus|Audio|HDAud|i8042|mou|kbd|wmi|acpi|Dell|Quick' -or
        $_.DisplayName -match 'Alps|Cirrus|Audio|Waves|Maxx|Dell|QuickSet|ACPI|WMI|HID|Touchpad'
    }
    Save-ReconObject -InputObject $targetedDrivers -BasePath (Join-Path $reportDir 'targeted-system-drivers')
} | Out-Null

# 2. Windows Services (filtered to hardware/Dell/audio/input/WMI)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Enumerate relevant hardware/vendor Windows services' -Action {
    $services = Get-SafeCimOrWmi -ClassName 'Win32_Service' |
        Select-Object Name, DisplayName, State, StartMode, PathName, Description |
        Where-Object {
            $_.Name -match 'Audio|Waves|Maxx|Cirrus|AECL|Alps|Apoint|Dell|QuickSet|HID|WMI|PlugPlay|Power|i8042|Intel' -or
            $_.DisplayName -match 'Audio|Waves|Maxx|Cirrus|Alps|Touchpad|Dell|QuickSet|Human Interface|Windows Management'
        } | Sort-Object Name
    Save-ReconObject -InputObject $services -BasePath (Join-Path $reportDir 'relevant-windows-services')
} | Out-Null

# 3. Running hardware-related processes (Alps, MaxxAudio, Cirrus, QuickSet, Dell)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Inspect running Dell/Alps/Cirrus/MaxxAudio/QuickSet processes' -Action {
    $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match 'Apoint|ApMsgFwd|ApntEx|DellT|hidfind|Maxx|Waves|AECL|Cirrus|QuickSet|QSHelp|DellAudio|Dell'
    } | ForEach-Object {
        $path = $null
        $ver = $null
        try { $path = $_.MainModule.FileName } catch {}
        try { $ver = $_.MainModule.FileVersionInfo.FileVersion } catch {}
        [PSCustomObject]@{
            ProcessName = $_.ProcessName
            Id          = $_.Id
            Path        = $path
            FileVersion = $ver
        }
    }
    Save-ReconObject -InputObject $procs -BasePath (Join-Path $reportDir 'running-vendor-processes')
} | Out-Null

# 4. Installed Dell / Alps / Cirrus / Waves / QuickSet / Intel hardware software entries
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Inventory installed hardware/vendor software packages' -Action {
    $uninstallPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $vendorRegex = 'Dell|Alps|Cirrus|Waves|MaxxAudio|QuickSet|Intel|Touchpad|Audio|Chipset|ACPI|Bluetooth|Wireless'
    $apps = Get-ItemProperty -Path $uninstallPaths -ErrorAction SilentlyContinue |
        Where-Object {
            ($_.PSObject.Properties['DisplayName'] -and $_.DisplayName -match $vendorRegex) -or
            ($_.PSObject.Properties['Publisher'] -and $_.Publisher -match $vendorRegex)
        } |
        Select-Object DisplayName, DisplayVersion, Publisher, InstallDate, InstallLocation |
        Sort-Object DisplayName
    Save-ReconObject -InputObject $apps -BasePath (Join-Path $reportDir 'installed-vendor-software')
} | Out-Null

# 5. Directory file inventories (metadata only) for installed Alps, MaxxAudio, Cirrus, QuickSet runtime trees
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Catalog installed Alps, MaxxAudio, Cirrus, and QuickSet directories' -Action {
    $scanTargets = @(
        @{ Label = 'Alps';      OutDir = $touchDir; Paths = @("$env:ProgramFiles\DellTPad", "${env:ProgramFiles(x86)}\DellTPad", "$env:ProgramFiles\Apoint", "${env:ProgramFiles(x86)}\Apoint", "$env:ProgramFiles\Apoint2K", "${env:ProgramFiles(x86)}\Apoint2K") },
        @{ Label = 'Cirrus';    OutDir = $audioDir; Paths = @("$env:ProgramFiles\Cirrus Logic", "${env:ProgramFiles(x86)}\Cirrus Logic", "$env:ProgramFiles\Dell\Dell Audio", "${env:ProgramFiles(x86)}\Dell\Dell Audio") },
        @{ Label = 'MaxxAudio'; OutDir = $maxxDir;  Paths = @("$env:ProgramFiles\Waves", "${env:ProgramFiles(x86)}\Waves", "$env:ProgramFiles\Waves Audio", "${env:ProgramFiles(x86)}\Waves Audio", "$env:ProgramData\Waves Audio", "$env:ProgramData\MaxxAudio") },
        @{ Label = 'QuickSet';  OutDir = $btnDir;   Paths = @("$env:ProgramFiles\Dell\QuickSet", "${env:ProgramFiles(x86)}\Dell\QuickSet") }
    )

    foreach ($t in $scanTargets) {
        $entries = New-Object System.Collections.Generic.List[object]
        foreach ($p in ($t.Paths | Select-Object -Unique)) {
            if ($p -and (Test-Path -LiteralPath $p)) {
                Get-ChildItem -LiteralPath $p -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
                    $ver = ''
                    $prod = ''
                    try {
                        $vi = $_.VersionInfo
                        $ver = $vi.FileVersion
                        $prod = $vi.ProductName
                    } catch {}
                    $entries.Add([PSCustomObject]@{
                        FullName      = $_.FullName
                        Length        = $_.Length
                        LastWriteTime = $_.LastWriteTime.ToString('o')
                        FileVersion   = $ver
                        ProductName   = $prod
                    })
                }
            }
        }
        $outBase = Join-Path $t.OutDir ("installed-" + $t.Label.ToLowerInvariant() + "-files")
        Save-ReconObject -InputObject $entries -BasePath $outBase
    }
} | Out-Null

# 6. Collect active MaxxAudio .mps / config files from ProgramData / System32 (read-only copy)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Preserve installed MaxxAudio preset (.mps) and config files' -Action {
    $presetOut = Join-Path $maxxDir 'Installed-Presets'
    if (-not (Test-Path -LiteralPath $presetOut)) {
        New-Item -ItemType Directory -Path $presetOut -Force | Out-Null
    }
    $searchDirs = @(
        "$env:SystemRoot\System32",
        "$env:SystemRoot\System32\drivers",
        "$env:ProgramData\Waves Audio",
        "$env:ProgramFiles\Waves",
        "${env:ProgramFiles(x86)}\Waves",
        "$env:ProgramFiles\Cirrus Logic",
        "${env:ProgramFiles(x86)}\Cirrus Logic"
    )
    $copied = New-Object System.Collections.Generic.List[object]
    foreach ($sd in $searchDirs) {
        if (-not (Test-Path -LiteralPath $sd)) { continue }
        # Avoid deep recursion into all of System32; only top-level in System32
        $recurse = ($sd -notmatch '\\System32(\\drivers)?$')
        $gciParams = @{
            LiteralPath = $sd
            Filter      = '*.mps'
            File        = $true
            ErrorAction = 'SilentlyContinue'
        }
        if ($recurse) { $gciParams['Recurse'] = $true }
        Get-ChildItem @gciParams | ForEach-Object {
            $destName = $_.Name
            $destPath = Join-Path $presetOut $destName
            if (Test-Path -LiteralPath $destPath) {
                $destName = ($_.Directory.Name -replace '[^A-Za-z0-9_-]', '_') + '_' + $_.Name
                $destPath = Join-Path $presetOut $destName
            }
            Copy-Item -LiteralPath $_.FullName -Destination $destPath -Force -ErrorAction SilentlyContinue
            $copied.Add([PSCustomObject]@{
                SourcePath = $_.FullName
                SavedAs    = $destName
                Length     = $_.Length
            })
        }
    }
    Save-ReconObject -InputObject $copied -BasePath (Join-Path $maxxDir 'discovered-mps-presets')
} | Out-Null

# 7. Hardware & Driver Event Viewer Logs (filtered, read-only)
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Export hardware/driver/audio/ACPI Windows Event Viewer logs' -Action {
    $providerRegex = 'Kernel-PnP|DriverFrameworks|ACPI|WMI|Audio|HDAud|Cirrus|Waves|Maxx|Alps|Apfiltr|QuickSet|Dell|i8042|HID|Service Control Manager'
    foreach ($logName in @('System', 'Application')) {
        try {
            $events = Get-WinEvent -LogName $logName -MaxEvents 2000 -ErrorAction Stop |
                Where-Object {
                    $_.ProviderName -match $providerRegex -or
                    ($_.Message -and $_.Message -match 'Alps|Apfiltr|Cirrus|CSLFDX|CSUFDX|MaxxAudio|Waves|QuickSet|Dell|ACPI|WMI|HDAUDIO')
                } |
                Select-Object -First 400 TimeCreated, Id, LevelDisplayName, ProviderName, Message
            Save-ReconObject -InputObject $events -BasePath (Join-Path $reportDir ("eventlog-" + $logName.ToLowerInvariant() + "-hardware"))
        } catch {
            Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message ("Could not query Event Log '$logName': " + $_.Exception.Message)
        }
    }

    # Also capture DeviceSetupManager / Kernel-PnP operational log if present
    foreach ($opLog in @('Microsoft-Windows-Kernel-PnP/Configuration', 'Microsoft-Windows-Kernel-PnP/Device Management')) {
        try {
            $opEvents = Get-WinEvent -LogName $opLog -MaxEvents 300 -ErrorAction Stop |
                Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message
            $safeName = ($opLog -replace '[^A-Za-z0-9]+', '-').ToLowerInvariant()
            Save-ReconObject -InputObject $opEvents -BasePath (Join-Path $reportDir ("eventlog-" + $safeName))
        } catch {
            Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message ("Operational log '$opLog' unavailable or requires elevation: " + $_.Exception.Message)
        }
    }
} | Out-Null

Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message 'Collect-Hardware finished.'
