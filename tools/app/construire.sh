#!/bin/sh
# Construit appli/MCIE-CLE.exe (mono mcs), MCIE/Aide/MCIE-Aide.exe et son installateur, MCIE/WinPE/MCIE-Demarrage.exe (mingw-w64), puis appli/MCIE-CLE-Setup.exe (makensis), depuis la racine du depot.
set -e
cd "$(dirname "$0")/../.."
mcs -target:winexe -sdk:4.5 -optimize -out:appli/MCIE-CLE.exe -win32icon:tools/app/mcie.ico \
  -resource:MCIE/Assets/logo.png,logo.png -resource:HISTORIQUE.md,HISTORIQUE.md -r:System.Windows.Forms.dll -r:System.Drawing.dll -r:System.Security.dll -r:System.Management.dll -langversion:5 tools/app/*.cs MCIE/Scripts/Verre.cs
# Outil d'aide des PC clients, copie sur la cle avec le dossier MCIE
mkdir -p MCIE/Aide
mcs -target:winexe -sdk:4.5 -optimize -out:MCIE/Aide/MCIE-Aide.exe -win32icon:tools/aide/aide.ico \
  -resource:MCIE/Assets/logo.png,logo.png -resource:MCIE/Assets/devanture.jpg,devanture.jpg -resource:tools/aide/barre.ico,barre.ico -r:System.Windows.Forms.dll -r:System.Drawing.dll -langversion:5 tools/aide/*.cs tools/app/Socle.cs MCIE/Scripts/Verre.cs
# Mise a niveau de Windows 10 vers 11, copiee par CREER-CLE a la racine de la cle. Pas de mot comme « setup » ou « update » dans le nom : Windows demanderait les droits d'office
mcs -target:winexe -sdk:4.5 -optimize -out:appli/MISE-A-NIVEAU-WIN11.exe -win32icon:tools/app/mcie.ico \
  -resource:MCIE/Assets/logo.png,logo.png -r:System.Windows.Forms.dll -r:System.Drawing.dll -r:System.Management.dll -r:System.Xml.dll -r:System.Security.dll -langversion:5 tools/miseaniveau/*.cs tools/app/Socle.cs MCIE/Scripts/Verre.cs
# Transfert de donnees d'un ancien disque : lance a la fin de l'installation si la case est cochee (PostInstall.ps1), et portable a la racine de la cle
mkdir -p MCIE/Transfert
mcs -target:winexe -sdk:4.5 -optimize -out:MCIE/Transfert/MCIE-Transfert.exe -win32icon:tools/transfert/transfert.ico \
  -resource:MCIE/Assets/logo.png,logo.png -r:System.Windows.Forms.dll -r:System.Drawing.dll -r:System.Management.dll -r:System.Web.Extensions.dll -langversion:5 tools/transfert/*.cs tools/app/Socle.cs MCIE/Scripts/Verre.cs
# Installateur de l'outil d'aide : utilise par la cle, et a donner aux clients deja installes
VAIDE=$(grep -o 'AssemblyVersion("[0-9.]*' tools/aide/Programme.cs | grep -o '[0-9]*\.[0-9]*\.[0-9]*' | head -1)
(cd installer && makensis -V2 -DVERSION="$VAIDE" MCIE-Aide.nsi)
# Ecran des questions et progression au demarrage sur la cle : C, sans dependance (WinPE n'a pas .NET)
if command -v x86_64-w64-mingw32-gcc >/dev/null; then
  RES=$(mktemp) && (cd tools/winpe && x86_64-w64-mingw32-windres demarrage.rc -O coff -o "$RES")
  x86_64-w64-mingw32-gcc -std=gnu99 -O2 -Wall -municode -mwindows -static -s -Wl,--no-insert-timestamp -o MCIE/WinPE/MCIE-Demarrage.exe tools/winpe/questions.c -x none "$RES" -lgdi32 -luser32
  rm -f "$RES"
else echo "mingw-w64 absent : MCIE/WinPE/MCIE-Demarrage.exe non recompile."; fi
VERSION=$(grep -o 'AssemblyVersion("[0-9.]*' tools/app/McieCle.cs | grep -o '[0-9]*\.[0-9]*\.[0-9]*' | head -1)
printf "%s" "$VERSION" > appli/version.txt
cd installer && makensis -V2 -DVERSION="$VERSION" MCIE-CLE.nsi
