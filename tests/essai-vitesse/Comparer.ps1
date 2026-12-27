# Compare la duree d'une installation avant et apres un changement, sur la meme machine de GitHub : une seule cle, puis une installation par ligne de
# plan.txt ("avant PRO", "apres PRO", "apres CONTRAT"...). "avant" : scripts de la version publiee (BASE). Jamais pour main. Tout est invente.
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = $env:GITHUB_WORKSPACE; $etat = 'D:\etat'; $vm = 'MCIE-ESSAI'; $fin = (Get-Date).AddMinutes(340); $chrono = [Diagnostics.Stopwatch]::StartNew()
$motSecours = 'Essai-Mcie-2026!'   # invente
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
$lignes = @(Get-Content "$PSScriptRoot\plan.txt" | Where-Object { $_ -match '^(avant|apres)\d? (PRO|CONTRAT)' }); $plan = $lignes -join ', '
$base = @(Get-Content "$PSScriptRoot\plan.txt" | Where-Object { $_ -match '^BASE=' })[0].Substring(5).Trim()
$rap = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\Rapporteur.ps1`" -Depot $($env:GITHUB_REPOSITORY)" -PassThru -WindowStyle Hidden
. "$repo\tests\controle\Machine.ps1"
$utf8 = New-Object Text.UTF8Encoding $true; $echecs = @()
# Tient la place de GLPI pour la machine virtuelle : repond « ok », et garde ce que la cle envoie elle-meme
$faux = Start-Job {
    $s = New-Object Net.HttpListener; $s.Prefixes.Add('http://+:8099/'); $s.Start(); $ok = [Text.Encoding]::UTF8.GetBytes('{"status":"ok","expiration":24}')
    while ($true) {
        $c = $s.GetContext(); $lu = (New-Object IO.StreamReader $c.Request.InputStream, ([Text.Encoding]::UTF8)).ReadToEnd()
        if ($lu -match '"versionclient":"MCIE-cle"') { [IO.File]::AppendAllText('D:\suivi\glpi.txt', "$lu`n") }
        $c.Response.ContentType = 'application/json'; $c.Response.OutputStream.Write($ok, 0, $ok.Length); $c.Response.Close()
    }
}

