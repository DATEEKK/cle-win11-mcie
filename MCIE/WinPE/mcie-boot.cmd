@echo off
rem ======================================================================
rem  MCIE - Lanceur integre a boot.wim (copie dans X:\Windows\System32 par Creer-Cle.ps1,
rem  demarre par winpeshl.ini a la place de l'installeur Windows).
rem  Il cherche la cle et lance MCIE\WinPE\Ask.cmd, qui reste sur la cle : on peut donc le
rem  modifier sans reconstruire boot.wim.
rem  Pourquoi : l'installeur de Windows 11 24H2 lance les commandes de autounattend.xml sans
rem  fenetre ni clavier, les questions du debut ne peuvent donc pas s'y afficher.
rem ======================================================================
rem 1) Le lecteur depuis lequel le PC a demarre (donne par WinPE) : c'est forcement la cle.
rem 2) Sinon, le lecteur qui a Ask.cmd, boot.wim ET l'image Windows (install.*) : un PC deja
rem    installe avec une ancienne cle a un C:\MCIE (parfois plus) qui ne doit jamais etre pris pour la cle.
set "CLE="
wpeutil UpdateBootInfo >nul 2>&1
for /f "tokens=3" %%a in ('reg query HKLM\System\CurrentControlSet\Control /v PEBootRamdiskSourceDrive 2^>nul') do call :TESTE %%a
if not defined CLE for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do if not defined CLE call :TESTE %%d:
if defined CLE (
  call %CLE%\MCIE\WinPE\Ask.cmd %CLE%
  exit /b
)
echo Dossier MCIE introuvable sur la cle : lancement de l'installation Windows standard.
X:\sources\setup.exe
exit /b

:TESTE
set "L=%~1"
set "L=%L:~0,2%"
if not exist %L%\MCIE\WinPE\Ask.cmd exit /b 0
if not exist %L%\sources\boot.wim exit /b 0
if exist %L%\sources\install.swm set "CLE=%L%"
if exist %L%\sources\install.wim set "CLE=%L%"
if exist %L%\sources\install.esd set "CLE=%L%"
exit /b 0
