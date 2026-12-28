@echo off
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -File "%~dp0HawkEye.ps1" %*
if errorlevel 1 (
    echo.
    echo The script stopped with an error.
    pause
)
endlocal
