#Requires -Version 3.0
<#
.SYNOPSIS
    Collects complete PnP Device IDs, Hardware IDs, Compatible IDs, Device
    Instance IDs, and detailed PnP device properties from the Dell Inspiron 13z 5323.
.DESCRIPTION
    Strictly read-only. Populates:
      - 02-Alps-Touchpad/
      - 03-Cirrus-Audio/
      - 05-Dedicated-Buttons/
      - 06-ACPI-WMI-EC/
      - 09-Reports-and-Logs/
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

Assert-Administrator -ScriptName 'Collect-DeviceIDs.ps1'
$OutputRoot = Initialize-ReconOutputTree -OutputRoot $OutputRoot
Assert-Dell5323Target -OutputRoot $OutputRoot -Force:$Force

$touchDir  = Join-Path $OutputRoot '02-Alps-Touchpad'
$audioDir  = Join-Path $OutputRoot '03-Cirrus-Audio'
$btnDir    = Join-Path $OutputRoot '05-Dedicated-Buttons'
$acpiDir   = Join-Path $OutputRoot '06-ACPI-WMI-EC'
$reportDir = Join-Path $OutputRoot '09-Reports-and-Logs'

$comp = 'Collect-DeviceIDs'

function Get-DetailedPnpProperties {
    param(
        [Parameter(Mandatory = $true)][string[]]$InstanceIds
    )
    $hasPnpProp = [bool](Get-Command -Name Get-PnpDeviceProperty -ErrorAction SilentlyContinue)
    $results = New-Object System.Collections.Generic.List[object]

    foreach ($id in ($InstanceIds | Sort-Object -Unique)) {
        if ([string]::IsNullOrWhiteSpace($id)) { continue }
        $propMap = [ordered]@{ InstanceId = $id }
        if ($hasPnpProp) {
            try {
                $props = Get-PnpDeviceProperty -InstanceId $id -ErrorAction Stop
                foreach ($p in $props) {
                    if ($null -ne $p.Data -and $p.Data -ne '') {
                        $val = if ($p.Data -is [array]) { $p.Data -join '; ' } else { [string]$p.Data }
                        $propMap[$p.KeyName] = $val
                    }
                }
            } catch {
                $propMap['_PropertyError'] = $_.Exception.Message
            }
        }
        $results.Add([PSCustomObject]$propMap)
    }
    return $results
}

# 1. Full Win32_PnPEntity inventory (works on Windows 7/8/10/11)
$allEntities = @()
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Enumerate all Win32_PnPEntity devices' -Action {
    $script:allEntities = Get-SafeCimOrWmi -ClassName 'Win32_PnPEntity' |
        Select-Object Name, Description, Manufacturer, PNPClass, ClassGuid, Service, Status, ConfigManagerErrorCode, DeviceID, PNPDeviceID, HardwareID, CompatibleID |
        Sort-Object PNPClass, Name

    Save-ReconObject -InputObject $script:allEntities -BasePath (Join-Path $reportDir 'all-pnp-entities')
    $script:allEntities | Select-Object PNPClass, Status, Service, Manufacturer, Name, DeviceID,
        @{N='HardwareIDs';E={ ($_.HardwareID -join ' | ') }},
        @{N='CompatibleIDs';E={ ($_.CompatibleID -join ' | ') }} |
        Export-Csv -LiteralPath (Join-Path $reportDir 'all-pnp-entities.csv') -NoTypeInformation -Encoding UTF8
} | Out-Null

# 2. Full Get-PnpDevice + Signed Drivers (Windows 8/10/11)
$allPnpDevices = @()
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Enumerate Get-PnpDevice and Win32_PnPSignedDriver' -Action {
    if (Get-Command -Name Get-PnpDevice -ErrorAction SilentlyContinue) {
        $script:allPnpDevices = Get-PnpDevice -ErrorAction Stop |
            Select-Object Class, FriendlyName, Status, InstanceId, Manufacturer, Service, Present, Problem |
            Sort-Object Class, FriendlyName
        Save-ReconObject -InputObject $script:allPnpDevices -BasePath (Join-Path $reportDir 'all-get-pnpdevice')
    } else {
        Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message 'Get-PnpDevice cmdlet unavailable on this Windows/PowerShell version; using Win32_PnPEntity.'
    }

    $signedDrivers = Get-SafeCimOrWmi -ClassName 'Win32_PnPSignedDriver' |
        Select-Object DeviceClass, DeviceName, Manufacturer, DriverProviderName, DriverVersion, DriverDate, InfName, DeviceID, HardWareID, CompatID, IsSigned, Signer, Location |
        Sort-Object DeviceClass, DeviceName
    Save-ReconObject -InputObject $signedDrivers -BasePath (Join-Path $reportDir 'all-pnp-signed-drivers')
    $signedDrivers | Export-Csv -LiteralPath (Join-Path $reportDir 'all-pnp-signed-drivers.csv') -NoTypeInformation -Encoding UTF8
} | Out-Null

# 3. Project A: Alps Touchpad & Pointing Devices
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Filter Alps touchpad and pointing device IDs + properties' -Action {
    $touchMatches = $allEntities | Where-Object {
        $hw = ($_.HardwareID -join ' ')
        $_.PNPClass -match 'Mouse|HIDClass' -or
        $_.Name -match 'Alps|Touchpad|Pointing|PS/2|Synaptics|I2C HID|Dell Touchpad' -or
        $_.Service -match 'Apfiltr|i8042prt|mouclass|mouhid' -or
        $hw -match 'DLL|ALP|PNP0F|SYN|MSFT000'
    }
    Save-ReconObject -InputObject $touchMatches -BasePath (Join-Path $touchDir 'touchpad-pnp-entities')

    $ids = @($touchMatches | Select-Object -ExpandProperty DeviceID)
    if ($ids.Count -gt 0) {
        $props = Get-DetailedPnpProperties -InstanceIds $ids
        Save-ReconObject -InputObject $props -BasePath (Join-Path $touchDir 'touchpad-pnp-properties')
    } else {
        Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message 'No Alps/touchpad PnP devices matched the filter.'
    }
} | Out-Null

