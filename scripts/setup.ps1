<#
.SYNOPSIS
    Checks prerequisites, installs dependencies, and runs Washing Advice.

.DESCRIPTION
    Installs nothing on the system: when a tool is missing it says where to get
    it and stops. Packages go where Flutter and uv normally keep them. It never
    creates or changes a .env file.

    If Windows refuses to run scripts, start it this way:
      powershell -ExecutionPolicy Bypass -File scripts\setup.ps1

.PARAMETER Mode
    demo    (default) Install app packages and open the demo. No server needed.
    full    Install server and app packages, start the server, open the app.
    install Install packages without starting anything.
    check   Only look for the tools and print their versions.

.PARAMETER Device
    Where Flutter runs the app: chrome (default), edge, windows, or any id
    printed by "flutter devices".

.PARAMETER Port
    Port for the server in full mode (default: 8000).
#>
[CmdletBinding()]
param(
    [ValidateSet('demo', 'full', 'install', 'check')]
    [string]$Mode = 'demo',

    [string]$Device = 'chrome',

    [ValidateRange(1, 65535)]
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
    $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    return $null
}

function Show-Missing {
    param([string]$Tool, [string]$Why, [string]$How)
    Write-Host "  [MISSING] $Tool -- $Why" -ForegroundColor Red
    Write-Host "            Get it: $How" -ForegroundColor Yellow
}

# The first line a tool prints about itself. Standard error is left alone on
# purpose: Windows PowerShell turns a redirected one into a terminating error.
function Get-FirstLine {
    param([string]$Exe, [string[]]$Arguments)
    $lines = @(& $Exe @Arguments)
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [BROKEN] $Exe $Arguments failed (exit $LASTEXITCODE)." -ForegroundColor Red
        exit 1
    }
    return ($lines | Where-Object { "$_".Trim() } | Select-Object -First 1)
}

Write-Section "Checking prerequisites (mode: $Mode)"

$missing = @()

$flutter = Find-Tool 'flutter'
if ($flutter) {
    # Flutter's own build steps break on a space in its path, with an error
    # that does not mention the space. Common when it sits in a user folder.
    if ($flutter -match ' ') {
        Write-Host "  [WARN] Flutter is in a folder with a space in its name: $flutter" -ForegroundColor Yellow
        Write-Host "         Builds can fail there. If one does, move Flutter to a path such as C:\sdk\flutter."
    }
    $flutterVersion = Get-FirstLine $flutter @('--version')
    Write-Host "  [OK] flutter ($flutter)" -ForegroundColor Green
    Write-Host "       $flutterVersion"

    # CI's pin is the one version known to work, so it is read and not repeated.
    $ci = Join-Path $RepoRoot '.github\workflows\ci.yml'
    $pin = Select-String -Path $ci -Pattern 'flutter-version:\s*([\d.]+)' | Select-Object -First 1
    if ($pin) {
        $wanted = $pin.Matches[0].Groups[1].Value
        if ("$flutterVersion" -notmatch "Flutter $([regex]::Escape($wanted))\b") {
            Write-Host "  [WARN] This project is tested with Flutter $wanted. If packages fail to resolve, use that version." -ForegroundColor Yellow
        }
    }
} else {
    Show-Missing -Tool 'flutter' `
        -Why 'needed to run the app and the demo (it includes Dart).' `
        -How 'https://docs.flutter.dev/get-started/install/windows, then add flutter\bin to PATH'
    $missing += 'flutter'
}

$uv = Find-Tool 'uv'
if ($uv) {
    $uvVersion = Get-FirstLine $uv @('--version')
    Write-Host "  [OK] uv ($uv)" -ForegroundColor Green
    Write-Host "       $uvVersion"
} elseif ($Mode -eq 'full') {
    Show-Missing -Tool 'uv' `
        -Why 'needed to run the server. It fetches the right Python itself.' `
        -How 'https://docs.astral.sh/uv/getting-started/installation/ (or: winget install astral-sh.uv)'
    $missing += 'uv'
} else {
    Write-Host "  [OPTIONAL] uv not found. Only the server needs it (-Mode full)." -ForegroundColor DarkGray
}

if ($missing.Count -gt 0) {
    Write-Host ""
    Write-Host "Missing: $($missing -join ', '). Install and run this again." -ForegroundColor Red
    exit 1
}

if ($Mode -eq 'check') {
    Write-Host ""
    Write-Host "Everything this mode needs is here." -ForegroundColor Green
    exit 0
}

Write-Section "Installing app packages"
Push-Location $AppDir
try {
    & $flutter pub get
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}

if ($Mode -eq 'full' -or ($Mode -eq 'install' -and $uv)) {
    Write-Section "Installing server packages"
    Push-Location $ServerDir
    try {
        & $uv sync --group dev --frozen
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
        Pop-Location
    }
}

if ($Mode -eq 'install') {
    Write-Host ""
    Write-Host "Packages installed." -ForegroundColor Green
    Write-Host "  Open the demo:      .\scripts\setup.ps1"
    Write-Host "  Server and app:     .\scripts\setup.ps1 -Mode full"
    exit 0
}

if ($Mode -eq 'demo') {
    Write-Section "Opening the demo on '$Device' (no server needed; the first build takes a minute or two)"
    Push-Location $AppDir
    try {
        & $flutter run -t lib/main_demo.dart -d $Device
        exit $LASTEXITCODE
    } finally {
        Pop-Location
    }
}

# Mode: full.
# Asked first, because whatever already holds the port would answer the health
# check below and look like the server this script started.
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
try {
    $listener.Start()
    $listener.Stop()
} catch {
    Write-Host "Port $Port is already in use. Close what is using it, or pass -Port with another number." -ForegroundColor Red
    exit 1
}

Write-Section "Starting the server on http://127.0.0.1:$Port"
$serverProc = Start-Process -FilePath $uv `
    -ArgumentList @('run', '--frozen', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', "$Port") `
    -WorkingDirectory $ServerDir `
    -PassThru `
    -NoNewWindow

$exitCode = 1
try {
    $healthUrl = "http://127.0.0.1:$Port/v1/health"
    $ready = $false
    $deadline = (Get-Date).AddSeconds(60)
    while (-not $ready -and (Get-Date) -lt $deadline) {
        if ($serverProc.HasExited) {
            Write-Host "The server stopped before it was ready. Its message is above." -ForegroundColor Red
            exit 1
        }
        try {
            $ready = [bool](Invoke-RestMethod -Uri $healthUrl -TimeoutSec 2).status
        } catch {
            Start-Sleep -Milliseconds 500
        }
    }
    if (-not $ready) {
        Write-Host "The server did not answer $healthUrl within a minute." -ForegroundColor Red
        exit 1
    }
    Write-Host "  [OK] The server answers at $healthUrl" -ForegroundColor Green

    Write-Section "Opening the app on '$Device'"
    Write-Host "  Scans return made-up answers until a key is set: see server\.env.example."
    if ($Port -ne 8000) {
        Write-Host "  The app looks for port 8000. Change its server address to http://localhost:$Port in Settings." -ForegroundColor Yellow
    }
    Push-Location $AppDir
    try {
        & $flutter run -d $Device
        $exitCode = $LASTEXITCODE
    } finally {
        Pop-Location
    }
} finally {
    if (-not $serverProc.HasExited) {
        Write-Section "Stopping the server"
        # The whole tree: uv starts Python as a child, and stopping uv alone
        # can leave that child holding the port.
        & taskkill.exe /PID $serverProc.Id /T /F | Out-Null
    }
}
exit $exitCode
