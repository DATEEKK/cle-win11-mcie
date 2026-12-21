@echo off
rem Recompile appli\MCIE-CLE.exe avec le compilateur C# fourni avec Windows,
rem puis appli\MCIE-CLE-Setup.exe si NSIS (https://nsis.sourceforge.io) est installe.
rem (Normalement inutile : les deux fichiers sont deja dans le depot GitHub.)
cd /d "%~dp0..\.."
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
"%CSC%" /nologo /target:winexe /optimize+ /out:appli\MCIE-CLE.exe /win32icon:tools\app\mcie.ico /resource:MCIE\Assets\logo.png,logo.png /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Security.dll /r:System.Management.dll tools\app\*.cs MCIE\Scripts\Verre.cs
if errorlevel 1 ( echo Echec de la compilation. & pause & exit /b 1 )
echo appli\MCIE-CLE.exe recompile.
set "NSIS=%ProgramFiles(x86)%\NSIS\makensis.exe"
if exist "%NSIS%" ( "%NSIS%" /V2 installer\MCIE-CLE.nsi && echo appli\MCIE-CLE-Setup.exe recree. ) else ( echo NSIS absent : installateur non recree. )
pause
