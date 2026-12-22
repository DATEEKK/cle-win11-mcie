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
rem 3) Pas encore visible (cle ou port USB lent a repondre) : nouvelle recherche pendant une minute, puis question.
set "TOUR=0"
:CHERCHE
set /a TOUR+=1
set "CLE="
wpeutil UpdateBootInfo >nul 2>&1
for /f "tokens=3" %%a in ('reg query HKLM\System\CurrentControlSet\Control /v PEBootRamdiskSourceDrive 2^>nul') do call :TESTE %%a
if not defined CLE for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do if not defined CLE call :TESTE %%d:
if defined CLE goto TROUVEE
if "%TOUR%"=="1" echo   Recherche de la cle MCIE...
rem Lecteurs relus par Windows, avec une lettre pour chacun
if "%TOUR%"=="4" call :RELIRE
if "%TOUR%"=="12" call :RELIRE
if %TOUR% geq 20 goto ABSENTE
ping -n 4 127.0.0.1 >nul
goto CHERCHE

:TROUVEE
call %CLE%\MCIE\WinPE\Ask.cmd %CLE%
exit /b

:ABSENTE
color 4F
echo.
echo   La cle USB MCIE n'est plus visible par le PC.
echo.
echo   Debranchez-la, rebranchez-la sur un autre port USB du PC (sans hub ni rallonge),
echo   attendez 5 secondes, puis appuyez sur Entree.
echo.
set "REP="
set /p "REP=  Entree = chercher de nouveau, W = installation Windows standard : "
color 0F
cls
if /i "%REP%"=="W" goto STANDARD
set "TOUR=0"
goto CHERCHE

:STANDARD
X:\sources\setup.exe
exit /b

:RELIRE
(echo automount enable
echo rescan) > X:\mcie-relire.txt
diskpart /s X:\mcie-relire.txt >nul 2>&1
exit /b 0

:TESTE
set "L=%~1"
set "L=%L:~0,2%"
if not exist %L%\MCIE\WinPE\Ask.cmd exit /b 0
if not exist %L%\sources\boot.wim exit /b 0
if exist %L%\sources\install.swm set "CLE=%L%"
if exist %L%\sources\install.wim set "CLE=%L%"
if exist %L%\sources\install.esd set "CLE=%L%"
exit /b 0
