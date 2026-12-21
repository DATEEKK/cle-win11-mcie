#!/bin/sh
# Construit appli/MCIE-CLE.exe (mono mcs), MCIE/Aide/MCIE-Aide.exe, puis appli/MCIE-CLE-Setup.exe (makensis), depuis la racine du depot.
set -e
cd "$(dirname "$0")/../.."
mcs -target:winexe -sdk:4.5 -optimize -out:appli/MCIE-CLE.exe -win32icon:tools/app/mcie.ico \
  -resource:MCIE/Assets/logo.png,logo.png -r:System.Windows.Forms.dll -r:System.Drawing.dll -r:System.Security.dll -r:System.Management.dll -langversion:5 tools/app/*.cs MCIE/Scripts/Verre.cs
# Outil d'aide des PC clients, copie sur la cle avec le dossier MCIE
mkdir -p MCIE/Aide
mcs -target:winexe -sdk:4.5 -optimize -out:MCIE/Aide/MCIE-Aide.exe -win32icon:tools/app/mcie.ico \
  -resource:MCIE/Assets/logo.png,logo.png -r:System.Windows.Forms.dll -r:System.Drawing.dll -langversion:5 tools/aide/*.cs tools/app/Socle.cs MCIE/Scripts/Verre.cs
VERSION=$(grep -o 'AssemblyVersion("[0-9.]*' tools/app/McieCle.cs | grep -o '[0-9]*\.[0-9]*\.[0-9]*' | head -1)
printf "%s" "$VERSION" > appli/version.txt
cd installer && makensis -V2 -DVERSION="$VERSION" MCIE-CLE.nsi
