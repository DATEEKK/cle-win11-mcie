@echo off
rem ======================================================================
rem  MCIE - Lanceur integre a boot.wim (copie dans X:\Windows\System32 par Creer-Cle.ps1,
rem  demarre par winpeshl.ini a la place de l'installeur Windows).
rem  Il cherche la cle et lance MCIE\WinPE\Ask.cmd, qui reste sur la cle : on peut donc le
rem  modifier sans reconstruire boot.wim.
rem  Pourquoi : l'installeur de Windows 11 24H2 lance les commandes de autounattend.xml sans
rem  fenetre ni clavier, les questions du debut ne peuvent donc pas s'y afficher.
rem ======================================================================
rem La cle = le lecteur qui a MCIE\WinPE\Ask.cmd ET sources\boot.wim : un PC deja installe avec la cle
rem a aussi un dossier C:\MCIE (sans Windows a installer), il ne doit pas etre pris pour la cle.
for %%d in (C D E F G H I J K L M N O P Q R S T U V Y Z) do (
  if exist %%d:\MCIE\WinPE\Ask.cmd if exist %%d:\sources\boot.wim (
    call %%d:\MCIE\WinPE\Ask.cmd %%d:
    exit /b
  )
)
echo Dossier MCIE introuvable sur la cle : lancement de l'installation Windows standard.
X:\sources\setup.exe
