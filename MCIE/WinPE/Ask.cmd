@echo off
rem ======================================================================
rem  MCIE - Questions au debut de l'installation, puis installation de Windows sur le disque 0
rem  Lance par mcie-boot.cmd (integre a boot.wim). Argument : lettre de la cle (ex. D:)
rem  Pas d'accents dans ce fichier : la console de l'installeur ne les affiche pas.
rem  L'environnement de l'installeur n'a pas findstr : tout est fait en cmd pur.
rem ======================================================================
setlocal EnableExtensions EnableDelayedExpansion
set "SRC=%~1"
set "MCIE=%SRC%\MCIE"
set "LOG=X:\mcie-winpe.log"
title MCIE - Installation Windows 11 Pro
color 0F
echo Demarrage %date% %time% > "%LOG%"

rem --- Pilotes de stockage (Intel RST / VMD) : sans eux le disque n'apparait pas sur certains PC ---
rem Charges avant tout le reste : ils peuvent changer la numerotation des disques.
if exist "%SRC%\Pilotes\Stockage" (
  echo   Chargement des pilotes de stockage...
  for /r "%SRC%\Pilotes\Stockage" %%f in (*.inf) do drvload "%%f" >> "%LOG%" 2>&1
)

rem --- Securite : la cle USB ne doit pas etre le disque 0 (celui qui sera efface) ---
(echo select volume %SRC:~0,1%& echo detail volume) > X:\dp-usb.txt
diskpart /s X:\dp-usb.txt > X:\dp-usb-out.txt
set "USBDISK="
for /f "usebackq tokens=1-3" %%a in ("X:\dp-usb-out.txt") do if "%%a"=="*" set "USBDISK=%%c"
echo Cle USB sur le disque [%USBDISK%] >> "%LOG%"
if not defined USBDISK (
  color 4F
  echo.
  echo  Impossible de trouver le disque de la cle USB : installation annulee.
  type X:\dp-usb-out.txt
  echo.
  pause
  wpeutil shutdown
  exit /b 1
)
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

