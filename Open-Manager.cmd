@echo off
cd /d "%~dp0"
start "Muvel Docs Manager" powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -STA -WindowStyle Hidden -File "%~dp0Manager.ps1"
