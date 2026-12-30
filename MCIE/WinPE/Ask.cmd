@echo off
rem ======================================================================
rem  MCIE - Questions au debut de l'installation, puis installation de Windows sur le disque interne (UEFI ou BIOS)
rem  Lance par mcie-boot.cmd (integre a boot.wim). Argument : lettre de la cle (ex. D:)
rem  Pas d'accents dans ce fichier : la console de l'installeur ne les affiche pas.
rem  L'environnement de l'installeur n'a pas findstr : tout est fait en cmd pur.
rem ======================================================================
setlocal EnableExtensions EnableDelayedExpansion
rem Un clic dans la fenetre la mettait en pause (mode "Selection") : relance dans une fenetre sans ce mode.
if /i not "%~2"=="SANSPAUSE" (
  reg add HKCU\Console /v QuickEdit /t REG_DWORD /d 0 /f >nul 2>&1
  start "MCIE" /wait cmd /c ""%~f0" %1 SANSPAUSE"
  exit /b
)
set "SRC=%~1"
rem Le lecteur recu doit contenir l'image Windows. Sinon (ancien lanceur qui a pris le C:\MCIE d'un PC
rem deja installe), on cherche la vraie cle et on relance son Ask.cmd, avant de toucher a quoi que ce soit.
call :IMAGE "%SRC%"
rem Priorite au lecteur depuis lequel le PC a demarre (la cle), puis aux autres lecteurs
if not defined IMG for /f "tokens=3" %%a in ('reg query HKLM\System\CurrentControlSet\Control /v PEBootRamdiskSourceDrive 2^>nul') do if exist "%%~da\MCIE\WinPE\Ask.cmd" call :IMAGE "%%~da"
if not defined IMG for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do if not defined IMG if exist %%d:\MCIE\WinPE\Ask.cmd call :IMAGE "%%d:"
if defined IMG if /i not "%IMGSRC%"=="%SRC%" (
  call "%IMGSRC%\MCIE\WinPE\Ask.cmd" %IMGSRC% SANSPAUSE
  exit /b
)
set "MCIE=%SRC%\MCIE"
set "LOG=X:\mcie-winpe.log"
title MCIE - Installation Windows 11 Pro
color 0F
echo Demarrage %date% %time% > "%LOG%"
rem Processeur a pleine vitesse pendant la copie de Windows (WinPE demarre en mode economie)
powercfg /s 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c >nul 2>&1

rem --- Pilotes de stockage (Intel RST / VMD) : sans eux le disque n'apparait pas sur certains PC ---
rem Charges avant tout le reste : ils peuvent changer la numerotation des disques.
if exist "%SRC%\Pilotes\Stockage" (
  echo   Chargement des pilotes de stockage...
  for /r "%SRC%\Pilotes\Stockage" %%f in (*.inf) do drvload "%%f" >> "%LOG%" 2>&1 && set "PILOTE_DISQUE=1"
)
rem Un pilote charge : ses disques peuvent mettre quelques secondes a apparaitre. Sans cette attente, un PC avec un second disque
rem ne proposerait que celui-la.
echo rescan> X:\dp-relire.txt
if defined PILOTE_DISQUE (
  ping -n 5 127.0.0.1 >nul
  diskpart /s X:\dp-relire.txt >nul 2>&1
)

rem --- Securite : la cle USB est reperee pour ne jamais l'effacer ---
(echo select volume %SRC:~0,1%& echo detail volume) > X:\dp-usb.txt
diskpart /s X:\dp-usb.txt > X:\dp-usb-out.txt
set "USBDISK="
for /f "usebackq tokens=1-3" %%a in ("X:\dp-usb-out.txt") do if "%%a"=="*" set "USBDISK=%%c"
rem ISO de la cle (DVD, machine virtuelle) : un lecteur de CD n'est sur aucun disque, il n'y a rien a proteger
if not defined USBDISK (
  echo list volume> X:\dp-vol.txt
  diskpart /s X:\dp-vol.txt > X:\dp-vol-out.txt
  for /f "usebackq tokens=1-3*" %%a in ("X:\dp-vol-out.txt") do if /i "%%c"=="%SRC:~0,1%" (
    set "V_LIGNE=%%d"
    if not "!V_LIGNE:-ROM=!"=="!V_LIGNE!" set "USBDISK=CD"
  )
)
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
rem --- Type de demarrage : UEFI (PC recents) ou BIOS (anciens PC, ou mode "Legacy/CSM") ---
wpeutil UpdateBootInfo >nul 2>&1
set "FW=UEFI"
for /f "tokens=3" %%a in ('reg query HKLM\System\CurrentControlSet\Control /v PEFirmwareType 2^>nul') do if "%%a"=="0x1" set "FW=BIOS"
echo Demarrage en mode %FW% >> "%LOG%"

rem --- PC deja installe avec la cle mais configuration pas finie (answers.ini est supprime par PostInstall.ps1
rem a la toute fin) : le PC a redemarre sur la cle au lieu du disque. On repart sur Windows au lieu de tout effacer.
set "ENCOURS="
for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do if not defined ENCOURS if /i not "%%d:"=="%SRC%" if exist %%d:\MCIE\answers.ini if exist %%d:\Windows\System32\config\SYSTEM set "ENCOURS=%%d:"
if defined ENCOURS call :ENCOURS

