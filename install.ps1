# SuiteSpot Installer
#
# One-liner install (always fetches the latest release):
#   iex (irm 'https://raw.githubusercontent.com/YOUR_GITHUB_USERNAME/SuiteSpot-releases/main/install.ps1')
#
# Or run locally:
#   .\scripts\install.ps1
#   .\scripts\install.ps1 -Tag v1.0.0.1056   # pin to a specific release

[CmdletBinding()]
param(
    [string]$Tag = "latest"
)

$ErrorActionPreference = "Stop"

# ── UPDATE THIS to match your release repo ──────────────────────────────────
$RELEASE_REPO = "FlickinCode/SuiteSpot-releases"
# ────────────────────────────────────────────────────────────────────────────

$BM = "$env:APPDATA\bakkesmod\bakkesmod"

function Write-Step { param($msg) Write-Host "  >> $msg" -ForegroundColor Cyan }
function Write-OK   { param($msg) Write-Host "  [OK] $msg" -ForegroundColor Green }
function Write-Skip { param($msg) Write-Host "  [--] $msg" -ForegroundColor DarkGray }

Write-Host ""
Write-Host " SuiteSpot Installer " -ForegroundColor White -BackgroundColor DarkBlue
Write-Host ""

# ── Pre-flight: BakkesMod must be installed ──────────────────────────────────
if (-not (Test-Path $BM)) {
    Write-Error @"
BakkesMod not found at:
  $BM

Install BakkesMod first, then re-run this script:
  https://bakkesmod.com
"@
}

# ── Fetch release metadata from GitHub API ───────────────────────────────────
$apiBase = "https://api.github.com/repos/$RELEASE_REPO/releases"
$apiUrl  = if ($Tag -eq "latest") { "$apiBase/latest" } else { "$apiBase/tags/$Tag" }

Write-Step "Fetching release info from $RELEASE_REPO..."
$headers = @{ "User-Agent" = "SuiteSpot-Installer/1.0" }
$release  = Invoke-RestMethod -Uri $apiUrl -Headers $headers -UseBasicParsing

$version  = $release.tag_name
$zipAsset = $release.assets | Where-Object { $_.name -eq "SuiteSpot.zip" } | Select-Object -First 1

if (-not $zipAsset) {
    Write-Error "SuiteSpot.zip asset not found in release '$version'. Check $RELEASE_REPO."
}

Write-Host ""
Write-Host "  Installing SuiteSpot $version" -ForegroundColor Yellow
Write-Host ""

# ── Download ─────────────────────────────────────────────────────────────────
$sizeMB     = [math]::Round($zipAsset.size / 1MB, 1)
$tempZip    = Join-Path $env:TEMP "SuiteSpot_$version.zip"
$tempExtract = Join-Path $env:TEMP "SuiteSpot_extract"

Write-Step "Downloading SuiteSpot.zip ($sizeMB MB)..."
Invoke-WebRequest -Uri $zipAsset.browser_download_url -OutFile $tempZip -UseBasicParsing

# ── Extract to temp location ──────────────────────────────────────────────────
Write-Step "Extracting..."
Remove-Item -Recurse -Force $tempExtract -ErrorAction SilentlyContinue
Expand-Archive -Path $tempZip -DestinationPath $tempExtract -Force

# ── Install: plugin DLL ───────────────────────────────────────────────────────
Write-Step "Installing to $BM..."

$pluginsDir = Join-Path $BM "plugins"
New-Item -ItemType Directory -Force -Path $pluginsDir | Out-Null
Copy-Item (Join-Path $tempExtract "plugins\SuiteSpot.dll") $pluginsDir -Force
Write-OK "plugins\SuiteSpot.dll"

# ── Install: data files (fonts, icons, images) ────────────────────────────────
# Copy everything under data\ except the seed JSON, which is handled below.
$srcData  = Join-Path $tempExtract "data"
$destData = Join-Path $BM "data"

Get-ChildItem -Recurse $srcData -File |
    Where-Object { $_.Name -ne "training_packs.seed.json" } |
    ForEach-Object {
        $rel  = $_.FullName.Substring($srcData.Length + 1)
        $dest = Join-Path $destData $rel
        New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
        Copy-Item $_.FullName $dest -Force
        Write-OK "data\$rel"
    }

# ── Install: training pack database (seed only on first install) ──────────────
$liveJson = Join-Path $BM "data\SuiteSpot\TrainingSuite\training_packs.json"
$seedJson = Join-Path $tempExtract "data\SuiteSpot\TrainingSuite\training_packs.seed.json"

if (-not (Test-Path $liveJson)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $liveJson) | Out-Null
    Copy-Item $seedJson $liveJson -Force
    Write-OK "data\SuiteSpot\TrainingSuite\training_packs.json (2300+ packs seeded)"
} else {
    Write-Skip "data\SuiteSpot\TrainingSuite\training_packs.json (kept — preserving your existing database)"
}

# ── Cleanup ───────────────────────────────────────────────────────────────────
Remove-Item $tempZip -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force $tempExtract -ErrorAction SilentlyContinue

# ── Done ──────────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host "  SuiteSpot $version installed successfully." -ForegroundColor Green
Write-Host "  Restart Rocket League and BakkesMod to load the plugin." -ForegroundColor Cyan
Write-Host ""
