# Pannes de demarrage provoquees une par une, sur une cle reduite et sur un disque prepare comme par Ask.cmd : une photo de l'ecran pour chacune.
# Seulement sur la branche d'essai. Rien de Windows n'est publie : captures et textes.
param([string]$Quoi = 'cle')
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = $env:GITHUB_WORKSPACE; $etat = 'D:\etat'; $t0 = [Diagnostics.Stopwatch]::StartNew(); $vm = ''
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire($t) { $l = "[{0,4:N0} s] {1}" -f $t0.Elapsed.TotalSeconds, $t; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
. "$repo\tests\controle\Machine.ps1"
# Avant Windows, l'ecran de la machine est plus petit : une image plus grande que lui est refusee. Plusieurs tailles sont essayees, puis l'ecran complet de vmconnect
function Save-Ecran([string]$Fichier) {
    $vsd = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_VirtualSystemSettingData | Where-Object VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized'
    $tete = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_VideoHead -ErrorAction SilentlyContinue | Select-Object -First 1
    $ms = Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService; $codes = @()
    $tailles = @(); if ($tete.CurrentHorizontalResolution) { $tailles += , @([int]$tete.CurrentHorizontalResolution, [int]$tete.CurrentVerticalResolution) }
    foreach ($t in $tailles + @(, @(1280, 800)) + @(, @(1024, 768)) + @(, @(800, 600)) + @(, @(640, 480)) + @(, @(320, 240))) {
        $w, $h = $t
        $r = Invoke-CimMethod $ms -MethodName GetVirtualSystemThumbnailImage -Arguments @{ TargetSystem = $vsd; WidthPixels = [uint16]$w; HeightPixels = [uint16]$h }
        $codes += "${w}x${h}=$($r.ReturnValue)/$(@($r.ImageData).Count)"
        if (-not $r.ImageData) { continue }
        $octets = [byte[]]$r.ImageData; $bmp = New-Object Drawing.Bitmap $w, $h, ([Drawing.Imaging.PixelFormat]::Format16bppRgb565)
        $bd = $bmp.LockBits((New-Object Drawing.Rectangle 0, 0, $w, $h), 'WriteOnly', $bmp.PixelFormat)
        [Runtime.InteropServices.Marshal]::Copy($octets, 0, $bd.Scan0, [Math]::Min($octets.Length, $bd.Stride * $h)); $bmp.UnlockBits($bd)
        $bmp.Save($Fichier, [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose(); break
    }
    Dire "   $([IO.Path]::GetFileName($Fichier)) : $($codes -join ' ')"; return 0.0
}
function Publier {
    $d = 'D:\pub'; Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $d | Out-Null; Copy-Item "$etat\*" $d
    $ErrorActionPreference = 'Continue'; Push-Location $d
    git init -q . 2>&1 | Out-Null; git config user.name essai; git config user.email essai@users.noreply.github.com; git add -A 2>&1 | Out-Null; git commit -q -m 'etat de l''essai' 2>&1 | Out-Null
    git push -q -f "https://x-access-token:$env:JETON@github.com/$env:GITHUB_REPOSITORY" HEAD:refs/heads/essai-demarrage-$Quoi-ecrans 2>&1 | Out-Null
    Pop-Location; $ErrorActionPreference = 'Stop'
}
function Lettre($Disque) { "$((Get-Partition -DiskNumber $Disque.Number | Where-Object { $_.DriveLetter -and $_.Type -ne 'Reserved' } | Sort-Object Size | Select-Object -Last 1).DriveLetter)" }
try {
$cache = 'D:\suivi'; $arbre = [Management.Automation.Language.Parser]::ParseFile("$repo\tools\Creer-Cle.ps1", [ref]$null, [ref]$null)
foreach ($nom in 'Get-VersionFichier', 'Save-Catalogue', 'Get-AnneeSignature', 'Save-Demarrages', 'Set-Demarrage') { . ([scriptblock]::Create($arbre.Find({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $nom }, $true).Extent.Text)) }
foreach ($nom in 'sys32', 'curl', 'navigateur') { . ([scriptblock]::Create($arbre.Find({ param($x) $x -is [Management.Automation.Language.AssignmentStatementAst] -and "$($x.Left)" -eq "`$$nom" }, $true).Extent.Text)) }
Save-Catalogue "$cache\products.cab" 60 26300; & "$sys32\expand.exe" "$cache\products.cab" "$cache\products.xml" | Out-Null
[xml]$x = Get-Content "$cache\products.xml" -Raw
$f = $x.SelectNodes('//File') | Where-Object { $_.LanguageCode -eq 'fr-fr' -and $_.Architecture -eq 'x64' -and $_.FileName -match 'CLIENTCONSUMER' -and (Get-VersionFichier $_.FileName).Version.Major -le 26300 } | Sort-Object { (Get-VersionFichier $_.FileName).Version } | Select-Object -Last 1
Dire $f.FileName; $taille = [long]$f.Size; $pas = [long][Math]::Ceiling($taille / 8)
$pr = 0..7 | ForEach-Object { Start-Process $curl "--silent --fail --location --retry 3 --range $($_ * $pas)-$([Math]::Min($taille, ($_ + 1) * $pas) - 1) --output D:\vm\part$_ $($f.FilePath)" -PassThru -WindowStyle Hidden }; $pr | Wait-Process
$s = [IO.File]::Create('D:\vm\win.esd'); 0..7 | ForEach-Object { $e = [IO.File]::OpenRead("D:\vm\part$_"); $e.CopyTo($s, 4MB); $e.Close(); Remove-Item "D:\vm\part$_" }; $s.Close(); if ((Get-Item D:\vm\win.esd).Length -ne $taille) { throw 'telechargement incomplet' }
Dire 'Telecharge'
$images = Get-WindowsImage -ImagePath D:\vm\win.esd; $pro = ($images | Where-Object { $_.ImageIndex -gt 3 -and (Get-WindowsImage -ImagePath D:\vm\win.esd -Index $_.ImageIndex).EditionId -eq 'Professional' } | Select-Object -First 1).ImageIndex; Dire "Edition Pro : $pro"

if ($Quoi -in 'pc', 'usure', 'fin') {
# --- Disque du PC, prepare comme par Ask.cmd : memes partitions, meme bcdboot. Windows y est pose pendant que la cle se prepare
New-VHD D:\vm\pc.vhdx -SizeBytes 64GB -Dynamic | Out-Null; $dp = Mount-VHD D:\vm\pc.vhdx -Passthru | Get-Disk
@("select disk $($dp.Number)", 'clean', 'convert gpt', 'create partition efi size=300', 'format quick fs=fat32 label="System"', 'assign letter=S', 'create partition msr size=16', 'create partition primary', 'shrink minimum=1500',
  'format quick fs=ntfs label="Windows"', 'assign letter=W', 'create partition primary', 'format quick fs=ntfs label="Recovery"', 'assign letter=R', 'set id="de94bba4-06d1-4d40-a16a-bfd50179d6ac"', 'gpt attributes=0x8000000000000001') | Set-Content D:\vm\dp.txt -Encoding ASCII
diskpart /s D:\vm\dp.txt | Out-Null; if (-not (Test-Path W:\)) { throw 'disque du PC non prepare' }
$pose = Start-Process dism.exe "/Apply-Image /ImageFile:D:\vm\win.esd /Index:$pro /ApplyDir:W:\" -PassThru -WindowStyle Hidden; $null = $pose.Handle
$pose.WaitForExit(); Dire "Windows pose sur le disque, code $($pose.ExitCode)"

W:\Windows\System32\bcdboot.exe W:\Windows /l fr-fr /s S: /f UEFI | ForEach-Object { Dire "   $_" }
Get-ChildItem S:\ -Recurse -Force -File | Where-Object Extension -in '.efi', '.mui', '' | ForEach-Object { Dire ('   {0} {1}' -f $_.FullName.Substring(2), $_.Length) }
Dire '--- BCD du disque'; bcdedit /store S:\EFI\Microsoft\Boot\BCD /enum all /v | Where-Object { $_.Trim() } | ForEach-Object { Dire "   $_" }
Dismount-VHD D:\vm\pc.vhdx
}
if ($Quoi -ne 'pc') {
# --- Cle reduite : support de Microsoft, boot.wim de l'installeur avec le lanceur MCIE, choix du demarrage comme CREER-CLE
New-VHD D:\vm\cle.vhdx -SizeBytes 12GB -Dynamic | Out-Null
$dc = Mount-VHD D:\vm\cle.vhdx -Passthru | Get-Disk; Initialize-Disk -Number $dc.Number -PartitionStyle MBR
$l = (New-Partition -DiskNumber $dc.Number -UseMaximumSize -IsActive -AssignDriveLetter).DriveLetter; Format-Volume -DriveLetter $l -FileSystem FAT32 -NewFileSystemLabel WIN11_MCIE -Confirm:$false | Out-Null
$media = 'D:\vm\media'; New-Item -ItemType Directory $media | Out-Null
Expand-WindowsImage -ImagePath D:\vm\win.esd -Index 1 -ApplyPath $media | Out-Null
Export-WindowsImage -SourceImagePath D:\vm\win.esd -SourceIndex 3 -DestinationImagePath "$media\sources\boot.wim" -CompressionType fast -Setbootable | Out-Null
$mount = 'D:\vm\montage'; New-Item -ItemType Directory $mount | Out-Null
Mount-WindowsImage -ImagePath "$media\sources\boot.wim" -Index 1 -Path $mount | Out-Null
Copy-Item "$repo\MCIE\WinPE\winpeshl.ini", "$repo\MCIE\WinPE\mcie-boot.cmd" "$mount\Windows\System32" -Force
Save-Demarrages $media "$mount\Windows\Boot"
Dismount-WindowsImage -Path $mount -Save | Out-Null
$Demarrage2023 = $false; Set-Demarrage $media
Copy-Item "$media\*" "${l}:\" -Recurse -Force
Dire '--- Fichiers de demarrage de la cle'
Get-ChildItem "${l}:\efi", "${l}:\boot", "${l}:\bootmgr*" -Recurse -Force -File | ForEach-Object { Dire ('   {0} {1}' -f $_.FullName.Substring(2), $_.Length) }
Dire '--- BCD UEFI de la cle'; bcdedit /store "${l}:\efi\microsoft\boot\bcd" /enum all /v | Where-Object { $_.Trim() } | ForEach-Object { Dire "   $_" }
Dismount-VHD D:\vm\cle.vhdx; Dire 'Cle prete'
}
Publier

if ($Quoi -eq 'usure') {
    # Une installation telle qu'Ask.cmd la termine (memes commandes de demarrage, puis redemarrage) : la cle en sort-elle changee ?
    $d = Mount-VHD D:\vm\cle.vhdx -Passthru | Get-Disk; $l = Lettre $d
    Copy-Item "$repo\MCIE" "${l}:\MCIE" -Recurse -Force; Set-Content "${l}:\sources\install.wim" 'essai' -Encoding ASCII
    Set-Content "${l}:\MCIE\WinPE\Ask.cmd" (@'
@echo off
set "J=%~1\usure-%random%.txt"
echo Demarrage %date% %time% > "%J%"
if exist "%~1\fait.txt" ( echo deuxieme demarrage de la cle >> "%J%" & ping -n 120 127.0.0.1 >nul )
echo 1 > "%~1\fait.txt"
(echo select disk 0
echo select partition 1
echo assign letter=S
echo select partition 3
echo assign letter=W
echo list volume) > X:\dp.txt
diskpart /s X:\dp.txt >> "%J%" 2>&1
bcdedit /enum all /v > X:\bcd-avant.txt 2>&1
copy /y X:\bcd-avant.txt %~1\bcd-avant.txt
dir /s /a %~1\efi\microsoft\boot\bcd* S:\EFI\Microsoft\Boot\BCD* >> "%J%" 2>&1
W:\Windows\System32\bcdboot.exe W:\Windows /l fr-fr /s S: /f UEFI >> "%J%" 2>&1
bcdedit /set {fwbootmgr} displayorder {bootmgr} /addfirst >> "%J%" 2>&1
bcdedit /set {fwbootmgr} bootsequence {bootmgr} >> "%J%" 2>&1
bcdedit /enum all /v > X:\bcd-apres.txt 2>&1
copy /y X:\bcd-apres.txt %~1\bcd-apres.txt
dir /s /a %~1\efi\microsoft\boot\bcd* S:\EFI\Microsoft\Boot\BCD* >> "%J%" 2>&1
reg query HKLM\BCD00000000\Description >> "%J%" 2>&1
reg query HKLM\SYSTEM\CurrentControlSet\Control\hivelist >> "%J%" 2>&1
ping -n 5 127.0.0.1 >nul
wpeutil reboot
'@ -replace "`r?`n", "`r`n") -Encoding ASCII
    $avant = (Get-FileHash "${l}:\efi\microsoft\boot\bcd").Hash; Dismount-VHD D:\vm\cle.vhdx; Dire "BCD de la cle avant : $avant"
    $vm = 'usure'; New-VM -Name $vm -Generation 2 -MemoryStartupBytes 4GB -Path D:\vm -NoVHD | Out-Null; Set-VMMemory $vm -DynamicMemoryEnabled $false; Set-VMProcessor $vm -Count 2
    Set-VM $vm -CheckpointType Disabled -AutomaticCheckpointsEnabled $false
    Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 0 -Path D:\vm\pc.vhdx; Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 1 -Path D:\vm\cle.vhdx
    Set-VMFirmware $vm -BootOrder (Get-VMHardDiskDrive $vm -ControllerLocation 1), (Get-VMHardDiskDrive $vm -ControllerLocation 0) -EnableSecureBoot Off
    Start-VM $vm
    1..14 | ForEach-Object { Start-Sleep 10; [void](Save-Ecran ("$etat\usure-{0:00}.jpg" -f $_)) }
    Get-VMFirmware $vm | Select-Object -ExpandProperty BootOrder | ForEach-Object { Dire "   ordre du PC : $($_.BootType) $($_.Description) $($_.FirmwarePath)" }
    Stop-VM $vm -TurnOff -Force; Remove-VM $vm -Force
    $d = Mount-VHD D:\vm\cle.vhdx -Passthru | Get-Disk; $l = Lettre $d
    Dire "BCD de la cle apres : $((Get-FileHash "${l}:\efi\microsoft\boot\bcd").Hash)"
    Get-ChildItem "${l}:\efi\microsoft\boot" -Force | ForEach-Object { Dire "   $($_.Name) $($_.Length) $($_.LastWriteTime)" }
    Get-ChildItem "${l}:\usure-*.txt", "${l}:\bcd-*.txt" | ForEach-Object { Copy-Item $_.FullName $etat }
    bcdedit /store "${l}:\efi\microsoft\boot\bcd" /enum all /v > "$etat\bcd-cle-apres.txt"
    Dismount-VHD D:\vm\cle.vhdx; Publier
}

if ($Quoi -eq 'grande') {
# --- Grandes cles, formatees par notre Fat32.cs comme CREER-CLE, puis une cle dont boot.wim a ete remplace apres coup (mise a jour sans formatage)
Add-Type -Path "$repo\tools\Fat32.cs"
if (Get-VHD D:\vm\cle.vhdx -ErrorAction SilentlyContinue | Where-Object Attached) { Dismount-VHD D:\vm\cle.vhdx }
$noms = @()
foreach ($go in 58, 128, 256, 1000) {
    $nom = "grande-$go"; $noms += $nom
    New-VHD "D:\vm\$nom.vhdx" -SizeBytes ($go * 1GB) -Dynamic | Out-Null; $dg = Mount-VHD "D:\vm\$nom.vhdx" -Passthru | Get-Disk; Initialize-Disk -Number $dg.Number -PartitionStyle MBR
    $pg = New-Partition -DiskNumber $dg.Number -Size (Get-Disk -Number $dg.Number).LargestFreeExtent -IsActive -AssignDriveLetter -MbrType FAT32; Start-Sleep 3; $pg = Get-Partition -DiskNumber $dg.Number -PartitionNumber $pg.PartitionNumber
    [McieFat32]::Formater($pg.DriveLetter, [int64]$pg.Size, [int64]$pg.Offset, 'WIN11_MCIE'); Start-Sleep 3; Update-HostStorageCache
    $lg = $pg.DriveLetter; $v = Get-Volume -DriveLetter $lg; Dire ("$nom : $($v.FileSystem) {0:N0} Go" -f ($v.Size / 1GB))
    & "$media\boot\bootsect.exe" /nt60 "${lg}:" /force /mbr | Out-Null
    Copy-Item "$media\*" "${lg}:\" -Recurse -Force
    Dismount-VHD "D:\vm\$nom.vhdx"
}
foreach ($nom in $noms) {
    New-VM -Name $nom -Generation 2 -MemoryStartupBytes 2560MB -Path D:\vm -NoVHD | Out-Null; Set-VMMemory $nom -DynamicMemoryEnabled $false; Set-VMProcessor $nom -Count 2
    Set-VM $nom -CheckpointType Disabled -AutomaticCheckpointsEnabled $false; Add-VMHardDiskDrive -VMName $nom -Path "D:\vm\$nom.vhdx"
    Set-VMFirmware $nom -BootOrder (Get-VMHardDiskDrive $nom) -EnableSecureBoot Off; Set-VMVideo $nom -HorizontalResolution 1280 -VerticalResolution 800 -ResolutionType Single
    Start-VM $nom; Start-Sleep 45; $vm = $nom; try { [void](Save-Ecran "$etat\$nom.jpg") } catch { Dire "   capture $nom : $_" }
    Stop-VM $nom -TurnOff -Force; Remove-VM $nom -Force; Dire "$nom : vu"; Publier
}
}

if ($Quoi -eq 'fin') {
    # La vraie fin d'Ask.cmd (memes lignes) : cle retiree pendant l'attente, puis cle laissee. L'ordre du PC met la cle en premier, comme les PC qui preferent l'USB
    $ask = [IO.File]::ReadAllText("$repo\MCIE\WinPE\Ask.cmd"); $a = $ask.IndexOf('rem Prochain demarrage sur Windows'); $z = $ask.IndexOf('cmd /c X:\fin.cmd & exit'); if ($a -lt 0 -or $z -lt $a) { throw 'fin d''Ask.cmd introuvable' }
    $tete = @'
@echo off
setlocal EnableExtensions EnableDelayedExpansion
set "SRC=%~1"
set "LOG=X:\ask.log"
set "FW=UEFI"
set "GUI=1"
(echo select disk 0
echo select partition 1
echo assign letter=S
echo select partition 3
echo assign letter=W) > X:\dp.txt
diskpart /s X:\dp.txt >> "%LOG%" 2>&1
mkdir W:\MCIE\Logs 2>nul
copy /y "%SRC%\MCIE\WinPE\MCIE-Demarrage.exe" X:\MCIE-Demarrage.exe >nul
>X:\suivi.txt echo 5
start "" X:\MCIE-Demarrage.exe suivi X:\suivi.txt %FW%
ping -n 8 127.0.0.1 >nul
W:\Windows\System32\bcdboot.exe W:\Windows /l fr-fr /s S: /f %FW% >> "%LOG%" 2>&1

'@
    $d = Mount-VHD D:\vm\cle.vhdx -Passthru | Get-Disk; $l = Lettre $d
    Copy-Item "$repo\MCIE" "${l}:\MCIE" -Recurse -Force; Set-Content "${l}:\sources\install.wim" 'essai' -Encoding ASCII
    [IO.File]::WriteAllText("${l}:\MCIE\WinPE\Ask.cmd", ($tete -replace "`r?`n", "`r`n") + $ask.Substring($a, $z - $a) + "cmd /c X:\fin.cmd & exit`r`n", [Text.Encoding]::ASCII); Dismount-VHD D:\vm\cle.vhdx
    foreach ($nom in 'retiree', 'laissee') {
        $vm = "fin-$nom"; New-VHD "D:\vm\$vm-pc.vhdx" -Differencing -ParentPath D:\vm\pc.vhdx | Out-Null; New-VHD "D:\vm\$vm-cle.vhdx" -Differencing -ParentPath D:\vm\cle.vhdx | Out-Null
        New-VM -Name $vm -Generation 2 -MemoryStartupBytes 4GB -Path D:\vm -NoVHD | Out-Null; Set-VMMemory $vm -DynamicMemoryEnabled $false; Set-VMProcessor $vm -Count 2
        Set-VM $vm -CheckpointType Disabled -AutomaticCheckpointsEnabled $false
        Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 0 -Path "D:\vm\$vm-pc.vhdx"; Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 1 -Path "D:\vm\$vm-cle.vhdx"
        Set-VMFirmware $vm -BootOrder (Get-VMHardDiskDrive $vm -ControllerLocation 1), (Get-VMHardDiskDrive $vm -ControllerLocation 0) -EnableSecureBoot Off; Set-VMVideo $vm -HorizontalResolution 1280 -VerticalResolution 800 -ResolutionType Single
        Start-VM $vm; $c = [Diagnostics.Stopwatch]::StartNew(); $vu = $false; $t = 0
        while ($c.Elapsed.TotalSeconds -lt 150) {
            $f = "$etat\$vm-{0:000}.jpg" -f [int]$c.Elapsed.TotalSeconds; try { [void](Save-Ecran $f) } catch { }
            if (-not $vu -and (Test-Path $f)) { $i = New-Object Drawing.Bitmap $f; $p = $i.GetPixel([int]($i.Width * .2), [int]($i.Height * .05)); $vu = $i.Width -eq 1280 -and $p.B -gt 90 -and $p.R -lt 90 -and $p.G -gt 40; $i.Dispose(); if ($vu) { $t = $c.Elapsed.TotalSeconds; Dire ("   $vm : page affichee a {0:N0} s" -f $t) } }
            if ($nom -eq 'retiree' -and $vu -and $t -and $c.Elapsed.TotalSeconds - $t -gt 15) { $t = 0; Get-VMHardDiskDrive $vm -ControllerLocation 1 | Remove-VMHardDiskDrive; Dire ("   $vm : cle retiree a {0:N0} s" -f $c.Elapsed.TotalSeconds) }
            Start-Sleep 2
        }
        Dire "$vm : $((Get-VM $vm).State)"; Stop-VM $vm -TurnOff -Force; Remove-VM $vm -Force; Publier
    }
}

if ($Quoi -eq 'retrait') {
# --- Cle intacte mais lente (comme une vraie cle USB), qui disparait a un moment donne du demarrage : retiree trop tot, ou contact perdu
if (Get-VHD D:\vm\cle.vhdx -ErrorAction SilentlyContinue | Where-Object Attached) { Dismount-VHD D:\vm\cle.vhdx }
foreach ($lot in @(3, 5, 7), @(9, 12, 16), @(22, 30, 45)) {
    foreach ($s in $lot) {
        $nom = "retrait-{0:00}s" -f $s; New-VHD "D:\vm\$nom.vhdx" -Differencing -ParentPath D:\vm\cle.vhdx | Out-Null
        New-VM -Name $nom -Generation 2 -MemoryStartupBytes 2560MB -Path D:\vm -NoVHD | Out-Null; Set-VMMemory $nom -DynamicMemoryEnabled $false; Set-VMProcessor $nom -Count 2
        Set-VM $nom -CheckpointType Disabled -AutomaticCheckpointsEnabled $false; Add-VMHardDiskDrive -VMName $nom -Path "D:\vm\$nom.vhdx" -MaximumIOPS 400
        Set-VMFirmware $nom -BootOrder (Get-VMHardDiskDrive $nom) -EnableSecureBoot Off; Set-VMVideo $nom -HorizontalResolution 1280 -VerticalResolution 800 -ResolutionType Single
    }
    foreach ($s in $lot) {
        $nom = "retrait-{0:00}s" -f $s; $vm = $nom; Start-VM $nom; $c = [Diagnostics.Stopwatch]::StartNew(); $dd = Get-VMHardDiskDrive $nom
        while ($c.Elapsed.TotalSeconds -lt $s - 1.5) { Start-Sleep -Milliseconds 100 }
        try { [void](Save-Ecran "$etat\$nom-avant.jpg") } catch { Dire "   $nom : $_" }
        while ($c.Elapsed.TotalSeconds -lt $s) { Start-Sleep -Milliseconds 50 }
        try { $dd | Remove-VMHardDiskDrive } catch { Dire "   retrait $nom : $_" }
        Dire ("   $nom : retiree a {0:N1} s" -f $c.Elapsed.TotalSeconds)
        foreach ($p in 4, 8, 12) { Start-Sleep 4; if ((Get-VM $nom).State -eq 'Running') { try { [void](Save-Ecran "$etat\$nom-apres.jpg") } catch { Dire "   $nom : $_" } } }
        Stop-VM $nom -TurnOff -Force -ErrorAction SilentlyContinue; Remove-VM $nom -Force
    }
    Publier
}
}

# --- Les pannes : $l est la lettre de la cle ou de la partition Windows du PC, $d le disque monte
$cas = @(
    @{ Nom = 'cle-01-intacte'; De = 'cle'; Faire = { } }
    @{ Nom = 'cle-02-sans-boot-wim'; De = 'cle'; Faire = { Remove-Item "${l}:\sources\boot.wim" -Force } }
    @{ Nom = 'cle-03-sans-boot-sdi'; De = 'cle'; Faire = { Remove-Item "${l}:\boot\boot.sdi" -Force } }
    @{ Nom = 'cle-04-sans-bcd'; De = 'cle'; Faire = { Remove-Item "${l}:\efi\microsoft\boot\bcd" -Force } }
    @{ Nom = 'cle-05-sans-polices'; De = 'cle'; Faire = { Remove-Item "${l}:\efi\microsoft\boot\fonts", "${l}:\efi\microsoft\boot\resources", "${l}:\boot\fonts", "${l}:\boot\resources" -Recurse -Force -ErrorAction SilentlyContinue; Remove-Item "${l}:\sources\boot.wim" -Force } }
    @{ Nom = 'cle-06-boot-wim-coupe'; De = 'cle'; Faire = { $s = [IO.File]::Open("${l}:\sources\boot.wim", 'Open'); $s.SetLength($s.Length / 2); $s.Close() } }
    @{ Nom = 'cle-07-boot-wim-abime'; De = 'cle'; Faire = { $s = [IO.File]::Open("${l}:\sources\boot.wim", 'Open'); $s.Position = 0; $z = New-Object byte[] 1048576; $s.Write($z, 0, $z.Length); $s.Close() } }
    # La cle disparait entre le menu de demarrage et la lecture de Windows : contact perdu, ou cle retiree
    @{ Nom = 'cle-08-retiree'; De = 'cle'; Faire = { bcdedit /store "${l}:\efi\microsoft\boot\bcd" /set '{bootmgr}' displaybootmenu yes | Out-Null; bcdedit /store "${l}:\efi\microsoft\boot\bcd" /set '{bootmgr}' timeout 60 | Out-Null }
        Pendant = { Start-Sleep 14; [void](Save-Ecran "$etat\cle-08-menu.jpg"); Get-VMHardDiskDrive $vm | Remove-VMHardDiskDrive; Start-Sleep 2; Invoke-CimMethod (Clavier) -MethodName TypeKey -Arguments @{ keyCode = [uint32]13 } | Out-Null } }
    @{ Nom = 'cle-09-entree-sans-disque'; De = 'cle'; Faire = { bcdedit /store "${l}:\efi\microsoft\boot\bcd" /deletevalue '{default}' device | Out-Null; bcdedit /store "${l}:\efi\microsoft\boot\bcd" /deletevalue '{default}' osdevice | Out-Null } }
    @{ Nom = 'pc-01-intact'; De = 'pc'; Faire = { } }
    @{ Nom = 'pc-02-partition-windows-effacee'; De = 'pc'; Faire = { Get-Partition -DiskNumber $d.Number | Where-Object Size -gt 20GB | Remove-Partition -Confirm:$false } }
    @{ Nom = 'pc-03-windows-vide'; De = 'pc'; Faire = { Format-Volume -DriveLetter $l -FileSystem NTFS -Confirm:$false | Out-Null } }
    @{ Nom = 'pc-06-efface-sans-francais'; De = 'pc'; Faire = { $e = Get-Partition -DiskNumber $d.Number | Where-Object Size -eq 300MB; Add-PartitionAccessPath -DiskNumber $d.Number -PartitionNumber $e.PartitionNumber -AccessPath T:\; Remove-Item T:\EFI\Microsoft\Boot\fr-FR -Recurse -Force; Remove-PartitionAccessPath -DiskNumber $d.Number -PartitionNumber $e.PartitionNumber -AccessPath T:\
        Get-Partition -DiskNumber $d.Number | Where-Object Size -gt 20GB | Remove-Partition -Confirm:$false } }
    @{ Nom = 'pc-04-sans-winload'; De = 'pc'; Faire = { cmd /c "takeown /f ${l}:\Windows\System32\winload.efi & icacls ${l}:\Windows\System32\winload.efi /grant *S-1-1-0:F & del /f ${l}:\Windows\System32\winload.efi" 2>&1 | Out-Null } }
    @{ Nom = 'pc-05-sans-bcd'; De = 'pc'; Faire = { $e = Get-Partition -DiskNumber $d.Number | Where-Object Size -eq 300MB; Add-PartitionAccessPath -DiskNumber $d.Number -PartitionNumber $e.PartitionNumber -AccessPath T:\; Remove-Item T:\EFI\Microsoft\Boot\BCD* -Force; Remove-PartitionAccessPath -DiskNumber $d.Number -PartitionNumber $e.PartitionNumber -AccessPath T:\ } }
)
$cas = @($cas | Where-Object { $_.De -eq $Quoi })
for ($i = 0; $i -lt $cas.Count; $i += 3) {
    $lot = @($cas[$i..([Math]::Min($i + 2, $cas.Count - 1))])
    foreach ($c in $lot) {
        $c.Vhd = "D:\vm\$($c.Nom).vhdx"; New-VHD $c.Vhd -Differencing -ParentPath "D:\vm\$($c.De).vhdx" | Out-Null
        try { $d = Mount-VHD $c.Vhd -Passthru | Get-Disk; Start-Sleep 2; $l = Lettre $d; & $c.Faire } catch { Dire "   $($c.Nom) : $_" } finally { Dismount-VHD $c.Vhd }
        New-VM -Name $c.Nom -Generation 2 -MemoryStartupBytes 2560MB -Path D:\vm -NoVHD | Out-Null; Set-VMMemory $c.Nom -DynamicMemoryEnabled $false; Set-VMProcessor $c.Nom -Count 2
        Set-VM $c.Nom -CheckpointType Disabled -AutomaticCheckpointsEnabled $false; Add-VMHardDiskDrive -VMName $c.Nom -Path $c.Vhd
        Set-VMFirmware $c.Nom -BootOrder (Get-VMHardDiskDrive $c.Nom) -EnableSecureBoot Off; Set-VMVideo $c.Nom -HorizontalResolution 1280 -VerticalResolution 800 -ResolutionType Single
    }
    foreach ($c in $lot) { Start-VM $c.Nom }
    foreach ($c in $lot) { if ($c.Pendant) { $vm = $c.Nom; try { & $c.Pendant } catch { Dire "   $($c.Nom) : $_" } } }
    foreach ($attente in 15, 20, 30) { Start-Sleep $attente; foreach ($c in $lot) { $vm = $c.Nom; try { [void](Save-Ecran "$etat\$($c.Nom).jpg") } catch { Dire "   capture $($c.Nom) : $_" } } }
    # Seconde vue de chaque machine : la fenetre de vmconnect, telle qu'une personne la verrait
    foreach ($c in $lot) {
        try {
            $p = Start-Process vmconnect.exe "localhost $($c.Nom)" -PassThru; Start-Sleep 5; Add-Type -AssemblyName System.Windows.Forms
            $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $img = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($img); $g.CopyFromScreen(0, 0, 0, 0, $img.Size)
            $img.Save("$etat\$($c.Nom)-vue.jpg", [Drawing.Imaging.ImageFormat]::Jpeg); $g.Dispose(); $img.Dispose(); Stop-Process -Id $p.Id -Force
        } catch { Dire "   vue $($c.Nom) : $_" }
    }
    foreach ($c in $lot) { Dire "$($c.Nom) : vu"; Stop-VM $c.Nom -TurnOff -Force; Remove-VM $c.Nom -Force; Remove-Item $c.Vhd -Force }
    Publier
}
} catch { Dire "ECHEC : $_ $($_.ScriptStackTrace)"; Publier; throw }
Dire 'Fini'; Publier
