#Requires -Version 3.0
<#
.SYNOPSIS
    Master Phase 0 orchestrator for the Dell Inspiron 13z 5323 Windows Hardware
    Reconnaissance & Driver Collection Toolkit.
.DESCRIPTION
    Runs all five strictly read-only collection scripts in sequence:
      1. Collect-SystemInfo.ps1
      2. Collect-DeviceIDs.ps1
      3. Collect-Hardware.ps1
      4. Collect-Drivers.ps1
      5. Collect-Registry.ps1
    Generates SHA-256 checksums for every collected file in 10-Checksums/ and
    exports the final archive as Inspiron-13Z-5323-Hardware-Dump.zip.
.PARAMETER OutputBaseDir
    Directory where the timestamped dump folder and ZIP archive will be created.
    Defaults to the current working directory.
.PARAMETER AdditionalDriverPaths
    Optional extra folder paths containing downloaded Dell driver packages to preserve.
.PARAMETER SkipZip
    If set, creates the dump folder and checksums without building the ZIP file.
.PARAMETER Force
    Bypass the Dell Inspiron 13z 5323 hardware guard (for dry-run testing only).
#>
[CmdletBinding()]
param(
    [string]$OutputBaseDir = (Get-Location).Path,
    [string[]]$AdditionalDriverPaths = @(),
    [switch]$SkipZip,
    [switch]$Force,
    [switch]$NoElevate,
    [switch]$PauseOnExit
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Recon-Common.ps1')

# Enforce Administrator privileges BEFORE creating any folders or running collection
if (-not (Test-IsAdministrator)) {
    if ($NoElevate) {
        Assert-Administrator -ScriptName 'Collect-All.ps1'
    }
    Write-Host 'Administrator privileges are required before starting collection. Requesting UAC elevation...' -ForegroundColor Yellow
    $argParts = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File', ('"' + $MyInvocation.MyCommand.Path + '"'),
        '-OutputBaseDir', ('"' + $OutputBaseDir + '"'),
        '-PauseOnExit'
    )
    if ($AdditionalDriverPaths -and $AdditionalDriverPaths.Count -gt 0) {
        $joined = ($AdditionalDriverPaths | ForEach-Object { '"' + ($_ -replace '"', '\"') + '"' }) -join ','
        $argParts += @('-AdditionalDriverPaths', $joined)
    }
    if ($SkipZip) { $argParts += '-SkipZip' }
    if ($Force)   { $argParts += '-Force' }

    try {
        $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList ($argParts -join ' ') -Wait -PassThru -ErrorAction Stop
        exit $proc.ExitCode
    } catch {
        Write-Host ('ERROR: Elevation was cancelled or failed: ' + $_.Exception.Message) -ForegroundColor Red
        Write-Host 'Collection aborted. Please open Windows PowerShell as Administrator and re-run Collect-All.ps1.' -ForegroundColor Yellow
        exit 1
    }
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$dumpFolderName = "Inspiron-13Z-5323-Hardware-Dump_$timestamp"
$outputRoot = Join-Path $OutputBaseDir $dumpFolderName
$outputRoot = Initialize-ReconOutputTree -OutputRoot $outputRoot

Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'INFO' -Message '================================================================='
Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'INFO' -Message 'Dell Inspiron 13z 5323 - Phase 0 Windows Hardware Reconnaissance'
Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'INFO' -Message 'Privilege check passed: running as Administrator.'
Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'INFO' -Message ("Output directory: " + $outputRoot)
Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'INFO' -Message '================================================================='

# Hardware guard check (aborts unless Dell Inspiron 13z 5323 or -Force)
Assert-Dell5323Target -OutputRoot $outputRoot -Force:$Force

$steps = @(
    @{ Script = 'Collect-SystemInfo.ps1'; Args = @{ OutputRoot = $outputRoot; Force = [bool]$Force } },
    @{ Script = 'Collect-DeviceIDs.ps1';  Args = @{ OutputRoot = $outputRoot; Force = [bool]$Force } },
    @{ Script = 'Collect-Hardware.ps1';   Args = @{ OutputRoot = $outputRoot; Force = [bool]$Force } },
    @{ Script = 'Collect-Drivers.ps1';    Args = @{ OutputRoot = $outputRoot; AdditionalDriverPaths = $AdditionalDriverPaths; Force = [bool]$Force } },
    @{ Script = 'Collect-Registry.ps1';   Args = @{ OutputRoot = $outputRoot; Force = [bool]$Force } }
)

$results = New-Object System.Collections.Generic.List[object]

foreach ($s in $steps) {
    $scriptPath = Join-Path $PSScriptRoot $s.Script
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $status = 'OK'
    $errText = ''
    try {
        $argHash = $s.Args
        & $scriptPath @argHash
    } catch {
        $status = 'FAILED'
        $errText = $_.Exception.Message
        Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'ERROR' -Message ("Step $($s.Script) threw an error: $errText")
    }
    $sw.Stop()
    $results.Add([PSCustomObject]@{
        Script          = $s.Script
        Status          = $status
        DurationSeconds = [math]::Round($sw.Elapsed.TotalSeconds, 2)
        Error           = $errText
    })
}

# Create a reminder template for manual observation of the 3 dedicated physical buttons
$buttonNotesPath = Join-Path (Join-Path $outputRoot '05-Dedicated-Buttons') 'MANUAL-BUTTON-OBSERVATIONS.txt'
$buttonTemplate = @"
Dell Inspiron 13z 5323 - Manual Observation Log for Three Dedicated Physical Buttons
====================================================================================
Please fill this in while Windows is still running on the Dell Inspiron 13z 5323,
then include it with your hardware dump (or paste your notes in chat):

Button 1 (Leftmost):
  - Icon / Label on chassis:
  - What happens on single press in Windows:
  - Does an On-Screen Display (OSD) appear? (e.g. Dell QuickSet / Mobility Center):
  - Does audio/MaxxAudio profile or app open or change?
  - Does it work if Dell QuickSet is closed? (optional):

Button 2 (Middle):
  - Icon / Label on chassis:
  - What happens on single press in Windows:
  - Does an On-Screen Display (OSD) appear?:
  - Does audio/MaxxAudio profile or app open or change?
  - Does it work if Dell QuickSet is closed? (optional):

Button 3 (Rightmost):
  - Icon / Label on chassis:
  - What happens on single press in Windows:
  - Does an On-Screen Display (OSD) appear?:
  - Does audio/MaxxAudio profile or app open or change?
  - Does it work if Dell QuickSet is closed? (optional):

Additional Fn-key / Audio / Touchpad Notes:
  - Does Fn+F3 (or touchpad toggle key) work and show an OSD?:
  - Which MaxxAudio preset/EQ settings do you normally use under Windows?:
"@
Set-Content -LiteralPath $buttonNotesPath -Value $buttonTemplate -Encoding UTF8

# Write execution summary
Save-ReconObject -InputObject $results -BasePath (Join-Path (Join-Path $outputRoot '09-Reports-and-Logs') 'collection-summary')

# Generate SHA-256 checksums for all collected files
Write-ReconChecksums -OutputRoot $outputRoot

# Package final ZIP archive
if (-not $SkipZip) {
    $zipPath = Join-Path $OutputBaseDir 'Inspiron-13Z-5323-Hardware-Dump.zip'
    if (Test-Path -LiteralPath $zipPath) {
        $backupZip = Join-Path $OutputBaseDir ("Inspiron-13Z-5323-Hardware-Dump_prev_" + $timestamp + ".zip")
        Move-Item -LiteralPath $zipPath -Destination $backupZip -Force
        Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'INFO' -Message ("Moved existing ZIP to $backupZip")
    }

    Invoke-ReconStep -OutputRoot $outputRoot -Component 'Collect-All' -Description ("Create ZIP archive at " + $zipPath) -Action {
        if (Get-Command -Name Compress-Archive -ErrorAction SilentlyContinue) {
            Compress-Archive -Path $outputRoot -DestinationPath $zipPath -CompressionLevel Optimal -Force
        } else {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [System.IO.Compression.ZipFile]::CreateFromDirectory($outputRoot, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $true)
        }
        $zipHash = Get-FileSha256Hex -LiteralPath $zipPath
        Set-Content -LiteralPath ($zipPath + '.sha256.txt') -Value ("$zipHash  Inspiron-13Z-5323-Hardware-Dump.zip") -Encoding UTF8
        Write-ReconLog -OutputRoot $outputRoot -Component 'Collect-All' -Level 'INFO' -Message ("Archive created: $zipPath (SHA-256: $zipHash)")
    } | Out-Null
}

# Report error count visibly
$errLog = Join-Path (Join-Path $outputRoot '09-Reports-and-Logs') 'collection-errors.log'
Write-Host ''
Write-Host '=================================================================' -ForegroundColor Cyan
Write-Host 'Phase 0 Collection Finished!' -ForegroundColor Green
Write-Host ("Dump Folder : " + $outputRoot)
if (-not $SkipZip) {
    Write-Host ("ZIP Archive : " + (Join-Path $OutputBaseDir 'Inspiron-13Z-5323-Hardware-Dump.zip'))
}
if (Test-Path -LiteralPath $errLog) {
    $warnErrCount = (Get-Content -LiteralPath $errLog | Measure-Object -Line).Lines
    Write-Host ("Warnings/Errors logged ($warnErrCount lines): " + $errLog) -ForegroundColor Yellow
} else {
    Write-Host 'No warnings or errors logged.' -ForegroundColor Green
}
Write-Host 'Next: Fill in 05-Dedicated-Buttons\MANUAL-BUTTON-OBSERVATIONS.txt (or report button behavior directly),'
Write-Host 'then transfer Inspiron-13Z-5323-Hardware-Dump.zip to the ASUS FX506HC workstation.'
Write-Host 'DO NOT wipe Windows or install Ubuntu until the dump is verified!' -ForegroundColor Yellow
Write-Host '=================================================================' -ForegroundColor Cyan

if ($PauseOnExit) {
    Write-Host ''
    Read-Host 'Press Enter to close this elevated window' | Out-Null
}
