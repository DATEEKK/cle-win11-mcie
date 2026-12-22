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
  !define VERSION "1.7.0"
!endif
!define TACHE "MCIE\Mise a jour Aide MCIE"
; Icone a cote de l'heure, lancee a chaque ouverture de session (tools\aide\Barre.cs)
!define CLE_RUN "Software\Microsoft\Windows\CurrentVersion\Run"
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

!define IMAGES "-aide"
!define MUI_ICON "..\tools\aide\aide.ico"
!define MUI_UNICON "..\tools\aide\aide.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "images\cote${IMAGES}.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "images\cote${IMAGES}.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "images\entete${IMAGES}.bmp"
!define MUI_ABORTWARNING
!include "images.nsh"
!define MUI_WELCOMEPAGE_TITLE "Installation de ${NOM}"
!define MUI_WELCOMEPAGE_TEXT "Ce logiciel aide le client en cas de panne : un guide rapide en images, et un support ticket dont le mail se prépare tout seul dans sa messagerie.$\r$\n$\r$\nCliquez sur Suivant pour continuer."
; Par l'Explorateur : le logiciel s'ouvre avec les droits normaux de l'utilisateur, pas ceux de l'installateur
!define MUI_FINISHPAGE_RUN "$WINDIR\explorer.exe"
!define MUI_FINISHPAGE_RUN_PARAMETERS "$\"$INSTDIR\MCIE-Aide.exe$\""
!define MUI_FINISHPAGE_RUN_TEXT "Lancer ${NOM}"

Var Client
Var MailContrat
Var MailPro
Var ChoixPro
Var ChoixContrat
Var CasePro
Var CaseContrat
Var ImagePro
Var ImageContrat
Var TexteClient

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
  FindWindow $0 "" "${NOM} - icone"
  ${If} $0 <> 0
    SendMessage $0 ${WM_CLOSE} 0 0 /TIMEOUT=3000
    Sleep 800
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

; Deux grandes cases : cliquer sur l'une choisit son bouton rond, et Windows decoche l'autre. Jamais les deux.
Function PageClient
  !insertmacro MUI_HEADER_TEXT "Pro ou Contrat ?" "Un seul choix possible. Il règle l'adresse qui reçoit les demandes d'aide de ce PC."
  InitPluginsDir
  !insertmacro ImageNette "choix-pro-1" "pro-1"
  !insertmacro ImageNette "choix-pro-0" "pro-0"
  !insertmacro ImageNette "choix-contrat-1" "contrat-1"
  !insertmacro ImageNette "choix-contrat-0" "contrat-0"
  nsDialogs::Create 1018
  Pop $0
  ${NSD_CreateBitmap} 0 2u 48% 84u ""
  Pop $CasePro
  ${NSD_OnClick} $CasePro ClicPro
  ${NSD_CreateBitmap} 52% 2u 48% 84u ""
  Pop $CaseContrat
  ${NSD_OnClick} $CaseContrat ClicContrat
  ${NSD_CreateRadioButton} 2u 92u 46% 14u "Pro"
  Pop $ChoixPro
  ${NSD_OnClick} $ChoixPro Montrer
  ${NSD_CreateRadioButton} 53% 92u 46% 14u "Contrat"
  Pop $ChoixContrat
  ${NSD_OnClick} $ChoixContrat Montrer
  ${NSD_CreateLabel} 2u 118u 98% 14u ""
  Pop $TexteClient
  CreateFont $1 "Segoe UI" 11 600
  SendMessage $ChoixPro ${WM_SETFONT} $1 0
  SendMessage $ChoixContrat ${WM_SETFONT} $1 0
  CreateFont $1 "Segoe UI" 10 400
  SendMessage $TexteClient ${WM_SETFONT} $1 0
  StrCpy $ImagePro ""
  StrCpy $ImageContrat ""
  ${If} $Client == "CONTRAT"
    ${NSD_Check} $ChoixContrat
  ${Else}
    ${NSD_Check} $ChoixPro
  ${EndIf}
  Call Afficher
  nsDialogs::Show
  ${NSD_FreeImage} $ImagePro
  ${NSD_FreeImage} $ImageContrat
FunctionEnd
Function ClicPro
  Pop $0
  ${NSD_Uncheck} $ChoixContrat
  ${NSD_Check} $ChoixPro
  Call Afficher
FunctionEnd
Function ClicContrat
  Pop $0
  ${NSD_Uncheck} $ChoixPro
  ${NSD_Check} $ChoixContrat
  Call Afficher
FunctionEnd
Function Montrer
  Pop $0
  Call Afficher