rem --- Disques internes (tous sauf la cle et les autres disques USB) ---
set "TOUR=0"
:DISQUES
echo list disk > X:\dp-list.txt
diskpart /s X:\dp-list.txt > X:\dp-list-out.txt
set "NBDISK=0"
set "CIBLE="
set "LISTE="
set "LISTE_SD="
set "DEMANDE_DISQUE="
for /f "usebackq tokens=1,2" %%a in ("X:\dp-list-out.txt") do (
  if /i "%%a"=="Disk" call :DISQUE %%b
  if /i "%%a"=="Disque" call :DISQUE %%b
)
rem Petits portables et mini PC : leur seul disque est une memoire eMMC, que diskpart annonce comme une carte SD.
rem Elle n'est proposee que si le PC n'a pas d'autre disque.
rem Une carte SD oubliee dans le lecteur lui ressemble : en mode texte aussi, le disque est alors toujours demande.
if "%NBDISK%"=="0" for %%d in (%LISTE_SD%) do (
  set /a NBDISK+=1
  set "DEMANDE_DISQUE=1"
  if not defined CIBLE set "CIBLE=%%d"
)
if %NBDISK% GTR 1 set "DEMANDE_DISQUE=1"
if not defined LISTE set "LISTE=%LISTE_SD%"
rem Aucun : le disque est peut-etre lent a repondre, nouvelle recherche pendant une vingtaine de secondes
if "%NBDISK%"=="0" if %TOUR% lss 5 (
  set /a TOUR+=1
  if "%TOUR%"=="0" echo   Recherche du disque du PC...
  ping -n 5 127.0.0.1 >nul
  diskpart /s X:\dp-relire.txt >nul 2>&1
  goto DISQUES
)
echo Disques internes :%LISTE% >> "%LOG%"
if "%NBDISK%"=="0" (
  color 4F
  echo.
  echo  Aucun disque interne trouve : installation annulee.
  echo  Le disque du PC n'est pas vu, meme avec les pilotes de stockage de la cle. Causes connues :
  echo   - PC Intel : disque en mode RAID, RST, Optane ou VMD dans le BIOS. Passez-le en AHCI si le BIOS le propose.
  echo   - Disque M.2 NVMe dans un emplacement M.2 qui n'accepte que le SATA ^(PC anciens^) : il n'apparait pas
  echo     non plus dans le BIOS. Prenez un disque M.2 SATA, ou un autre emplacement M.2.
  echo   - Disque mal enfonce ou en panne : remettez-le en place et verifiez qu'il apparait dans le BIOS.
  rem Controleur Intel en mode RAID, RST ou Optane : la cle n'a pas son pilote, le disque NVMe reste cache derriere lui
  set "RAID_INTEL="
  set "RAID_AMD="
  for /f "delims=" %%k in ('reg query HKLM\SYSTEM\CurrentControlSet\Enum\PCI 2^>nul') do (
    set "R_LIGNE=%%k"
    if not "!R_LIGNE:VEN_8086=!"=="!R_LIGNE!" if not "!R_LIGNE:DEV_282A=!"=="!R_LIGNE!" set "RAID_INTEL=1"
    if not "!R_LIGNE:VEN_8086=!"=="!R_LIGNE!" if not "!R_LIGNE:DEV_2822=!"=="!R_LIGNE!" set "RAID_INTEL=1"
    rem AMD en mode RAID : SATA 7905, 7916, 7917 et NVMe B000. Pilote AMD RAID absent ou refuse par ce PC
    if not "!R_LIGNE:VEN_1022=!"=="!R_LIGNE!" for %%d in (7905 7916 7917 B000) do if not "!R_LIGNE:DEV_%%d=!"=="!R_LIGNE!" set "RAID_AMD=1"
  )
  if defined RAID_INTEL echo  CE PC : controleur Intel en mode RAID. Dans le BIOS, passez le stockage en AHCI, puis recommencez.
  if defined RAID_INTEL echo Controleur Intel en mode RAID ^(282A ou 2822^) >> "%LOG%"
  if defined RAID_AMD echo  CE PC : controleur AMD en mode RAID. Dans le BIOS, passez SATA et NVMe en AHCI, puis recommencez.
  if defined RAID_AMD echo Controleur AMD en mode RAID >> "%LOG%"
  type X:\dp-list-out.txt
  rem Pour savoir ce qui manque : journal, disques et composants PCI du PC notes sur la cle
  if not "%USBDISK%"=="CD" (
    if not exist "%SRC%\Rapports\" mkdir "%SRC%\Rapports" >nul 2>&1
    (echo ===== %date% %time% : aucun disque interne
    type "%LOG%"
    type X:\dp-list-out.txt
    echo Composants PCI :
    reg query HKLM\SYSTEM\CurrentControlSet\Enum\PCI) >> "%SRC%\Rapports\demarrage-aucun-disque.txt" 2>nul
    echo  Details notes sur la cle : Rapports\demarrage-aucun-disque.txt
  )
  echo.
  pause
  wpeutil shutdown
  exit /b 1
)

rem --- Image Windows a installer ---
call :IMAGE "%SRC%"
if not defined IMG (
  color 4F
  echo  Image Windows introuvable dans %SRC%\sources. Installation annulee.
  echo.
  echo  Version de la cle : & type "%~dp0..\version.txt" 2>nul
  echo  Lecteurs vus :
  for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do if exist %%d:\ (echo   %%d: & dir /b %%d:\sources\install* %%d:\sources\boot.wim 2^>nul)
  pause
  wpeutil shutdown
  exit /b 1
)

