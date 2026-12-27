@echo off
rem Recompile appli\MCIE-CLE.exe et MCIE\Aide\MCIE-Aide.exe avec le compilateur C# fourni avec Windows,
rem puis appli\MCIE-CLE-Setup.exe si NSIS (https://nsis.sourceforge.io) est installe.
rem MCIE\WinPE\MCIE-Demarrage.exe (ecran du demarrage sur la cle, en C) se recompile avec tools/app/construire.sh.
rem (Normalement inutile : ces fichiers sont deja dans le depot GitHub.)
cd /d "%~dp0..\.."
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
"%CSC%" /nologo /target:winexe /optimize+ /out:appli\MCIE-CLE.exe /win32icon:tools\app\mcie.ico /resource:MCIE\Assets\logo.png,logo.png /resource:HISTORIQUE.md,HISTORIQUE.md /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Security.dll /r:System.Management.dll tools\app\*.cs MCIE\Scripts\Verre.cs
if errorlevel 1 ( echo Echec de la compilation. & pause & exit /b 1 )
echo appli\MCIE-CLE.exe recompile.
rem Outil d'aide des PC clients, copie sur la cle avec le dossier MCIE
if not exist MCIE\Aide mkdir MCIE\Aide
"%CSC%" /nologo /target:winexe /optimize+ /out:MCIE\Aide\MCIE-Aide.exe /win32icon:tools\aide\aide.ico /resource:MCIE\Assets\logo.png,logo.png /resource:MCIE\Assets\devanture.jpg,devanture.jpg /resource:tools\aide\barre.ico,barre.ico /r:System.Windows.Forms.dll /r:System.Drawing.dll tools\aide\*.cs tools\app\Socle.cs MCIE\Scripts\Verre.cs
if errorlevel 1 ( echo Echec de la compilation de l'outil d'aide. & pause & exit /b 1 )
echo MCIE\Aide\MCIE-Aide.exe recompile.
rem Mise a niveau de Windows 10 vers 11, copiee par CREER-CLE a la racine de la cle
"%CSC%" /nologo /target:winexe /optimize+ /out:appli\MISE-A-NIVEAU-WIN11.exe /win32icon:tools\app\mcie.ico /resource:MCIE\Assets\logo.png,logo.png /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Management.dll /r:System.Xml.dll /r:System.Security.dll tools\miseaniveau\*.cs tools\app\Socle.cs MCIE\Scripts\Verre.cs
if errorlevel 1 ( echo Echec de la compilation de la mise a niveau. & pause & exit /b 1 )
echo appli\MISE-A-NIVEAU-WIN11.exe recompile.
rem Transfert de donnees d'un ancien disque : lance a la fin de l'installation si la case est cochee, et portable a la racine de la cle
if not exist MCIE\Transfert mkdir MCIE\Transfert
"%CSC%" /nologo /target:winexe /optimize+ /out:MCIE\Transfert\MCIE-Transfert.exe /win32icon:tools\transfert\transfert.ico /resource:MCIE\Assets\logo.png,logo.png /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Management.dll /r:System.Web.Extensions.dll tools\transfert\*.cs tools\app\Socle.cs MCIE\Scripts\Verre.cs
if errorlevel 1 ( echo Echec de la compilation du transfert de donnees. & pause & exit /b 1 )
echo MCIE\Transfert\MCIE-Transfert.exe recompile.
set "NSIS=%ProgramFiles(x86)%\NSIS\makensis.exe"
if exist "%NSIS%" ( "%NSIS%" /V2 installer\MCIE-Aide.nsi && "%NSIS%" /V2 installer\MCIE-CLE.nsi && echo appli\MCIE-CLE-Setup.exe et MCIE\Aide\MCIE-Aide-Setup.exe recrees. ) else ( echo NSIS absent : installateurs non recrees. )
pause
