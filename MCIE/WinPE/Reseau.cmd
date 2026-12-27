@echo off
rem ======================================================================
rem  MCIE - Pilotes Ethernet de la cle, charges dans l'installeur pour relire la liste des entreprises par Internet.
rem  Lance sans fenetre par MCIE-Demarrage.exe (bouton "Rafraichir"), seulement si aucune carte Ethernet n'est reconnue.
rem  Pas d'accents dans ce fichier : la console de l'installeur ne les affiche pas.
rem ======================================================================
setlocal EnableExtensions EnableDelayedExpansion
set "PIL=%~dp0..\..\Pilotes"
set "LOG=X:\mcie-winpe.log"
set "EXPAND=%SystemRoot%\System32\expand.exe"
if not exist "%PIL%\index.txt" goto RESEAU
if not exist "%EXPAND%" (
  echo Pilotes Ethernet : expand.exe absent de l'installeur >> "%LOG%"
  goto RESEAU
)
rem Puces de ce PC, comme dans Ask.cmd : index.txt donne la puce de chaque pilote
for /f "tokens=6 delims=\" %%a in ('reg query HKLM\SYSTEM\CurrentControlSet\Enum\PCI 2^>nul') do (
  set "HWID=%%a"
  set "HW_!HWID:~0,17!=1"
  set "HW_!HWID:~0,33!=1"
  set "HW_!HWID:~0,17!!HWID:~33!=1"
)
for /f "usebackq tokens=1,2 delims=;" %%a in ("%PIL%\index.txt") do if defined HW_%%a call :PILOTE "%%b"
:RESEAU
wpeutil InitializeNetwork >> "%LOG%" 2>&1
exit /b 0

rem Un pilote Ethernet : decompresse en memoire, puis charge. Les autres pilotes (Wi-Fi, carte graphique...) ne servent pas ici
:PILOTE
set "NOM=%~1"
if /i not "%NOM:~0,6%%~x1"=="Reseau.cab" exit /b
if exist "X:\MCIE-Reseau\%~n1" exit /b
mkdir "X:\MCIE-Reseau\%~n1"
"%EXPAND%" "%PIL%\%NOM%" -F:* "X:\MCIE-Reseau\%~n1" >nul 2>&1
echo Pilote Ethernet pour l'installeur : %NOM% >> "%LOG%"
for /f "delims=" %%i in ('dir /b /s "X:\MCIE-Reseau\%~n1\*.inf" 2^>nul') do drvload "%%i" >> "%LOG%" 2>&1
exit /b