FunctionEnd
; Lit le bouton choisi, colore la case correspondante et affiche l'adresse
Function Afficher
  ${NSD_GetState} $ChoixContrat $0
  ${If} $0 == ${BST_CHECKED}
    StrCpy $Client "CONTRAT"
    StrCpy $1 "0"
    StrCpy $2 "1"
    ${NSD_SetText} $TexteClient "Les demandes d'aide partiront à : $MailContrat"
  ${Else}
    StrCpy $Client "PRO"
    StrCpy $1 "1"
    StrCpy $2 "0"
    ${NSD_SetText} $TexteClient "Les demandes d'aide partiront à : $MailPro"
  ${EndIf}
  ${If} $ImagePro != ""
    ${NSD_FreeImage} $ImagePro
    ${NSD_FreeImage} $ImageContrat
  ${EndIf}
  ${NSD_SetStretchedImage} $CasePro "$PLUGINSDIR\pro-$1.bmp" $ImagePro
  ${NSD_SetStretchedImage} $CaseContrat "$PLUGINSDIR\contrat-$2.bmp" $ImageContrat
FunctionEnd
Function FinPageClient
  Call Afficher
FunctionEnd

Section "Installation"
  ; Mise a jour automatique (/S) : le client garde sa fenetre ouverte, la nouvelle version servira a la prochaine ouverture
  ${IfNot} ${Silent}
    !insertmacro FermerAide
  ${EndIf}
  SetOutPath "$INSTDIR"
  Delete "$INSTDIR\ancien-*.exe"
  ; Windows refuse d'ecraser un programme ouvert, mais accepte de le renommer. L'ancien est efface au passage suivant.
  StrCpy $1 ""
  ClearErrors
  ${If} ${FileExists} "$INSTDIR\MCIE-Aide.exe"
    System::Call 'kernel32::GetTickCount()i.r1'
    StrCpy $1 "$INSTDIR\ancien-$1.exe"
    Rename "$INSTDIR\MCIE-Aide.exe" $1
    ClearErrors
  ${EndIf}
  SetOverwrite try
  File "..\MCIE\Aide\MCIE-Aide.exe"
  SetOverwrite on
  ${If} ${Errors}
    Delete "$INSTDIR\MCIE-Aide.exe"
    ${If} $1 != ""
      Rename $1 "$INSTDIR\MCIE-Aide.exe"
    ${EndIf}
    SetErrorLevel 3
    Abort "Impossible de remplacer MCIE-Aide.exe."
  ${EndIf}
  ${If} $1 != ""
    Delete $1
  ${EndIf}
  ClearErrors
  FileOpen $0 "$INSTDIR\aide.ini" w
  FileWrite $0 "PROFIL=$Client$\r$\nMAIL_CONTRAT=$MailContrat$\r$\nMAIL_PRO=$MailPro$\r$\n"
  FileClose $0
  WriteUninstaller "$INSTDIR\Desinstaller.exe"
  CreateShortcut "$DESKTOP\${NOM}.lnk" "$INSTDIR\MCIE-Aide.exe" "" "$INSTDIR\MCIE-Aide.exe" 0 SW_SHOWNORMAL "" "Demander de l'aide à MCIE"
  CreateShortcut "$SMPROGRAMS\${NOM}.lnk" "$INSTDIR\MCIE-Aide.exe" "" "$INSTDIR\MCIE-Aide.exe" 0 SW_SHOWNORMAL "" "Demander de l'aide à MCIE"
  ; previent l'Explorateur que l'icone a change (mise a jour sans fenetre : Barre.cs le refait dans la session du client)
  ${RefreshShellIcons}

  WriteRegStr HKLM "${CLE_RUN}" "${NOM}" '"$INSTDIR\MCIE-Aide.exe" /barre'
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

  ; Tache planifiee de mise a jour automatique (tools\aide\MiseAJour.cs)
  InitPluginsDir
  File "/oname=$PLUGINSDIR\tache.xml" "maj-tache.xml"
  nsExec::ExecToLog '"$SYSDIR\schtasks.exe" /Create /F /TN "${TACHE}" /XML "$PLUGINSDIR\tache.xml"'
  Pop $0
SectionEnd

Function un.onInit
  SetRegView 64
  SetShellVarContext all
FunctionEnd
Section "Uninstall"
  nsExec::ExecToLog '"$SYSDIR\schtasks.exe" /Delete /F /TN "${TACHE}"'
  Pop $0
  DeleteRegValue HKLM "${CLE_RUN}" "${NOM}"
  !insertmacro FermerAide
  Delete "$DESKTOP\${NOM}.lnk"
  Delete "$SMPROGRAMS\${NOM}.lnk"
  Delete /REBOOTOK "$INSTDIR\MCIE-Aide.exe"
  Delete "$INSTDIR\ancien-*.exe"
  Delete "$INSTDIR\maj.log"
  RMDir /r "$INSTDIR\maj"
  Delete "$INSTDIR\aide.ini"
  Delete "$INSTDIR\Desinstaller.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKLM "${CLE_DESINST}"
  DeleteRegKey HKCU "Software\MCIE\Aide"
SectionEnd
