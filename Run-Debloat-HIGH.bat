@echo off
:: Double-click to open Windows Debloat HIGH (the window with the living picture).
:: Same tool as Run-Debloat.bat: it asks for administrator rights, and nothing
:: changes until you press Apply.
:: Just looking? Run:  Run-Debloat-HIGH.bat -Preview   (no admin, changes nothing)
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Windows-Debloat-HIGH.ps1" %*
