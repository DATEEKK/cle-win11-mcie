@echo off
setlocal EnableExtensions EnableDelayedExpansion
set "MCIE=%~dp0..\..\MCIE"
rem ---------------- Fenetre PowerShell vide a la fin ----------------
echo.
set "PSF_MCIE="
set "PSFIN=OUI"
set /p "PSF_MCIE=  Ouvrir une fenetre PowerShell a la fin (Entree = oui, N = non) : "
if /i "!PSF_MCIE!"=="N" set "PSFIN=NON"

rem ---------------- Applications ----------------
echo.
echo   Applications :
for /f "usebackq eol=# tokens=1,2 delims=;" %%a in ("%MCIE%\apps.txt") do echo     %%a = %%b
rem Entree seule : toutes, sauf Bitdefender qui se demande par son numero
set "ALLAPPS="
set "SAUF_MCIE="
for /f "usebackq eol=# tokens=1-3 delims=;" %%a in ("%MCIE%\apps.txt") do if /i "%%c"=="bitdefender" ( set "SAUF_MCIE= sauf %%b" ) else set "ALLAPPS=!ALLAPPS! %%a"
:APPS
set "APPS_MCIE="
set /p "APPS_MCIE=  Numeros separes par des espaces (Entree = toutes!SAUF_MCIE!, 0 = aucune) : "
if not defined APPS_MCIE set "APPS_MCIE=!ALLAPPS!"
if "!APPS_MCIE!"=="0" set "APPS_MCIE="
if defined APPS_MCIE (
  call :VALIDE APPS_MCIE "0123456789 "
  if errorlevel 1 ( echo   Chiffres et espaces uniquement. & goto APPS )
)

rem ---------------- Disque (question seulement si le PC a plusieurs disques internes) ----------------
echo [PSFIN=%PSFIN%] [APPS=!APPS_MCIE!]
exit /b
:VALIDE
exit /b 0
