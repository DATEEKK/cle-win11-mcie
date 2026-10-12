<#
.SYNOPSIS
  Cree la cle USB d'installation Windows 11 Pro MCIE, comme l'outil de creation de media de Microsoft.

.DESCRIPTION
  1. Telecharge la derniere version de Windows 11 directement chez Microsoft (le meme catalogue que
     l'outil de creation de media), verifie l'empreinte du fichier et le garde en cache.
  2. Construit les fichiers d'installation en ne gardant que l'edition Pro.
  3. Ajoute autounattend.xml et le dossier MCIE.
  4. Efface et formate la cle USB choisie, puis copie tout dessus.
  Option -Iso : fabrique aussi une ISO (necessite oscdimg.exe du Windows ADK ou dans tools\).

  Le plus simple : double-cliquer sur CREER-CLE.bat a la racine du depot.

.EXAMPLE
  .\tools\Creer-Cle.ps1                         # telecharge Windows 11 et cree la cle
  .\tools\Creer-Cle.ps1 -SourceIso D:\Win11.iso  # utilise une ISO deja telechargee
  .\tools\Creer-Cle.ps1 -Iso                     # cree aussi out\Win11-Pro-MCIE-AAAA-MM.iso
#>
param(
    [string]$Langue = 'fr-fr',
    [string]$SourceIso,
    [int]$DiskNumber = -1,
    [switch]$Iso,
    [switch]$PasDeCle,                                             # seulement l'ISO, sans ecrire de cle
    [string]$Dossier,                                              # prepare un dossier pret a copier sur une cle, sans toucher aux cles
    [string]$CatalogUrl = 'https://go.microsoft.com/fwlink/?LinkId=2156292'   # catalogue Windows 11 de l'outil Microsoft
)
$ErrorActionPreference = 'Stop'
if ($Dossier) { $PasDeCle = $true }
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest est tres lent avec la barre de progression

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Lancer ce script en administrateur (ou double-cliquer sur CREER-CLE.bat).'
}

$repo  = Split-Path $PSScriptRoot -Parent
$cache = Join-Path $repo 'cache'
# Dossiers de travail hors de %TEMP% : le nettoyage automatique de Windows (Assistant stockage)
# y efface les fichiers "anciens", or les fichiers de Windows gardent leur date d'origine.
$travail = Join-Path $repo 'travail'
$media = Join-Path $travail 'media'
New-Item -ItemType Directory -Force -Path $cache | Out-Null
function Step($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }

# ------------------------------------------------------------------ 1. Choix de la cle USB
$usb = $null
if (-not $PasDeCle) {
    Step 'Choix de la cle USB'
    $disks = @(Get-Disk | Where-Object BusType -eq 'USB')
    if (-not $disks) { throw 'Aucune cle USB detectee. Branchez une cle de 8 Go minimum.' }
    $disks | Format-Table Number, FriendlyName, @{ n = 'Taille (Go)'; e = { [math]::Round($_.Size / 1GB, 1) } } -AutoSize | Out-Host
    if ($DiskNumber -lt 0) {
        $DiskNumber = if ($disks.Count -eq 1) { $disks[0].Number } else { [int](Read-Host 'Numero de la cle a utiliser') }
    }
    $usb = $disks | Where-Object Number -eq $DiskNumber
    if (-not $usb) { throw "Le disque $DiskNumber n'est pas une cle USB." }
    if ($usb.Size -lt 7GB) { throw 'La cle doit faire au moins 8 Go.' }
    Write-Host "La cle '$($usb.FriendlyName)' ($([math]::Round($usb.Size / 1GB, 1)) Go) va etre ENTIEREMENT effacee." -ForegroundColor Yellow
    if ((Read-Host 'Taper OUI pour continuer') -ne 'OUI') { throw 'Annule.' }
}

# ------------------------------------------------------------------ 2. Recuperation de Windows 11
if (Test-Path $media) { Remove-Item $media -Recurse -Force }
New-Item -ItemType Directory -Path $media | Out-Null

function Get-ProIndex([string]$Image) {
    foreach ($i in Get-WindowsImage -ImagePath $Image) {
        $d = Get-WindowsImage -ImagePath $Image -Index $i.ImageIndex
        if ($d.EditionId -eq 'Professional') { return $d }
    }
    throw "Edition Pro introuvable dans $Image"
}

