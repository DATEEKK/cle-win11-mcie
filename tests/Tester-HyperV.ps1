<#
.SYNOPSIS
  Teste la cle MCIE dans une machine virtuelle Hyper-V, sans cle USB ni disque reel.

.DESCRIPTION
  A utiliser quand Hyper-V est actif sur le PC : VirtualBox y est alors beaucoup trop lent.
  1. Prepare le dossier CLE (Creer-Cle.ps1 -Dossier) s'il est absent ou incomplet, ou si -Reconstruire.
  2. Cree un disque virtuel cle-usb.vhdx (MBR, FAT32) qui joue le role de la cle, et y copie CLE.
  3. Cree la VM MCIE-TEST (generation 2 = UEFI, demarrage securise, TPM 2.0, 4 Go de RAM,
     disque vide de 64 Go en disque 0, la "cle" en disque 1) et la demarre.
  4. Pendant le test (option -Pilotage, 6 h max) :
     - copie l'ecran de la VM toutes les 10 s dans VM-HYPERV\ecran.png ;
     - envoie a la VM ce qui est ecrit dans VM-HYPERV\clavier.txt (une action par ligne) :
         TXT:texte   tape le texte (touches d'un clavier QWERTY)
         ENTREE      appuie sur Entree
         LOGS        eteint la VM et copie C:\MCIE\Logs de la VM dans VM-HYPERV\Logs
         FIN         arrete le pilotage
     Ce fichier ne peut agir que sur la VM de test.
  Le plus simple : double-cliquer sur TESTER-HYPERV.bat dans le dossier tests du depot.
#>
param(
    [switch]$Reconstruire,
    [switch]$Pilotage,
    [string]$VmName = 'MCIE-TEST',
    [long]$Ram = 4GB
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Lancer ce script en administrateur (ou double-cliquer sur TESTER-HYPERV.bat).'
}
if (-not (Get-Command New-VM -ErrorAction SilentlyContinue)) { throw 'Hyper-V n''est pas installe sur ce PC : utiliser TESTER-VM.bat (VirtualBox).' }
$repo  = Split-Path $PSScriptRoot -Parent
$cle   = Join-Path $repo 'CLE'
$vmDir = Join-Path $repo 'VM-HYPERV'
$vhd   = Join-Path $vmDir 'cle-usb.vhdx'
$disk  = Join-Path $vmDir 'disque-windows.vhdx'
function Step($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }

# ------------------------------------------------------------------ 1. Dossier CLE
$requis = 'autounattend.xml', 'MCIE\WinPE\Ask.cmd', 'sources\boot.wim', 'efi\boot\bootx64.efi', 'sources\install.*'
$incomplet = @($requis | Where-Object { -not (Test-Path (Join-Path $cle $_)) })
if ($Reconstruire -or $incomplet) {
    Step 'Preparation du dossier CLE'
    & (Join-Path $repo 'tools\Creer-Cle.ps1') -Dossier $cle
} else {
    Write-Host "Dossier CLE deja present ($cle). Utiliser -Reconstruire pour le refaire."
}
foreach ($f in $requis) { if (-not (Test-Path (Join-Path $cle $f))) { throw "Fichier manquant dans CLE : $f" } }

# ------------------------------------------------------------------ 2. Ancienne VM
if (Get-VM -Name $VmName -ErrorAction SilentlyContinue) {
    Step "Suppression de l'ancienne VM $VmName"
    Stop-VM -Name $VmName -TurnOff -Force -ErrorAction SilentlyContinue
    Remove-VM -Name $VmName -Force
}
foreach ($v in $vhd, $disk) { if (Test-Path $v) { Dismount-VHD -Path $v -ErrorAction SilentlyContinue } }
if (Test-Path $vmDir) { Remove-Item $vmDir -Recurse -Force }
New-Item -ItemType Directory -Path $vmDir | Out-Null

# ------------------------------------------------------------------ 3. Fausse cle USB (VHDX FAT32)
Step 'Creation du disque virtuel qui remplace la cle USB'
New-VHD -Path $vhd -SizeBytes 31GB -Dynamic | Out-Null
$d = Mount-VHD -Path $vhd -Passthru | Get-Disk
try {
    Initialize-Disk -Number $d.Number -PartitionStyle MBR
    $part = New-Partition -DiskNumber $d.Number -UseMaximumSize -IsActive -AssignDriveLetter
    Format-Volume -Partition $part -FileSystem FAT32 -NewFileSystemLabel 'WIN11_MCIE' -Confirm:$false | Out-Null
    $letter = (Get-Partition -DiskNumber $d.Number -PartitionNumber $part.PartitionNumber).DriveLetter
    Step "Copie du dossier CLE sur le disque virtuel ($letter`:)"
    robocopy $cle "$($letter):\" /E /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Erreur de copie (robocopy code $LASTEXITCODE)" }
} finally { Dismount-VHD -Path $vhd }

