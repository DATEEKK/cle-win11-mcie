# Essai de la cle de mise a niveau : vraie creation de la cle, puis un vrai Windows 10 dans une machine virtuelle, avec les reglages d'un client
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = $env:GITHUB_WORKSPACE; $etat = 'D:\etat'; $vm = 'MCIE-ESSAI'; $fin = (Get-Date).AddMinutes(335)
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
$rap = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\Rapporteur.ps1`" -Depot $($env:GITHUB_REPOSITORY)" -PassThru -WindowStyle Hidden
. "$PSScriptRoot\Machine.ps1"
$compte = 'Client'; $motDePasse = 'Client-2026!'
try {
    # Windows 10 francais, telecharge chez Microsoft en meme temps que la creation de la cle
    $w10 = Start-Job { param($d)
        $ProgressPreference = 'SilentlyContinue'; New-Item -ItemType Directory -Force "$d\cat" | Out-Null
        curl.exe -sSL --fail -o "$d\products.cab" 'https://go.microsoft.com/fwlink/?LinkId=841361'
        & "$env:SystemRoot\System32\expand.exe" "$d\products.cab" "$d\cat\products.xml" | Out-Null
        [xml]$x = Get-Content "$d\cat\products.xml"
        $f = $x.SelectNodes('//File') | Where-Object { $_.LanguageCode -eq 'fr-fr' -and $_.Architecture -eq 'x64' -and $_.FileName -match 'CLIENTCONSUMER' } | Select-Object -First 1
        "$($f.FileName) $($f.FilePath)"
        curl.exe -sSL --fail --retry 5 -C - -o "$d\w10.esd" $f.FilePath; "code $LASTEXITCODE"
    } -ArgumentList 'D:\vm'
    Set-Content "$repo\config-prive.ini" "COMPTE_ADMIN2=MCIE07`r`nMDP_ADMIN2=Essai-Mcie-2026!`r`nGLPI_SERVEUR=https://127.0.0.1/" -Encoding ASCII
    New-Item -ItemType Directory -Force "$repo\prive" | Out-Null; Set-Content "$repo\prive\glpi-agent-tag.txt" "ESSAI1;Entreprise Essai Un`r`nESSAI2;Entreprise Essai Deux" -Encoding ASCII
    $script = "$repo\tools\Creer-Cle.ps1"; $t = [IO.File]::ReadAllText($script)
    $t2 = $t.Replace("BusType -eq 'USB'", "BusType -eq 'File Backed Virtual'"); if ($t2 -eq $t) { throw 'type de disque introuvable dans Creer-Cle.ps1' }
    [IO.File]::WriteAllText($script, $t2, (New-Object Text.UTF8Encoding $true))
    $cle = 'D:\vm\cle.vhdx'; New-VHD -Path $cle -SizeBytes 29GB -Dynamic | Out-Null
    $disque = Mount-VHD $cle -Passthru | Get-Disk
    Dire 'Creation de la cle de mise a niveau'; $c = [Diagnostics.Stopwatch]::StartNew()
    $pr = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -MiseANiveau -Suivi D:\suivi -DiskNumber $($disque.Number) -TailleDisque $($disque.Size)" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$etat\creation-1.txt" -RedirectStandardError "$etat\creation-1-err.txt"
    $null = $pr.Handle; $ecrit = ''
    while (-not $pr.HasExited) {
        Start-Sleep 5; $s = @{}; try { Get-Content D:\suivi\suivi.txt -Encoding UTF8 -ErrorAction Stop | ForEach-Object { $k, $v = $_.Split('=', 2); $s[$k] = $v } } catch { }
        if ($s.ETAPE -and $s.ETAPE -ne $ecrit) { $ecrit = $s.ETAPE; Dire "   $($s.PCT) % $ecrit" }
    }
    Dire "Cle : code $($pr.ExitCode), $([int]$c.Elapsed.TotalMinutes) min, etat $($s.ETAT) $($s.MESSAGE)"
    if ($pr.ExitCode) { throw 'creation de la cle en echec' }
    $l = (Get-Partition -DiskNumber $disque.Number | Where-Object DriveLetter | Select-Object -First 1).DriveLetter
    Get-ChildItem "${l}:\" -Recurse -File -Force | ForEach-Object { '{0,14:N0}  {1}' -f $_.Length, $_.FullName } | Set-Content "$etat\contenu-cle.txt" -Encoding UTF8
    Dismount-VHD $cle
    Dire 'Windows 10 : attente du telechargement'; Wait-Job $w10 | Out-Null; Dire "Windows 10 : $((Receive-Job $w10) -join ' / ')"
    # Disque du client : Windows 10 Professionnel, deja passe par les questions de depart
    $dd = 'D:\vm\disque.vhdx'; New-VHD -Path $dd -SizeBytes 100GB -Dynamic | Out-Null; $n = (Mount-VHD $dd -Passthru | Get-Disk).Number
    Initialize-Disk $n -PartitionStyle GPT
    $efi = New-Partition -DiskNumber $n -Size 260MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'; $efi | Format-Volume -FileSystem FAT32 -Confirm:$false | Out-Null; $efi | Add-PartitionAccessPath -AccessPath 'S:'
    $win = New-Partition -DiskNumber $n -UseMaximumSize; $win | Format-Volume -FileSystem NTFS -Confirm:$false | Out-Null; $win | Add-PartitionAccessPath -AccessPath 'W:'
    $img = Get-WindowsImage -ImagePath D:\vm\w10.esd | Where-Object ImageName -match '^Windows 10 (Pro|Professionnel)$' | Select-Object -First 1
    Dire "Windows 10 : image $($img.ImageIndex) $($img.ImageName)"
    Expand-WindowsImage -ImagePath D:\vm\w10.esd -Index $img.ImageIndex -ApplyPath W:\ | Out-Null
    W:\Windows\System32\bcdboot.exe W:\Windows /l fr-fr /s S: /f UEFI | Out-Null
    $a = 'processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"'
    New-Item -ItemType Directory -Force W:\Windows\Panther | Out-Null
    Set-Content W:\Windows\Panther\unattend.xml -Encoding UTF8 @"
<?xml version="1.0" encoding="utf-8"?><unattend xmlns="urn:schemas-microsoft-com:unattend"><settings pass="specialize"><component name="Microsoft-Windows-Shell-Setup" $a><ComputerName>PC-CLIENT</ComputerName></component></settings>
<settings pass="oobeSystem"><component name="Microsoft-Windows-International-Core" $a><InputLocale>040c:0000040c</InputLocale><SystemLocale>fr-FR</SystemLocale><UILanguage>fr-FR</UILanguage><UserLocale>fr-FR</UserLocale></component>
<component name="Microsoft-Windows-Shell-Setup" $a xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State"><OOBE><HideEULAPage>true</HideEULAPage><HideOnlineAccountScreens>true</HideOnlineAccountScreens><HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE><ProtectYourPC>3</ProtectYourPC></OOBE>
<UserAccounts><LocalAccounts><LocalAccount wcm:action="add"><Name>$compte</Name><Group>Administrators</Group><Password><Value>$motDePasse</Value><PlainText>true</PlainText></Password></LocalAccount></LocalAccounts></UserAccounts>
<AutoLogon><Enabled>true</Enabled><Username>$compte</Username><LogonCount>9</LogonCount><Password><Value>$motDePasse</Value><PlainText>true</PlainText></Password></AutoLogon></component></settings></unattend>
"@
    Dismount-VHD $dd
    Dire 'Creation de la machine virtuelle'; New-Reseau; New-Machine $cle $dd
    $essai = 0; while ($essai -lt 80) { $essai++; try { $v = Dans-Vm { "$((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version)" }; break } catch { Start-Sleep 10 } }
    Dire "Dans la machine : $v"
    Start-Sleep 60
    # Reglages d'un client : adresse fixe, DNS, lecteur reseau, fichiers, logiciel, fond d'ecran
    Dans-Vm {
        $i = (Get-NetAdapter | Select-Object -First 1).ifIndex; Set-NetIPInterface -InterfaceIndex $i -Dhcp Disabled
        New-NetIPAddress -InterfaceIndex $i -IPAddress 192.168.77.60 -PrefixLength 24 -DefaultGateway 192.168.77.1 | Out-Null; Set-DnsClientServerAddress -InterfaceIndex $i -ServerAddresses 1.1.1.1, 8.8.4.4
        New-Item -ItemType Directory -Force C:\Partage, C:\Users\Client\Documents\Compta, 'C:\Program Files\LogicielMetier' | Out-Null
        Set-Content C:\Users\Client\Documents\Compta\factures.txt 'a garder'; Set-Content 'C:\Program Files\LogicielMetier\metier.exe' 'x'
        New-SmbShare -Name Partage -Path C:\Partage -FullAccess 'Tout le monde' | Out-Null; cmd /c 'net use Z: \\localhost\Partage /persistent:yes 2>&1'
        New-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\LogicielMetier' -Force | New-ItemProperty -Name DisplayName -Value 'Logiciel Metier 5' -Force | Out-Null
    }
    Dire 'Client pret, en attente de commandes'
} catch { Dire "ECHEC : $_ (ligne $($_.InvocationInfo.ScriptLineNumber) : $($_.InvocationInfo.Line.Trim()))" }
Invoke-Commandes $fin
Dire 'Fin de l''essai'; Start-Sleep 40
Stop-Process -Id $rap.Id -Force -ErrorAction SilentlyContinue
