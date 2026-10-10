@echo off
rem ======================================================================
rem  MCIE - Questions au debut de l'installation + preparation du disque
rem  Lance par autounattend.xml (passe windowsPE). Argument : lettre de la cle (ex. D:)
rem  Pas d'accents dans ce fichier : la console de l'installeur ne les affiche pas.
rem ======================================================================
setlocal EnableExtensions EnableDelayedExpansion
set "SRC=%~1"
set "MCIE=%SRC%\MCIE"
set "LOG=X:\mcie-winpe.log"
title MCIE - Installation Windows 11 Pro
color 0F
echo Demarrage %date% %time% > "%LOG%"

rem --- Contournement des controles TPM / Secure Boot / RAM (anciens PC) ---
for %%k in (BypassTPMCheck BypassSecureBootCheck BypassRAMCheck BypassCPUCheck BypassStorageCheck) do (
  reg add HKLM\SYSTEM\Setup\LabConfig /v %%k /t REG_DWORD /d 1 /f >nul
)

rem --- Securite : la cle USB ne doit pas etre le disque 0 (celui qui sera efface) ---
(echo select volume %SRC:~0,1%& echo detail volume) > X:\dp-usb.txt
diskpart /s X:\dp-usb.txt > X:\dp-usb-out.txt
set "USBDISK="
for /f "tokens=3" %%a in ('findstr /b /c:"* " X:\dp-usb-out.txt') do set "USBDISK=%%a"
echo Cle USB sur le disque [%USBDISK%] >> "%LOG%"
if "%USBDISK%"=="0" (
  color 4F
  echo.
  echo  La cle USB est le disque 0 : installation annulee pour ne pas l'effacer.
  echo  Demarrez la cle sur un autre port USB, ou verifiez que le PC a bien un disque interne.
  echo.
  pause
  wpeutil shutdown
  exit /b 1
)

:ENTETE
cls
echo.
echo  ==================================================================
echo              MICRO CONCEPT INFORMATIQUE - Windows 11 Pro
echo  ==================================================================
echo.
echo   ATTENTION : tout le contenu du disque 0 de ce PC va etre efface.
echo   Pour annuler, eteignez le PC maintenant.
echo.

rem ---------------- Nom d'utilisateur ----------------
:USER
set "USERNAME_MCIE="
set /p "USERNAME_MCIE=  Nom d'utilisateur (lettres, chiffres, espace . - _ ; 20 max) : "
if not defined USERNAME_MCIE goto USER
if not "!USERNAME_MCIE:~20,1!"=="" ( echo   Trop long. & goto USER )
echo(!USERNAME_MCIE!| findstr /r /i /c:"^[a-z0-9._ -]*$" >nul || ( echo   Caracteres non autorises. & goto USER )

rem ---------------- Mot de passe ----------------
set "PASS_MCIE="
set /p "PASS_MCIE=  Mot de passe du compte (Entree = aucun mot de passe) : "

rem ---------------- Nom du PC (NetBIOS) ----------------
:PCNAME
set "PC_MCIE="
set /p "PC_MCIE=  Nom du PC (lettres, chiffres, tiret ; 15 max) : "
if not defined PC_MCIE goto PCNAME
if not "!PC_MCIE:~15,1!"=="" ( echo   15 caracteres maximum. & goto PCNAME )
echo(!PC_MCIE!| findstr /r /i /c:"^[a-z0-9-]*$" >nul || ( echo   Lettres, chiffres et tiret uniquement. & goto PCNAME )
echo(!PC_MCIE!| findstr /r /c:"^[0-9]*$" >nul && ( echo   Le nom ne peut pas etre uniquement des chiffres. & goto PCNAME )

rem ---------------- Office ----------------
echo.
echo   Office :  1 = Microsoft 365    2 = Office 2021    3 = Aucun
:OFFICE
set "OFF_MCIE="
set /p "OFF_MCIE=  Votre choix [1] : "
if not defined OFF_MCIE set "OFF_MCIE=1"
if "%OFF_MCIE%"=="1" ( set "OFFICE=365" ) else if "%OFF_MCIE%"=="2" ( set "OFFICE=2021" ) else if "%OFF_MCIE%"=="3" ( set "OFFICE=AUCUN" ) else goto OFFICE

rem ---------------- Applications ----------------
echo.
echo   Applications :
for /f "usebackq eol=# tokens=1,2 delims=;" %%a in ("%MCIE%\apps.txt") do echo     %%a = %%b
set "ALLAPPS="
for /f "usebackq eol=# tokens=1 delims=;" %%a in ("%MCIE%\apps.txt") do set "ALLAPPS=!ALLAPPS! %%a"
set "APPS_MCIE="
set /p "APPS_MCIE=  Numeros separes par des espaces (Entree = toutes, 0 = aucune) : "
if not defined APPS_MCIE set "APPS_MCIE=!ALLAPPS!"
if "!APPS_MCIE!"=="0" set "APPS_MCIE="

rem ---------------- Recapitulatif ----------------
echo.
echo   Utilisateur : !USERNAME_MCIE!
if defined PASS_MCIE ( echo   Mot de passe : oui ) else ( echo   Mot de passe : aucun )
echo   Nom du PC   : !PC_MCIE!
echo   Office      : %OFFICE%
echo   Applis      : !APPS_MCIE!
echo.
set "OK_MCIE="
set /p "OK_MCIE=  Entree pour lancer l'installation, N pour recommencer : "
if /i "!OK_MCIE!"=="N" goto ENTETE

rem ---------------- Partitionnement du disque 0 (UEFI / GPT) ----------------
echo.
echo   Preparation du disque...
(
echo select disk 0
echo clean
echo convert gpt
echo create partition efi size=300
echo format quick fs=fat32 label="System"
echo create partition msr size=16
echo create partition primary
echo shrink minimum=1000
echo format quick fs=ntfs label="Windows"
echo assign letter=W
echo create partition primary
echo format quick fs=ntfs label="Recovery"
echo set id="de94bba4-06d1-4d40-a16a-bfd50179d6ac"
echo gpt attributes=0x8000000000000001
) > X:\dp-disk.txt
diskpart /s X:\dp-disk.txt >> "%LOG%" 2>&1
if not exist W:\ (
  color 4F
  echo   Echec du partitionnement. Voir %LOG%
  type "%LOG%"
  pause
  wpeutil shutdown
  exit /b 1
)

rem ---------------- Copie des scripts et reponses sur le disque ----------------
xcopy "%MCIE%" W:\MCIE\ /e /i /h /y /q >> "%LOG%" 2>&1
mkdir W:\MCIE\Logs 2>nul
set "ANS=W:\MCIE\answers.ini"
> "%ANS%" echo(UTILISATEUR=!USERNAME_MCIE!
>>"%ANS%" echo(MOTDEPASSE=!PASS_MCIE!
>>"%ANS%" echo(NOMPC=!PC_MCIE!
>>"%ANS%" echo(OFFICE=%OFFICE%
>>"%ANS%" echo(APPS=!APPS_MCIE!
>>"%ANS%" echo(CLE_USB_DISQUE=%USBDISK%
copy /y "%LOG%" W:\MCIE\Logs\winpe.log >nul
echo   OK, l'installation de Windows continue toute seule.
endlocal
exit /b 0
