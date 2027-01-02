<#
.SYNOPSIS
    Updates the Windows app to the newest code, always in the same folder.

.DESCRIPTION
    Downloads the newest code, builds it, and puts the result in
    build\windows\Washing Advice, replacing what was there. Folders named after a
    version (Washing Advice 0.50.0), which older builds left behind, are removed.

    The wardrobe is kept in your Windows profile, not in these folders, so it is
    not touched. If the build fails, the app you have stays as it was.

    If Windows refuses to run scripts, start it this way:
      powershell -ExecutionPolicy Bypass -File scripts\update-windows.ps1

.PARAMETER Server
    The address of your server, such as https://wash.example.com. The app then
    starts out knowing it. An address saved in the app's settings still wins.

.PARAMETER NoPull
    Build the code as it is here, without downloading anything.
#>
[CmdletBinding()]
param(
    [ValidatePattern('^(https?://\S+)?$')]
    [string]$Server = '',

    [switch]$NoPull
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$AppDir = Join-Path $RepoRoot 'app'
$OutDir = Join-Path $RepoRoot 'build\windows'
$Target = Join-Path $OutDir 'Washing Advice'
$Incoming = "$Target.new"
$Outgoing = "$Target.old"

function Stop-Update {
    param([string]$Text)
    Write-Host ""
    Write-Host $Text -ForegroundColor Red
    exit 1
}

foreach ($tool in 'git', 'flutter') {
    if (-not (Get-Command $tool -CommandType Application -ErrorAction SilentlyContinue)) {
        Stop-Update "$tool was not found. See docs\DESKTOP.md for what a build needs."
    }
}

if (-not $NoPull) {
    Write-Host "==> Downloading the newest code" -ForegroundColor Cyan
    $branch = & git -C $RepoRoot branch --show-current
    if ($branch -ne 'main') {
        Stop-Update "This copy is on the branch '$branch', not main. Run 'git switch main' first, or use -NoPull to build it as it is."
    }
    & git -C $RepoRoot pull --ff-only
    if ($LASTEXITCODE -ne 0) { Stop-Update 'The newest code could not be downloaded. Nothing was changed.' }
}

$version = (Select-String -Path (Join-Path $AppDir 'pubspec.yaml') -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value

Write-Host "==> Building $version (a minute or two)" -ForegroundColor Cyan
Push-Location $AppDir
try {
    $defines = @()
    if ($Server) { $defines += "--dart-define=BACKEND_URL=$Server" }
    & flutter build windows --release @defines
    $built = $LASTEXITCODE -eq 0
    # The build rewrites these with other line endings, which would look like an
    # edit. Left alone when something in them really changed.
    & git -c core.safecrlf=false diff --quiet --ignore-space-at-eol -- windows/flutter
    if ($LASTEXITCODE -eq 0) { & git checkout --quiet -- windows/flutter }
}
finally { Pop-Location }
if (-not $built) { Stop-Update 'The build failed. The app you have was not changed.' }

New-Item -ItemType Directory -Force $OutDir | Out-Null
if (Test-Path -LiteralPath $Incoming) { Remove-Item -LiteralPath $Incoming -Recurse -Force }
Copy-Item -LiteralPath (Join-Path $AppDir 'build\windows\x64\runner\Release') -Destination $Incoming -Recurse

# Windows will not replace a program that is open. It is asked for rather than
# closed from here, because it may be in the middle of something.
function Test-AppOpen {
    @(Get-Process washing_advice -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -and $_.Path.StartsWith("$OutDir\", 'OrdinalIgnoreCase') }).Count -gt 0
}
if (Test-AppOpen) {
    Write-Host "==> Close Washing Advice to finish. Waiting..." -ForegroundColor Yellow
    while (Test-AppOpen) { Start-Sleep -Seconds 1 }
    Start-Sleep -Seconds 1
}

if (Test-Path -LiteralPath $Outgoing) { Remove-Item -LiteralPath $Outgoing -Recurse -Force }
if (Test-Path -LiteralPath $Target) { Move-Item -LiteralPath $Target -Destination $Outgoing }
try { Move-Item -LiteralPath $Incoming -Destination $Target }
catch {
    if (Test-Path -LiteralPath $Outgoing) { Move-Item -LiteralPath $Outgoing -Destination $Target }
    throw
}

$stale = @(Get-ChildItem -LiteralPath $OutDir -Directory |
        Where-Object { $_.FullName -eq $Outgoing -or $_.Name -match '^Washing Advice \d+\.\d+\.\d+$' })
foreach ($folder in $stale) {
    Remove-Item -LiteralPath $folder.FullName -Recurse -Force
    Write-Host "    Removed $($folder.Name)"
}

Write-Host ""
Write-Host "Washing Advice $version is ready:" -ForegroundColor Green
Write-Host "  $(Join-Path $Target 'washing_advice.exe')"