# 4. Project B: Cirrus Logic Audio, HDA Controller & Audio Endpoints
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Filter Cirrus Logic audio, HDA, and AudioEndpoint IDs + properties' -Action {
    $soundDevices = Get-SafeCimOrWmi -ClassName 'Win32_SoundDevice' |
        Select-Object Name, Manufacturer, ProductName, PNPDeviceID, Status, StatusInfo, PowerManagementSupported
    Save-ReconObject -InputObject $soundDevices -BasePath (Join-Path $audioDir 'win32-sounddevice')

    $audioMatches = $allEntities | Where-Object {
        $hw = ($_.HardwareID -join ' ')
        $_.PNPClass -match 'MEDIA|AudioEndpoint|Sound' -or
        $_.DeviceID -match '^HDAUDIO\\' -or
        $_.Name -match 'Cirrus|Audio|Maxx|Waves|Speaker|Microphone|Headphone|High Definition Audio' -or
        $_.Service -match 'CSLFDX|CSUFDX|HDAudBus|HdAudAddService|IntcDAud|Cirrus' -or
        $hw -match 'VEN_1013|HDAUDIO|DEV_1E20|DEV_1C20'
    }
    Save-ReconObject -InputObject $audioMatches -BasePath (Join-Path $audioDir 'audio-pnp-entities')

    $ids = @($audioMatches | Select-Object -ExpandProperty DeviceID)
    if ($ids.Count -gt 0) {
        $props = Get-DetailedPnpProperties -InstanceIds $ids
        Save-ReconObject -InputObject $props -BasePath (Join-Path $audioDir 'audio-pnp-properties')
    }
} | Out-Null

# 5. Project C: Dedicated Physical Buttons, Keyboard, HID & Hotkey Devices
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Filter keyboard, HID, ACPI button, and Dell WMI/hotkey devices' -Action {
    $btnMatches = $allEntities | Where-Object {
        $hw = ($_.HardwareID -join ' ')
        $_.PNPClass -match 'Keyboard|HIDClass' -or
        $_.Name -match 'Keyboard|Button|Hotkey|WMI|QuickSet|Consumer Control|Wireless Radio|Airplane|Lid|Sleep|Power' -or
        $_.Service -match 'i8042prt|kbdclass|kbdhid|wmiacpi|HidBtn|CmBatt' -or
        $hw -match 'PNP0C14|PNP0C0C|PNP0C0D|PNP0C0E|PNP0303|DELL|DLL|ACPI\\INT'
    }
    Save-ReconObject -InputObject $btnMatches -BasePath (Join-Path $btnDir 'buttons-hid-keyboard-entities')

    $ids = @($btnMatches | Select-Object -ExpandProperty DeviceID)
    if ($ids.Count -gt 0) {
        $props = Get-DetailedPnpProperties -InstanceIds $ids
        Save-ReconObject -InputObject $props -BasePath (Join-Path $btnDir 'buttons-hid-keyboard-properties')
    }
} | Out-Null

# 6. ACPI, Embedded Controller, PCI/PCIe, USB, SMBus & I2C Bus Inventories
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Filter ACPI, EC, PCI, USB, SMBus, and I2C devices' -Action {
    $acpiMatches = $allEntities | Where-Object { $_.DeviceID -match '^ACPI\\|^ACPI_HAL\\' }
    Save-ReconObject -InputObject $acpiMatches -BasePath (Join-Path $acpiDir 'acpi-devices')

    $ecWmiIds = @($acpiMatches | Where-Object {
        $hw = ($_.HardwareID -join ' ')
        $hw -match 'PNP0C09|PNP0C14|PNP0C02|PNP0C0F|DELL|DLL|INT' -or $_.Name -match 'Embedded Controller|WMI|ACPI|Button'
    } | Select-Object -ExpandProperty DeviceID)
    if ($ecWmiIds.Count -gt 0) {
        $ecProps = Get-DetailedPnpProperties -InstanceIds $ecWmiIds
        Save-ReconObject -InputObject $ecProps -BasePath (Join-Path $acpiDir 'acpi-ec-wmi-properties')
    }

    $pciMatches = $allEntities | Where-Object { $_.DeviceID -match '^PCI\\' }
    Save-ReconObject -InputObject $pciMatches -BasePath (Join-Path $acpiDir 'pci-devices')

    $usbMatches = $allEntities | Where-Object { $_.DeviceID -match '^USB\\' }
    Save-ReconObject -InputObject $usbMatches -BasePath (Join-Path $acpiDir 'usb-devices')

    $smbusI2cMatches = $allEntities | Where-Object {
        $_.Name -match 'SMBus|I2C|LPC|Thermal|Management Engine|Chipset' -or
        ($_.HardwareID -join ' ') -match 'DEV_1E22|DEV_1E5|I2C'
    }
    Save-ReconObject -InputObject $smbusI2cMatches -BasePath (Join-Path $acpiDir 'smbus-i2c-chipset-devices')
} | Out-Null

Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message 'Collect-DeviceIDs finished.'
