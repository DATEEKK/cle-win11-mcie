@echo off
rem Double-clic : teste l'installation MCIE dans une machine virtuelle VirtualBox (aucun disque reel touche).
net session >nul 2>&1 || (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
cd /d "%~dp0"
where git >nul 2>&1 && if exist .git ( echo Mise a jour depuis GitHub... & git pull )
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Tester-VM.ps1" %*
echo.
pause
