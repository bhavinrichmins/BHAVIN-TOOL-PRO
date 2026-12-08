@echo off
setlocal
title BHAVIN TOOL PRO Launcher
where powershell.exe >nul 2>&1
if errorlevel 1 (
  echo Windows PowerShell was not found.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0BHAVIN-TOOL-PRO.ps1"
if errorlevel 1 (
  echo.
  echo BHAVIN TOOL PRO closed with an error. Review the message above.
  pause
)
endlocal