if ($SourceIso) {
    Step "Copie de l'ISO $SourceIso"
    $isoPath = (Resolve-Path $SourceIso).Path
    $img = Mount-DiskImage -ImagePath $isoPath -PassThru
    try {
        $drive = ($img | Get-Volume).DriveLetter + ':\'
        robocopy $drive $media /E /XF install.wim install.esd /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
        $src = @("${drive}sources\install.wim", "${drive}sources\install.esd") | Where-Object { Test-Path $_ } | Select-Object -First 1
        $pro = Get-ProIndex $src
        Write-Host "Edition : $($pro.ImageName) - version $($pro.Version)"
        Export-WindowsImage -SourceImagePath $src -SourceIndex $pro.ImageIndex -DestinationImagePath "$media\sources\install.wim" -CompressionType max | Out-Null
    } finally { Dismount-DiskImage -ImagePath $isoPath | Out-Null }
    $sourceTxt = Split-Path $isoPath -Leaf
} else {
    Step 'Recherche de la derniere version de Windows 11 chez Microsoft'
    $cab = Join-Path $cache 'products.cab'
    Invoke-WebRequest $CatalogUrl -OutFile $cab -UseBasicParsing
    & expand.exe $cab (Join-Path $cache 'products.xml') | Out-Null   # expand refuse un dossier cible contenant le .cab
    [xml]$catalog = Get-Content (Join-Path $cache 'products.xml') -Raw
    $file = $catalog.SelectNodes('//File') | Where-Object {
        $_.LanguageCode -eq $Langue -and $_.Architecture -eq 'x64' -and $_.FileName -match 'CLIENTCONSUMER'
    } | Select-Object -First 1
    if (-not $file) { throw "Aucun fichier Windows 11 x64 '$Langue' dans le catalogue Microsoft." }
    Write-Host "Version trouvee : $($file.FileName) ($([math]::Round([int64]$file.Size / 1GB, 2)) Go)"

    $esd = Join-Path $cache $file.FileName
    $expected = "$($file.Sha1)".ToUpper()
    $valid = (Test-Path $esd) -and ((Get-FileHash $esd -Algorithm SHA1).Hash -eq $expected)
    if ($valid) { Write-Host 'Deja telechargee (cache), empreinte verifiee.' -ForegroundColor Green }
    else {
        Get-ChildItem $cache -Filter *.esd | Remove-Item -Force   # anciennes versions
        Step 'Telechargement de Windows 11 (plusieurs Go, patience)'
        Start-BitsTransfer -Source $file.FilePath -Destination $esd -DisplayName 'Windows 11 MCIE' -Priority Foreground
        Step "Verification de l'empreinte du fichier"
        if ((Get-FileHash $esd -Algorithm SHA1).Hash -ne $expected) { Remove-Item $esd -Force; throw 'Fichier corrompu (empreinte SHA1 incorrecte), relancer le script.' }
        Write-Host 'Empreinte correcte.' -ForegroundColor Green
    }

    # Le fichier ESD contient : 1 = fichiers du support, 2 = WinPE, 3 = Setup, puis les editions
    Step "Construction des fichiers d'installation"
    Expand-WindowsImage -ImagePath $esd -Index 1 -ApplyPath $media | Out-Null
    Export-WindowsImage -SourceImagePath $esd -SourceIndex 2 -DestinationImagePath "$media\sources\boot.wim" -CompressionType max | Out-Null
    Export-WindowsImage -SourceImagePath $esd -SourceIndex 3 -DestinationImagePath "$media\sources\boot.wim" -CompressionType max -Setbootable | Out-Null
    $pro = Get-ProIndex $esd
    Write-Host "Edition : $($pro.ImageName) - version $($pro.Version)"
    Export-WindowsImage -SourceImagePath $esd -SourceIndex $pro.ImageIndex -DestinationImagePath "$media\sources\install.wim" -CompressionType max | Out-Null
    $sourceTxt = $file.FileName
}

# ------------------------------------------------------------------ 3. Configuration MCIE
# L'installeur 24H2 lance les commandes de autounattend.xml sans fenetre : on remplace son demarrage
# (index 2 de boot.wim) par mcie-boot.cmd, qui lance MCIE\WinPE\Ask.cmd depuis la cle.
Step 'Demarrage MCIE dans boot.wim'
# Un montage reste parfois enregistre apres un script interrompu : on le libere, puis on monte
# dans un dossier neuf pour ne jamais dependre d'un ancien montage.
Get-WindowsImage -Mounted -ErrorAction SilentlyContinue | Where-Object { $_.Path -match '\\mcie-mount|\\travail\\montage' } |
    ForEach-Object { Dismount-WindowsImage -Path $_.Path -Discard -ErrorAction SilentlyContinue | Out-Null }
Clear-WindowsCorruptMountPoint -ErrorAction SilentlyContinue | Out-Null
Get-ChildItem $env:TEMP, $travail -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^(mcie-mount|montage)' |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
$mount = Join-Path $travail ('montage-{0:yyyyMMddHHmmss}' -f (Get-Date))
New-Item -ItemType Directory -Path $mount | Out-Null
Set-ItemProperty "$media\sources\boot.wim" -Name IsReadOnly -Value $false
Mount-WindowsImage -ImagePath "$media\sources\boot.wim" -Index 2 -Path $mount | Out-Null
try {
    Copy-Item (Join-Path $repo 'MCIE\WinPE\winpeshl.ini'), (Join-Path $repo 'MCIE\WinPE\mcie-boot.cmd') "$mount\Windows\System32" -Force
    Dismount-WindowsImage -Path $mount -Save | Out-Null
} catch { Dismount-WindowsImage -Path $mount -Discard | Out-Null; throw }
Remove-Item $mount -Recurse -Force -ErrorAction SilentlyContinue

