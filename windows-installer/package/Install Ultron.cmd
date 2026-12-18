@echo off
title Installing Ultron
if not exist "%~dp0setup\install.ps1" (
  echo.
  echo  Please unzip first: right-click the ZIP file, choose "Extract All...",
  echo  then open the extracted folder and double-click "Install Ultron" there.
  echo.
  pause
  exit /b 1
)
echo Starting Ultron setup...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup\install.ps1"
echo.
echo You can close this window now.
pause >nul