rem ---------------- Ecran des questions ----------------
rem MCIE-Demarrage.exe (sources dans tools\winpe) pose toutes les questions sur une page. Il ecrit les choix dans
rem X:\mcie-choix.txt et le futur answers.ini dans X:\mcie-reponses.ini. Codes de sortie :
rem 0 = installer, 4 = eteindre le PC, autre = questions en mode texte ci-dessous (F8, ou affichage impossible).
set "GUI="
if not exist "%MCIE%\WinPE\MCIE-Demarrage.exe" goto ENTETE
del X:\mcie-choix.txt X:\mcie-reponses.ini >nul 2>&1
copy /y "%MCIE%\WinPE\MCIE-Demarrage.exe" X:\MCIE-Demarrage.exe >nul
set "DISQUES=%LISTE:~1%"
set "DISQUES=%DISQUES: =,%"
start "" /wait X:\MCIE-Demarrage.exe questions "%MCIE%" X: %DISQUES% %FW%
set "CODE_ECRAN=%errorlevel%"
echo Ecran des questions : code %CODE_ECRAN% >> "%LOG%"
if "%CODE_ECRAN%"=="4" ( wpeutil shutdown & exit )
if not "%CODE_ECRAN%"=="0" goto ENTETE
if not exist X:\mcie-reponses.ini goto ENTETE
set "CIBLE_DEFAUT=%CIBLE%"
for %%v in (USERNAME_MCIE PC_MCIE CLIENT OFFICE APPS_MCIE CIBLE GLPI) do set "%%v="
for /f "usebackq tokens=1* delims==" %%a in ("X:\mcie-choix.txt") do set "%%a=%%b"
rem Seul un disque de la liste peut etre efface
set "DSK_OK="
for %%d in (%LISTE%) do if "%%d"=="%CIBLE%" set "DSK_OK=1"
if not defined USERNAME_MCIE set "DSK_OK="
if not defined PC_MCIE set "DSK_OK="
if not defined OFFICE set "DSK_OK="
if not defined DSK_OK ( set "CIBLE=%CIBLE_DEFAUT%" & goto ENTETE )
set "GUI=1"
rem Page de progression : elle suit le numero d'etape ecrit dans X:\suivi.txt et l'avancement de dism (X:\dism.txt)
>X:\suivi.txt echo 1
start "" X:\MCIE-Demarrage.exe suivi X:\suivi.txt %FW%
goto PARTITION

