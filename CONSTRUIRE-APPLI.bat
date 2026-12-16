@echo off
rem Recompile MCIE-CLE.exe a partir de tools\app\McieCle.cs avec le compilateur C# fourni avec Windows.
rem (Normalement inutile : MCIE-CLE.exe est deja dans le depot GitHub.)
cd /d "%~dp0"
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
"%CSC%" /nologo /target:winexe /optimize+ /out:MCIE-CLE.exe /win32icon:tools\app\mcie.ico /resource:tools\app\logo.png,logo.png /r:System.Windows.Forms.dll /r:System.Drawing.dll tools\app\McieCle.cs
if errorlevel 1 ( echo Echec de la compilation. ) else ( echo MCIE-CLE.exe recompile. )
pause