foreach ($f in 'efi\boot\bootx64.efi', 'bootmgr', 'sources\boot.wim', 'sources\install.wim') {
    if (-not (Test-Path (Join-Path $media $f))) { throw "Fichier manquant dans les fichiers d'installation : $f" }
}

Step 'Ajout de la configuration MCIE'
Copy-Item (Join-Path $repo 'autounattend.xml') $media -Force
robocopy (Join-Path $repo 'MCIE') (Join-Path $media 'MCIE') /E /XD Logs /XF answers.ini setup.exe /NFL /NDL /NJH /NJS | Out-Null
$commit = try { $ErrorActionPreference = 'Continue'; (git -C $repo rev-parse --short HEAD 2>&1) -join '' } catch { 'inconnu' } finally { $ErrorActionPreference = 'Stop' }
"Cle creee le $(Get-Date -Format 'dd/MM/yyyy HH:mm') - Windows : $sourceTxt - config : commit $commit" |
    Set-Content (Join-Path $media 'MCIE\version.txt') -Encoding UTF8

# ------------------------------------------------------------------ 4. ISO (optionnel)
if ($Iso -or ($PasDeCle -and -not $Dossier)) {
    Step "Fabrication de l'ISO"
    $oscdimg = @((Join-Path $PSScriptRoot 'oscdimg.exe'),
        "${env:ProgramFiles(x86)}\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $oscdimg) { Write-Warning 'oscdimg.exe introuvable (Windows ADK) : ISO non creee.' }
    else {
        $out = Join-Path $repo ('out\Win11-Pro-MCIE-{0:yyyy-MM}.iso' -f (Get-Date))
        New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
        & $oscdimg -m -o -u2 -udfver102 -lWIN11_MCIE "-bootdata:2#p0,e,b$media\boot\etfsboot.com#pEF,e,b$media\efi\microsoft\boot\efisys.bin" $media $out
        if ($LASTEXITCODE -eq 0) { Write-Host "ISO : $out" -ForegroundColor Green } else { Write-Warning "oscdimg a echoue (code $LASTEXITCODE)" }
    }
}

# ------------------------------------------------------------------ 5. Ecriture sur la cle ou dans un dossier
if ($usb -or $Dossier) {
    # FAT32 obligatoire pour demarrer en UEFI sur tous les PC : fichiers de 4 Go max, d'ou le decoupage
    $wim = "$media\sources\install.wim"
    if ((Get-Item $wim).Length -ge 4GB - 1MB) {
        Step 'Decoupage de install.wim (limite FAT32 de 4 Go)'
        Split-WindowsImage -ImagePath $wim -SplitImagePath "$media\sources\install.swm" -FileSize 3800 | Out-Null
        Remove-Item $wim -Force
    }

    if ($Dossier) {
        Step "Copie dans le dossier $Dossier"
        if (Test-Path $Dossier) { Remove-Item $Dossier -Recurse -Force }
        robocopy $media $Dossier /E /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Erreur de copie (robocopy code $LASTEXITCODE)" }
        Write-Host "`nDossier pret : copier TOUT son contenu a la racine d'une cle USB formatee en FAT32." -ForegroundColor Green
        Remove-Item $media -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    Step 'Formatage de la cle'
    if ($usb.PartitionStyle -ne 'RAW') { Clear-Disk -Number $usb.Number -RemoveData -RemoveOEM -Confirm:$false }
    # Clear-Disk laisse parfois la cle deja initialisee (MBR ou GPT) : Initialize-Disk echoue alors
    Start-Sleep 2
    $style = (Get-Disk -Number $usb.Number).PartitionStyle
    if ($style -eq 'RAW') { Initialize-Disk -Number $usb.Number -PartitionStyle MBR }
    elseif ($style -ne 'MBR') { Set-Disk -Number $usb.Number -PartitionStyle MBR }
    $size = [math]::Min((Get-Disk -Number $usb.Number).LargestFreeExtent, 32GB)   # FAT32 limite a 32 Go par Windows
    $part = New-Partition -DiskNumber $usb.Number -Size $size -IsActive -AssignDriveLetter
    Start-Sleep 3
    Format-Volume -Partition $part -FileSystem FAT32 -NewFileSystemLabel 'WIN11_MCIE' -Confirm:$false | Out-Null
    $letter = (Get-Partition -DiskNumber $usb.Number -PartitionNumber $part.PartitionNumber).DriveLetter

    Step "Copie des fichiers sur la cle $letter`:"
    robocopy $media "$letter`:\" /E /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Erreur de copie sur la cle (robocopy code $LASTEXITCODE)" }
    Write-Host "`nCle prete ($letter`:). Version : $sourceTxt" -ForegroundColor Green
}
Remove-Item $media -Recurse -Force -ErrorAction SilentlyContinue
