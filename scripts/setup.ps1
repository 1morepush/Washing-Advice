<#
.SYNOPSIS
    Checks prerequisites, installs dependencies, and runs Washing Advice.

.DESCRIPTION
    Does NOT install system software silently. When a tool is missing, prints
    where to get it and exits cleanly with a non-zero status.

.PARAMETER Mode
    demo    (default) Install app deps and launch the seeded, in-memory demo.
    full    Install server + app deps, start FastAPI locally, and launch the app.
    install Check prerequisites and install dependencies without launching.
    check   Only check prerequisites and print detected versions.

.PARAMETER Device
    Flutter target device for demo/full mode (default: chrome).

.PARAMETER Port
    Local port for the FastAPI server in full mode (default: 8000).
#>
[CmdletBinding()]
param(
    [ValidateSet('demo', 'full', 'install', 'check')]
    [string]$Mode = 'demo',

    [string]$Device = 'chrome',

    [int]$Port = 8000
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$AppDir = Join-Path $RepoRoot 'app'
$ServerDir = Join-Path $RepoRoot 'server'

function Write-Section {
    param([string]$Text)
    Write-Host ""
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Find-Tool {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Show-Missing {
    param(
        [string]$Tool,
        [string]$Why,
        [string]$How
    )
    Write-Host "  [MISSING] $Tool -- $Why" -ForegroundColor Red
    Write-Host "            Install: $How" -ForegroundColor Yellow
}

Write-Section "Checking prerequisites (mode: $Mode)"

$missing = @()
$flutter = Find-Tool 'flutter'
$dart = Find-Tool 'dart'
$uv = Find-Tool 'uv'

if ($flutter) {
    $flutterVer = (& flutter --version 2>&1 | Select-Object -First 1)
    Write-Host "  [OK] flutter ($flutter)" -ForegroundColor Green
    Write-Host "       $flutterVer"
} else {
    Show-Missing -Tool 'flutter' `
        -Why 'Required to install packages and run the app/demo.' `
        -How 'https://docs.flutter.dev/get-started/install/windows (add flutter\bin to PATH)'
    $missing += 'flutter'
}

if ($dart) {
    $dartVer = (& dart --version 2>&1 | Select-Object -First 1)
    Write-Host "  [OK] dart ($dart)" -ForegroundColor Green
    Write-Host "       $dartVer"
} else {
    Show-Missing -Tool 'dart' `
        -Why 'Usually bundled with Flutter; needed for packages/wardrobe_core.' `
        -How 'Included with Flutter SDK (or https://dart.dev/get-dart)'
    $missing += 'dart'
}

$needUv = ($Mode -eq 'full')
if ($uv) {
    $uvVer = (& uv --version 2>&1 | Select-Object -First 1)
    Write-Host "  [OK] uv ($uv)" -ForegroundColor Green
    Write-Host "       $uvVer"
} elseif ($needUv) {
    Show-Missing -Tool 'uv' `
        -Why 'Required in full mode to run the FastAPI backend.' `
        -How 'https://docs.astral.sh/uv/getting-started/installation/  (e.g. winget install --id=astral-sh.uv -e)'
    $missing += 'uv'
} else {
    Write-Host "  [OPTIONAL] uv not found (only needed for -Mode full or server/ tests)." -ForegroundColor DarkGray
}

if ($missing.Count -gt 0) {
    Write-Host ""
    Write-Host "Missing required tool(s): $($missing -join ', '). Install them and re-run this script." -ForegroundColor Red
    exit 1
}

if ($Mode -eq 'check') {
    Write-Host ""
    Write-Host "All required prerequisites are available." -ForegroundColor Green
    exit 0
}

Write-Section "Installing Flutter app dependencies"
Push-Location $AppDir
try {
    & flutter pub get
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}

if ($Mode -eq 'full' -or ($Mode -eq 'install' -and $uv)) {
    Write-Section "Installing FastAPI server dependencies"
    Push-Location $ServerDir
    try {
        & uv sync --group dev
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
        Pop-Location
    }
}

if ($Mode -eq 'install') {
    Write-Host ""
    Write-Host "Dependencies installed." -ForegroundColor Green
    Write-Host "  Run demo:         .\scripts\setup.ps1 -Mode demo"
    Write-Host "  Run server + app: .\scripts\setup.ps1 -Mode full"
    exit 0
}

if ($Mode -eq 'demo') {
    Write-Section "Starting Washing Advice demo on '$Device' (no backend needed)"
    Push-Location $AppDir
    try {
        & flutter run -t lib/main_demo.dart -d $Device
        exit $LASTEXITCODE
    } finally {
        Pop-Location
    }
}

# Mode: full
Write-Section "Starting FastAPI server on http://127.0.0.1:$Port"
$serverProc = Start-Process -FilePath $uv `
    -ArgumentList @('run', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', "$Port") `
    -WorkingDirectory $ServerDir `
    -PassThru `
    -NoNewWindow

$healthUrl = "http://127.0.0.1:$Port/v1/health"
$ready = $false
for ($i = 0; $i -lt 30; $i++) {
    if ($serverProc.HasExited) {
        Write-Host "Server exited early with code $($serverProc.ExitCode)." -ForegroundColor Red
        exit 1
    }
    try {
        $resp = Invoke-RestMethod -Uri $healthUrl -TimeoutSec 2
        if ($resp.status) {
            Write-Host "  [OK] Server healthy ($($resp.status)) at $healthUrl" -ForegroundColor Green
            $ready = $true
            break
        }
    } catch {
        Start-Sleep -Milliseconds 500
    }
}

if (-not $ready) {
    Write-Host "  [WARN] Server did not answer /v1/health within 15 s; continuing anyway." -ForegroundColor Yellow
}

Write-Section "Starting Washing Advice app on '$Device'"
Write-Host "  Tip: the server uses the deterministic fake provider by default."
Write-Host "  Copy server\.env.example to server\.env to enable Gemini or Tavily."
try {
    Push-Location $AppDir
    try {
        & flutter run -d $Device
        $exitCode = $LASTEXITCODE
    } finally {
        Pop-Location
    }
} finally {
    if ($serverProc -and -not $serverProc.HasExited) {
        Write-Section "Stopping local FastAPI server (PID $($serverProc.Id))"
        Stop-Process -Id $serverProc.Id -Force -ErrorAction SilentlyContinue
    }
}
exit $exitCode
