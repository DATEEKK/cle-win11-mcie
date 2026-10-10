@echo off
rem Double-clic : cree la cle USB Windows 11 Pro MCIE (telechargement Microsoft + configuration).
net session >nul 2>&1 || (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
cd /d "%~dp0"
where git >nul 2>&1 && ( echo Mise a jour de la configuration depuis GitHub... & git pull )
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Creer-Cle.ps1" %*
echo.
pause
