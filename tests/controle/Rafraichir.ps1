# Essai court du bouton « Rafraîchir » dans le vrai installeur de Windows : une cle reduite (sans image de Windows), demarree dans une machine virtuelle.
param([string[]]$Cas = @('actuel'))
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent; $etat = 'D:\etat'; $vm = 'MCIE-ESSAI'; $t0 = [Diagnostics.Stopwatch]::StartNew()
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire($t) { Write-Host ("[{0,4:N0} s] {1}" -f $t0.Elapsed.TotalSeconds, $t) }
. "$PSScriptRoot\Machine.ps1"
$cache = 'D:\suivi'; $arbre = [Management.Automation.Language.Parser]::ParseFile("$repo\tools\Creer-Cle.ps1", [ref]$null, [ref]$null)
foreach ($nom in 'Get-VersionFichier', 'Save-Catalogue', 'Read-Prive') { . ([scriptblock]::Create($arbre.Find({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $nom }, $true).Extent.Text)) }
foreach ($nom in 'sys32', 'curl', 'navigateur') { . ([scriptblock]::Create($arbre.Find({ param($x) $x -is [Management.Automation.Language.AssignmentStatementAst] -and "$($x.Left)" -eq "`$$nom" }, $true).Extent.Text)) }
$tache = Start-Job { Install-WindowsFeature DHCP -IncludeManagementTools | Out-Null }
Save-Catalogue "$cache\products.cab" 60 26300; & "$sys32\expand.exe" "$cache\products.cab" "$cache\products.xml" | Out-Null
[xml]$x = Get-Content "$cache\products.xml" -Raw
$f = $x.SelectNodes('//File') | Where-Object { $_.LanguageCode -eq 'fr-fr' -and $_.Architecture -eq 'x64' -and $_.FileName -match 'CLIENTCONSUMER' -and (Get-VersionFichier $_.FileName).Version.Major -le 26300 } | Sort-Object { (Get-VersionFichier $_.FileName).Version } | Select-Object -Last 1
Dire $f.FileName; $taille = [long]$f.Size; $pas = [long][Math]::Ceiling($taille / 8)
$pr = 0..7 | ForEach-Object { Start-Process $curl "--silent --fail --location --retry 3 --range $($_ * $pas)-$([Math]::Min($taille, ($_ + 1) * $pas) - 1) --output D:\vm\part$_ $($f.FilePath)" -PassThru -WindowStyle Hidden }; $pr | Wait-Process
$sortieEsd = [IO.File]::Create('D:\vm\win.esd'); 0..7 | ForEach-Object { $e = [IO.File]::OpenRead("D:\vm\part$_"); $e.CopyTo($sortieEsd, 4MB); $e.Close(); Remove-Item "D:\vm\part$_" }; $sortieEsd.Close(); if ((Get-Item D:\vm\win.esd).Length -ne $taille) { throw 'telechargement incomplet' }
Dire 'Telecharge'
$images = Get-WindowsImage -ImagePath D:\vm\win.esd; $images | ForEach-Object { Dire "$($_.ImageIndex) $($_.ImageName)" }
$cle = 'D:\vm\cle.vhdx'; New-VHD -Path $cle -SizeBytes 12GB -Dynamic | Out-Null
$disque = Mount-VHD $cle -Passthru | Get-Disk; Initialize-Disk -Number $disque.Number -PartitionStyle MBR
$l = (New-Partition -DiskNumber $disque.Number -UseMaximumSize -AssignDriveLetter).DriveLetter; Format-Volume -DriveLetter $l -FileSystem FAT32 -NewFileSystemLabel MCIE -Confirm:$false | Out-Null
$nSupport = ($images | Where-Object ImageName -match 'Media|Support').ImageIndex; if (-not $nSupport) { $nSupport = 1 }
Expand-WindowsImage -ImagePath D:\vm\win.esd -Index $nSupport -ApplyPath "${l}:\" | Out-Null
Export-WindowsImage -SourceImagePath D:\vm\win.esd -SourceIndex 3 -DestinationImagePath D:\vm\boot.wim -CompressionType fast -Setbootable | Out-Null
$mount = 'D:\vm\montage'; New-Item -ItemType Directory $mount | Out-Null
Mount-WindowsImage -ImagePath D:\vm\boot.wim -Index 1 -Path $mount | Out-Null
Copy-Item "$repo\MCIE\WinPE\winpeshl.ini", "$repo\MCIE\WinPE\mcie-boot.cmd" "$mount\Windows\System32" -Force
Dire "Dans l'installeur : $(@('winhttp.dll', 'crypt32.dll', 'iphlpapi.dll', 'schannel.dll', 'ncrypt.dll', 'dhcpcsvc.dll', 'dnsapi.dll', 'curl.exe', 'expand.exe', 'ipconfig.exe', 'netsh.exe', 'sc.exe', 'certutil.exe' | ForEach-Object { "$_=$(Test-Path "$mount\Windows\System32\$_")" }) -join ' ')"
Dismount-WindowsImage -Path $mount -Save | Out-Null
Copy-Item D:\vm\boot.wim "${l}:\sources\boot.wim" -Force; Remove-Item D:\vm\win.esd
Set-Content "${l}:\sources\install.wim" 'essai' -Encoding ASCII
Copy-Item "$repo\MCIE" "${l}:\MCIE" -Recurse -Force
Add-Content "${l}:\MCIE\config.ini" "EDITION=Pro`r`nGLPI_SERVEUR=http://192.168.77.1:8099/" -Encoding UTF8
New-Item -ItemType Directory -Force "${l}:\MCIE\GLPI" | Out-Null
Dismount-VHD $cle; Dire 'Cle reduite prete'
[void](Wait-Job $tache); New-Reseau
$n = 0
foreach ($c in $Cas) {
    $n++; Dire "===== Cas $c"
    $l = (Mount-VHD $cle -Passthru | Get-Disk | Get-Partition | Where-Object DriveLetter | Select-Object -First 1).DriveLetter
    Set-Content "${l}:\MCIE\GLPI\tags.txt" "ESSAI1;Entreprise Essai Un`r`nESSAI2;Entreprise Essai Deux; SANS CONTRAT" -Encoding ASCII
    Set-Content "${l}:\MCIE\GLPI\acces.ini" "LISTE=https://api.github.com/repos/$env:GITHUB_REPOSITORY/contents/tests/controle/entreprises-essai.txt?ref=$env:GITHUB_SHA", "TOKEN=$env:JETON" -Encoding ASCII
    Remove-Item "${l}:\essai-*.txt" -ErrorAction SilentlyContinue
    if (Test-Path "$PSScriptRoot\cas\$c") { Copy-Item "$PSScriptRoot\cas\$c\*" "${l}:\MCIE\WinPE" -Force }
    # Pendant que l'ecran attend : etat du reseau et journal, recopies sur la cle ; arret propre au bout de deux minutes
    $ask = [IO.File]::ReadAllText("$repo\MCIE\WinPE\Ask.cmd"); $repere = 'echo Demarrage %date% %time% > "%LOG%"'; if (-not $ask.Contains($repere)) { throw 'repere absent de Ask.cmd' }
    [IO.File]::WriteAllText("${l}:\MCIE\WinPE\Ask.cmd", $ask.Replace($repere, "$repere`r`nstart `"`" /b cmd /c `"%SRC%\MCIE\WinPE\essai.cmd`" %SRC%"))
    Set-Content "${l}:\MCIE\WinPE\essai.cmd" @'
@echo off
for /l %%i in (1,1,24) do (
  echo ----- %%i !time! %time%>> X:\essai-reseau.txt
  if %%i lss 4 ipconfig /all >> X:\essai-reseau.txt 2>&1
  if %%i gtr 3 ipconfig >> X:\essai-reseau.txt 2>&1
  if %%i equ 2 (sc query dhcp & sc query dnscache & sc query nlasvc & net start) >> X:\essai-reseau.txt 2>&1
  copy /y X:\essai-reseau.txt %1\essai-reseau.txt >nul 2>&1
  copy /y X:\mcie-winpe.log %1\essai-journal.txt >nul 2>&1
  copy /y X:\mcie-liste.txt %1\essai-liste.txt >nul 2>&1
  ping -n 6 127.0.0.1 >nul
)
wpeutil shutdown
'@ -Encoding ASCII
    Dismount-VHD $cle
    $disquePc = "D:\vm\disque-$n.vhdx"; New-Machine $cle $disquePc; $debut = Get-Date
    $pret = 0; while ($pret -lt 2 -and ((Get-Date) - $debut).TotalSeconds -lt 150) { Start-Sleep 4; if ((Save-Ecran "$etat\ecran.jpg") -gt 0.5) { $pret++ } else { $pret = 0 } }
    Dire "Ecran affiche apres $([int]((Get-Date) - $debut).TotalSeconds) s"; Start-Sleep 25
    Souris 250 211; Start-Sleep 1; Texte 'menuiserie'; Start-Sleep 1; [void](Save-Ecran "$etat\$c-absente.jpg"); Souris 627 664; Dire 'Clic sur Rafraichir'
    for ($i = 1; $i -le 12; $i++) { Start-Sleep 5; [void](Save-Ecran "$etat\$c-$i.jpg") }
    $limite = (Get-Date).AddMinutes(4); while ((Get-VM $vm).State -ne 'Off' -and (Get-Date) -lt $limite) { Start-Sleep 3 }
    if ((Get-VM $vm).State -ne 'Off') { Dire 'Arret force'; Stop-VM $vm -TurnOff -Force }
    Get-VMHardDiskDrive $vm | Remove-VMHardDiskDrive; Remove-VM $vm -Force
    $l = (Mount-VHD $cle -Passthru | Get-Disk | Get-Partition | Where-Object DriveLetter | Select-Object -First 1).DriveLetter
    foreach ($j in 'essai-journal.txt', 'essai-liste.txt', 'essai-reseau.txt') { Write-Host "--- $j"; if (Test-Path "${l}:\$j") { Get-Content "${l}:\$j" -Encoding Oem | Where-Object { $_.Trim() } | Write-Host } else { Write-Host '(absent)' } }
    Write-Host '--- tags.txt de la cle'; Get-Content "${l}:\MCIE\GLPI\tags.txt" -Encoding UTF8 | Write-Host
    Dismount-VHD $cle
}
