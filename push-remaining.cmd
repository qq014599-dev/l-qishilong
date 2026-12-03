@echo off
cd /d "%~dp0"
echo Starting push to GitHub, please wait...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "tools\push-remaining.ps1"
echo.
echo Finished. Press any key to close.
pause >nul
