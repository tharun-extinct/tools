@echo off
setlocal
title Keep unlocked - close this window to stop
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0KeepUnlocked.ps1"
if errorlevel 1 (
    echo.
    echo The script stopped with an error. Administrator policies may restrict it.
    pause
)
endlocal
