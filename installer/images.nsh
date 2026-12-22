; Installateur net sur les ecrans regles a 125 % et plus : les textes suivent l'echelle de Windows,
; et les images sont prises a la bonne taille (dessinees par tools\app\images-installateur.py).
ManifestDPIAware true
Var Echelle
!define MUI_CUSTOMFUNCTION_GUIINIT ImagesNettes
; Fin du nom des images de cote et du haut : celles de l'Aide MCIE ont leur propre logo
!ifndef IMAGES
  !define IMAGES ""
!endif

!macro ImageNette NOM CIBLE
  ${If} $Echelle > 168
    File "/oname=$PLUGINSDIR\${CIBLE}.bmp" "images\${NOM}-200.bmp"
  ${ElseIf} $Echelle > 132
    File "/oname=$PLUGINSDIR\${CIBLE}.bmp" "images\${NOM}-150.bmp"
  ${ElseIf} $Echelle > 108
    File "/oname=$PLUGINSDIR\${CIBLE}.bmp" "images\${NOM}-125.bmp"
  ${Else}
    File "/oname=$PLUGINSDIR\${CIBLE}.bmp" "images\${NOM}.bmp"
  ${EndIf}
!macroend

; Appelee une fois la fenetre creee, avant la premiere page
Function ImagesNettes
  InitPluginsDir
  StrCpy $Echelle 96
  System::Call 'user32::GetDC(p 0) p .r0'
  System::Call 'gdi32::GetDeviceCaps(p r0, i 88) i .r1'
  System::Call 'user32::ReleaseDC(p 0, p r0)'
  ${If} $1 > 96
    StrCpy $Echelle $1
    !insertmacro ImageNette "cote${IMAGES}" "modern-wizard"
    !insertmacro ImageNette "entete${IMAGES}" "modern-header"
    SetBrandingImage /IMGID=1046 /RESIZETOFIT "$PLUGINSDIR\modern-header.bmp"
  ${EndIf}
FunctionEnd
