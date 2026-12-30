# Essai de la cle de mise a niveau, sans personne (essai-complet.yml, client NIVEAU, a la main seulement) : vraie creation de la cle, puis un vrai
# Windows 10 Professionnel dans une machine virtuelle (TPM, demarrage securise), avec les reglages d'un client : adresse IP fixe, DNS, lecteur reseau,
# fichiers et logiciel metier. Le logiciel MISE-A-NIVEAU-WIN11.exe est utilise a la souris comme un technicien : Pro sans contrat, entreprise
# absente de la cle et ajoutee avec « Rafraîchir », Microsoft 365, sans PowerShell a la fin. Puis le rapport et ce qui doit etre garde.
# Controle aussi la separation des cles : la cle de mise a niveau ne demarre pas et n'a rien de l'installation Pro/Famille a sa racine.
# Pieges connus : un Windows 10 tout neuf reclame un redemarrage avant que le logiciel l'accepte ; la cle est retiree apres la copie.
param([int]$Minutes = 335)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$etat = 'D:\etat'; $vm = 'MCIE-ESSAI'; $fin = (Get-Date).AddMinutes($Minutes)
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
. "$PSScriptRoot\Machine.ps1"
# Le compte du client dans le Windows 10 de l'essai (invente), utilise par Dans-Vm
$compte = 'Client'; $compteVm = $compte; $motDePasse = 'Client-2026!'; $motSecours = $motDePasse; $erreurs = @(); $fini = $false
# Tient la place de GLPI pour la machine virtuelle
$faux = Start-Job {
    $s = New-Object Net.HttpListener; $s.Prefixes.Add('http://+:8099/'); $s.Start(); $ok = [Text.Encoding]::UTF8.GetBytes('{"status":"ok","expiration":24}')
    while ($true) {
        $c = $s.GetContext(); $lu = (New-Object IO.StreamReader $c.Request.InputStream, ([Text.Encoding]::UTF8)).ReadToEnd()
        if ($lu -match '"versionclient":"MCIE-cle"') { [IO.File]::AppendAllText('D:\suivi\glpi.txt', "$lu`n") }
        $c.Response.ContentType = 'application/json'; $c.Response.OutputStream.Write($ok, 0, $ok.Length); $c.Response.Close()
    }
}
New-NetFirewallRule -DisplayName 'GLPI de l''essai' -Direction Inbound -Protocol TCP -LocalPort 8099 -Action Allow | Out-Null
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
    Set-Content "$repo\config-prive.ini" "COMPTE_ADMIN2=MCIE07`r`nMDP_ADMIN2=Essai-Mcie-2026!`r`nGLPI_SERVEUR=http://192.168.77.1:8099/" -Encoding ASCII
    New-Item -ItemType Directory -Force "$repo\prive" | Out-Null; Set-Content "$repo\prive\glpi-agent-tag.txt" "ESSAI1;Entreprise Essai Un`r`nESSAI2;Entreprise Essai Deux; SANS CONTRAT" -Encoding ASCII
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
    Dire "Cle : $("$(Get-Content "${l}:\MCIE\version.txt" -Raw)".Trim()), Aide MCIE $(if (Test-Path "${l}:\MCIE\Aide") { 'PRESENT' } else { 'absent' })"
    # Separation des cles : rien qui demarre ni rien de l'installation Pro/Famille a la racine ; Windows dans Windows11, le programme et son reglage
    $intrus = @('bootmgr', 'bootmgr.efi', 'efi', 'boot', 'sources', 'autounattend.xml', 'MCIE\WinPE' | Where-Object { Test-Path "${l}:\$_" })
    $manque = @('MISE-A-NIVEAU-WIN11.exe', 'MCIE\mise-a-niveau.ini', 'Windows11\setup.exe', 'MCIE\Scripts\MiseANiveau.ps1' | Where-Object { -not (Test-Path "${l}:\$_") })
    if (-not (Test-Path "${l}:\Windows11\sources\install.*")) { $manque += 'Windows11\sources\install.*' }
    Dire "Cle de mise a niveau : $(if ($manque -or $intrus) { "manque [$($manque -join ', ')], en trop [$($intrus -join ', ')]" } else { 'complete, rien de la cle Pro/Famille' })"
    if ($intrus) { $erreurs += "sur la cle de mise a niveau : $($intrus -join ', ')" }
    if ($manque) { $erreurs += "cle de mise a niveau incomplete : $($manque -join ', ')" }
    Set-Content "${l}:\MCIE\GLPI\acces.ini" "LISTE=https://api.github.com/repos/$env:GITHUB_REPOSITORY/contents/tests/controle/entreprises-essai.txt?ref=$env:GITHUB_SHA", "TOKEN=$env:JETON" -Encoding ASCII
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
    Dire 'Creation de la machine virtuelle'; New-Reseau; New-Machine $cle $dd -Existant -Tpm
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
        # Volet « Reseau : voulez-vous autoriser les autres PC... » de Windows 10 : il couvrait le logiciel et prenait les clics (echec du 30/12 a 18 h)
        New-Item 'HKLM:\SYSTEM\CurrentControlSet\Control\Network\NewNetworkWindowOff' -Force | Out-Null; Get-NetConnectionProfile | Set-NetConnectionProfile -NetworkCategory Private -ErrorAction SilentlyContinue
        New-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\LogicielMetier' -Force | New-ItemProperty -Name DisplayName -Value 'Logiciel Metier 5' -Force | Out-Null
    }
    Dire 'Client pret'
    # Un Windows tout neuf attend souvent un redemarrage : le logiciel le refuse, a raison
    for ($i = 1; $i -le 4; $i++) {
        try { Dans-Vm { Restart-Computer -Force } } catch { }
        Start-Sleep 60; $attente = $true; $limite = (Get-Date).AddMinutes(6)
        while ($attente -and (Get-Date) -lt $limite) { Start-Sleep 8; $attente = try { Dans-Vm { -not (Get-Process explorer -EA 0) } } catch { $true } }
        Start-Sleep 60
        $attente = try { Dans-Vm { (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') } } catch { $true }
        Dire "Redemarrage $i, encore un a faire : $attente"; if (-not $attente) { break }
    }
    # Le logiciel de mise a niveau, a la souris comme un technicien : Pro, entreprise absente de la cle, « Rafraîchir », Microsoft 365, sans PowerShell a la fin
    Dans-Vm {
        $l = (Get-Volume | Where-Object { $_.DriveLetter -and (Test-Path "$($_.DriveLetter):\MISE-A-NIVEAU-WIN11.exe") }).DriveLetter
        $a = New-ScheduledTaskAction -Execute "${l}:\MISE-A-NIVEAU-WIN11.exe"; $p = New-ScheduledTaskPrincipal -UserId Client -LogonType Interactive -RunLevel Highest
        Register-ScheduledTask essai -Action $a -Principal $p -Force | Out-Null; Start-ScheduledTask essai
    }
    # Premiere ouverture de session parfois longue : attend le bureau, puis la fenetre du logiciel
    $limite = (Get-Date).AddMinutes(8); $la = $false
    while (-not $la -and (Get-Date) -lt $limite) { Start-Sleep 6; $la = try { Dans-Vm { [bool](Get-Process MISE* -EA 0) -and [bool](Get-Process ShellExperienceHost, StartMenuExperienceHost -EA 0) } } catch { $false } }
    Start-Sleep 60; [void](Save-Ecran "$etat\etape-1.jpg"); Dire "   ecran 1 : $(Read-TexteEcran "$etat\etape-1.jpg")"
    Souris 1197 392; Start-Sleep 2
    Souris 304 230; Souris 407 316; Texte 'menuiserie'; Start-Sleep 1; [void](Save-Ecran "$etat\etape-2.jpg")
    Souris 706 587; Start-Sleep 12; [void](Save-Ecran "$etat\etape-3.jpg"); Souris 800 587
    Souris 772 229; Souris 512 458; Start-Sleep 1; [void](Save-Ecran "$etat\etape-4.jpg")
    Souris 875 674; Start-Sleep 5; [void](Save-Ecran "$etat\etape-5.jpg"); Dire "   ecran 5 : $(Read-TexteEcran "$etat\etape-5.jpg")"
    foreach ($y in 575, 562, 549, 536) { Souris 726 $y }
    Start-Sleep 5; [void](Save-Ecran "$etat\etape-6.jpg"); Dire "   ecran 6 : $(Read-TexteEcran "$etat\etape-6.jpg")"
    $limite = (Get-Date).AddMinutes(4); $parti = $false
    while (-not $parti -and (Get-Date) -lt $limite) { Start-Sleep 5; $parti = try { Dans-Vm { Test-Path C:\MCIE-W11 } } catch { $false } }
    if (-not $parti) {
        try { Dire "   dans la machine : $(Dans-Vm { "logiciel ouvert : $(@(Get-Process MISE* -EA 0).Count) ; cle visible : $(@(Get-Volume | Where-Object { $_.DriveLetter -and (Test-Path "$($_.DriveLetter):\MISE-A-NIVEAU-WIN11.exe") }).DriveLetter) ; journal : $(@(Get-Content C:\MCIE\Logs\mise-a-niveau.log, C:\MCIE\Logs\mcie.log -Tail 5 -EA 0) -join ' / ')" })" } catch { }
        throw 'la mise a niveau n''a pas demarre (voir les captures)'
    }
    Dire 'Mise a niveau commencee'; $debut = Get-Date; $avant = ''; $l = ''
    # Tout copie, le logiciel continue depuis C: et attend que la cle soit retiree
    $copie = $false; while (-not $copie -and ((Get-Date) - $debut).TotalMinutes -lt 30) { Start-Sleep 8; [void](Save-Ecran "$etat\ecran.jpg"); $copie = try { Dans-Vm { [bool](Get-Process MISE* -EA 0 | Where-Object { $_.Path -like 'C:\*' }) } } catch { $false } }
    if (-not $copie) { throw 'la copie sur le PC ne finit pas' }
    Start-Sleep 8; [void](Save-Ecran "$etat\etape-7.jpg"); Get-VMHardDiskDrive $vm | Where-Object Path -like '*cle.vhdx' | Remove-VMHardDiskDrive
    Dire "Copie en $([int]((Get-Date) - $debut).TotalMinutes) min, cle retiree"; $dites = @()
    while (((Get-Date) - $debut).TotalMinutes -lt 110) {
        Start-Sleep 12; try { [void](Save-Ecran "$etat\ecran.jpg") } catch { }
        $l = try { Dans-Vm { "$([Environment]::OSVersion.Version.Build)|$(@(Get-ChildItem C:\MCIE\Logs\Rapport*.html -EA 0).Count)|$(Get-Content C:\MCIE\Logs\mcie.log -Tail 1 -Encoding UTF8 -EA 0)" } } catch { '' }
        if ($l -and $l -ne $avant) { $avant = $l; Dire "   $l" }
        if ($l -match '^\d+\|[1-9]') { break }
    }
    if ($l -notmatch '^\d+\|[1-9]') { throw 'pas de rapport de fin' }
    Dire "Rapport present, mise a niveau en $([int]((Get-Date) - $debut).TotalMinutes) min"; Start-Sleep 90; [void](Save-Ecran "$etat\fin.jpg")
    $r = Dans-Vm {
        $x = Get-ChildItem C:\MCIE\Logs\Rapport*.html | Select-Object -Last 1
        [pscustomobject]@{ Rapport = [IO.File]::ReadAllText($x.FullName); Journal = (Get-Content C:\MCIE\Logs\mcie.log -Encoding UTF8) -join "`n"
            Agent = "$((Get-ItemProperty 'HKLM:\SOFTWARE\GLPI-Agent' -EA 0).tag)$(if (Get-Service glpi-agent -EA 0) { ' service' })"
            Aide = "$(@('C:\Program Files\MCIE Aide', 'C:\MCIE\Aide', 'C:\Users\Public\Desktop\Aide MCIE.lnk' | Where-Object { Test-Path $_ }) -join ', ')"
            Restes = "$(@(@(Get-ChildItem C:\MCIE, C:\MCIE-W11 -Recurse -Include tags.*, acces.ini, answers.ini -EA 0) + @(Get-ChildItem 'C:\Program Files\MCIE' -EA 0 | Where-Object Name -ne 'rapport-glpi.json') + @(Get-ScheduledTask 'MCIE-Envoi-GLPI' -EA 0) | ForEach-Object { "$_" }) -join ', ')"
            Reseau = "$((Get-NetIPAddress -AddressFamily IPv4 | Where-Object PrefixOrigin -ne 'WellKnown' | ForEach-Object { "$($_.IPAddress) $($_.PrefixOrigin)" }) -join ', ') / $((Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses).ServerAddresses -join ', ')"
            Garde = "$(Test-Path C:\Users\Client\Documents\Compta\factures.txt) $(Test-Path 'C:\Program Files\LogicielMetier\metier.exe') $(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\LogicielMetier')"
            Windows = "$((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version)" }
    }
    [IO.File]::WriteAllText("$etat\rapport.html", $r.Rapport); [IO.File]::WriteAllText("$etat\mcie.log.txt", $r.Journal); $r.Journal -split "`n" | Where-Object { $_ -match 'ERREUR|ATTENTION|GLPI|AnyDesk|Aide' } | ForEach-Object { Dire "   journal : $_" }
    $lignes = { param($classe) @([regex]::Matches($r.Rapport, "<tr class='$classe'>(.*?)</tr>", 'Singleline') | ForEach-Object { ([Net.WebUtility]::HtmlDecode(($_.Groups[1].Value -replace '</td>', ' | ' -replace '<[^>]+>', '')) -replace '\s+', ' ').Trim(' ', '|') }) }
    foreach ($e in @(& $lignes 'ERREUR')) { Dire "   ERREUR $e"; $erreurs += $e }; foreach ($e in @(& $lignes 'ATTENTION')) { Dire "   ATTENTION $e" }; foreach ($e in @(& $lignes 'OK') -match 'GLPI|Entreprise|Conserv|Client') { Dire "   OK $e" }
    Dire "$($r.Windows) ; agent GLPI : [$($r.Agent)] ; Aide MCIE : [$($r.Aide)] ; restes : [$($r.Restes)] ; reseau : $($r.Reseau) ; fichiers et logiciel du client : $($r.Garde)"
    $envois = @(Get-Content D:\suivi\glpi.txt -Encoding UTF8 -EA 0 | ForEach-Object { $_ | ConvertFrom-Json }); $c = $envois[0].content
    Dire "GLPI : $($envois.Count) envoi(s)$(if ($envois) { " pour $($c.hardware.name), TAG $($envois[0].tag), AnyDesk $(if ($c.remote_mgmt.id) { 'oui' } else { 'non' }), numero $(if ($c.bios.ssn -eq "MCIE-$($c.hardware.uuid)") { 'bon' } else { 'MAUVAIS' }), rapport de $($c.envs[0].val.Length) caracteres" })"
    if ($r.Agent -or $envois.Count -ne 1 -or $envois[0].tag -ne 'ESSAI3' -or $c.hardware.name -ne 'PC-CLIENT' -or -not $c.remote_mgmt.id -or $c.bios.ssn -ne "MCIE-$($c.hardware.uuid)") { $erreurs += 'envoi a GLPI incorrect' }
    if ($r.Aide) { $erreurs += 'Aide MCIE present' }; if ($r.Restes) { $erreurs += "restes : $($r.Restes)" }
    if ($r.Reseau -notmatch '192\.168\.77\.60 Manual' -or $r.Reseau -notmatch '1\.1\.1\.1, 8\.8\.4\.4') { $erreurs += 'reseau du client change' }; if ($r.Garde -ne 'True True True') { $erreurs += 'fichiers ou logiciel du client perdus' }
    $fini = $true; Dire "Resultat : $(if ($erreurs) { "KO : $($erreurs -join ' ; ')" } else { 'OK' })"
} catch {
    Dire "ECHEC : $_ (ligne $($_.InvocationInfo.ScriptLineNumber) : $($_.InvocationInfo.Line.Trim()))"
    try { [void](Save-Ecran "$etat\echec.jpg"); Dire "   ecran a l'echec : $(Read-TexteEcran "$etat\echec.jpg")" } catch { }
}
Remove-Job $faux -Force -ErrorAction SilentlyContinue
Copy-Item "$repo\cache\journaux\*.txt" $etat -ErrorAction SilentlyContinue
Dire "Resultat mise a niveau : $(if ($fini -and -not $erreurs) { 'OK' } else { 'KO' }), $($erreurs.Count) erreur(s)"
Write-Bilan "Essai NIVEAU : $(if ($fini -and -not $erreurs) { 'OK' } else { 'KO' }), $($erreurs.Count) erreur(s)$(if ($erreurs) { ' : ' + ($erreurs -join ' ; ') })" ($fini -and -not $erreurs)
if (-not $fini -or $erreurs) { exit 1 }
exit 0
