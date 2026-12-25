#Requires -Version 3.0
<#
.SYNOPSIS
    Shared read-only helper functions for the Dell Inspiron 13z 5323 Phase 0
    Windows Hardware Reconnaissance Toolkit.
.NOTES
    Strictly read-only. Never modifies drivers, services, or registry state.
#>

Set-StrictMode -Version Latest

function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Assert-Administrator {
    [CmdletBinding()]
    param(
        [string]$ScriptName = 'This script'
    )
    if (-not (Test-IsAdministrator)) {
        Write-Host "ERROR: $ScriptName MUST be run as Administrator." -ForegroundColor Red
        Write-Host 'Please right-click Windows PowerShell -> "Run as administrator" and try again.' -ForegroundColor Yellow
        exit 1
    }
}

function Get-SafeCimOrWmi {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ClassName,
        [string]$Namespace = 'root\cimv2',
        [string]$Filter = ''
    )
    if (Get-Command -Name Get-CimInstance -ErrorAction SilentlyContinue) {
        $params = @{
            ClassName   = $ClassName
            Namespace   = $Namespace
            ErrorAction = 'Stop'
        }
        if ($Filter) { $params['Filter'] = $Filter }
        return Get-CimInstance @params
    } else {
        $params = @{
            Class       = $ClassName
            Namespace   = $Namespace
            ErrorAction = 'Stop'
        }
        if ($Filter) { $params['Filter'] = $Filter }
        return Get-WmiObject @params
    }
}

function Initialize-ReconOutputTree {
    [CmdletBinding()]
    param(
        [string]$OutputRoot
    )
    if ([string]::IsNullOrWhiteSpace($OutputRoot)) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $baseDir = Split-Path -Parent $PSScriptRoot
        if (-not (Test-Path $baseDir)) { $baseDir = (Get-Location).Path }
        $OutputRoot = Join-Path $baseDir ("Inspiron-13Z-5323-Hardware-Dump_" + $stamp)
    }

    $subDirs = @(
        '01-System-Information',
        '02-Alps-Touchpad',
        '03-Cirrus-Audio',
        '04-MaxxAudio',
        '05-Dedicated-Buttons',
        '06-ACPI-WMI-EC',
        '07-Original-Drivers',
        '08-Registry-Exports',
        '09-Reports-and-Logs',
        '10-Checksums'
    )

    if (-not (Test-Path -LiteralPath $OutputRoot)) {
        New-Item -ItemType Directory -Path $OutputRoot -Force | Out-Null
    }
    foreach ($sub in $subDirs) {
        $p = Join-Path $OutputRoot $sub
        if (-not (Test-Path -LiteralPath $p)) {
            New-Item -ItemType Directory -Path $p -Force | Out-Null
        }
    }
    return $OutputRoot
}

function Write-ReconLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$OutputRoot,
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR')][string]$Level = 'INFO',
        [string]$Component = 'Toolkit'
    )
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "[$ts] [$Level] [$Component] $Message"
    $logDir = Join-Path $OutputRoot '09-Reports-and-Logs'
    if (-not (Test-Path -LiteralPath $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }
    $mainLog = Join-Path $logDir 'collection.log'
    Add-Content -LiteralPath $mainLog -Value $line -Encoding UTF8

    if ($Level -eq 'ERROR' -or $Level -eq 'WARN') {
        $errLog = Join-Path $logDir 'collection-errors.log'
        Add-Content -LiteralPath $errLog -Value $line -Encoding UTF8
    }

    switch ($Level) {
        'INFO'  { Write-Host $line }
        'WARN'  { Write-Warning $line }
        'ERROR' { Write-Host $line -ForegroundColor Red }
    }
}

function Invoke-ReconStep {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$OutputRoot,
        [Parameter(Mandatory = $true)][string]$Component,
        [Parameter(Mandatory = $true)][string]$Description,
        [Parameter(Mandatory = $true)][scriptblock]$Action
    )
    Write-ReconLog -OutputRoot $OutputRoot -Component $Component -Level 'INFO' -Message ("Starting: " + $Description)
    try {
        & $Action
        Write-ReconLog -OutputRoot $OutputRoot -Component $Component -Level 'INFO' -Message ("Completed: " + $Description)
        return $true
    } catch {
        $errMsg = $_.Exception.Message
        Write-ReconLog -OutputRoot $OutputRoot -Component $Component -Level 'ERROR' -Message ("Failed: $Description -- $errMsg")
        return $false
    }
}

