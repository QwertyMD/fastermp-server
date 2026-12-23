<#
.SYNOPSIS
Install this repo's FasterMP server customization into an existing server folder.

.DESCRIPTION
Copies server.toml and resources\heist, qwerty-core and weapons from this repo
into the target FasterMP server folder. Anything replaced is first moved/copied
into a timestamped backup folder inside the target:
  .fastermp-backup-YYYYMMDD-HHMMSS\

weapons takes the place of the stock resource of that name. Never touches
sixm-server.key, sixm-server.cert, admins.txt, bans, or other stock resources. Refuses to run unless the target looks like a FasterMP server
folder (sixm-server.exe, sixm-server, start.bat or server.toml present),
unless -Force is given.

.EXAMPLE
.\scripts\install.ps1 "C:\path\to\sixm-server"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Target,

    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot

# --- Validate source -------------------------------------------------------
$sourceToml = Join-Path $repoRoot 'server.toml'
$sourceResources = @('heist', 'qwerty-core', 'weapons') | ForEach-Object {
    Join-Path $repoRoot (Join-Path 'resources' $_)
}
foreach ($path in @($sourceToml) + $sourceResources) {
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Missing in this repo: $path"
    }
}

# --- Validate target -------------------------------------------------------
if (-not (Test-Path -LiteralPath $Target -PathType Container)) {
    throw "Target folder does not exist: $Target"
}
$targetRoot = (Resolve-Path -LiteralPath $Target).Path

$markers = @('sixm-server.exe', 'sixm-server', 'start.bat', 'server.toml')
$looksLikeServer = $false
foreach ($marker in $markers) {
    if (Test-Path -LiteralPath (Join-Path $targetRoot $marker)) {
        $looksLikeServer = $true
        break
    }
}
if (-not $looksLikeServer -and -not $Force) {
    throw "Target does not look like a FasterMP server folder (none of: $($markers -join ', ')): $targetRoot`nRun the server once first, or pass -Force if you are sure."
}

# --- Backup whatever will be replaced --------------------------------------
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $targetRoot ".fastermp-backup-$stamp"
$backupResources = Join-Path $backupRoot 'resources'

$targetToml = Join-Path $targetRoot 'server.toml'
$targetResourcesDir = Join-Path $targetRoot 'resources'

# Preserve the server name chosen at first start ([list] name).
$oldNameLine = $null
if (Test-Path -LiteralPath $targetToml) {
    $inList = $false
    foreach ($line in Get-Content -LiteralPath $targetToml) {
        if ($line -match '^\[list\]') { $inList = $true }
        elseif ($inList -and $line -match '^name\s*=') { $oldNameLine = $line; break }
    }
}

$backedUp = @()
if (Test-Path -LiteralPath $targetToml) {
    New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null
    Copy-Item -LiteralPath $targetToml -Destination (Join-Path $backupRoot 'server.toml')
    $backedUp += 'server.toml'
}
foreach ($name in @('heist', 'qwerty-core', 'weapons')) {
    $existing = Join-Path $targetResourcesDir $name
    if (Test-Path -LiteralPath $existing) {
        New-Item -ItemType Directory -Force -Path $backupResources | Out-Null
        Move-Item -LiteralPath $existing -Destination (Join-Path $backupResources $name)
        $backedUp += "resources\$name"
    }
}

# --- Install ---------------------------------------------------------------
Copy-Item -LiteralPath $sourceToml -Destination $targetToml -Force
if ($oldNameLine) {
    $inList = $false
    $done = $false
    $lines = foreach ($line in Get-Content -LiteralPath $targetToml) {
        if ($line -match '^\[list\]') { $inList = $true }
        if ($inList -and -not $done -and $line -match '^name\s*=') {
            $done = $true
            $oldNameLine
        } else {
            $line
        }
    }
    Set-Content -LiteralPath $targetToml -Value $lines -Encoding utf8
    Write-Host "Preserved existing server name: $oldNameLine"
}
New-Item -ItemType Directory -Force -Path $targetResourcesDir | Out-Null
foreach ($source in $sourceResources) {
    Copy-Item -LiteralPath $source -Destination $targetResourcesDir -Recurse -Force
}

# What the scripts saved (marked banks, who chose a character) lives in the
# resource folders: bring it along.
foreach ($name in @('heist', 'qwerty-core')) {
    foreach ($file in @('store.json', 'kvp.json')) {
        $saved = Join-Path (Join-Path $backupResources $name) $file
        if (Test-Path -LiteralPath $saved) {
            Copy-Item -LiteralPath $saved -Destination (Join-Path (Join-Path $targetResourcesDir $name) $file)
            Write-Host "Kept saved data: resources\$name\$file"
        }
    }
}

Write-Host "Installed into: $targetRoot"
Write-Host "  server.toml"
Write-Host "  resources\heist"
Write-Host "  resources\qwerty-core"
Write-Host "  resources\weapons"
if ($backedUp.Count -gt 0) {
    Write-Host "Backed up replaced files to: $backupRoot"
    foreach ($item in $backedUp) { Write-Host "  $item" }
} else {
    Write-Host "Nothing replaced; no backup needed."
}
Write-Host "Untouched: sixm-server.key, sixm-server.cert, admins.txt, bans, other stock resources."
if (-not (Test-Path -LiteralPath (Join-Path $targetResourcesDir 'chat'))) {
    Write-Host ""
    Write-Host "WARNING: no stock resources found (resources\chat missing)."
    Write-Host "This server.toml sets empty_world = true, which skips installing bundled"
    Write-Host "default resources. On a fresh server: restore the generated default"
    Write-Host "server.toml from the backup above (or delete server.toml), run start.bat"
    Write-Host "once so stock resources install, stop the server, then run this installer again."
    Write-Host "An existing initialized server with stock resources needs none of this."
}
Write-Host ""
Write-Host "Next steps:"
Write-Host "  1. Start the server (start.bat, or sixm-server.exe) in $targetRoot"
Write-Host "  2. In the server console: resources   (heist, qwerty-core and weapons should be running)"
Write-Host "     Added while it was already running? refresh, then start each one"
Write-Host "  3. Join once yourself in Free Roam, then in the console: players, admin add #<your id>"
Write-Host "  4. Mark a bank in game: stand at its front door, type /heistadmin (docs/HEIST.md)"
Write-Host "  5. Invite friends: type invite in the console, send them the connect line (docs\REMOTE_PLAY.md)"
Write-Host "  6. Heist: F3 (LB + D-pad left) opens the planning board; friends join your crew there"
