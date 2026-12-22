; Installateur de MCIE-CLE (NSIS 3, Unicode). Construit appli\MCIE-CLE-Setup.exe.
; Installation pour l'utilisateur courant : aucun droit administrateur demande.
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "LogicLib.nsh"

!define NOM "MCIE - Clé Windows 11"
!define EDITEUR "Micro Concept Informatique"
!ifndef VERSION
  !define VERSION "2.4.0"
!endif
!define CLE_DESINST "Software\Microsoft\Windows\CurrentVersion\Uninstall\MCIE-CLE"

Name "${NOM}"
OutFile "..\appli\MCIE-CLE-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\MCIE-CLE"
InstallDirRegKey HKCU "Software\MCIE\MCIE-CLE" "Dossier"
RequestExecutionLevel user
BrandingText "${EDITEUR}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${NOM}"
VIAddVersionKey "CompanyName" "${EDITEUR}"
VIAddVersionKey "FileDescription" "Installation de ${NOM}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "${EDITEUR}"

!define MUI_ICON "..\tools\app\mcie.ico"
!define MUI_UNICON "..\tools\app\mcie.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "images\cote.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "images\cote.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "images\entete.bmp"
!define MUI_ABORTWARNING
!include "images.nsh"
!define MUI_WELCOMEPAGE_TITLE "Installation de ${NOM}"
!define MUI_WELCOMEPAGE_TEXT "Cet outil crée les clés USB d'installation Windows 11 Pro de ${EDITEUR} et vérifie qu'elles sont à jour.$\r$\n$\r$\nCliquez sur Suivant pour continuer."
!define MUI_FINISHPAGE_RUN "$INSTDIR\MCIE-CLE.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Lancer ${NOM}"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "French"

Section "Installation"
  ; ferme l'outil s'il est ouvert (mise a jour)
  nsExec::Exec 'taskkill /f /im MCIE-CLE.exe'
  Sleep 500
  SetOutPath "$INSTDIR"
  File "..\appli\MCIE-CLE.exe"
  ; icone a part, avec la version dans le nom : Windows ne peut pas reprendre une ancienne icone de son cache
  Delete "$INSTDIR\mcie-*.ico"
  File "/oname=mcie-${VERSION}.ico" "..\tools\app\mcie.ico"
  Delete "$INSTDIR\MCIE-CLE.old.exe"
  WriteUninstaller "$INSTDIR\Desinstaller.exe"

  Delete "$DESKTOP\${NOM}.lnk"
  Delete "$SMPROGRAMS\${NOM}.lnk"
  CreateShortcut "$DESKTOP\${NOM}.lnk" "$INSTDIR\MCIE-CLE.exe" "" "$INSTDIR\mcie-${VERSION}.ico" 0
  CreateShortcut "$SMPROGRAMS\${NOM}.lnk" "$INSTDIR\MCIE-CLE.exe" "" "$INSTDIR\mcie-${VERSION}.ico" 0
  ; previent l'Explorateur que les icones ont change
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'


  WriteRegStr HKCU "Software\MCIE\MCIE-CLE" "Dossier" "$INSTDIR"
  WriteRegStr HKCU "${CLE_DESINST}" "DisplayName" "${NOM}"
  WriteRegStr HKCU "${CLE_DESINST}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${CLE_DESINST}" "Publisher" "${EDITEUR}"
  WriteRegStr HKCU "${CLE_DESINST}" "DisplayIcon" "$INSTDIR\mcie-${VERSION}.ico"
  WriteRegStr HKCU "${CLE_DESINST}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${CLE_DESINST}" "UninstallString" '"$INSTDIR\Desinstaller.exe"'
  WriteRegDWORD HKCU "${CLE_DESINST}" "NoModify" 1
  WriteRegDWORD HKCU "${CLE_DESINST}" "NoRepair" 1
  ; mise a jour lancee depuis le logiciel (mode silencieux) : on le rouvre
  IfSilent 0 +2
    Exec '"$INSTDIR\MCIE-CLE.exe"'
SectionEnd

; La desinstallation retire l'outil seulement : la configuration telechargee (dossier MCIE-CLE) et ses caches restent.
Section "Uninstall"
  nsExec::Exec 'taskkill /f /im MCIE-CLE.exe'
  Sleep 500
  Delete "$DESKTOP\${NOM}.lnk"
  Delete "$SMPROGRAMS\${NOM}.lnk"
  Delete "$INSTDIR\MCIE-CLE.exe"
  Delete "$INSTDIR\MCIE-CLE.old.exe"
  Delete "$INSTDIR\Desinstaller.exe"
  Delete "$INSTDIR\mcie-*.ico"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${CLE_DESINST}"
  DeleteRegKey HKCU "Software\MCIE\MCIE-CLE"
SectionEnd