function Assert-Dell5323Target {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$OutputRoot,
        [switch]$Force
    )
    $mfg = 'Unknown'
    $model = 'Unknown'
    try {
        $cs = Get-SafeCimOrWmi -ClassName 'Win32_ComputerSystem'
        if ($cs) {
            $mfg = [string]$cs.Manufacturer
            $model = [string]$cs.Model
        }
    } catch {
        Write-ReconLog -OutputRoot $OutputRoot -Component 'TargetCheck' -Level 'WARN' -Message ("Could not query Win32_ComputerSystem: " + $_.Exception.Message)
        return
    }

    Write-ReconLog -OutputRoot $OutputRoot -Component 'TargetCheck' -Level 'INFO' -Message ("Detected system: Manufacturer='$mfg', Model='$model'")

    $isDell5323 = ($mfg -match 'Dell') -and ($model -match '5323|Inspiron.*13z')
    if (-not $isDell5323) {
        Write-ReconLog -OutputRoot $OutputRoot -Component 'TargetCheck' -Level 'WARN' -Message ("WARNING: This machine ('$mfg $model') does NOT match target hardware 'Dell Inspiron 13z 5323'!")
        if (-not $Force) {
            throw "Hardware target guard triggered: detected '$mfg $model', expected Dell Inspiron 13z 5323. Run this toolkit on the Dell Inspiron 13z 5323, or re-run with -Force only for dry-run testing."
        } else {
            Write-ReconLog -OutputRoot $OutputRoot -Component 'TargetCheck' -Level 'WARN' -Message 'Proceeding because -Force was explicitly specified. DO NOT treat this output as Dell Inspiron 13z 5323 hardware data!'
        }
    }
}

function Save-ReconObject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$InputObject,
        [Parameter(Mandatory = $true)][string]$BasePath
    )
    # Save human-readable text report
    $txtPath = $BasePath + '.txt'
    $InputObject | Format-List * | Out-String -Width 4096 | Set-Content -LiteralPath $txtPath -Encoding UTF8

    # Save structured JSON report (when ConvertTo-Json is available)
    if (Get-Command -Name ConvertTo-Json -ErrorAction SilentlyContinue) {
        $jsonPath = $BasePath + '.json'
        try {
            $InputObject | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
        } catch {
            # Fallback to shallower depth if circular reference encountered
            $InputObject | ConvertTo-Json -Depth 2 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
        }
    }
}

function Get-FileSha256Hex {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$LiteralPath
    )
    if (Get-Command -Name Get-FileHash -ErrorAction SilentlyContinue) {
        return (Get-FileHash -LiteralPath $LiteralPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $stream = [System.IO.File]::OpenRead($LiteralPath)
    try {
        $hashBytes = $sha.ComputeHash($stream)
        return ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    } finally {
        $stream.Dispose()
        $sha.Dispose()
    }
}

function Write-ReconChecksums {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$OutputRoot
    )
    $checksumDir = Join-Path $OutputRoot '10-Checksums'
    if (-not (Test-Path -LiteralPath $checksumDir)) {
        New-Item -ItemType Directory -Path $checksumDir -Force | Out-Null
    }
    $shaFile = Join-Path $checksumDir 'SHA256SUMS.txt'
    $csvFile = Join-Path $checksumDir 'file-manifest.csv'

    $rootFull = (Resolve-Path -LiteralPath $OutputRoot).Path.TrimEnd('\')
    $files = Get-ChildItem -LiteralPath $OutputRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notlike (Join-Path $checksumDir '*') } |
        Sort-Object FullName

    $shaLines = New-Object System.Collections.Generic.List[string]
    $manifestRows = New-Object System.Collections.Generic.List[object]

    foreach ($f in $files) {
        $rel = $f.FullName.Substring($rootFull.Length + 1) -replace '\\', '/'
        try {
            $hash = Get-FileSha256Hex -LiteralPath $f.FullName
            $shaLines.Add("$hash  $rel")
            $manifestRows.Add([PSCustomObject]@{
                RelativePath  = $rel
                SizeBytes     = $f.Length
                LastWriteTime = $f.LastWriteTimeUtc.ToString('o')
                SHA256        = $hash
            })
        } catch {
            Write-ReconLog -OutputRoot $OutputRoot -Component 'Checksums' -Level 'ERROR' -Message ("Hash failed for '$rel': " + $_.Exception.Message)
        }
    }

    Set-Content -LiteralPath $shaFile -Value $shaLines -Encoding UTF8
    $manifestRows | Export-Csv -LiteralPath $csvFile -NoTypeInformation -Encoding UTF8
    Write-ReconLog -OutputRoot $OutputRoot -Component 'Checksums' -Level 'INFO' -Message ("Generated SHA-256 checksums for $($manifestRows.Count) files.")
}
