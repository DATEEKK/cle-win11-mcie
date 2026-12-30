# Essai de la cle Famille, sans personne (essai-complet.yml, client FAMILLE, a la main seulement) : vraie creation d'une cle Windows 11 Famille sur un
# disque virtuel, vraie installation dans une machine virtuelle Hyper-V, puis lecture du disque du PC, machine eteinte (Famille n'a pas de compte de
# secours, et son compte n'a pas de mot de passe : PowerShell Direct ne peut pas y entrer).
# Controle aussi la separation des cles : rien de MCIE07, de GLPI ni de la mise a niveau sur la cle Famille ni sur le PC installe.
# Tout est invente. La case « PowerShell à la fin » est decochee ici (personne pour fermer la fenetre) : elle est essayee par l'essai Pro.
param([int]$Minutes = 300)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$etat = 'D:\etat'; $vm = 'MCIE-ESSAI'; $fin = (Get-Date).AddMinutes($Minutes); $chrono = [Diagnostics.Stopwatch]::StartNew()
$motSecours = 'Essai-Mcie-2026!'                                                 # invente : ne doit PAS arriver sur la cle Famille
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
. "$PSScriptRoot\Machine.ps1"
$utf8 = New-Object Text.UTF8Encoding $true
$reglages = [IO.File]::ReadAllText((Join-Path $repo 'MCIE\config.ini'))
$Nom = [regex]::Match($reglages, '(?m)^WINDOWS_NOM=(\w+)').Groups[1].Value
$resultat = 'KO'; $detail = ''; $erreurs = @()
# Le disque du PC, machine eteinte : rend la lettre de la partition Windows
function Open-DisquePc([string]$Vhd) {
    $d = Mount-VHD $Vhd -Passthru | Get-Disk
    $w = Get-Partition -DiskNumber $d.Number | Where-Object { $_.Type -eq 'Basic' -or $_.GptType -eq '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}' } | Sort-Object Size -Descending | Select-Object -First 1
    if (-not $w.DriveLetter) { $w | Add-PartitionAccessPath -AssignDriveLetter; $w = Get-Partition -DiskNumber $d.Number -PartitionNumber $w.PartitionNumber }
    return $w.DriveLetter
}
try {
    Dire "Essai de Windows 11 $Nom Famille, sur $((Get-CimInstance Win32_OperatingSystem).Caption), $((Get-CimInstance Win32_Processor).Name)"
    # --- La cle. La configuration privee contient un compte de secours et un serveur GLPI : la cle Famille ne doit garder ni l'un ni l'autre
    Set-Content "$repo\config-prive.ini" "COMPTE_ADMIN2=MCIE07`r`nMDP_ADMIN2=$motSecours`r`nGLPI_SERVEUR=http://192.168.77.1:8099/" -Encoding ASCII
    New-Item -ItemType Directory -Force "$repo\prive" | Out-Null
    Set-Content "$repo\prive\glpi-agent-tag.txt" "ESSAI1;Entreprise Essai Un`r`nESSAI2;Entreprise Essai Deux; SANS CONTRAT" -Encoding ASCII
    $script = "$repo\tools\Creer-Cle.ps1"; $t = [IO.File]::ReadAllText($script)
    $t2 = $t.Replace("BusType -eq 'USB'", "BusType -eq 'File Backed Virtual'"); if ($t2 -eq $t) { throw 'type de disque introuvable dans Creer-Cle.ps1' }
    [IO.File]::WriteAllText($script, $t2, $utf8)
    $cle = 'D:\vm\cle.vhdx'; New-VHD -Path $cle -SizeBytes 58GB -Dynamic | Out-Null
    $disque = Mount-VHD $cle -Passthru | Get-Disk
    Initialize-Disk -Number $disque.Number -PartitionStyle MBR; $p = New-Partition -DiskNumber $disque.Number -UseMaximumSize -AssignDriveLetter
    Format-Volume -Partition $p -FileSystem exFAT -Confirm:$false | Out-Null
    $pr = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -Edition Famille -Suivi D:\suivi -DiskNumber $($disque.Number) -TailleDisque $($disque.Size)" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$etat\creation.txt" -RedirectStandardError "$etat\creation-erreurs.txt"
    $null = $pr.Handle; $ecrit = ''; $s = @{}
    while (-not $pr.HasExited) {
        Start-Sleep 5
        if ((Get-Date) -gt $fin.AddMinutes(-90)) { cmd /c "taskkill /PID $($pr.Id) /T /F >nul 2>&1"; throw 'la creation de la cle n''en finit pas' }
        $s = @{}; try { Get-Content D:\suivi\suivi.txt -Encoding UTF8 -ErrorAction Stop | ForEach-Object { $k, $v = $_.Split('=', 2); $s[$k] = $v } } catch { }
        if ($s.ETAPE -and $s.ETAPE -ne $ecrit) { $ecrit = $s.ETAPE; Dire "   $($s.PCT) % $ecrit" }
    }
    if (Test-Path D:\suivi\avertissements.txt) { Copy-Item D:\suivi\avertissements.txt $etat; Get-Content D:\suivi\avertissements.txt -Encoding UTF8 | ForEach-Object { Dire "   message : $_" } }
    if ($pr.ExitCode) { throw "creation de la cle en echec : $($s.MESSAGE)" }
    $l = (Get-Partition -DiskNumber $disque.Number | Where-Object DriveLetter | Select-Object -First 1).DriveLetter
    Get-ChildItem "${l}:\" -Recurse -File -Force | ForEach-Object { '{0,14:N0}  {1}' -f $_.Length, $_.FullName } | Set-Content "$etat\contenu-cle.txt" -Encoding UTF8
    $versionCle = "$(Get-Content "${l}:\MCIE\version.txt" -Raw)".Trim(); Dire "Cle creee en $([int]$chrono.Elapsed.TotalMinutes) min : $versionCle"
    Dire "Demarrage de la cle : $(Get-DemarrageCle "${l}:\")"
    # Separation des cles : la cle Famille demarre, a son image et rien du compte de secours, de GLPI ni de la mise a niveau
    $iniCle = [IO.File]::ReadAllText("${l}:\MCIE\config.ini")
    $manque = @('efi\boot\bootx64.efi', 'boot\bcd', 'boot\boot.sdi', 'sources\boot.wim', 'autounattend.xml', 'MCIE\Scripts\PostInstall.ps1' | Where-Object { -not (Test-Path "${l}:\$_") })
    if (-not (Test-Path "${l}:\sources\install.*")) { $manque += 'sources\install.*' }
    if ($manque) { $erreurs += "cle Famille incomplete : $($manque -join ', ')" }
    $intrus = @('MCIE\GLPI', 'MISE-A-NIVEAU-WIN11.exe', 'Windows11', 'MCIE\mise-a-niveau.ini', 'MCIE\Scripts\MiseANiveau.ps1' | Where-Object { Test-Path "${l}:\$_" })
    if ($iniCle -notmatch '(?m)^EDITION=Famille') { $intrus += 'EDITION n''est pas Famille' }
    if ($iniCle -match '(?m)^MDP_ADMIN2=\S' -or $iniCle -match [regex]::Escape($motSecours)) { $intrus += 'mot de passe du compte de secours' }
    if ($iniCle -match '(?m)^GLPI_SERVEUR=\S') { $intrus += 'serveur GLPI' }
    if ($intrus) { $erreurs += "sur la cle Famille : $($intrus -join ', ')" }
    Dire "Cle Famille : $(if ($manque -or $intrus) { "manque [$($manque -join ', ')], en trop [$($intrus -join ', ')]" } else { 'complete, rien de Pro ni de la mise a niveau' })"
    Dismount-VHD $cle

    # --- L'installation. Ecran des questions de la cle Famille (tools\winpe\questions.c, 1280 x 800, echelle 1,176) : pas de client, nom,
    # nom du PC, PowerShell decoche, continuer, puis « Effacer et installer Windows » (la feuille est plus basse sans la ligne Client).
    New-Reseau
    $disquePc = 'D:\vm\disque.vhdx'; New-Machine $cle $disquePc
    Dire 'Machine virtuelle demarree'
    $lance = $false
    for ($essai = 1; $essai -le 4 -and -not $lance; $essai++) {
        $pret = 0; $limite = (Get-Date).AddMinutes(6)
        while ($pret -lt 3 -and (Get-Date) -lt $limite) { Start-Sleep 10; if ((Save-Ecran "$etat\ecran.jpg") -gt 0.5) { $pret++ } else { $pret = 0 } }
        Start-Sleep 20
        if ($essai -gt 1) { Souris 364 222; Vider; Souris 364 328; Vider }
        Souris 364 222; Texte 'Client Essai'; Souris 364 328; Texte 'PC-ESSAI'; Start-Sleep 1
        if ($essai -eq 1) { Souris 242 432 }            # PowerShell a la fin : decoche (la case garde son etat si l'ecran revient)
        Start-Sleep 1; [void](Save-Ecran "$etat\questions-$essai.jpg"); Souris 919 706; Start-Sleep 2; [void](Save-Ecran "$etat\confirmation-$essai.jpg"); Souris 742 558
        $limite = (Get-Date).AddMinutes(4)
        while (-not $lance -and (Get-Date) -lt $limite) { Start-Sleep 5; [void](Save-Ecran "$etat\ecran.jpg"); $lance = (Get-Item $disquePc).Length -gt 1GB }
    }
    if (-not $lance) { throw 'l''installation ne demarre pas depuis l''ecran des questions (voir les captures)' }
    Dire 'Installation de Windows commencee'
    $debutPc = $chrono.Elapsed; $n = 0; $calme = 0; $blanc = 0; $lectures = 0; $lu = $null; $prochaine = (Get-Date).AddMinutes(25)
    # La fin se voit de l'exterieur : rapport ouvert (ecran surtout blanc) ou machine au repos. On eteint alors proprement et on lit le disque ;
    # si le rapport n'y est pas encore, la machine repart (l'installation reprend toute seule apres un redemarrage).
    while (-not $lu) {
        Start-Sleep 20
        if ((Get-Date) -gt $fin.AddMinutes(-10)) { throw 'l''installation ne se termine pas (voir les captures)' }
        try { [void](Save-Ecran "$etat\ecran.jpg") } catch { }
        $n++; if ($n % 15 -eq 0) { Copy-Item "$etat\ecran.jpg" ("$etat\etape-{0:000}.jpg" -f ($n / 15)) -Force -ErrorAction SilentlyContinue }
        $cpu = (Get-VM $vm).CPUUsage
        if ($cpu -lt 4) { $calme++ } else { $calme = 0 }
        if ($script:blancs -gt 0.35 -and $cpu -lt 4) { $blanc++ } else { $blanc = 0 }
        if ((Get-Date) -lt $prochaine -or ($blanc -lt 3 -and $calme -lt 30)) { continue }
        $lectures++; Dire "   lecture du disque $lectures (processeur $cpu %, ecran blanc a $([int](100 * $script:blancs)) %)"
        [void](Save-Ecran "$etat\avant-lecture-$lectures.jpg")
        try { Stop-VM $vm -Force -ErrorAction Stop } catch { Dire "   arret : $_"; Stop-VM $vm -TurnOff -Force }
        $c = Open-DisquePc $disquePc
        try {
            $r = @(Get-ChildItem "${c}:\MCIE\Logs\Rapport*.html" -ErrorAction SilentlyContinue | Sort-Object Name)
            Dire "   $(Get-Content "${c}:\MCIE\Logs\mcie.log" -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue)"
            # Office 365 : Word attend que quelqu'un se connecte a son compte, personne ici. Comme le bouton « Passer » : l'etape est notee faite,
            # et l'installation reprend apres le redemarrage de la machine
            # Tests du son et de la camera : personne pour les faire, notes « passes » (la machine reprend apres l'etape)
            if (-not $r -and -not (Test-Path "${c}:\MCIE\Logs\tests-materiel.ini") -and (Select-String -LiteralPath "${c}:\MCIE\Logs\mcie.log" -Pattern 'Tests du son, du casque et de la camera : attente' -SimpleMatch -Quiet -ErrorAction SilentlyContinue)) {
                Set-Content "${c}:\MCIE\Logs\tests-materiel.ini" 'HAUTPARLEURS=PASSE', 'CASQUE=PASSE', 'CAMERA=PASSE', "DATE=$(Get-Date -Format 'dd/MM/yyyy HH:mm')" -Encoding UTF8
                Dire '   Tests du son et de la camera : passes (personne pour les faire)'
            }
            if (-not $r -and -not (Test-Path "${c}:\MCIE\Logs\office365.ini") -and (Select-String -LiteralPath "${c}:\MCIE\Logs\mcie.log" -Pattern 'Compte Microsoft 365 : attente' -SimpleMatch -Quiet -ErrorAction SilentlyContinue)) {
                Set-Content "${c}:\MCIE\Logs\office365.ini" 'STATUT=PASSE', 'COMPTE=', 'DETAIL=passe par l''essai automatique, personne pour se connecter', "DATE=$(Get-Date -Format 'dd/MM/yyyy HH:mm')" -Encoding UTF8
                Dire '   Office 365 : connexion passee (personne pour se connecter)'
            }
            if ($r -or $lectures -ge 4) {
                Get-ChildItem "${c}:\MCIE\Logs" -File | Where-Object Length -lt 3MB | ForEach-Object { Copy-Item $_.FullName "$etat\pc-$($_.Name)" }
                $lu = [pscustomobject]@{
                    Rapport = if ($r) { [IO.File]::ReadAllText($r[-1].FullName) } else { '' }
                    # Pas « MCIE07 » seul : il est aussi dans les adresses mail de config.ini (contrat@mcie07.com)
                    Secours = @(Get-ChildItem "${c}:\Windows\Panther\unattend*.xml", "${c}:\MCIE\*.ini" -ErrorAction SilentlyContinue | Select-String -Pattern 'COMPTE_ADMIN2=MCIE07', '>MCIE07<', $motSecours -SimpleMatch -List | ForEach-Object { $_.Path })
                    Glpi = @('Program Files\GLPI-Agent' | Where-Object { Test-Path "${c}:\$_" })
                    Niveau = @('MCIE-W11', 'MCIE\mise-a-niveau.ini' | Where-Object { Test-Path "${c}:\$_" })
                    Restes = @(Get-ChildItem "${c}:\MCIE" -Recurse -Include tags.*, acces.ini, config-prive* -ErrorAction SilentlyContinue | ForEach-Object Name)
                    Aide = @('Program Files\MCIE Aide', 'MCIE\Aide', 'Users\Public\Desktop\Aide MCIE.lnk' | Where-Object { Test-Path "${c}:\$_" })
                    Recup = [int]((Get-Partition -DiskNumber (Get-VHD $disquePc).DiskNumber | Where-Object { $_.GptType -eq '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}' } | Measure-Object Size -Sum).Sum / 1MB)
                    ReAgent = "$(Get-Content "${c}:\Windows\System32\Recovery\ReAgent.xml" -Raw -ErrorAction SilentlyContinue)"
                }
            }
        } finally { Dismount-VHD $disquePc }
        if (-not $lu) { Start-VM $vm; $calme = 0; $blanc = 0; $prochaine = (Get-Date).AddMinutes(12) }
    }
    $dureePc = [int]($chrono.Elapsed - $debutPc).TotalMinutes
    if (-not $lu.Rapport) { throw 'pas de rapport de fin sur le disque du PC (voir pc-mcie.log)' }
    $texte = $lu.Rapport
    $lignes = { param($classe) @([regex]::Matches($texte, "<tr class='$classe'>(.*?)</tr>", 'Singleline') | ForEach-Object { ([Net.WebUtility]::HtmlDecode(($_.Groups[1].Value -replace '</td>', ' | ' -replace '<[^>]+>', '')) -replace '\s+', ' ').Trim(' ', '|') }) }
    $erreursRapport = @(& $lignes 'ERREUR'); $attentions = @(& $lignes 'ATTENTION')
    foreach ($e in $erreursRapport) { Dire "   ERREUR $e" }; foreach ($e in $attentions) { Dire "   ATTENTION $e" }
    $erreurs += $erreursRapport
    if ($texte -notmatch 'Famille') { $erreurs += 'le rapport ne parle pas de Windows Famille' }
    Dire "PC : recuperation $($lu.Recup) Mo, compte de secours [$($lu.Secours -join ', ')], GLPI [$($lu.Glpi -join ', ')], mise a niveau [$($lu.Niveau -join ', ')], restes [$($lu.Restes -join ', ')]"
    if ($lu.Secours) { $erreurs += "compte de secours sur un PC Famille : $($lu.Secours -join ', ')" }
    if ($lu.Glpi) { $erreurs += "GLPI sur un PC Famille : $($lu.Glpi -join ', ')" }
    if ($lu.Niveau) { $erreurs += "trace de la mise a niveau : $($lu.Niveau -join ', ')" }
    if ($lu.Restes) { $erreurs += "reste sur le PC : $($lu.Restes -join ', ')" }
    if ($reglages -notmatch '(?m)^AIDE_MCIE=OUI' -and $lu.Aide) { $erreurs += "Aide MCIE devait rester de cote : $($lu.Aide -join ', ')" }
    if ($lu.Recup -lt 1000) { $erreurs += "partition de recuperation absente ou trop petite ($($lu.Recup) Mo)" }
    if ($lu.ReAgent -notmatch 'WinreBCD id="\{[0-9a-fA-F]') { $erreurs += 'environnement de recuperation non configure (ReAgent.xml)' }
    $autres = @($attentions | Where-Object { $_ -notmatch 'Activation Windows|Office 365 : compte' })
    $detail = "cle en $([int]$debutPc.TotalMinutes) min, PC en $dureePc min, $($erreurs.Count) erreur(s)$(if ($erreurs) { ' : ' + ($erreurs -join ' ; ') })$(if ($autres) { ", a voir : $($autres -join ' ; ')" })"
    if (-not $erreurs) { $resultat = 'OK' }
} catch {
    $detail = "$($_.Exception.Message)$(if ($erreurs) { ' ; ' + ($erreurs -join ' ; ') })"
    Dire "ECHEC : $detail (ligne $($_.InvocationInfo.ScriptLineNumber))"
    try { [void](Save-Ecran "$etat\echec.jpg"); Dire "   ecran a l'echec : $(Read-TexteEcran "$etat\echec.jpg")" } catch { }
}
Copy-Item "$repo\cache\journaux\*.txt" $etat -ErrorAction SilentlyContinue
$detail = ($detail -replace '\s+', ' ').Trim(); if ($detail.Length -gt 600) { $detail = $detail.Substring(0, 600) + '...' }
Dire "Resultat Famille : $resultat, $detail"
Write-Bilan "Essai FAMILLE : $resultat, $detail" ($resultat -eq 'OK')
if ($resultat -ne 'OK') { exit 1 }
exit 0
