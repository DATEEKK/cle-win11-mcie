@echo off
rem Double-clic : teste l'installation MCIE dans une machine virtuelle Hyper-V (aucun disque reel touche).
rem A utiliser quand Hyper-V est actif (VirtualBox est alors trop lent).
net session >nul 2>&1 || (
  if "%~1"=="" ( powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" ) else ( powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs" )
  exit /b
)
cd /d "%~dp0"
where git >nul 2>&1 && if exist .git ( echo Mise a jour depuis GitHub... & git pull )
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Tester-HyperV.ps1" %*
echo.
pause
