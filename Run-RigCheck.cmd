@echo off
setlocal
powershell.exe -NoLogo -NoProfile -File "%~dp0RigCheck.ps1"
if errorlevel 1 (
  echo.
  echo RigCheck could not finish. Check the error above.
  pause
)
