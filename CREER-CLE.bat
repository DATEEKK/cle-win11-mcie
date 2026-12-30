@echo off
rem Double-clic : cree la cle USB Windows 11 Pro MCIE (telechargement Microsoft + configuration).
rem Windows 11 Famille : CREER-CLE.bat -Edition Famille (ou le choix "Famille" dans le logiciel MCIE-CLE).
rem Chemin entre apostrophes pour PowerShell : une apostrophe dans le nom du profil (N'Diaye) y est doublee
set "MCIE_BAT=%~f0"
set "MCIE_BAT=%MCIE_BAT:'=''%"
net session >nul 2>&1 || (
  if "%~1"=="" ( powershell -NoProfile -Command "Start-Process -FilePath '%MCIE_BAT%' -Verb RunAs" ) else ( powershell -NoProfile -Command "Start-Process -FilePath '%MCIE_BAT%' -ArgumentList '%*' -Verb RunAs" )
  exit /b
)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Sans-EditionRapide.ps1" >nul 2>&1
if not exist "%~dp0.git" (
  echo.
  echo  ATTENTION : ce dossier n'est pas relie a GitHub, la configuration ne sera pas mise a jour.
  echo  Utilisez plutot le dossier Documents\cle-win11-mcie-git ^(ou faites : git clone https://github.com/DATEEKK/cle-win11-mcie^).
  echo.
  pause
) else (
  where git >nul 2>&1 && ( echo Mise a jour de la configuration depuis GitHub... & set "GIT_TERMINAL_PROMPT=0" & set "GCM_INTERACTIVE=never" & git -c credential.interactive=never pull --ff-only || echo  Mise a jour GitHub impossible ^(connexion ?^) : la configuration deja presente est utilisee. )
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Creer-Cle.ps1" %*
echo.
pause
