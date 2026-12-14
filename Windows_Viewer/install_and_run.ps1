# DexDock Viewer - Windows 11 Setup & Launch
$ErrorActionPreference = "Stop"

# 1. Install prerequisites via winget if missing
if (-not (Get-Command flutter -ErrorAction SilentlyContinue))
{
    Write-Host "[1/3] Installing Flutter SDK..." -ForegroundColor Cyan
    winget install --id Google.Flutter -e --silent --accept-source-agreements --accept-package-agreements
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
}

# 2. Build release executable
Write-Host "[2/3] Resolving dependencies and compiling release binary..." -ForegroundColor Cyan
flutter config --enable-windows-desktop
flutter pub get
flutter run -d windows
