# Essai complet, sans personne (.github\workflows\essai-complet.yml, une fois par mois) : vraie creation d'une cle Windows 11 Pro sur un disque virtuel,
# vraie installation dans une machine virtuelle Hyper-V, puis lecture du rapport de fin. Une nouvelle version de Windows peut etre essayee avant d'etre
# validee pour les cles : -Nom 27H2 -Numero 29500.
# Tout est invente (compte de secours, entreprises). Rien de Windows ni d'Office n'est publie : seulement les journaux, le rapport et les captures.
# Une cle Pro : c'est la seule qui a le compte de secours, dont l'essai a besoin pour lire le resultat.
param([string]$Nom, [int]$Numero, [switch]$Publier, [switch]$SansAlerte, [string]$Branche = 'veille', [int]$Minutes = 300)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$etat = 'D:\etat'; $vm = 'MCIE-ESSAI'; $fin = (Get-Date).AddMinutes($Minutes); $chrono = [Diagnostics.Stopwatch]::StartNew()
$motSecours = 'Essai-Mcie-2026!'                                                 # invente : n'existe que dans cette machine virtuelle
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
. "$PSScriptRoot\Machine.ps1"
$utf8 = New-Object Text.UTF8Encoding $true
$ini = Join-Path $repo 'MCIE\config.ini'; $reglages = [IO.File]::ReadAllText($ini)
$nouvelle = [bool]$Nom
if ($nouvelle) {
    if ($Nom -notmatch '^\d\dH\d$' -or $Numero -lt 26300) { throw "version $Nom ($Numero) mal ecrite" }
    [IO.File]::WriteAllText($ini, ($reglages -replace '(?m)^WINDOWS_MAX=\d+', "WINDOWS_MAX=$Numero" -replace '(?m)^WINDOWS_NOM=\w+', "WINDOWS_NOM=$Nom"), (New-Object Text.UTF8Encoding $false))
} else { $Nom = [regex]::Match($reglages, '(?m)^WINDOWS_NOM=(\w+)').Groups[1].Value }
$resultat = 'KO'; $detail = ''
try {
    Dire "Essai de Windows 11 $Nom sur $((Get-CimInstance Win32_OperatingSystem).Caption), $((Get-CimInstance Win32_Processor).Name)"
    # --- La cle
    Set-Content "$repo\config-prive.ini" "COMPTE_ADMIN2=MCIE07`r`nMDP_ADMIN2=$motSecours`r`nGLPI_SERVEUR=https://127.0.0.1/" -Encoding ASCII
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
    if ($nouvelle -and $versionCle -notmatch "(?<!\d)$Numero\.") { throw "la cle ne contient pas la version $Nom ($Numero)" }
    Dismount-VHD $cle

    # --- L'installation. Reponses donnees a l'ecran des questions a la souris (tools\winpe\questions.c, en 1280 x 800) : entreprise (la seconde de la
    # liste, sous contrat : « Contrat » et GLPI suivent tout seuls), nom, nom du PC, continuer, confirmer. Refait si le disque ne se remplit pas : l'ecran a pu tarder a s'afficher.
    New-Reseau
    $disquePc = 'D:\vm\disque.vhdx'; New-Machine $cle $disquePc
    Dire 'Machine virtuelle demarree'
    $lance = $false
    for ($essai = 1; $essai -le 4 -and -not $lance; $essai++) {
        $pret = 0; $limite = (Get-Date).AddMinutes(6)
        while ($pret -lt 3 -and (Get-Date) -lt $limite) { Start-Sleep 10; if ((Save-Ecran "$etat\ecran.jpg") -gt 0.5) { $pret++ } else { $pret = 0 } }
        Start-Sleep 20
        Souris 250 211; Start-Sleep 1; [void](Save-Ecran "$etat\entreprises-$essai.jpg"); Souris 640 325; Start-Sleep 1
        if ($essai -gt 1) { Souris 360 380; Vider; Souris 360 482; Vider }
        Souris 360 380; Texte 'Client Essai'; Souris 360 482; Texte 'PC-ESSAI'; Start-Sleep 1
        [void](Save-Ecran "$etat\questions-$essai.jpg"); Souris 919 706; Start-Sleep 2; [void](Save-Ecran "$etat\confirmation-$essai.jpg"); Souris 742 571
        $limite = (Get-Date).AddMinutes(4)
        while (-not $lance -and (Get-Date) -lt $limite) { Start-Sleep 5; [void](Save-Ecran "$etat\ecran.jpg"); $lance = (Get-Item $disquePc).Length -gt 1GB }
    }
    if (-not $lance) { throw 'l''installation ne demarre pas depuis l''ecran des questions (voir les captures)' }
    Dire 'Installation de Windows commencee'
    $debutPc = $chrono.Elapsed; $avant = ''; $ligne = ''; $n = 0
    while ($true) {
        Start-Sleep 10
        if ((Get-Date) -gt $fin.AddMinutes(-15)) { throw "l'installation ne se termine pas (derniere etape : $avant)" }
        try { [void](Save-Ecran "$etat\ecran.jpg") } catch { }
        $ligne = try { Dans-Vm { "$(@(Get-ChildItem C:\MCIE\Logs\Rapport*.html -ErrorAction SilentlyContinue).Count)|$(Get-Content C:\MCIE\Logs\mcie.log -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue)" } } catch { '' }
        if ($ligne -and $ligne -ne $avant) { $avant = $ligne; Dire "   $ligne"; $n++; if ($n % 5 -eq 0) { Copy-Item "$etat\ecran.jpg" ("$etat\etape-{0:000}.jpg" -f $n) -Force } }
        if ($ligne -match '^[1-9]') { break }
        # La fenetre PowerShell de la fin, cochee au depart, attend le technicien : refermee ici (la seule lancee sans rien apres son nom)
        if ($ligne -match 'attente de sa fermeture') { [void](Save-Ecran "$etat\powershell.jpg"); Dans-Vm { Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match 'powershell\.exe"?\s*$' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force } } }
    }
    Start-Sleep 60; [void](Save-Ecran "$etat\fin.jpg")
    $dureePc = [int]($chrono.Elapsed - $debutPc).TotalMinutes

    # --- Le resultat : journaux, rapport, et ce que le rapport ne dit pas (partition de recuperation)
    $lus = Dans-Vm { Get-ChildItem C:\MCIE\Logs -File | Where-Object Length -lt 3MB | ForEach-Object { [pscustomobject]@{ Nom = $_.Name; Octets = [IO.File]::ReadAllBytes($_.FullName) } } }
    foreach ($x in $lus) { [IO.File]::WriteAllBytes("$etat\pc-$($x.Nom)", [byte[]]$x.Octets) }
    $rapport = Get-ChildItem "$etat\pc-Rapport-MCIE-*.html" | Sort-Object Name | Select-Object -Last 1
    $texte = [IO.File]::ReadAllText($rapport.FullName)
    $lignes = { param($classe) @([regex]::Matches($texte, "<tr class='$classe'>(.*?)</tr>", 'Singleline') | ForEach-Object { ([Net.WebUtility]::HtmlDecode(($_.Groups[1].Value -replace '</td>', ' | ' -replace '<[^>]+>', '')) -replace '\s+', ' ').Trim(' ', '|') }) }
    $erreurs = & $lignes 'ERREUR'; $attentions = & $lignes 'ATTENTION'
    foreach ($e in $erreurs) { Dire "   ERREUR $e" }; foreach ($e in $attentions) { Dire "   ATTENTION $e" }
    $recup = Dans-Vm {
        $p = Get-Partition | Where-Object { $_.GptType -eq '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}' } | Select-Object -First 1
        $libre = ($p | Get-Volume).SizeRemaining; $etatRe = (reagentc.exe /info | Out-String)
        [pscustomobject]@{ Taille = [int]($p.Size / 1MB); Libre = [int]($libre / 1MB); Active = $etatRe -match ':\s+(Enabled|Activ)'; Windows = "$([Environment]::OSVersion.Version.Build) $((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').DisplayVersion)" }
    }
    Dire "Recuperation : $($recup.Taille) Mo, $($recup.Libre) Mo libres, active : $($recup.Active). Windows installe : $($recup.Windows)"
    if (-not $recup.Active) { $erreurs += 'environnement de recuperation inactif' }
    elseif ($recup.Libre -lt 250) { $erreurs += "partition de recuperation presque pleine ($($recup.Libre) Mo libres, Windows en demande 250)" }
    # Le meme rapport, laisse a l'agent GLPI : tous les controles y sont. Rapport.ps1 essaie l'envoi lui-meme
    $confie = Dans-Vm { $f = (Get-ItemProperty 'HKLM:\SOFTWARE\GLPI-Agent' -ErrorAction SilentlyContinue).'additional-content'; if ($f -and (Test-Path $f)) { [IO.File]::ReadAllText($f) } }
    $lu = if ($confie) {
        $gz = New-Object IO.Compression.GZipStream (New-Object IO.MemoryStream (, [Convert]::FromBase64String(($confie | ConvertFrom-Json).content.envs[0].val))), ([IO.Compression.CompressionMode]::Decompress)
        (New-Object IO.StreamReader $gz, ([Text.Encoding]::UTF8)).ReadToEnd() | ConvertFrom-Json
    }
    $attendus = [regex]::Matches($texte, "<tr class='(OK|ATTENTION|ERREUR)'>").Count
    Dire "Rapport pour GLPI : $(@($lu.controles).Count) controles sur $attendus, $(@($lu.durees).Count) etapes, $(@($lu.actions).Count) actions, $("$confie".Length) caracteres"
    if (-not $lu -or @($lu.controles).Count -ne $attendus) { $erreurs += 'rapport pour GLPI absent ou incomplet' }
    # Sans vraie licence, une machine virtuelle n'est jamais activee : ce seul point est normal
    $autres = @($attentions | Where-Object { $_ -notmatch 'Activation Windows' })
    $detail = "cle en $([int]$debutPc.TotalMinutes) min, PC en $dureePc min, $($erreurs.Count) erreur(s)$(if ($erreurs) { ' : ' + ($erreurs -join ' ; ') })$(if ($autres) { ", a voir : $($autres -join ' ; ')" })"
    if (-not $erreurs) { $resultat = 'OK' }
} catch {
    $detail = "$($_.Exception.Message)"
    Dire "ECHEC : $detail (ligne $($_.InvocationInfo.ScriptLineNumber))"
    try { [void](Save-Ecran "$etat\echec.jpg") } catch { }
}
Copy-Item "$repo\cache\journaux\*.txt" $etat -ErrorAction SilentlyContinue
$detail = ($detail -replace '\s+', ' ').Trim(); if ($detail.Length -gt 400) { $detail = $detail.Substring(0, 400) + '...' }
Dire "Resultat : $resultat, $detail"
if ($Publier) {
    . "$PSScriptRoot\Etat.ps1"
    $cleEtat = if ($nouvelle) { 'ESSAI_NOUVEAU' } else { 'ESSAI' }
    Publish-Etat -Branche $Branche -Message "Essai complet $Nom : $resultat" -Changer {
        param($d)
        $l = @(Get-Content "$d\etat.txt" -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -and $_ -notmatch "^$cleEtat=" }) + "$cleEtat=$Nom;$(Get-Date -Format 'yyyy-MM-dd');$resultat;$($detail -replace ';', ',')"
        [IO.File]::WriteAllText("$d\etat.txt", ($l -join "`n") + "`n", (New-Object Text.UTF8Encoding $false))
    }
    if (-not $SansAlerte) {
        if ($nouvelle) { Update-Alerte "Windows 11 $Nom est sorti" @($(if ($resultat -eq 'OK') { "Installée toute seule dans une machine virtuelle : tout est conforme ($detail). Il reste à l'essayer sur un vrai PC avant de la valider pour les clés." } else { "L'essai automatique a échoué : $detail. Les clés restent sur la version d'avant." })) }
        else { Update-Alerte 'Essai complet des clés : échec' @(if ($resultat -ne 'OK') { $detail }) }
    }
}
if ($resultat -ne 'OK') { exit 1 }
