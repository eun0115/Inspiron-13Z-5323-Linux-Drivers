#Requires -Version 3.0
<#
.SYNOPSIS
    Exports installed Windows driver packages and preserves original Dell driver
    directories with filenames, directory structures, versions, and signatures.
.DESCRIPTION
    Strictly read-only with respect to installed Windows drivers.
    Populates 07-Original-Drivers/ (and copies key INF/metadata summaries into
    02-Alps-Touchpad/, 03-Cirrus-Audio/, and 04-MaxxAudio/).
.PARAMETER OutputRoot
    Target dump root folder. If omitted, a timestamped directory is created.
.PARAMETER AdditionalDriverPaths
    Optional array of extra folders containing downloaded Dell .exe/.msi driver
    installers to preserve into 07-Original-Drivers/User-Supplied-Packages/.
.PARAMETER SkipExportAllDrivers
    If set, skips full 'pnputil /export-driver *' and only exports targeted
    Dell/Alps/Cirrus/Waves/Intel/HID/ACPI driver store packages.
.PARAMETER Force
    Bypass the Dell Inspiron 13z 5323 hardware guard (for dry-run testing only).
#>
[CmdletBinding()]
param(
    [string]$OutputRoot,
    [string[]]$AdditionalDriverPaths = @(),
    [switch]$SkipExportAllDrivers,
    [switch]$Force
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Recon-Common.ps1')

Assert-Administrator -ScriptName 'Collect-Drivers.ps1'
$OutputRoot = Initialize-ReconOutputTree -OutputRoot $OutputRoot
Assert-Dell5323Target -OutputRoot $OutputRoot -Force:$Force

$drvRoot  = Join-Path $OutputRoot '07-Original-Drivers'
$pnpDir   = Join-Path $drvRoot 'PnPUtil-Export'
$repoDir  = Join-Path $drvRoot 'DriverStore-Targeted'
$dellDir  = Join-Path $drvRoot 'Dell-Local-Packages'
$extraDir = Join-Path $drvRoot 'User-Supplied-Packages'

foreach ($d in @($pnpDir, $repoDir, $dellDir)) {
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

$comp = 'Collect-Drivers'
$isAdmin = Test-IsAdministrator
if (-not $isAdmin) {
    Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message 'Not running as Administrator: pnputil /export-driver may fail; DriverStore read-only copy will be attempted as fallback.'
}

# 1. Enumerate installed third-party driver packages via pnputil
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Run pnputil driver enumeration' -Action {
    $outPath = Join-Path $drvRoot 'pnputil-enum-drivers.txt'
    $output = & pnputil.exe /enum-drivers 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message 'pnputil /enum-drivers returned non-zero; retrying legacy Windows 7/8 syntax (pnputil -e).'
        $output = & pnputil.exe -e 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "pnputil failed with exit code $LASTEXITCODE"
        }
    }
    $output | Set-Content -LiteralPath $outPath -Encoding UTF8
} | Out-Null

# 2. Export installed third-party drivers via pnputil /export-driver * (Win10+) or DriverStore fallback
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Export installed Windows third-party driver packages' -Action {
    $exportedViaPnp = $false
    if (-not $SkipExportAllDrivers) {
        $pnpOut = & pnputil.exe /export-driver * $pnpDir 2>&1
        $pnpOut | Set-Content -LiteralPath (Join-Path $drvRoot 'pnputil-export-log.txt') -Encoding UTF8
        if ($LASTEXITCODE -eq 0) {
            $exportedViaPnp = $true
        } else {
            Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message ("pnputil /export-driver * exited with code $LASTEXITCODE (expected on Windows 7/8 or non-Admin); falling back to targeted DriverStore copy.")
        }
    }

    # Always also perform targeted DriverStore FileRepository copy if pnputil export did not succeed
    if (-not $exportedViaPnp) {
        $fileRepo = Join-Path $env:SystemRoot 'System32\DriverStore\FileRepository'
        if (-not (Test-Path -LiteralPath $fileRepo)) {
            throw "DriverStore FileRepository not found at $fileRepo"
        }
        $pattern = 'apfiltr|alps|cl_audio|cs420|cirrus|waves|maxx|dell|quickset|igdlh|igfx|ialpss|heci|mei|netw|e1c|rt64|bth|acpi|hid|smbus|chipset|ibex|panther'
        $matchedDirs = Get-ChildItem -LiteralPath $fileRepo -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match $pattern }

        $copiedList = New-Object System.Collections.Generic.List[string]
        foreach ($md in $matchedDirs) {
            $dest = Join-Path $repoDir $md.Name
            Copy-Item -LiteralPath $md.FullName -Destination $dest -Recurse -Force -ErrorAction Stop
            $copiedList.Add($md.Name)
        }
        $copiedList | Set-Content -LiteralPath (Join-Path $drvRoot 'driverstore-targeted-list.txt') -Encoding UTF8
        Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message ("Copied $($copiedList.Count) targeted packages from DriverStore FileRepository.")
    }
} | Out-Null

