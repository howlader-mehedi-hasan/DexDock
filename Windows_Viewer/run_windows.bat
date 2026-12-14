@echo off
setlocal
cd /d "%~dp0"

echo [1/3] Ensuring Windows Desktop support...
call flutter config --enable-windows-desktop

echo [2/3] Resolving dependencies...
call flutter pub get

echo [3/3] Launching DexDock Viewer...
call flutter run -d windows

if %ERRORLEVEL% neq 0 (
    echo.
    echo ========================================================
    echo Build failed with error code %ERRORLEVEL%.
    echo Keeping window open for review.
    echo ========================================================
    pause
)
