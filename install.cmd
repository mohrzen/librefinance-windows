@echo off
setlocal
cd /d "%~dp0"
echo.
echo  LibreFinance no Windows - instalador
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
if errorlevel 1 pause
