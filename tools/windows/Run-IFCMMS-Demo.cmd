@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Run-IFCMMS-Demo.ps1"
if errorlevel 1 (
  echo.
  echo IFCMMS demo could not be started. Review the error above.
  pause
)
