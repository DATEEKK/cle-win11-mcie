<#
.SYNOPSIS
  Teste la cle MCIE dans une machine virtuelle VirtualBox, sans cle USB ni disque reel.

.DESCRIPTION
  1. Prepare le dossier CLE (Creer-Cle.ps1 -Dossier) s'il n'existe pas ou si -Reconstruire.
  2. Installe VirtualBox (winget) s'il est absent.
  3. Cree un disque virtuel cle-usb.vhd (MBR, FAT32) qui joue le role de la cle, et y copie CLE.
  4. Cree la VM MCIE-TEST (UEFI, TPM 2.0, 6 Go de RAM, disque vide de 64 Go en disque 0)
     et la demarre. Il suffit ensuite de repondre aux questions dans la fenetre de la VM.
  Le rapport final s'affiche sur le bureau de la VM.

  Le plus simple : double-cliquer sur TESTER-VM.bat a la racine du depot.
#>
param(
    [switch]$Reconstruire,   # refait le dossier CLE meme s'il existe
    [string]$VmName = 'MCIE-TEST',
    [int]$RamMo = 6144
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Lancer ce script en administrateur (ou double-cliquer sur TESTER-VM.bat).'
}
$repo  = Split-Path $PSScriptRoot -Parent
$cle   = Join-Path $repo 'CLE'
$vmDir = Join-Path $repo 'VM-TEST'
$vhd   = Join-Path $vmDir 'cle-usb.vhd'
function Step($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }

# ------------------------------------------------------------------ 1. Dossier CLE
if ($Reconstruire -or -not (Test-Path (Join-Path $cle 'sources\boot.wim'))) {
    Step 'Preparation du dossier CLE (telechargement de Windows 11 si besoin)'
    & (Join-Path $PSScriptRoot 'Creer-Cle.ps1') -Dossier $cle
} else {
    Write-Host "Dossier CLE deja present ($cle). Utiliser -Reconstruire pour le refaire."
}
foreach ($f in 'autounattend.xml', 'MCIE\WinPE\Ask.cmd', 'sources\boot.wim', 'efi\boot\bootx64.efi') {
    if (-not (Test-Path (Join-Path $cle $f))) { throw "Fichier manquant dans CLE : $f" }
}
# Windows : install.wim, ou install.swm + install2.swm une fois decoupe pour FAT32
if (-not (Test-Path (Join-Path $cle 'sources\install.*'))) { throw 'Fichier manquant dans CLE : sources\install.wim / install.swm' }

# ------------------------------------------------------------------ 2. VirtualBox
$vbm = Join-Path $env:ProgramFiles 'Oracle\VirtualBox\VBoxManage.exe'
if (-not (Test-Path $vbm)) {
    Step 'Installation de VirtualBox'
    winget install -e --id Microsoft.VCRedist.2015+.x64 --silent --accept-package-agreements --accept-source-agreements | Out-Null
    winget install -e --id Oracle.VirtualBox --silent --accept-package-agreements --accept-source-agreements
    if (-not (Test-Path $vbm)) { throw 'VirtualBox ne s''est pas installe. Installez-le depuis virtualbox.org puis relancez.' }
}
function VBox {
    $ErrorActionPreference = 'Continue'
    & $vbm @args 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage $($args -join ' ') : code $LASTEXITCODE" } }

# ------------------------------------------------------------------ 3. Ancienne VM
# (erreurs ignorees : PowerShell 5.1 transforme la sortie d'erreur des programmes en exception)
$ErrorActionPreference = 'Continue'
if ((& $vbm list vms 2>&1) -match "`"$VmName`"") {
    Step "Suppression de l'ancienne VM $VmName"
    & $vbm controlvm $VmName poweroff 2>&1 | Out-Null
    Start-Sleep 3
    & $vbm unregistervm $VmName --delete 2>&1 | Out-Null
}
& $vbm closemedium disk $vhd 2>&1 | Out-Null
$ErrorActionPreference = 'Stop'
if (Test-Path $vmDir) { Remove-Item $vmDir -Recurse -Force }
New-Item -ItemType Directory -Path $vmDir | Out-Null

# ------------------------------------------------------------------ 4. Fausse cle USB (VHD FAT32)
Step 'Creation du disque virtuel qui remplace la cle USB'
$letter = (68..90 | ForEach-Object { [char]$_ } | Where-Object { -not (Test-Path "$($_):\") } | Select-Object -Last 1)
$dp = Join-Path $env:TEMP 'mcie-vhd.txt'
@"
create vdisk file="$vhd" maximum=8192 type=expandable
select vdisk file="$vhd"
attach vdisk
convert mbr
create partition primary
active
format fs=fat32 quick label=WIN11_MCIE
assign letter=$letter
"@ | Set-Content $dp -Encoding ASCII
diskpart /s $dp | Out-Host
if (-not (Test-Path "$($letter):\")) { throw 'Le disque virtuel n''a pas pu etre prepare.' }
try {
    Step "Copie du dossier CLE sur le disque virtuel ($letter`:)"
    robocopy $cle "$($letter):\" /E /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Erreur de copie (robocopy code $LASTEXITCODE)" }
} finally {
    "select vdisk file=`"$vhd`"`r`ndetach vdisk" | Set-Content $dp -Encoding ASCII
    diskpart /s $dp | Out-Null
}

# ------------------------------------------------------------------ 5. VM
Step "Creation de la VM $VmName"
VBox createvm --name $VmName --ostype Windows11_64 --register --basefolder $vmDir
VBox modifyvm $VmName --memory $RamMo --cpus 2 --firmware efi --tpm-type 2.0 --graphicscontroller vboxsvga --vram 128 --nic1 nat --mouse usbtablet --audio-enabled off --boot1 disk --boot2 none --boot3 none --boot4 none
VBox storagectl $VmName --name SATA --add sata --controller IntelAhci --portcount 2
$target = Join-Path $vmDir 'disque-windows.vdi'
VBox createmedium disk --filename $target --size 65536 --format VDI
VBox storageattach $VmName --storagectl SATA --port 0 --device 0 --type hdd --medium $target   # disque 0 : efface par l'installation
VBox storageattach $VmName --storagectl SATA --port 1 --device 0 --type hdd --medium $vhd      # disque 1 : la "cle"

Step 'Demarrage de la VM'
VBox startvm $VmName --type gui
Write-Host @"

La VM $VmName demarre dans une nouvelle fenetre.
 - Repondez aux questions (par exemple : utilisateur Test, nom du PC MCIE-TEST, Office 3 = Aucun pour aller plus vite).
 - Si la VM affiche un shell UEFI ou "No bootable medium", tapez : FS0:\EFI\BOOT\BOOTX64.EFI puis Entree.
 - A la fin, le rapport HTML s'ouvre sur le bureau de la VM. Envoyez-en une capture.
Pour recommencer : relancez TESTER-VM.bat (l'ancienne VM est supprimee automatiquement).
"@ -ForegroundColor Green