# 3. Preserve local Dell driver directories with original filenames & structures
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Preserve local Dell driver directories (ProgramData\Dell\drivers, C:\Dell\Drivers, C:\Drivers)' -Action {
    $candidates = @(
        @{ Label = 'ProgramData_Dell_drivers'; Path = "$env:ProgramData\Dell\drivers" },
        @{ Label = 'C_Dell_Drivers';           Path = 'C:\Dell\Drivers' },
        @{ Label = 'C_Drivers';                Path = 'C:\Drivers' }
    )
    $foundAny = $false
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c.Path) {
            $foundAny = $true
            $dest = Join-Path $dellDir $c.Label
            Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message ("Copying '$($c.Path)' -> '$dest'")
            Copy-Item -LiteralPath $c.Path -Destination $dest -Recurse -Force -ErrorAction Stop
        }
    }
    if (-not $foundAny) {
        Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message 'No local Dell driver directories found in standard locations (C:\ProgramData\Dell\drivers, C:\Dell\Drivers, C:\Drivers).'
    }
} | Out-Null

# 4. Preserve any user-specified additional driver folders
if ($AdditionalDriverPaths -and $AdditionalDriverPaths.Count -gt 0) {
    Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Preserve user-supplied driver package folders' -Action {
        if (-not (Test-Path -LiteralPath $extraDir)) { New-Item -ItemType Directory -Path $extraDir -Force | Out-Null }
        foreach ($ap in $AdditionalDriverPaths) {
            if (Test-Path -LiteralPath $ap) {
                $leaf = Split-Path -Leaf $ap
                $dest = Join-Path $extraDir $leaf
                Copy-Item -LiteralPath $ap -Destination $dest -Recurse -Force -ErrorAction Stop
            } else {
                Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'WARN' -Message ("AdditionalDriverPath not found: $ap")
            }
        }
    } | Out-Null
}

# 5. Collect file version & digital signature metadata for all collected driver artifacts
Invoke-ReconStep -OutputRoot $OutputRoot -Component $comp -Description 'Record file versions and Authenticode signatures for collected drivers' -Action {
    $exts = @('.sys', '.dll', '.exe', '.msi', '.cat', '.inf', '.ini', '.dat', '.mps', '.xml')
    $rootFull = (Resolve-Path -LiteralPath $drvRoot).Path.TrimEnd('\')
    $files = Get-ChildItem -LiteralPath $drvRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $exts -contains $_.Extension.ToLowerInvariant() } |
        Sort-Object FullName

    $metaRows = New-Object System.Collections.Generic.List[object]
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($rootFull.Length + 1) -replace '\\', '/'
        $fileVer = ''
        $prodVer = ''
        $company = ''
        $desc = ''
        $sigStatus = ''
        $signer = ''

        if ($f.Extension.ToLowerInvariant() -in @('.sys', '.dll', '.exe')) {
            try {
                $vi = $f.VersionInfo
                $fileVer = $vi.FileVersion
                $prodVer = $vi.ProductVersion
                $company = $vi.CompanyName
                $desc = $vi.FileDescription
            } catch {}
        }

        if ($f.Extension.ToLowerInvariant() -in @('.sys', '.dll', '.exe', '.msi', '.cat')) {
            try {
                $sig = Get-AuthenticodeSignature -LiteralPath $f.FullName -ErrorAction Stop
                $sigStatus = [string]$sig.Status
                if ($sig.SignerCertificate) {
                    $signer = $sig.SignerCertificate.Subject
                }
            } catch {
                $sigStatus = 'Error: ' + $_.Exception.Message
            }
        }

        $metaRows.Add([PSCustomObject]@{
            RelativePath    = $rel
            Extension       = $f.Extension.ToLowerInvariant()
            SizeBytes       = $f.Length
            LastWriteTime   = $f.LastWriteTimeUtc.ToString('o')
            FileVersion     = $fileVer
            ProductVersion  = $prodVer
            CompanyName     = $company
            FileDescription = $desc
            SignatureStatus = $sigStatus
            SignerSubject   = $signer
        })
    }

    $metaRows | Export-Csv -LiteralPath (Join-Path $drvRoot 'driver-binaries-metadata.csv') -NoTypeInformation -Encoding UTF8
    Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message ("Cataloged metadata and signatures for $($metaRows.Count) driver files.")
} | Out-Null

Write-ReconLog -OutputRoot $OutputRoot -Component $comp -Level 'INFO' -Message 'Collect-Drivers finished.'