rem --- Image Windows a installer ---
set "IMG="
if exist "%SRC%\sources\install.wim" set "IMG=/ImageFile:%SRC%\sources\install.wim"
if exist "%SRC%\sources\install.esd" set "IMG=/ImageFile:%SRC%\sources\install.esd"
if exist "%SRC%\sources\install.swm" set "IMG=/ImageFile:%SRC%\sources\install.swm /SWMFile:%SRC%\sources\install*.swm"
if not defined IMG (
  color 4F
  echo  Image Windows introuvable dans %SRC%\sources. Installation annulee.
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
call :VALIDE USERNAME_MCIE "abcdefghijklmnopqrstuvwxyz0123456789._- "
if errorlevel 1 ( echo   Caracteres non autorises. & goto USER )
if "!USERNAME_MCIE: =!"=="" goto USER

rem ---------------- Mot de passe ----------------
set "PASS_MCIE="
set /p "PASS_MCIE=  Mot de passe du compte (Entree = aucun mot de passe) : "

rem ---------------- Nom du PC (NetBIOS) ----------------
:PCNAME
set "PC_MCIE="
set /p "PC_MCIE=  Nom du PC (lettres, chiffres, tiret ; 15 max) : "
if not defined PC_MCIE goto PCNAME
if not "!PC_MCIE:~15,1!"=="" ( echo   15 caracteres maximum. & goto PCNAME )
call :VALIDE PC_MCIE "abcdefghijklmnopqrstuvwxyz0123456789-"
if errorlevel 1 ( echo   Lettres, chiffres et tiret uniquement. & goto PCNAME )
call :VALIDE PC_MCIE "0123456789"
if not errorlevel 1 ( echo   Le nom ne peut pas etre uniquement des chiffres. & goto PCNAME )
if /i "!PC_MCIE!"=="!USERNAME_MCIE!" ( echo   Le nom du PC doit etre different du nom d'utilisateur. & goto PCNAME )

rem ---------------- Office ----------------
echo.
echo   Office :  1 = Microsoft 365    2 = Office 2021    3 = Aucun
:OFFICE
set "OFF_MCIE="
set /p "OFF_MCIE=  Votre choix [1] : "
if not defined OFF_MCIE set "OFF_MCIE=1"
if "!OFF_MCIE!"=="1" ( set "OFFICE=365" ) else if "!OFF_MCIE!"=="2" ( set "OFFICE=2021" ) else if "!OFF_MCIE!"=="3" ( set "OFFICE=AUCUN" ) else goto OFFICE

rem ---------------- Applications ----------------
echo.
echo   Applications :
for /f "usebackq eol=# tokens=1,2 delims=;" %%a in ("%MCIE%\apps.txt") do echo     %%a = %%b
set "ALLAPPS="
for /f "usebackq eol=# tokens=1 delims=;" %%a in ("%MCIE%\apps.txt") do set "ALLAPPS=!ALLAPPS! %%a"
:APPS
set "APPS_MCIE="
set /p "APPS_MCIE=  Numeros separes par des espaces (Entree = toutes, 0 = aucune) : "
if not defined APPS_MCIE set "APPS_MCIE=!ALLAPPS!"
if "!APPS_MCIE!"=="0" set "APPS_MCIE="
if defined APPS_MCIE (
  call :VALIDE APPS_MCIE "0123456789 "
  if errorlevel 1 ( echo   Chiffres et espaces uniquement. & goto APPS )
)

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
echo assign letter=S
echo create partition msr size=16
echo create partition primary
echo shrink minimum=1000
echo format quick fs=ntfs label="Windows"
echo assign letter=W
echo create partition primary
echo format quick fs=ntfs label="Recovery"
echo assign letter=R
echo set id="de94bba4-06d1-4d40-a16a-bfd50179d6ac"
echo gpt attributes=0x8000000000000001
) > X:\dp-disk.txt
diskpart /s X:\dp-disk.txt >> "%LOG%" 2>&1
if not exist W:\ call :ECHEC "Echec du partitionnement"

rem ---------------- Installation de Windows ----------------
echo   Installation de Windows (10 a 20 minutes)...
dism /Apply-Image %IMG% /Index:1 /ApplyDir:W:\
if errorlevel 1 call :ECHEC "Echec de l'installation de l'image Windows (dism)"
echo dism OK >> "%LOG%"

rem Pilotes Wi-Fi et stockage de la cle ajoutes a Windows (non bloquant : Windows ne garde que ceux du PC)
if exist "%SRC%\Pilotes" (
  echo   Ajout des pilotes Wi-Fi et stockage...
  dism /Image:W:\ /Add-Driver /Driver:"%SRC%\Pilotes" /Recurse >> "%LOG%" 2>&1
)

echo   Demarrage du disque...
W:\Windows\System32\bcdboot.exe W:\Windows /l fr-fr /s S: /f UEFI >> "%LOG%" 2>&1
if errorlevel 1 call :ECHEC "Echec de bcdboot"

rem Environnement de recuperation (non bloquant)
mkdir R:\Recovery\WindowsRE 2>nul
if exist W:\Windows\System32\Recovery\Winre.wim (
  xcopy /h /y W:\Windows\System32\Recovery\Winre.wim R:\Recovery\WindowsRE\ >> "%LOG%" 2>&1
  W:\Windows\System32\Reagentc.exe /Setreimage /Path R:\Recovery\WindowsRE /Target W:\Windows >> "%LOG%" 2>&1
)

rem ---------------- Reponses pour la suite de l'installation ----------------
rem Le compte doit etre declare dans unattend.xml des maintenant : un compte cree plus tard par script
rem n'est pas reconnu par l'accueil Windows, qui reste alors bloque sur "Veuillez patienter".
mkdir W:\Windows\Panther 2>nul
call :UNATTEND "%SRC%\autounattend.xml" W:\Windows\Panther\unattend.xml
if not exist W:\Windows\Panther\unattend.xml call :ECHEC "Copie de autounattend.xml impossible"
echo unattend.xml ecrit pour le compte !USERNAME_MCIE! et le PC !PC_MCIE! >> "%LOG%"

xcopy "%MCIE%" W:\MCIE\ /e /i /h /y /q >> "%LOG%" 2>&1
mkdir W:\MCIE\Logs 2>nul
set "ANS=W:\MCIE\answers.ini"
> "%ANS%" echo(UTILISATEUR=!USERNAME_MCIE!
>>"%ANS%" echo(MOTDEPASSE=!PASS_MCIE!
>>"%ANS%" echo(NOMPC=!PC_MCIE!
>>"%ANS%" echo(OFFICE=%OFFICE%
>>"%ANS%" echo(APPS=!APPS_MCIE!
>>"%ANS%" echo(CLE_USB_DISQUE=%USBDISK%
echo Fin %date% %time% >> "%LOG%"
copy /y "%LOG%" W:\MCIE\Logs\winpe.log >nul
echo.
echo   OK, le PC va redemarrer et l'installation de Windows continue toute seule.
echo   Vous pouvez retirer la cle USB.
ping -n 11 127.0.0.1 >nul
wpeutil reboot
endlocal
exit /b 0

rem ----------------------------------------------------------------------
rem  :VALIDE nom_variable "caracteres autorises" -> errorlevel 1 si un caractere est interdit
:VALIDE
set "V_RESTE=!%~1!"
set "V_OK=%~2"
:VALIDE_BOUCLE
if not defined V_RESTE exit /b 0
set "V_C=!V_RESTE:~0,1!"
set "V_RESTE=!V_RESTE:~1!"
set "V_TROUVE="
for /l %%i in (0,1,40) do if not defined V_TROUVE if /i "!V_OK:~%%i,1!"=="!V_C!" set "V_TROUVE=1"
if not defined V_TROUVE exit /b 1
goto VALIDE_BOUCLE

rem  :UNATTEND source destination -> copie le fichier en remplacant MCIE_UTILISATEUR et MCIE_NOMPC par
rem  les reponses (lettres, chiffres, espace . - _ seulement : rien a echapper dans le XML).
rem  Expansion retardee coupee pendant la lecture pour garder les "!" des commentaires XML.
:UNATTEND
setlocal DisableDelayedExpansion
> "%~2" (
  for /f "usebackq delims=" %%L in ("%~1") do (
    set "U_LIGNE=%%L"
    call :UNATTEND_LIGNE
  )
)
endlocal
exit /b
:UNATTEND_LIGNE
setlocal EnableDelayedExpansion
set "U_LIGNE=!U_LIGNE:MCIE_UTILISATEUR=%USERNAME_MCIE%!"
set "U_LIGNE=!U_LIGNE:MCIE_NOMPC=%PC_MCIE%!"
echo(!U_LIGNE!
endlocal
exit /b

rem  :ECHEC "message" -> affiche le journal et eteint le PC
:ECHEC
color 4F
echo.
echo   %~1. Journal :
type "%LOG%"
echo.
pause
wpeutil shutdown
exit