# ------------------------------------------------------------------ 4. VM
Step "Creation de la VM $VmName"
$switch = Get-VMSwitch -Name 'Default Switch' -ErrorAction SilentlyContinue
if (-not $switch) { $switch = Get-VMSwitch | Where-Object SwitchType -eq 'External' | Select-Object -First 1 }
$vm = New-VM -Name $VmName -Generation 2 -MemoryStartupBytes $Ram -Path $vmDir -NewVHDPath $disk -NewVHDSizeBytes 64GB
if ($switch) { Connect-VMNetworkAdapter -VMName $VmName -SwitchName $switch.Name }
else { Write-Warning 'Aucun commutateur reseau Hyper-V : la VM n''aura pas Internet (applis winget en erreur).' }
Set-VMMemory -VMName $VmName -DynamicMemoryEnabled $false
Set-VMProcessor -VMName $VmName -Count 2
Set-VM -VMName $VmName -CheckpointType Disabled -AutomaticCheckpointsEnabled $false
Set-VMKeyProtector -VMName $VmName -NewLocalKeyProtector
Enable-VMTPM -VMName $VmName
# disque 0 (emplacement SCSI 0) : efface par l'installation ; disque 1 : la "cle"
Add-VMHardDiskDrive -VMName $VmName -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 1 -Path $vhd
# Demarrage : disque 0 d'abord (vide au premier demarrage, donc la cle prend le relais ; ensuite Windows)
$hd0 = Get-VMHardDiskDrive -VMName $VmName -ControllerLocation 0
$hd1 = Get-VMHardDiskDrive -VMName $VmName -ControllerLocation 1
Set-VMFirmware -VMName $VmName -BootOrder $hd0, $hd1 -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows

Step 'Demarrage de la VM'
Start-VM -Name $VmName
vmconnect.exe localhost $VmName
Write-Host "La VM $VmName demarre (fenetre Connexion a une machine virtuelle)." -ForegroundColor Green
if (-not $Pilotage) { return }

# ------------------------------------------------------------------ 5. Pilotage (ecran + clavier)
Add-Type -AssemblyName System.Drawing
$ns = 'root\virtualization\v2'
function Get-McieVm { Get-CimInstance -Namespace $ns -ClassName Msvm_ComputerSystem -Filter "ElementName='$VmName'" }
function Save-Ecran([string]$Path) {
    $cs  = Get-McieVm
    $vsd = Get-CimAssociatedInstance $cs -ResultClassName Msvm_VirtualSystemSettingData |
        Where-Object VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized'
    $ms  = Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService
    $w = 1024; $h = 768
    $r = Invoke-CimMethod $ms -MethodName GetVirtualSystemThumbnailImage -Arguments @{ TargetSystem = $vsd; WidthPixels = [uint16]$w; HeightPixels = [uint16]$h }
    if (-not $r.ImageData) { return }
    $bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format16bppRgb565)
    $bd = $bmp.LockBits((New-Object System.Drawing.Rectangle 0, 0, $w, $h), 'WriteOnly', $bmp.PixelFormat)
    [Runtime.InteropServices.Marshal]::Copy([byte[]]$r.ImageData, 0, $bd.Scan0, [Math]::Min($r.ImageData.Length, $bd.Stride * $h))
    $bmp.UnlockBits($bd)
    $tmp = "$Path.tmp.png"; $bmp.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    Move-Item $tmp $Path -Force
}
function Get-Clavier { Get-CimAssociatedInstance (Get-McieVm) -ResultClassName Msvm_Keyboard }

$cmdFile = Join-Path $vmDir 'clavier.txt'
$journal = Join-Path $vmDir 'pilotage.log'
$fin = (Get-Date).AddHours(6)
Write-Host 'Pilotage actif (ecran.png / clavier.txt). Ne pas fermer cette fenetre pendant le test.' -ForegroundColor Yellow
while ((Get-Date) -lt $fin) {
    try { if ((Get-VM -Name $VmName).State -eq 'Running') { Save-Ecran (Join-Path $vmDir 'ecran.png') } } catch { }
    if (Test-Path $cmdFile) {
        $lignes = Get-Content $cmdFile; Remove-Item $cmdFile -Force
        foreach ($l in $lignes) {
            Add-Content $journal "$(Get-Date -Format HH:mm:ss) $l"
            try {
                if ($l -like 'TXT:*') { Invoke-CimMethod (Get-Clavier) -MethodName TypeText -Arguments @{ asciiText = $l.Substring(4) } | Out-Null }
                elseif ($l -eq 'ENTREE') { Invoke-CimMethod (Get-Clavier) -MethodName TypeKey -Arguments @{ keyCode = [uint32]13 } | Out-Null }
                elseif ($l -eq 'LOGS') {
                    Stop-VM -Name $VmName -Force
                    $m = Mount-VHD -Path $disk -ReadOnly -Passthru | Get-Disk
                    try {
                        $win = Get-Partition -DiskNumber $m.Number | Where-Object { $_.Type -eq 'Basic' -and $_.Size -gt 20GB } | Select-Object -First 1
                        if (-not $win.DriveLetter) { $win | Add-PartitionAccessPath -AssignDriveLetter; $win = Get-Partition -DiskNumber $m.Number -PartitionNumber $win.PartitionNumber }
                        robocopy "$($win.DriveLetter):\MCIE\Logs" (Join-Path $vmDir 'Logs') /E /NFL /NDL /NJH /NJS | Out-Null
                        Add-Content $journal "$(Get-Date -Format HH:mm:ss) LOGS copies (robocopy $LASTEXITCODE)"
                    } finally { Dismount-VHD -Path $disk }
                }
                elseif ($l -eq 'FIN') { return }
                Start-Sleep -Milliseconds 300
            } catch { Add-Content $journal "  ERREUR : $_" }
        }
    }
    Start-Sleep 10
}
