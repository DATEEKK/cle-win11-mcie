@echo off
rem Double-clic : teste l'installation MCIE dans une machine virtuelle Hyper-V (aucun disque reel touche).
rem A utiliser quand Hyper-V est actif (VirtualBox est alors trop lent).
net session >nul 2>&1 || (
  if "%~1"=="" ( powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" ) else ( powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs" )
  exit /b
)
cd /d "%~dp0"
where git >nul 2>&1 && if exist .git ( echo Mise a jour depuis GitHub... & set "GIT_TERMINAL_PROMPT=0" & set "GCM_INTERACTIVE=never" & git -c credential.interactive=never pull --ff-only || echo  Mise a jour GitHub impossible ^(connexion ?^) : la configuration deja presente est utilisee. )
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Tester-HyperV.ps1" %*
echo.
pause