:ENTETE
cls
echo.
echo  ==================================================================
echo              MICRO CONCEPT INFORMATIQUE - Windows 11 Pro
echo  ==================================================================
echo.
echo   ATTENTION : tout le contenu du disque interne choisi va etre efface.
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
rem Espace au debut ou a la fin, point a la fin : refuses par Windows ou retires, le compte ne correspondrait plus a l'ouverture de session
if "!USERNAME_MCIE:~0,1!"==" " ( echo   Pas d'espace au debut ni a la fin. & goto USER )
if "!USERNAME_MCIE:~-1!"==" " ( echo   Pas d'espace au debut ni a la fin. & goto USER )
if "!USERNAME_MCIE:~-1!"=="." ( echo   Le nom ne peut pas finir par un point. & goto USER )
rem Noms deja pris par Windows (comptes et groupes) ou par le compte de secours : le compte ne serait pas cree
set "ADMIN2="
for /f "usebackq tokens=1,* delims==" %%a in ("%MCIE%\config.ini") do if /i "%%a"=="COMPTE_ADMIN2" set "ADMIN2=%%b"
set "SECOURS="
if defined ADMIN2 for /f "usebackq tokens=1,* delims==" %%a in ("%MCIE%\config.ini") do if /i "%%a"=="MDP_ADMIN2" if not "%%b"=="" set "SECOURS=OUI"
for %%r in (administrateur administrator invite guest defaultaccount defaultuser0 wdagutilityaccount system administrateurs administrators utilisateurs users invites guests !ADMIN2!) do if /i "!USERNAME_MCIE!"=="%%r" ( echo   Ce nom est reserve, choisissez-en un autre. & goto USER )

rem ---------------- Nom du PC (NetBIOS) ----------------
:PCNAME
set "PC_MCIE="
set /p "PC_MCIE=  Nom NetBIOS (lettres, chiffres, tiret ; 15 max) : "
if not defined PC_MCIE goto PCNAME
if not "!PC_MCIE:~15,1!"=="" ( echo   15 caracteres maximum. & goto PCNAME )
call :VALIDE PC_MCIE "abcdefghijklmnopqrstuvwxyz0123456789-"
if errorlevel 1 ( echo   Lettres, chiffres et tiret uniquement. & goto PCNAME )
call :VALIDE PC_MCIE "0123456789"
if not errorlevel 1 ( echo   Le nom ne peut pas etre uniquement des chiffres. & goto PCNAME )
if /i "!PC_MCIE!"=="!USERNAME_MCIE!" ( echo   Le nom NetBIOS doit etre different du nom d'utilisateur. & goto PCNAME )

rem ---------------- Type de client (sous contrat ou non : GLPI, et l'adresse d'Aide MCIE) ----------------
rem Seulement sur les cles Pro
set "CLIENT="
for /f "usebackq tokens=1,* delims==" %%a in ("%MCIE%\config.ini") do if /i "%%a"=="EDITION" if /i "%%b"=="Famille" goto FINCLIENT
echo.
echo   Client :  1 = Pro    2 = Contrat
:CLIENT
set "CLI_MCIE="
set /p "CLI_MCIE=  Votre choix : "
if "!CLI_MCIE!"=="1" ( set "CLIENT=PRO" ) else if "!CLI_MCIE!"=="2" ( set "CLIENT=CONTRAT" ) else goto CLIENT
:FINCLIENT
rem Agent GLPI : le choix de l'entreprise (TAG) demande la recherche de l'ecran graphique, pas de mode texte
set "GLPI="
if defined CLIENT if exist "%MCIE%\GLPI\tags.txt" echo   GLPI : pas propose en mode texte. Verifiez que l'entreprise y est, avec un TAG.

rem ---------------- Compte administrateur de secours (seulement si la cle a son nom et son mot de passe) ----------------
if not defined SECOURS goto FINSECOURS
echo.
set "SEC_MCIE="
set /p "SEC_MCIE=  Creer la session admin de secours !ADMIN2! (Entree = oui, N = non) : "
if /i "!SEC_MCIE!"=="N" set "SECOURS=NON"
:FINSECOURS

rem ---------------- Office ----------------
echo.
echo   Bureautique :  1 = Microsoft 365    2 = Office 2021    3 = LibreOffice    4 = Aucune
:OFFICE
set "OFF_MCIE="
set /p "OFF_MCIE=  Votre choix [1] : "
if not defined OFF_MCIE set "OFF_MCIE=1"
if "!OFF_MCIE!"=="1" ( set "OFFICE=365" ) else if "!OFF_MCIE!"=="2" ( set "OFFICE=2021" ) else if "!OFF_MCIE!"=="3" ( set "OFFICE=LIBRE" ) else if "!OFF_MCIE!"=="4" ( set "OFFICE=AUCUN" ) else goto OFFICE

rem Facultatif : cle Office 2021 si la cle USB n'en a pas (CLE_OFFICE2021 dans config.ini)
:CLEOFFICE
set "COFF_MCIE="
if not "%OFFICE%"=="2021" goto FINOFFICE
set "COFF_LA="
for /f "usebackq tokens=1,* delims==" %%a in ("%MCIE%\config.ini") do if /i "%%a"=="CLE_OFFICE2021" if not "%%b"=="" set "COFF_LA=1"
if defined COFF_LA goto FINOFFICE
set /p "COFF_MCIE=  Cle Office 2021, avec ses tirets (Entree = ignorer) : "
if not defined COFF_MCIE goto FINOFFICE
if "!COFF_MCIE:~28,1!"=="" ( echo   Une cle a 25 lettres et chiffres, et 4 tirets. & goto CLEOFFICE )
if not "!COFF_MCIE:~29,1!"=="" ( echo   Une cle a 25 lettres et chiffres, et 4 tirets. & goto CLEOFFICE )
call :VALIDE COFF_MCIE "abcdefghijklmnopqrstuvwxyz0123456789-"
if errorlevel 1 ( echo   Lettres, chiffres et tirets uniquement. & goto CLEOFFICE )
:FINOFFICE

rem ---------------- Fenetre PowerShell vide a la fin ----------------
echo.
set "PSF_MCIE="
set "PSFIN=OUI"
set /p "PSF_MCIE=  Ouvrir une fenetre PowerShell a la fin (Entree = oui, N = non) : "
if /i "!PSF_MCIE!"=="N" set "PSFIN=NON"

rem ---------------- Transfert de donnees d'un ancien disque, a la fin ----------------
set "TRF_MCIE="
set "TRANSFERT=NON"
set /p "TRF_MCIE=  Transferer les donnees d'un ancien disque a la fin (O = oui, Entree = non) : "
if /i "!TRF_MCIE!"=="O" set "TRANSFERT=OUI"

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

rem ---------------- Disque (question seulement si le PC a plusieurs disques internes, ou une memoire eMMC / carte SD) ----------------
if defined DEMANDE_DISQUE (
  echo.
  echo   Disques du PC :
  type X:\dp-list-out.txt
  echo   La cle USB est le disque %USBDISK%. Disques possibles :%LISTE%
)
:DISK
if defined DEMANDE_DISQUE (
  set "DSK_MCIE="
  set /p "DSK_MCIE=  Numero du disque a effacer pour Windows [!CIBLE!] : "
  if not defined DSK_MCIE set "DSK_MCIE=!CIBLE!"
  set "DSK_OK="
  for %%d in (%LISTE%) do if "%%d"=="!DSK_MCIE!" set "DSK_OK=1"
  if not defined DSK_OK ( echo   Choisissez un des disques possibles. & goto DISK )
  set "CIBLE=!DSK_MCIE!"
)

rem ---------------- Recapitulatif ----------------
echo.
echo   Utilisateur : !USERNAME_MCIE!
echo   Nom NetBIOS : !PC_MCIE!
if "%CLIENT%"=="CONTRAT" echo   Client      : contrat
if "%CLIENT%"=="PRO" echo   Client      : pro
if defined SECOURS echo   Session !ADMIN2! : %SECOURS%
echo   Bureautique : %OFFICE%
if defined COFF_MCIE echo   Cle Office  : saisie
echo   PowerShell  : %PSFIN%
echo   Transfert   : %TRANSFERT%
echo   Applis      : !APPS_MCIE!
echo   Disque      : !CIBLE! ^(demarrage %FW%^)
echo.
set "OK_MCIE="
set /p "OK_MCIE=  Entree pour lancer l'installation, N pour recommencer : "
if /i "!OK_MCIE!"=="N" goto ENTETE

rem ---------------- Partitionnement : GPT en UEFI, MBR en BIOS ----------------
rem Partition de recuperation de 1500 Mo : son image Winre.wim en prend deja 854 en 26H2, et Windows demande 250 Mo libres pour la mettre a jour
rem (sinon une mise a jour reste en echec, erreur 0x80070643). Avec 1000 Mo, il en restait 128.
:PARTITION
echo.
echo   Preparation du disque %CIBLE%...
rem Heure de debut de chaque etape, pour le rapport final
> X:\mcie-durees.txt echo DISQUE;!time!
rem Lettres S, W et R reservees au disque choisi. Deja prises par une partition d'un autre disque (PC a plusieurs disques et
rem beaucoup de partitions, lecteur de CD) : le partitionnement s'arretait, ou Windows aurait ete copie sur cette autre partition.
for %%l in (S W R) do if /i not "%%l:"=="%SRC%" (
  (echo select volume %%l& echo remove letter=%%l noerr) > X:\dp-lettre.txt
  diskpart /s X:\dp-lettre.txt >nul 2>&1
)
if "%FW%"=="UEFI" (
(
echo select disk %CIBLE%
echo clean
echo convert gpt
echo create partition efi size=300
echo format quick fs=fat32 label="System"
echo assign letter=S
echo create partition msr size=16
echo create partition primary
echo shrink minimum=1500
echo format quick fs=ntfs label="Windows"
echo assign letter=W
echo create partition primary
echo format quick fs=ntfs label="Recovery"
echo assign letter=R
echo set id="de94bba4-06d1-4d40-a16a-bfd50179d6ac"
echo gpt attributes=0x8000000000000001
) > X:\dp-disk.txt
) else (
(
echo select disk %CIBLE%
echo clean
echo convert mbr
echo create partition primary size=500
echo format quick fs=ntfs label="System"
echo assign letter=S
echo active
echo create partition primary
echo shrink minimum=1500
echo format quick fs=ntfs label="Windows"
echo assign letter=W
echo create partition primary
echo format quick fs=ntfs label="Recovery"
echo assign letter=R
echo set id=27
) > X:\dp-disk.txt
)
diskpart /s X:\dp-disk.txt >> "%LOG%" 2>&1
rem Disque encore occupe, hors ligne ou protege en ecriture : remis en etat, puis un second essai
call :PARTS_OK
if not defined PARTS_OK (
  echo   Second essai...
  ping -n 4 127.0.0.1 >nul
  (
  echo select disk %CIBLE%
  echo online disk noerr
  echo attributes disk clear readonly noerr
  ) > X:\dp-pret.txt
  diskpart /s X:\dp-pret.txt >> "%LOG%" 2>&1
  diskpart /s X:\dp-disk.txt >> "%LOG%" 2>&1
  call :PARTS_OK
)
if not defined PARTS_OK call :ECHEC "Echec du partitionnement"

rem ---------------- Logiciels choisis, copies en meme temps que Windows ----------------
rem Seulement ce qui a ete choisi : les fichiers d'Office (3 Go), LibreOffice et les applis non voulues restent sur la cle
> X:\exclure.txt echo \MCIE\WinPE\
rem La liste des entreprises clientes, et l'acces pour la relire, ne doivent jamais rester sur le PC d'un client. L'agent GLPI : seulement sous contrat
>> X:\exclure.txt echo \MCIE\GLPI\tags.
>> X:\exclure.txt echo \MCIE\GLPI\acces.ini
if not "%GLPI%-%CLIENT%"=="OUI-CONTRAT" >> X:\exclure.txt echo \MCIE\GLPI\
if not "%OFFICE%"=="365" if not "%OFFICE%"=="2021" >> X:\exclure.txt echo \MCIE\Office\Office\
if not "%OFFICE%"=="LIBRE" >> X:\exclure.txt echo \MCIE\LibreOffice\
for /f "usebackq eol=# tokens=1,4 delims=;" %%a in ("%MCIE%\apps.txt") do (
  set "VOULU="
  for %%n in (!APPS_MCIE!) do if "%%n"=="%%a" set "VOULU=1"
  if not defined VOULU >> X:\exclure.txt echo %%b
)
rem La copie de Windows attend surtout le processeur : la cle a le temps de donner aussi les logiciels. Le code de fin est ecrit dans
rem X:\copie-finie.txt, attendu plus bas. Second essai apres une lecture ratee : l'un apres l'autre, pour menager la cle.
del X:\copie-finie.txt >nul 2>&1
(
echo @echo off
echo xcopy "%MCIE%" W:\MCIE\ /e /i /h /y /q /exclude:X:\exclure.txt ^> X:\copie.txt 2^>^&1
echo ^>X:\copie-finie.txt echo %%errorlevel%%
) > X:\copie.cmd
if not defined SECOND start "" /b cmd /c X:\copie.cmd

rem ---------------- Installation de Windows ----------------
echo   Installation de Windows (10 a 20 minutes)...
if defined GUI >X:\suivi.txt echo 2
>> X:\mcie-durees.txt echo WINDOWS;!time!
if defined GUI (
  dism /Apply-Image %IMG% /Index:1 /ApplyDir:W:\ > X:\dism.txt 2>&1
) else (
  dism /Apply-Image %IMG% /Index:1 /ApplyDir:W:\
)
if not errorlevel 1 goto IMAGE_OK
rem Une lecture ratee de la cle (faux contact, cle qui chauffe) : tout est repris une fois depuis le partitionnement
if defined SECOND call :ECHEC "Echec de l'installation de l'image Windows (dism)"
set "SECOND=1"
call :FIN_COPIE
echo Echec de dism, second essai >> "%LOG%"
if defined GUI type X:\dism.txt >> "%LOG%"
echo   La cle a ete mal lue : second essai...
ping -n 6 127.0.0.1 >nul
goto PARTITION
:IMAGE_OK
echo dism OK >> "%LOG%"
rem Dossier de travail de dism sur le disque : la memoire de l'installeur est trop petite pour les gros pilotes
mkdir W:\MCIE-Temp 2>nul

if defined GUI >X:\suivi.txt echo 3
>> X:\mcie-durees.txt echo PILOTES;!time!
rem Pilotes de la cle ajoutes a Windows (non bloquant). index.txt donne la puce de chaque pilote : seuls ceux des
rem puces de ce PC sont ajoutes (carte graphique comprise), c'est bien plus rapide que de tous les prendre.
rem Ils sont d'abord mis ensemble sur le disque : une seule commande dism au lieu d'une par pilote. Un pilote en .cab ou
rem .wim est une archive, decompressee la : bien plus rapide que de lire des milliers de petits fichiers sur la cle.
set "EXPAND=%SystemRoot%\System32\expand.exe"
if not exist "%EXPAND%" set "EXPAND=W:\Windows\System32\expand.exe"
if exist "%SRC%\Pilotes\index.txt" (
  echo   Ajout des pilotes de ce PC ^(carte graphique, reseau, Wi-Fi...^)...
  set "HW_TOUS=1"
  for /f "tokens=6 delims=\" %%a in ('reg query HKLM\SYSTEM\CurrentControlSet\Enum\PCI 2^>nul') do (
    set "HWID=%%a"
    set "HW_!HWID:~0,17!=1"
    set "HW_!HWID:~0,33!=1"
    set "HW_!HWID:~0,17!!HWID:~33!=1"
  )
  rem Composants de la carte mere (GPIO, I2C, gestion d'energie...) : AMDI0030, INTC1099...
  for /f "tokens=6 delims=\" %%a in ('reg query HKLM\SYSTEM\CurrentControlSet\Enum\ACPI 2^>nul') do set "HW_%%a=1"
  for /f "usebackq tokens=1-3 delims=;" %%a in ("%SRC%\Pilotes\index.txt") do if defined HW_%%a if not defined PRIS_%%b (
    set "PRIS_%%b=1"
    set "PRIS=1"
    set "CATEG=%%b"
    if /i "!CATEG:~0,5!"=="Video" set "VIDEO_CLE=1"
    echo     %%b
    if /i "%%~xb"==".cab" (
      mkdir "W:\MCIE-Pilotes\%%b"
      "!EXPAND!" "%SRC%\Pilotes\%%b" -F:* "W:\MCIE-Pilotes\%%b" > X:\expand.txt 2>&1
      if errorlevel 1 echo Archive illisible : %%b >> "%LOG%"
    ) else if /i "%%~xb"==".wim" (
      mkdir "W:\MCIE-Pilotes\%%b"
      dism /Apply-Image /ImageFile:"%SRC%\Pilotes\%%b" /Index:1 /ApplyDir:"W:\MCIE-Pilotes\%%b" /ScratchDir:W:\MCIE-Temp > X:\expand.txt 2>&1
      if errorlevel 1 echo Archive illisible : %%b >> "%LOG%"
    ) else (
      xcopy "%SRC%\Pilotes\%%b" "W:\MCIE-Pilotes\%%b" /e /i /h /y /q >> "%LOG%" 2>&1
      if errorlevel 1 set "UN_PAR_UN=1"
    )
    rem 3e colonne : seul fichier .inf a garder, un pilote NVIDIA en a un par marque de PC
    if not "%%c"=="" for /f "delims=" %%i in ('dir /b /s "W:\MCIE-Pilotes\%%b\*.inf"') do if /i not "%%~nxi"=="%%c" del /f /q "%%i"
  )
  if defined PRIS if not defined UN_PAR_UN (
    dism /Image:W:\ /Add-Driver /Driver:W:\MCIE-Pilotes /Recurse /ScratchDir:W:\MCIE-Temp >> "%LOG%" 2>&1
    if errorlevel 1 set "UN_PAR_UN=1"
  )
  rem Copie ou ajout groupe en erreur : chaque pilote est ajoute a part, un pilote refuse ne gene pas les autres
  if defined UN_PAR_UN (
    echo Pilotes ajoutes un par un >> "%LOG%"
    for /f "usebackq tokens=1-3 delims=;" %%a in ("%SRC%\Pilotes\index.txt") do if defined HW_%%a if not defined FAIT_%%b (
      set "FAIT_%%b=1"
      set "PIL=%SRC%\Pilotes\%%b"
      set "SOUS=/Recurse"
      if /i "%%~xb"==".cab" set "PIL=W:\MCIE-Pilotes\%%b"
      if /i "%%~xb"==".wim" set "PIL=W:\MCIE-Pilotes\%%b"
      if not "%%c"=="" set "PIL=!PIL!\%%c"
      if not "%%c"=="" set "SOUS="
      dism /Image:W:\ /Add-Driver /Driver:"!PIL!" !SOUS! /ScratchDir:W:\MCIE-Temp >> "%LOG%" 2>&1
    )
  )
  if exist W:\MCIE-Pilotes rmdir /s /q W:\MCIE-Pilotes
)
if not exist "%SRC%\Pilotes\index.txt" if exist "%SRC%\Pilotes" (
  echo   Ajout des pilotes...
  dism /Image:W:\ /Add-Driver /Driver:"%SRC%\Pilotes" /Recurse /ScratchDir:W:\MCIE-Temp >> "%LOG%" 2>&1
)
if exist W:\MCIE-Temp rmdir /s /q W:\MCIE-Temp

if defined GUI >X:\suivi.txt echo 4
>> X:\mcie-durees.txt echo DEMARRAGE;!time!
echo   Demarrage du disque...
rem Secure Boot : cle faite avec "Demarrage pour PC tres recent" (efi\boot\bootx64.efi = efi\mcie\2023\bootx64.efi, pas celui de 2011).
rem Ce PC ne connait peut-etre plus que le certificat de 2023 : Windows recoit le meme demarrage (bcdboot /bootex, fichiers EFI_EX).
rem Avec celui de 2011, mis par defaut, il refusait de demarrer sur le disque.
rem Pas pour une ISO : elle demarre par efisys.bin, pas par efi\boot\bootx64.efi.
set "BOOTEX="
if "%FW%"=="UEFI" if not "%USBDISK%"=="CD" if exist "%SRC%\efi\mcie\2023\bootx64.efi" if exist W:\Windows\Boot\EFI_EX\ (
  for %%a in ("%SRC%\efi\boot\bootx64.efi") do for %%b in ("%SRC%\efi\mcie\2023\bootx64.efi") do if "%%~za"=="%%~zb" set "BOOTEX=/bootex"
  if exist "%SRC%\efi\mcie\2011\bootx64.efi" for %%a in ("%SRC%\efi\boot\bootx64.efi") do for %%c in ("%SRC%\efi\mcie\2011\bootx64.efi") do if "%%~za"=="%%~zc" set "BOOTEX="
)
if defined BOOTEX echo Cle demarree en Secure Boot 2023 : bcdboot /bootex >> "%LOG%"
W:\Windows\System32\bcdboot.exe W:\Windows /l fr-fr /s S: /f %FW% %BOOTEX% >> "%LOG%" 2>&1
if errorlevel 1 if defined BOOTEX (
  echo bcdboot /bootex refuse : demarrage par defaut >> "%LOG%"
  W:\Windows\System32\bcdboot.exe W:\Windows /l fr-fr /s S: /f %FW% >> "%LOG%" 2>&1
)
if errorlevel 1 call :ECHEC "Echec de bcdboot"
rem Aucun pilote de la cle pour la carte graphique de ce PC : Windows demarre quand meme dans la plus haute resolution que l'ecran
rem annonce, au lieu de 1024x768, en attendant le pilote de Windows Update (non bloquant). Seulement en UEFI : un ancien BIOS peut
rem annoncer une resolution que l'ecran n'affiche pas.
if defined VIDEO_CLE (echo Pilote graphique de la cle ajoute >> "%LOG%") else echo Pas de pilote graphique sur la cle pour ce PC >> "%LOG%"
if not defined VIDEO_CLE if "%FW%"=="UEFI" bcdedit /store S:\EFI\Microsoft\Boot\BCD /set {globalsettings} highestmode on >> "%LOG%" 2>&1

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

if defined GUI >X:\suivi.txt echo 5
>> X:\mcie-durees.txt echo LOGICIELS;!time!
echo   Copie de la configuration et des logiciels choisis...
if defined SECOND cmd /c X:\copie.cmd
call :FIN_COPIE
type X:\copie.txt >> "%LOG%" 2>nul
rem Fichier mal lu : tout est recopie, en sautant seulement ce qui reste illisible. Il manquerait alors un logiciel, dit dans le rapport
if not "%COPIE%"=="0" (
  echo Copie de la configuration incomplete, second essai >> "%LOG%"
  ping -n 4 127.0.0.1 >nul
  xcopy "%MCIE%" W:\MCIE\ /e /i /h /y /q /c /exclude:X:\exclure.txt >> "%LOG%" 2>&1
)
rem Sans ces fichiers, Windows demarrerait sans aucun reglage : mieux vaut le dire maintenant
for %%f in (config.ini apps.txt Scripts\Common.ps1 Scripts\Specialize.ps1 Scripts\PostInstall.ps1 Scripts\Verify.ps1) do if not exist "W:\MCIE\%%f" call :ECHEC "Copie de la cle incomplete (%%f)"
mkdir W:\MCIE\Logs 2>nul
set "ANS=W:\MCIE\answers.ini"
if defined GUI (
  copy /y X:\mcie-reponses.ini "%ANS%" >nul
  if not exist "%ANS%" call :ECHEC "Copie des reponses impossible"
  goto FINREPONSES
)
> "%ANS%" echo(UTILISATEUR=!USERNAME_MCIE!
>>"%ANS%" echo(NOMPC=!PC_MCIE!
if defined CLIENT >>"%ANS%" echo(CLIENT=%CLIENT%
if defined CLIENT if exist "%MCIE%\GLPI\tags.txt" >>"%ANS%" echo(ENTREPRISE=NON_VERIFIEE
if defined SECOURS >>"%ANS%" echo(ADMIN_SECOURS=%SECOURS%
>>"%ANS%" echo(OFFICE=%OFFICE%
>>"%ANS%" echo(APPS=!APPS_MCIE!
>>"%ANS%" echo(POWERSHELL=%PSFIN%
>>"%ANS%" echo(TRANSFERT=%TRANSFERT%
if defined COFF_MCIE >>"%ANS%" echo(CLE_OFFICE2021=!COFF_MCIE!
:FINREPONSES
>>"%ANS%" echo(CLE_USB_DISQUE=%USBDISK%
echo Fin %date% %time% >> "%LOG%"
rem Prochain demarrage sur Windows (disque interne) et pas sur la cle : en UEFI, Windows passe en tete
rem de l'ordre de demarrage et il est force pour le prochain demarrage (BootNext).
if "%FW%"=="UEFI" (
  bcdedit /set {fwbootmgr} displayorder {bootmgr} /addfirst >> "%LOG%" 2>&1
  bcdedit /set {fwbootmgr} bootsequence {bootmgr} >> "%LOG%" 2>&1
)
copy /y "%LOG%" W:\MCIE\Logs\winpe.log >nul
>> X:\mcie-durees.txt echo FIN;!time!
copy /y X:\mcie-durees.txt W:\MCIE\Logs\durees-cle.txt >nul
if defined GUI >X:\suivi.txt echo 9
echo.
echo   C'est pret. RETIREZ LA CLE USB : le PC redemarre des qu'elle est retiree.
echo   Sans rien faire, il redemarre tout seul dans 20 secondes.
rem Certains PC redemarrent d'abord sur la cle, malgre l'ordre donne plus haut. La retirer a ce moment coupe son demarrage : erreur 0xc000000f,
rem et il faut redemarrer encore une fois. La cle est donc retiree avant, ou laissee jusqu'a Windows ("Preparation" ne vient que du disque).
rem L'attente tourne depuis X: (en memoire) : ce fichier-ci est sur la cle et ne peut plus etre lu ensuite.
(
echo @echo off
echo for /l %%%%i in ^(1,1,20^) do ^(
echo   if not exist %SRC%\sources\boot.wim goto PARTIE
echo   ping -n 2 127.0.0.1 ^>nul
echo ^)
echo ^>X:\suivi.txt echo R
echo echo.
echo echo   Le PC redemarre. Ne retirez plus la cle avant que "Preparation" s'affiche.
echo ping -n 4 127.0.0.1 ^>nul
echo :PARTIE
echo wpeutil reboot
echo ping -n 61 127.0.0.1 ^>nul
) > X:\fin.cmd
cmd /c X:\fin.cmd & exit

rem ----------------------------------------------------------------------
rem  :ENCOURS -> Windows deja installe sur %ENCOURS%, configuration pas finie : redemarrage sur Windows
rem  (ou R pour tout reinstaller). Ne revient que si R est choisi.
:ENCOURS
cls
color 1F
echo.
echo  ==================================================================
echo     Windows est deja installe sur ce PC (lecteur %ENCOURS%)
echo     et sa configuration n'est pas terminee.
echo  ==================================================================
echo.
echo   Le PC a redemarre sur la cle USB au lieu du disque.
echo   Il va repartir sur Windows pour finir l'installation.
echo.
set "CHOIX=D"
set "CHOICEEXE="
if exist X:\Windows\System32\choice.exe set "CHOICEEXE=X:\Windows\System32\choice.exe"
if not defined CHOICEEXE if exist "%MCIE%\WinPE\outils\choice.exe" set "CHOICEEXE=%MCIE%\WinPE\outils\choice.exe"
if defined CHOICEEXE (
  "!CHOICEEXE!" /c DR /t 15 /d D /n /m "  Demarrage sur Windows dans 15 secondes. R = tout reinstaller (efface le disque) : "
  if "!errorlevel!"=="2" set "CHOIX=R"
) else (
  set /p "CHOIX=  Entree = demarrer sur Windows, R = tout reinstaller (efface le disque) : "
)
if /i "!CHOIX!"=="R" (
  color 0F
  echo %ENCOURS% en cours, reinstallation demandee >> "%LOG%"
  exit /b 0
)
echo %ENCOURS% en cours : redemarrage sur Windows >> "%LOG%"
rem UEFI : Windows force pour le prochain demarrage. Une seule tentative (fichier sur le disque, efface par
rem Specialize.ps1) : si le PC revient quand meme sur la cle, on demande de la retirer.
set "ESSAI=%ENCOURS%\MCIE\Logs\relance-disque.txt"
if "%FW%"=="UEFI" if not exist "%ESSAI%" (
  echo %date% %time% > "%ESSAI%"
  bcdedit /set {fwbootmgr} displayorder {bootmgr} /addfirst >> "%LOG%" 2>&1
  bcdedit /set {fwbootmgr} bootsequence {bootmgr} >> "%LOG%" 2>&1
  if not errorlevel 1 (
    echo.
    echo   Redemarrage sur Windows...
    ping -n 4 127.0.0.1 >nul
    wpeutil reboot
    exit
  )
)
rem BIOS, ou le PC ignore l'ordre de demarrage : on attend que la cle soit retiree, puis redemarrage.
rem L'attente tourne depuis X: (en memoire) : ce fichier-ci est sur la cle et ne peut plus etre lu ensuite.
(
echo @echo off
echo :BOUCLE
echo ping -n 3 127.0.0.1 ^>nul
echo if exist %SRC%\sources\boot.wim goto BOUCLE
echo wpeutil reboot
echo ping -n 61 127.0.0.1 ^>nul
) > X:\attente.cmd
echo.
echo   RETIREZ LA CLE USB : le PC redemarrera tout seul sur Windows.
rem Dans un cmd a part : lance directement depuis un "call :ENCOURS", Windows chercherait le repere ENCOURS dans attente.cmd,
rem ne le trouverait pas, et reviendrait aux questions. "exit" sur la meme ligne : deja lu quand la cle est retiree.
cmd /c X:\attente.cmd & exit

rem ----------------------------------------------------------------------
rem  :DISQUE numero -> ajoute le disque a LISTE s'il n'est ni la cle ni un disque USB (a LISTE_SD si c'est une carte SD ou une memoire eMMC)
:DISQUE
set "D_N=%~1"
call :VALIDE D_N "0123456789"
if errorlevel 1 exit /b 0
if "%D_N%"=="%USBDISK%" exit /b 0
(echo select disk %D_N%& echo detail disk) > X:\dp-d.txt
diskpart /s X:\dp-d.txt > X:\dp-d-out.txt
set "D_TYPE="
for /f "usebackq tokens=1-3" %%x in ("X:\dp-d-out.txt") do if /i "%%x"=="Type" set "D_TYPE=%%z"
rem Cles et disques USB : jamais proposes pour Windows
if /i "%D_TYPE%"=="USB" exit /b 0
if /i "%D_TYPE%"=="SD" ( set "LISTE_SD=%LISTE_SD% %D_N%" & exit /b 0 )
if /i "%D_TYPE%"=="MMC" ( set "LISTE_SD=%LISTE_SD% %D_N%" & exit /b 0 )
set /a NBDISK+=1
if not defined CIBLE set "CIBLE=%D_N%"
set "LISTE=%LISTE% %D_N%"
exit /b 0

rem ----------------------------------------------------------------------
rem  :PARTS_OK -> PARTS_OK defini si W: (Windows) et S: (demarrage) existent et sont bien sur le disque choisi
:PARTS_OK
set "PARTS_OK="
if not exist W:\ exit /b 0
if not exist S:\ exit /b 0
set "P_W="
set "P_S="
for %%l in (W S) do (
  (echo select volume %%l& echo detail volume) > X:\dp-v.txt
  diskpart /s X:\dp-v.txt > X:\dp-v-out.txt
  for /f "usebackq tokens=1-3" %%a in ("X:\dp-v-out.txt") do if "%%a"=="*" set "P_%%l=%%c"
)
echo Partitions : W sur le disque [%P_W%], S sur le disque [%P_S%] >> "%LOG%"
if "%P_W%"=="%CIBLE%" if "%P_S%"=="%CIBLE%" set "PARTS_OK=1"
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
rem Ferme la page de progression pour montrer le journal
if defined GUI (
  >X:\suivi.txt echo F
  ping -n 3 127.0.0.1 >nul
)
color 4F
echo.
echo   %~1. Journal :
type "%LOG%"
if defined GUI if exist X:\dism.txt type X:\dism.txt
echo.
pause
wpeutil shutdown
exit

rem  :FIN_COPIE -> attend la fin de la copie des logiciels. COPIE : son code (0 = tout est copie)
:FIN_COPIE
set "COPIE="
if exist X:\copie-finie.txt set /p "COPIE=" < X:\copie-finie.txt
if defined COPIE exit /b 0
ping -n 2 127.0.0.1 >nul
goto FIN_COPIE

rem  :IMAGE lecteur -> IMG et IMGSRC si le lecteur contient l'image Windows
:IMAGE
set "IMG="
if exist "%~1\sources\install.wim" set "IMG=/ImageFile:%~1\sources\install.wim"
if exist "%~1\sources\install.esd" set "IMG=/ImageFile:%~1\sources\install.esd"
if exist "%~1\sources\install.swm" set "IMG=/ImageFile:%~1\sources\install.swm /SWMFile:%~1\sources\install*.swm"
if defined IMG set "IMGSRC=%~1"
exit /b 0
