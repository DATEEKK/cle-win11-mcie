; Installateur du logiciel « Aide MCIE » (NSIS 3, Unicode). Construit MCIE\Aide\MCIE-Aide-Setup.exe.
; Installe pour tous les utilisateurs du PC (droits administrateur demandes). Il apparait dans « Applications installees » et se desinstalle de la.
; Sans fenetre (utilise par la cle) : MCIE-Aide-Setup.exe /S /CLIENT=PRO|CONTRAT [/MAILCONTRAT=adresse] [/MAILPRO=adresse]
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "TextFunc.nsh"
!include "nsDialogs.nsh"
!include "LogicLib.nsh"

!define NOM "Aide MCIE"
!define EDITEUR "Micro Concept Informatique"
!ifndef VERSION
  !define VERSION "1.1.0"
!endif
!define CLE_DESINST "Software\Microsoft\Windows\CurrentVersion\Uninstall\MCIE-Aide"

Name "${NOM}"
OutFile "..\MCIE\Aide\MCIE-Aide-Setup.exe"
InstallDir "$PROGRAMFILES64\MCIE Aide"
RequestExecutionLevel admin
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
!define MUI_WELCOMEFINISHPAGE_BITMAP "cote.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "cote.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "entete.bmp"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "Installation de ${NOM}"
!define MUI_WELCOMEPAGE_TEXT "Ce logiciel permet au client de demander de l'aide à ${EDITEUR} : il remplit un court formulaire et le mail se prépare tout seul dans sa messagerie.$\r$\n$\r$\nCliquez sur Suivant pour continuer."
!define MUI_FINISHPAGE_RUN "$INSTDIR\MCIE-Aide.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Lancer ${NOM}"

Var Client
Var MailContrat
Var MailPro
Var ChoixPro
Var ChoixContrat

!insertmacro MUI_PAGE_WELCOME
Page custom PageClient FinPageClient
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "French"

; Demande au logiciel de se fermer s'il est ouvert, comme un clic sur sa croix (mise a jour, desinstallation)
!macro FermerAide
  FindWindow $0 "" "${NOM}"
  ${If} $0 <> 0
    SendMessage $0 ${WM_CLOSE} 0 0 /TIMEOUT=3000
    Sleep 1200
  ${EndIf}
!macroend

; Reglage deja en place sur ce PC (mise a jour) : garde si rien d'autre n'est demande
!macro Garder VARIABLE NOMREGLAGE DEFAUT
  ${If} ${VARIABLE} == ""
    ${ConfigRead} "$INSTDIR\aide.ini" "${NOMREGLAGE}=" ${VARIABLE}
  ${EndIf}
  ${If} ${VARIABLE} == ""
    StrCpy ${VARIABLE} "${DEFAUT}"
  ${EndIf}
!macroend

Function .onInit
  SetRegView 64
  SetShellVarContext all
  ${GetParameters} $R0
  ClearErrors
  ${GetOptions} $R0 "/CLIENT=" $Client
  ClearErrors
  ${GetOptions} $R0 "/MAILCONTRAT=" $MailContrat
  ClearErrors
  ${GetOptions} $R0 "/MAILPRO=" $MailPro
  ClearErrors
  !insertmacro Garder $Client "PROFIL" "PRO"
  !insertmacro Garder $MailContrat "MAIL_CONTRAT" "contrat@mcie07.com"
  !insertmacro Garder $MailPro "MAIL_PRO" "pro@mcie07.com"
  ${If} $Client != "CONTRAT"
    StrCpy $Client "PRO"
  ${EndIf}
  ClearErrors
FunctionEnd

Function PageClient
  !insertmacro MUI_HEADER_TEXT "Type de client" "Il choisit l'adresse qui reçoit les demandes d'aide de ce PC."
  nsDialogs::Create 1018
  Pop $0
  ${NSD_CreateRadioButton} 0 20u 100% 14u "Pro ($MailPro)"
  Pop $ChoixPro
  ${NSD_CreateRadioButton} 0 40u 100% 14u "Contrat ($MailContrat)"
  Pop $ChoixContrat
  ${If} $Client == "CONTRAT"
    ${NSD_Check} $ChoixContrat
  ${Else}
    ${NSD_Check} $ChoixPro
  ${EndIf}
  nsDialogs::Show
FunctionEnd
Function FinPageClient
  ${NSD_GetState} $ChoixContrat $0
  ${If} $0 == ${BST_CHECKED}
    StrCpy $Client "CONTRAT"
  ${Else}
    StrCpy $Client "PRO"
  ${EndIf}
FunctionEnd

Section "Installation"
  !insertmacro FermerAide
  SetOutPath "$INSTDIR"
  File "..\MCIE\Aide\MCIE-Aide.exe"
  FileOpen $0 "$INSTDIR\aide.ini" w
  FileWrite $0 "PROFIL=$Client$\r$\nMAIL_CONTRAT=$MailContrat$\r$\nMAIL_PRO=$MailPro$\r$\n"
  FileClose $0
  WriteUninstaller "$INSTDIR\Desinstaller.exe"
  CreateShortcut "$DESKTOP\${NOM}.lnk" "$INSTDIR\MCIE-Aide.exe" "" "$INSTDIR\MCIE-Aide.exe" 0 SW_SHOWNORMAL "" "Demander de l'aide à MCIE"
  CreateShortcut "$SMPROGRAMS\${NOM}.lnk" "$INSTDIR\MCIE-Aide.exe" "" "$INSTDIR\MCIE-Aide.exe" 0 SW_SHOWNORMAL "" "Demander de l'aide à MCIE"

  WriteRegStr HKLM "${CLE_DESINST}" "DisplayName" "${NOM}"
  WriteRegStr HKLM "${CLE_DESINST}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${CLE_DESINST}" "Publisher" "${EDITEUR}"
  WriteRegStr HKLM "${CLE_DESINST}" "DisplayIcon" "$INSTDIR\MCIE-Aide.exe"
  WriteRegStr HKLM "${CLE_DESINST}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${CLE_DESINST}" "UninstallString" '"$INSTDIR\Desinstaller.exe"'
  WriteRegStr HKLM "${CLE_DESINST}" "QuietUninstallString" '"$INSTDIR\Desinstaller.exe" /S'
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKLM "${CLE_DESINST}" "EstimatedSize" $0
  WriteRegDWORD HKLM "${CLE_DESINST}" "NoModify" 1
  WriteRegDWORD HKLM "${CLE_DESINST}" "NoRepair" 1
SectionEnd

Function un.onInit
  SetRegView 64
  SetShellVarContext all
FunctionEnd
Section "Uninstall"
  !insertmacro FermerAide
  Delete "$DESKTOP\${NOM}.lnk"
  Delete "$SMPROGRAMS\${NOM}.lnk"
  Delete "$INSTDIR\MCIE-Aide.exe"
  Delete "$INSTDIR\aide.ini"
  Delete "$INSTDIR\Desinstaller.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKLM "${CLE_DESINST}"
SectionEnd
