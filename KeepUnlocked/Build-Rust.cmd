@echo off
setlocal
cd /d "%~dp0"
"C:\Users\2472081\.cargo\bin\rustc.exe" --edition=2021 -C opt-level=z -C lto -C codegen-units=1 -C panic=abort -C strip=symbols keep_unlocked.rs -o KeepUnlocked.exe
if errorlevel 1 exit /b 1
KeepUnlocked.exe --check