# Processeur et disque de la machine de GitHub, toutes les 5 secondes : dit si une etape attend ou travaille
$mesures = Start-Job {
    Get-Counter -Counter '\Hyper-V Hypervisor Logical Processor(_Total)\% Total Run Time', '\PhysicalDisk(_Total)\Disk Read Bytes/sec', '\PhysicalDisk(_Total)\Disk Write Bytes/sec', '\PhysicalDisk(_Total)\% Idle Time' -SampleInterval 5 -Continuous -ErrorAction SilentlyContinue | ForEach-Object {
        $v = @($_.CounterSamples | ForEach-Object CookedValue)
        [IO.File]::AppendAllText('D:\etat\charge.txt', ('{0:HH:mm:ss} {1:N0} {2:N0} {3:N0} {4:N0}' -f $_.Timestamp, $v[0], ($v[1] / 1MB), ($v[2] / 1MB), $v[3]) + "`n")
    }
}
# Scripts de la cle : ceux de la version publiee, ou ceux de cette branche
function Set-VersionCle([string]$Quoi) {
    $d = "D:\version-$Quoi"
    if (-not (Test-Path $d)) {
        New-Item -ItemType Directory -Force $d | Out-Null
        $ref = if ($Quoi -eq 'avant') { $base } else { $env:GITHUB_SHA }
        Push-Location $repo; git archive --format=zip -o "$d.zip" $ref MCIE/Scripts MCIE/WinPE autounattend.xml; $code = $LASTEXITCODE; Pop-Location
        if ($code) { throw "version $ref introuvable" }
        Expand-Archive "$d.zip" $d -Force
    }
    $x = Mount-VHD $cle -Passthru | Get-Disk; $l = (Get-Partition -DiskNumber $x.Number | Where-Object DriveLetter | Select-Object -First 1).DriveLetter
    Copy-Item "$d\*" "${l}:\" -Recurse -Force; Copy-Item D:\glpi-cle\* "${l}:\MCIE\GLPI" -Force
    # Heure de chaque controle de la verification finale (seulement pour l'essai)
    $v = "${l}:\MCIE\Scripts\Verify.ps1"; $t = [IO.File]::ReadAllText($v); $debut = 'function Check($Categorie, $Nom, $Etat, $Attendu, $Constate) {'
    if (-not $t.Contains($debut)) { throw 'fonction Check introuvable' }
    [IO.File]::WriteAllText($v, $t.Replace($debut, $debut + "`r`n    [IO.File]::AppendAllText('C:\MCIE\Logs\chrono-verif.txt', (Get-Date -Format 'HH:mm:ss.f') + "" `$Categorie : `$Nom`n"")"), $utf8)
    Dire "Cle : scripts $Quoi ($((Get-FileHash "${l}:\MCIE\Scripts\PostInstall.ps1").Hash.Substring(0, 12)), Ask.cmd $((Get-FileHash "${l}:\MCIE\WinPE\Ask.cmd").Hash.Substring(0, 12)))"
    Dismount-VHD $cle
}
function Install-Pc([string]$Quoi, [string]$Client) {
    Remove-Item D:\suivi\glpi.txt -Force -ErrorAction SilentlyContinue
    $disquePc = "D:\vm\$Quoi.vhdx"; New-Machine $cle $disquePc
    Dire "$Quoi : machine virtuelle demarree"
    $lance = $false
    for ($essai = 1; $essai -le 4 -and -not $lance; $essai++) {
        $pret = 0; $limite = (Get-Date).AddMinutes(6)
        while ($pret -lt 3 -and (Get-Date) -lt $limite) { Start-Sleep 10; if ((Save-Ecran "$etat\ecran.jpg") -gt 0.5) { $pret++ } else { $pret = 0 } }
        Start-Sleep 20
        Souris 250 211; Start-Sleep 1; [void](Save-Ecran "$etat\$quoi-entreprises-$essai.jpg")
        if ($Client -eq 'CONTRAT') { Souris 640 325; Start-Sleep 1 }
        else {
            Texte 'menuiserie'; Start-Sleep 1; [void](Save-Ecran "$etat\$quoi-absente-$essai.jpg"); Souris 627 664; Start-Sleep 3; [void](Save-Ecran "$etat\$quoi-relecture-$essai.jpg")
            Start-Sleep 30; [void](Save-Ecran "$etat\$quoi-relue-$essai.jpg"); Souris 640 265; Start-Sleep 1
        }
        if ($essai -gt 1) { Souris 360 380; Vider; Souris 360 482; Vider }
        Souris 360 380; Texte 'Client Essai'; Souris 360 482; Texte 'PC-ESSAI'; Start-Sleep 1
        [void](Save-Ecran "$etat\$quoi-questions-$essai.jpg"); Souris 919 706; Start-Sleep 2; [void](Save-Ecran "$etat\$quoi-confirmation-$essai.jpg"); Souris 742 571
        $limite = (Get-Date).AddMinutes(4)
        while (-not $lance -and (Get-Date) -lt $limite) { Start-Sleep 5; [void](Save-Ecran "$etat\ecran.jpg"); $lance = (Get-Item $disquePc).Length -gt 1GB }
    }
    if (-not $lance) { throw 'l''installation ne demarre pas depuis l''ecran des questions (voir les captures)' }
    Dire 'Installation de Windows commencee'
    $avant = ''; $ligne = ''; $n = 0
    while ($true) {
        Start-Sleep 10
        if ((Get-Date) -gt $fin.AddMinutes(-15)) { throw "l'installation ne se termine pas (derniere etape : $avant)" }
        try { [void](Save-Ecran "$etat\ecran.jpg") } catch { }
        $ligne = try { Dans-Vm { "$(@(Get-ChildItem C:\MCIE\Logs\Rapport*.html -ErrorAction SilentlyContinue).Count)|$(Get-Content C:\MCIE\Logs\mcie.log -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue)" } } catch { '' }
        if ($ligne -and $ligne -ne $avant) { $avant = $ligne; Dire "   $ligne"; $n++; if ($n % 5 -eq 0) { Copy-Item "$etat\ecran.jpg" ("$etat\$quoi-etape-{0:000}.jpg" -f $n) -Force } }
        if ($ligne -match '^[1-9]') { break }
        # La fenetre PowerShell de la fin, cochee au depart, attend le technicien : refermee ici (la seule lancee sans rien apres son nom)
        if ($ligne -match 'attente de sa fermeture') { [void](Save-Ecran "$etat\$quoi-powershell.jpg"); Dans-Vm { Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match 'powershell\.exe"?\s*$' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force } } }
    }
    Start-Sleep 60; [void](Save-Ecran "$etat\$Quoi-fin.jpg")
    $lus = Dans-Vm {
        # Ce que Windows a fait et quand : demarrages, arrets, journaux de son installation
        Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-General'; Id = 12, 13 } -ErrorAction SilentlyContinue | Sort-Object TimeCreated | ForEach-Object { '{0:yyyy-MM-dd HH:mm:ss} {1}' -f $_.TimeCreated, $(if ($_.Id -eq 12) { 'demarrage' } else { 'arret' }) } | Set-Content C:\MCIE\Logs\demarrages.txt
        foreach ($f in 'C:\Windows\Panther\setupact.log', 'C:\Windows\Panther\UnattendGC\setupact.log', 'C:\Windows\Panther\UnattendGC\diagerr.xml') { if (Test-Path $f) { Copy-Item $f ("C:\MCIE\Logs\win-" + ($f -replace '^C:\\Windows\\Panther\\' -replace '\\', '-')) -Force } }
        Get-ChildItem C:\MCIE\Logs -File | Where-Object Length -lt 3MB | ForEach-Object { [pscustomobject]@{ Nom = $_.Name; Octets = [IO.File]::ReadAllBytes($_.FullName) } }
    }
    foreach ($x in $lus) { [IO.File]::WriteAllBytes("$etat\$Quoi-$($x.Nom)", [byte[]]$x.Octets) }
    $rapport = Get-ChildItem "$etat\$Quoi-Rapport-MCIE-*.html" | Sort-Object Name | Select-Object -Last 1
    $texte = [IO.File]::ReadAllText($rapport.FullName)
    foreach ($classe in 'ERREUR', 'ATTENTION') {
        foreach ($m in [regex]::Matches($texte, "<tr class='$classe'>(.*?)</tr>", 'Singleline')) { $t = ([Net.WebUtility]::HtmlDecode(($m.Groups[1].Value -replace '</td>', ' | ' -replace '<[^>]+>', '')) -replace '\s+', ' ').Trim(' ', '|'); Dire "   $classe $t"; if ($classe -eq 'ERREUR') { $script:echecs += "$Quoi : $t" } }
    }
    $pc = Dans-Vm { [pscustomobject]@{ Tag = "$((Get-ItemProperty 'HKLM:\SOFTWARE\GLPI-Agent' -ErrorAction SilentlyContinue).tag)"; Envois = 0 } }
    $envois = @(Get-Content D:\suivi\glpi.txt -Encoding UTF8 -ErrorAction SilentlyContinue)
    Dire "$Quoi : $([regex]::Matches($texte, "<tr class='(OK|ATTENTION|ERREUR)'>").Count) controles, agent GLPI $(if ($pc.Tag) { "TAG $($pc.Tag)" } else { 'absent' }), $($envois.Count) envoi(s) de la cle"
    # OneDrive : pose par Windows a un moment variable. Ce qui le lance, puis ce que donne un simple redemarrage du PC
    $lire = {
        $s = (Get-LocalUser | Where-Object { $_.Enabled -and $_.Name -notin 'MCIE07', 'Administrateur' } | Select-Object -First 1).SID.Value
        "OneDrive present : $(@(Get-Item 'C:\Users\*\AppData\Local\Microsoft\OneDrive\OneDrive.exe', 'C:\Program Files\Microsoft OneDrive\OneDrive.exe' -Force -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FullName) $($_.VersionInfo.ProductVersion)" }) -join ' ; ')"
        "OneDriveSetup.exe de Windows : $((Get-Item C:\Windows\System32\OneDriveSetup.exe, C:\Windows\SysWOW64\OneDriveSetup.exe -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FullName) $($_.VersionInfo.ProductVersion)" }) -join ' ; ')"
        foreach ($c in "HKEY_USERS\$s\Software\Microsoft\Windows\CurrentVersion\Run", "HKEY_USERS\$s\Software\Microsoft\Windows\CurrentVersion\RunOnce", "HKEY_USERS\$s\Software\Microsoft\Windows\CurrentVersion\RunNotification", 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Run') { $k = Get-Item "Registry::$c" -ErrorAction SilentlyContinue; if ($k) { foreach ($n in $k.GetValueNames()) { "$($c -replace '^.*\\') : $n = $($k.GetValue($n))" } } }
        Get-CimInstance Win32_Process -Filter "Name='OneDriveSetup.exe'" | ForEach-Object { "en cours : $($_.CommandLine), depuis $($_.CreationDate)" }
        Get-ChildItem 'C:\Users\*\AppData\Local\Microsoft\OneDrive\setup\logs\*', 'C:\Windows\Temp\OneDrive*', 'C:\Windows\Logs\OneDrive*' -Force -ErrorAction SilentlyContinue | ForEach-Object { "journal : $($_.FullName) $($_.LastWriteTime)" }
        Get-ChildItem C:\Windows\Prefetch\ONEDRIVE* -Force -ErrorAction SilentlyContinue | ForEach-Object { "deja lance : $($_.Name) $($_.CreationTime)" }
    }
    try { Dans-Vm $lire | ForEach-Object { Dire "   fin : $_" } } catch { Dire "   OneDrive non lu : $_" }
    Dans-Vm { Restart-Computer -Force }; Start-Sleep 60
    foreach ($m in 1, 3, 6, 10) { Start-Sleep $(if ($m -eq 1) { 60 } else { 150 }); try { [void](Save-Ecran "$etat\$Quoi-redemarre-$m.jpg"); Dans-Vm $lire | ForEach-Object { Dire "   redemarre, tour $m : $_" } } catch { Dire "   tour $m non lu : $_" } }
    # Tout ce qui a ete regle : registre, services, logiciels, pour comparer les deux versions
    try { $e = Dans-Vm ([scriptblock]::Create([IO.File]::ReadAllText("$listeEtat"))); [IO.File]::WriteAllLines("$etat\$Quoi-etat-pc.txt", [string[]]$e) } catch { Dire "   etat du PC non lu : $_" }
    Stop-VM $vm -TurnOff -Force; Remove-VM $vm -Force; Remove-Item $disquePc -Force
}
$listeEtat = "$PSScriptRoot\Etat-Pc.ps1"
try {
    New-NetFirewallRule -DisplayName 'GLPI de l''essai' -Direction Inbound -Protocol TCP -LocalPort 8099 -Action Allow | Out-Null
    Dire "Comparaison ($plan) sur $((Get-CimInstance Win32_OperatingSystem).Caption), $((Get-CimInstance Win32_Processor).Name)"
    # --- La cle
    Set-Content "$repo\config-prive.ini" "COMPTE_ADMIN2=MCIE07`r`nMDP_ADMIN2=$motSecours`r`nGLPI_SERVEUR=http://192.168.77.1:8099/" -Encoding ASCII
    New-Item -ItemType Directory -Force "$repo\prive" | Out-Null
    Set-Content "$repo\prive\glpi-agent-tag.txt" "ESSAI1;Entreprise Essai Un`r`nESSAI2;Entreprise Essai Deux; SANS CONTRAT" -Encoding ASCII
    # Le disque virtuel joue la cle USB : seul le type de connexion attendu change
    $script = "$repo\tools\Creer-Cle.ps1"; $t = [IO.File]::ReadAllText($script)
    $t2 = $t.Replace("BusType -eq 'USB'", "BusType -eq 'File Backed Virtual'"); if ($t2 -eq $t) { throw 'type de disque introuvable dans Creer-Cle.ps1' }
    [IO.File]::WriteAllText($script, $t2, $utf8)
    $cle = 'D:\vm\cle.vhdx'; New-VHD -Path $cle -SizeBytes 58GB -Dynamic | Out-Null
    $disque = Mount-VHD $cle -Passthru | Get-Disk
    Initialize-Disk -Number $disque.Number -PartitionStyle MBR; $p = New-Partition -DiskNumber $disque.Number -UseMaximumSize -AssignDriveLetter
    Format-Volume -Partition $p -FileSystem exFAT -Confirm:$false | Out-Null
    $pr = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -Edition Pro -Suivi D:\suivi -DiskNumber $($disque.Number) -TailleDisque $($disque.Size)" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$etat\creation.txt" -RedirectStandardError "$etat\creation-erreurs.txt"
    $null = $pr.Handle; $ecrit = ''
    while (-not $pr.HasExited) {
        Start-Sleep 5
        if ((Get-Date) -gt $fin.AddMinutes(-90)) { cmd /c "taskkill /PID $($pr.Id) /T /F >nul 2>&1"; throw 'la creation de la cle n''en finit pas' }
        $s = @{}; try { Get-Content D:\suivi\suivi.txt -Encoding UTF8 -ErrorAction Stop | ForEach-Object { $k, $v = $_.Split('=', 2); $s[$k] = $v } } catch { }
        if ($s.ETAPE -and $s.ETAPE -ne $ecrit) { $ecrit = $s.ETAPE; Dire "   $($s.PCT) % $ecrit" }
    }
    if (Test-Path D:\suivi\avertissements.txt) { Copy-Item D:\suivi\avertissements.txt $etat; Get-Content D:\suivi\avertissements.txt -Encoding UTF8 | ForEach-Object { Dire "   message : $_" } }
    if ($pr.ExitCode) { throw "creation de la cle en echec : $($s.MESSAGE)" }
    $l = (Get-Partition -DiskNumber $disque.Number | Where-Object DriveLetter | Select-Object -First 1).DriveLetter
    $versionCle = "$(Get-Content "${l}:\MCIE\version.txt" -Raw)".Trim(); Dire "Cle creee en $([int]$chrono.Elapsed.TotalMinutes) min : $versionCle"
    # Bouton « Rafraîchir » : la liste a relire est celle de ce depot, avec le jeton de l'essai. Elle a une entreprise de plus que la cle
    if (-not $env:JETON -or -not (Test-Path "${l}:\MCIE\GLPI\tags.txt")) { throw 'liste des entreprises absente de la cle, ou pas de jeton pour la relire' }
    Set-Content "${l}:\MCIE\GLPI\acces.ini" "LISTE=https://api.github.com/repos/$env:GITHUB_REPOSITORY/contents/tests/controle/entreprises-essai.txt?ref=$env:GITHUB_SHA", "TOKEN=$env:JETON" -Encoding ASCII
    Copy-Item "${l}:\MCIE\GLPI" D:\glpi-cle -Recurse   # liste d'origine, remise avant chaque installation (« Rafraîchir » la complete)
    # La machine virtuelle n'a aucune puce connue : quelques pilotes de la cle lui sont donnes comme si c'etait les siens (une carte graphique et dix autres)
    $index = "${l}:\Pilotes\index.txt"; $li = @(Get-Content $index -Encoding ASCII); $vus = @{}
    $choix = @(@($li | Where-Object { $_ -match ';Video[^;]*\.wim' } | Select-Object -First 1) + @($li | Where-Object { $_ -match '\.cab(;|$)' -and -not $vus["$(($_ -split ';')[1])"] -and ($vus["$(($_ -split ';')[1])"] = 1) } | Select-Object -First 10))
    Add-Content $index @($choix | ForEach-Object { $q = $_ -split ';', 2; "MSFT1000;$($q[1])" }) -Encoding ASCII
    foreach ($c in $choix) { $f = ($c -split ';')[1]; Dire "   pilote donne a la machine : $f ($([int]((Get-Item "${l}:\Pilotes\$f").Length / 1MB)) Mo)" }
    Dismount-VHD $cle
    New-Reseau
    foreach ($ligne0 in $lignes) {
        $quoi, $client0 = $ligne0.Split(' ')
        if ((Get-Date) -gt $fin.AddMinutes(-45)) { Dire "$quoi : plus assez de temps"; break }
        Set-VersionCle ($quoi -replace '\d')
        $c0 = $chrono.Elapsed
        try { Install-Pc "$quoi-$client0" $client0; Dire "$quoi $client0 : $([int]($chrono.Elapsed - $c0).TotalMinutes) min" }
        catch {
            $echecs += "$quoi $client0 : $_"; Dire "ECHEC $quoi $client0 : $_ (ligne $($_.InvocationInfo.ScriptLineNumber))"; try { [void](Save-Ecran "$etat\$quoi-$client0-echec.jpg") } catch { }
            try { Stop-VM $vm -TurnOff -Force; Remove-VM $vm -Force } catch { }
        }
    }
} catch { $echecs += "$_"; Dire "ECHEC : $_ (ligne $($_.InvocationInfo.ScriptLineNumber))"; try { [void](Save-Ecran "$etat\echec.jpg") } catch { } }
Dire "Fini : $($echecs.Count) echec(s) $($echecs -join ' ; ')"
Start-Sleep 45   # dernier envoi des journaux
if ($echecs) { exit 1 }
