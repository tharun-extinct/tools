@echo off
setlocal
title Hawk Eye 🦅
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -File "%~dp0HawkEye.ps1"
if errorlevel 1 (
    echo.
    echo The script stopped with an error. Administrator policies may restrict it.
    pause
)
endlocal


