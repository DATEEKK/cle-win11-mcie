# Suite de l'essai : Windows 10 du client
$ErrorActionPreference = 'Stop'; $sys = "$env:SystemRoot\System32"
Remove-Item D:\vm\cat -Recurse -Force; New-Item -ItemType Directory -Force D:\vm\cat | Out-Null
curl.exe -sSL --fail -o D:\vm\products.cab 'https://go.microsoft.com/fwlink/?LinkId=841361'
& "$sys\expand.exe" D:\vm\products.cab D:\vm\cat\products.xml | Out-Null
[xml]$x = Get-Content D:\vm\cat\products.xml
$f = $x.SelectNodes('//File') | Where-Object { $_.LanguageCode -eq 'fr-fr' -and $_.Architecture -eq 'x64' -and $_.FileName -match 'CLIENTCONSUMER' } | Select-Object -First 1
Dire "Windows 10 : $($f.FileName) $([math]::Round($f.Size / 1GB, 1)) Go"
curl.exe -sSL --fail --retry 5 -o D:\vm\w10.esd $f.FilePath; if ($LASTEXITCODE) { throw "telechargement : code $LASTEXITCODE" }
Dire 'Windows 10 telecharge'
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
        New-SmbShare -Name Partage -Path C:\Partage -FullAccess (Get-LocalGroup -SID S-1-1-0 -ErrorAction SilentlyContinue).Name -ErrorAction SilentlyContinue | Out-Null
        New-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\LogicielMetier' -Force | New-ItemProperty -Name DisplayName -Value 'Logiciel Metier 5' -Force | Out-Null
    }
    Dire 'Client pret, en attente de commandes'
