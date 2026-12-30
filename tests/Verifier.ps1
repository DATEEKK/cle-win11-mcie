# Verifications automatiques du depot, sans toucher a un disque ni a une cle. Lance a chaque envoi sur GitHub (.github\workflows\verifications.yml),
# sur un vrai Windows, et a la main : powershell -ExecutionPolicy Bypass -File tests\Verifier.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$script:ko = 0
function Resultat([string]$Nom, [string[]]$Erreurs) {
    if (-not $Erreurs) { Write-Host "OK   $Nom" -ForegroundColor Green; return }
    $script:ko += $Erreurs.Count
    foreach ($e in $Erreurs) { Write-Host "KO   $Nom : $e" -ForegroundColor Red; if ($env:GITHUB_ACTIONS) { Write-Host "::error title=$Nom::$e" } }
}
function Lire([string]$Chemin) { [IO.File]::ReadAllText((Join-Path $repo ($Chemin -replace '\\', [IO.Path]::DirectorySeparatorChar))) }
function Lignes([string]$Chemin) { @((Lire $Chemin) -split "`r?`n" | Where-Object { $_ -and $_ -notmatch '^\s*#' }) }
$fichiers = @(Get-ChildItem $repo -Recurse -File -Force | Where-Object { $_.FullName -notmatch '[\\/](\.git|cache|travail|CLE|VM-TEST|VM-HYPERV|out|prive)[\\/]' })

# Scripts : lisibles par Windows PowerShell 5.1 (sans BOM, il lirait mal les accents)
Resultat 'Scripts PowerShell sans erreur de syntaxe' @(foreach ($f in $fichiers | Where-Object Extension -eq '.ps1') {
    $err = $null; [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$err)
    foreach ($e in $err) { "$($f.Name) ligne $($e.Extent.StartLineNumber) : $($e.Message)" }
})
# Une fonction ecrite dans un "if" n'existe pas quand ce "if" est saute : l'appeler plus loin echouerait, par exemple apres un redemarrage
Resultat 'Fonctions toujours definies avant leur appel' @(foreach ($f in $fichiers | Where-Object { $_.Extension -eq '.ps1' -and $_.FullName -match '[\\/](MCIE|tools)[\\/]' }) {
    $arbre = [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
    $fonctions = @($arbre.FindAll({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] }, $true))
    $appels = @($arbre.FindAll({ param($x) $x -is [Management.Automation.Language.CommandAst] }, $true))
    foreach ($d in $fonctions) {
        $si = $null; $p = $d.Parent
        while ($p -and $p -isnot [Management.Automation.Language.FunctionDefinitionAst]) { if ($p -is [Management.Automation.Language.IfStatementAst]) { $si = $p }; $p = $p.Parent }
        if (-not $si -or $p -or @($fonctions | Where-Object { $_.Name -eq $d.Name }).Count -gt 1) { continue }
        foreach ($a in $appels) { if ($a.GetCommandName() -eq $d.Name -and ($a.Extent.StartOffset -lt $si.Extent.StartOffset -or $a.Extent.StartOffset -gt $si.Extent.EndOffset)) { "$($f.Name) ligne $($a.Extent.StartLineNumber) : $($d.Name) n'est definie que dans le bloc de la ligne $($si.Extent.StartLineNumber)" } }
    }
})
Resultat 'Accents lisibles par Windows' @(foreach ($f in $fichiers | Where-Object { $_.Extension -in '.ps1', '.cs' }) {
    $o = [IO.File]::ReadAllBytes($f.FullName)
    if (-not ($o.Length -ge 3 -and $o[0] -eq 0xEF -and $o[1] -eq 0xBB -and $o[2] -eq 0xBF) -and @($o | Where-Object { $_ -gt 127 } | Select-Object -First 1).Count) { "$($f.Name) : accents sans marque UTF-8" }
})
Resultat 'Fichiers de commandes au format de Windows' @(foreach ($f in $fichiers | Where-Object { $_.Extension -in '.cmd', '.bat' }) {
    $t = [IO.File]::ReadAllText($f.FullName)
    if ($t -match '[^\x00-\x7F]') { "$($f.Name) : caracteres accentues" }
    if ($t -match '(?<!\r)\n') { "$($f.Name) : fins de ligne Linux" }
    # Etiquette appelee mais absente : la fenetre se fermerait sans rien dire
    $etiquettes = @([regex]::Matches($t, '(?m)^\s*(?:echo\s+)?:(\w[\w-]*)') | ForEach-Object { $_.Groups[1].Value })
    foreach ($m in [regex]::Matches($t, '(?im)\b(?:goto\s+:?|call\s+:)([A-Za-z_][\w-]*)')) { if ($m.Groups[1].Value -ne 'eof' -and $m.Groups[1].Value -notin $etiquettes) { "$($f.Name) : etiquette $($m.Groups[1].Value) absente" } }
})
Resultat 'Fichiers XML valides' @(foreach ($f in $fichiers | Where-Object Extension -eq '.xml') { try { $x = New-Object Xml.XmlDocument; $x.Load($f.FullName) } catch { "$($f.Name) : $($_.Exception.Message)" } })
# Office installe depuis la cle (regles de Val) : en francais, sans Access, sans question ; Office 365 sans le nouvel Outlook ; jamais de cle de
# produit dans le depot public (elle vient de config-prive.ini ou de la question du debut)
Resultat 'Office sans Access ni cle' @(foreach ($n in '365', '2021') {
    $x = [xml](Lire "MCIE\Office\office-$n.xml"); $p = $x.Configuration.Add.Product
    $exclus = @($p.ExcludeApp | ForEach-Object { $_.ID })
    if (@($p).Count -ne 1) { "office-$n.xml : un seul produit attendu" }
    if ($exclus -notcontains 'Access') { "office-$n.xml : Access n'est pas exclu" }
    if ($n -eq '365' -and $exclus -notcontains 'OutlookForWindows') { "office-$n.xml : le nouvel Outlook n'est pas exclu" }
    if (@($p.Language | ForEach-Object { $_.ID }) -join ',' -ne 'fr-fr') { "office-$n.xml : langue autre que fr-fr" }
    if ($p.PIDKEY) { "office-$n.xml : cle de produit dans le depot" }
    if ($x.Configuration.Display.Level -ne 'None' -or $x.Configuration.Display.AcceptEULA -ne 'TRUE') { "office-$n.xml : l'installation afficherait une fenetre" }
})

# Listes lues par la creation de la cle
Resultat 'Liste des pilotes' @(
    $vus = @{}
    foreach ($l in Lignes 'MCIE\pilotes.txt') {
        $c = $l.Split(';')
        if ($c.Count -ne 4) { "$l : 4 colonnes attendues"; continue }
        if ($c[0] -notin 'Stockage', 'Wifi', 'Reseau', 'Divers', 'Video') { "$($c[1]) : categorie $($c[0]) inconnue" }
        if ($c[2] -notmatch '^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}(&REV_[0-9A-F]{2})?|ACPI\\[A-Z]{3,4}[0-9A-F]{4}|USB\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}|NVIDIA|AMD)$') { "$($c[1]) : numero de puce $($c[2]) mal ecrit" }
        foreach ($q in "nom $($c[0]) $($c[1])", "puce $($c[2]) $(if ($c[2] -in 'NVIDIA', 'AMD') { $c[1] })") { if ($vus[$q]) { "$q en double" }; $vus[$q] = $true }
        if ($c[2] -notin 'NVIDIA', 'AMD') { try { [void][regex]$c[3] } catch { "$($c[1]) : mot attendu illisible" } }
    }
)
Resultat 'Liste des logiciels' @(foreach ($l in Lignes 'MCIE\apps.txt') { $c = $l.Split(';'); if ($c.Count -lt 7 -or $c[0] -notmatch '^\d+$' -or $c[2] -notin 'fichier', 'winget', 'bitdefender') { "$l : ligne mal ecrite" } })
Resultat 'Fichiers indispensables' @('autounattend.xml', 'CREER-CLE.bat', 'HISTORIQUE.md', 'appli\version.txt', 'appli\MCIE-CLE.exe', 'appli\MCIE-CLE-Setup.exe', 'appli\MISE-A-NIVEAU-WIN11.exe',
    'MCIE\config.ini', 'MCIE\WinPE\Ask.cmd', 'MCIE\WinPE\Reseau.cmd', 'MCIE\WinPE\mcie-boot.cmd', 'MCIE\WinPE\MCIE-Demarrage.exe', 'MCIE\Aide\maj.txt', 'MCIE\Aide\MCIE-Aide.exe', 'MCIE\Aide\MCIE-Aide-Setup.exe', 'MCIE\Transfert\MCIE-Transfert.exe',
    'MCIE\Scripts\PostInstall.ps1', 'MCIE\Scripts\Specialize.ps1', 'MCIE\Scripts\Verify.ps1', 'MCIE\Scripts\Common.ps1' | Where-Object { -not (Test-Path (Join-Path $repo ($_ -replace '\\', [IO.Path]::DirectorySeparatorChar))) } | ForEach-Object { "$_ absent" })
Resultat 'Historique des trois blocs' @(foreach ($p in 'Pro', 'Famille', 'Mise à niveau') { if ((Lire 'HISTORIQUE.md') -notmatch "(?m)^## $p\s*$") { "partie $p absente" } })
Resultat 'Version du logiciel' @(
    $source = [regex]::Match((Lire 'tools\app\McieCle.cs'), 'AssemblyVersion\("(\d+\.\d+\.\d+)').Groups[1].Value
    $publiee = (Lire 'appli\version.txt').Trim()
    if ($source -ne $publiee) { "source $source, version publiee $publiee" }
)
# Mises a jour : ce que Windows Update propose, tel qu'il le presente (releve sur un vrai Windows 11 le 23/12/2026), et ce que l'installation doit en faire
Resultat 'Tri des mises a jour' @(
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('MCIE\Scripts\Common.ps1' -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    . ([scriptblock]::Create(($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-McieMisesAJour' }, $true) | Select-Object -First 1).Extent.Text))
    . ([scriptblock]::Create(($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and "$($n.Left)" -eq '$Global:McieMotifDefender' }, $true) | Select-Object -First 1).Extent.Text))
    function Write-McieLog { }
    function Get-McieConfig { @{ WINDOWS_NOM = '26H2' } }; function Get-McieReg { '26H2' }
    $essaisFaits = @{ 'f' = 3; 'g' = 3; 'g-ok' = 3 }
    function Read-McieIni { $essaisFaits }
    $maj = { param($id, $type, $titre, $kb, $question) [pscustomobject]@{ Identity = [pscustomobject]@{ UpdateID = $id }; Type = $type; Title = $titre; BrowseOnly = $false; DriverClass = 'System'; MaxDownloadSize = 1; KBArticleIDs = @($kb); Categories = @(); InstallationBehavior = [pscustomobject]@{ CanRequestUserInput = $question } } }
    $proposees = @(
        (& $maj 'a' 2 'INTEL - System - 10.1.30.4' @() $true), (& $maj 'b' 2 'Advanced Micro Devices, Inc driver update for AMD SMBus' @() $true),
        (& $maj 'c' 1 'Mise a jour pour Microsoft Defender Antivirus plateforme anti-programme malveillant - Ko4052623' '4052623' $false),
        (& $maj 'd' 1 'Mise a jour pour Windows Security platform - KB5007651' '5007651' $false),
        (& $maj 'e' 1 'Mise a jour de la selection disjointe pour Microsoft Defender Antivirus - 2267602 Ko' '2267602' $false),
        (& $maj 'f' 1 'Mise a jour refusee' '1' $false), (& $maj 'g' 1 'Mise a jour reposee' '2' $false), (& $maj 'h' 1 'Logiciel qui pose une question' '3' $true),
        # Versions de Windows : pas plus recente que celle de config.ini. Une mise a jour du mois de la version en place est prise
        (& $maj 'i' 1 'Windows 11, version 27H2' '5000001' $false), (& $maj 'j' 1 'Mise a jour de fonctionnalites vers Windows 11, version 27H2' '5000002' $false),
        (& $maj 'k' 1 'Windows 11, version 26H2' '5000003' $false), (& $maj 'l' 1 '2026-12 Mise a jour cumulative pour Windows 11, version 26H2 pour les systemes x64 (KB5000004)' '5000004' $false),
        (& $maj 'm' 1 '2026-12 .NET Framework 4.8.1 pour Windows 11, version 26H2 et Windows 11, version 27H2 (KB5000005)' '5000005' $false))
    $chercheur = [pscustomobject]@{} | Add-Member ScriptMethod Search { param($c) [pscustomobject]@{ ResultCode = 2; Updates = $(if ($c -match 'Optional') { @() } else { $proposees }) } } -PassThru
    $r = Get-McieMisesAJour ([pscustomobject]@{} | Add-Member ScriptMethod CreateUpdateSearcher { $chercheur } -PassThru)
    # Defender (definitions et plateforme) : jamais dans la boucle des mises a jour, a part avec une limite de temps, et sans bloquer le rapport
    $lu = @{}; foreach ($x in $r) { $lu[$x.Id] = "$(if ($x.Defender) { 'Defender a part' } elseif ($x.Bloquee) { 'laissee' } else { 'a installer' })$(if (-not $x.Importante -and -not $x.Defender) { ', du jour' } elseif ($x.Importante -and $x.Defender) { ', importante' })$(if ($x.DejaInstallee) { ', deja installee' })" }
    $voulu = @{ a = 'a installer'; b = 'a installer'; c = 'Defender a part'; d = 'a installer'; e = 'Defender a part'; f = 'laissee'; g = 'laissee, deja installee'; h = 'laissee'; i = $null; j = $null; k = 'a installer'; l = 'a installer'; m = 'a installer' }
    foreach ($k in $voulu.Keys | Sort-Object) { if ($lu[$k] -ne $voulu[$k]) { "$(($proposees | Where-Object { $_.Identity.UpdateID -eq $k }).Title) : $($lu[$k]) au lieu de $($voulu[$k])" } }
)
# Une seule version de Windows validee, dans config.ini : la creation des cles, les PC et le logiciel la lisent la
Resultat 'Version de Windows validee' @(
    $c = @{}; foreach ($l in Lignes 'MCIE\config.ini') { $k, $v = $l.Split('=', 2); $c[$k] = $v }
    if ($c.AIDE_MCIE -notin 'OUI', 'NON') { "AIDE_MCIE=$($c.AIDE_MCIE) : OUI ou NON" }
    if ($c.WINDOWS_MAX -notmatch '^\d{5}$' -or $c.WINDOWS_NOM -notmatch '^\d\dH\d$') { "WINDOWS_MAX=$($c.WINDOWS_MAX), WINDOWS_NOM=$($c.WINDOWS_NOM)" }
    foreach ($f in $fichiers | Where-Object { $_.FullName -match '[\\/](MCIE|tools)[\\/]' -and $_.Extension -in '.ps1', '.cs', '.cmd', '.c' }) {
        $n = 0; foreach ($l in [IO.File]::ReadAllLines($f.FullName)) { $n++; if ($l -notmatch '^\s*(#|//|rem )' -and ($l -replace '\s//.*$') -match '(?<!\d)26300(?!\d)|[''"]26H2[''"]') { "$($f.Name) ligne $n : version ecrite en dur" } }
    }
)
# Ce que Windows retire ou change : un outil supprime (wmic), ou une page Internet lue avec Internet Explorer (sans -UseBasicParsing), qui demande
# maintenant une confirmation a l'ecran et bloquerait l'installation
Resultat 'Rien de ce que Windows retire' @(foreach ($f in $fichiers | Where-Object { $_.Extension -eq '.ps1' -and $_.FullName -match '[\\/](MCIE|tools|controle)[\\/]' }) {
    $arbre = [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
    foreach ($a in $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.CommandAst] }, $true)) {
        $nom = "$($a.GetCommandName())"
        if ($nom -eq 'Invoke-WebRequest' -and -not @($a.CommandElements | Where-Object { $_ -is [Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'UseBasicParsing' })) { "$($f.Name) ligne $($a.Extent.StartLineNumber) : Invoke-WebRequest sans -UseBasicParsing" }
        if ($nom -match '^(wmic|bitsadmin|dsget)(\.exe)?$|^Get-WmiObject$') { "$($f.Name) ligne $($a.Extent.StartLineNumber) : $nom n'existe plus partout" }
    }
})
# Commandes de Windows qui peuvent attendre sans fin (point de restauration et cliches instantanes, disques derriere certains pilotes RAID, travail
# en arriere-plan) : jamais directement dans les scripts du PC, seulement dans un PowerShell a part arrete au bout d'un temps (Start-McieAPart)
Resultat 'Rien qui attend sans limite' @(foreach ($f in $fichiers | Where-Object { $_.Extension -eq '.ps1' -and $_.FullName -match '[\\/]MCIE[\\/]Scripts[\\/]' }) {
    $arbre = [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
    foreach ($a in $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.CommandAst] }, $true)) {
        $nom = "$($a.GetCommandName())"
        if ($f.Name -eq 'Specialize.ps1' -and $nom -eq 'Remove-AppxProvisionedPackage') { continue }   # avant la premiere session : ni Store, ni autre travail sur les applications
        if ($nom -notmatch '^(Checkpoint-Computer|Enable-ComputerRestore|Disable-ComputerRestore|Get-ComputerRestorePoint|vssadmin(\.exe)?|Update-MpSignature|Get-MpComputerStatus|Start-Job|Wait-Job|Receive-Job|Remove-Job|Stop-Job|Start-Service|Restart-Service|Get-PhysicalDisk|Get-Disk|Get-Partition|Get-Volume|Get-AppxPackage|Remove-AppxPackage|Remove-AppxProvisionedPackage)$') { continue }
        $p = $a.Parent; $aPart = $false
        while ($p -and -not $aPart) { $aPart = $p -is [Management.Automation.Language.ScriptBlockExpressionAst] -and $p.Parent -is [Management.Automation.Language.CommandAst] -and $p.Parent.GetCommandName() -eq 'Start-McieAPart'; $p = $p.Parent }
        if (-not $aPart) { "$($f.Name) ligne $($a.Extent.StartLineNumber) : $nom en direct (peut attendre sans fin : Start-McieAPart)" }
    }
    # Lecture WMI : toujours avec une limite de temps (-OperationTimeoutSec) ou a part
    foreach ($a in $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.CommandAst] -and "$($x.GetCommandName())" -in 'Get-CimInstance', 'Invoke-CimMethod' }, $true)) {
        $p = $a.Parent; $aPart = $false
        while ($p -and -not $aPart) { $aPart = $p -is [Management.Automation.Language.ScriptBlockExpressionAst] -and $p.Parent -is [Management.Automation.Language.CommandAst] -and $p.Parent.GetCommandName() -eq 'Start-McieAPart'; $p = $p.Parent }
        if (-not $aPart -and -not @($a.CommandElements | Where-Object { $_ -is [Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'OperationTimeoutSec' })) { "$($f.Name) ligne $($a.Extent.StartLineNumber) : $($a.GetCommandName()) sans -OperationTimeoutSec" }
    }
})
# Ce PowerShell a part : sa sortie est rendue, et il est arrete (avec ce qu'il a lance) une fois son temps passe, sans attendre plus
Resultat 'Commande arretee au bout de son temps' @(& {
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('MCIE\Scripts\Common.ps1' -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    foreach ($nom in 'Start-McieAPart', 'Wait-McieAPart') { . ([scriptblock]::Create(($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $nom }, $true) | Select-Object -First 1).Extent.Text)) }
    function Write-McieLog { }
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    $r = Start-McieAPart "'debut'; `$Nom; Start-Sleep 60; 'fin'" 5 @{ Nom = "l'essai ‘é’" }
    if ($r.Fini -or $r.Sortie -ne "debut`r`nl'essai ‘é’" -or $chrono.Elapsed.TotalSeconds -gt 30) { "bloque : fini $($r.Fini), sortie [$($r.Sortie)], $([int]$chrono.Elapsed.TotalSeconds) s" }
    $r = Start-McieAPart "'ok'; throw 'panne'" 60
    if (-not $r.Fini -or $r.Code -ne 1 -or $r.Sortie -notmatch '(?s)^ok.*ERREUR\|panne$') { "erreur : fini $($r.Fini), code $($r.Code), sortie [$($r.Sortie)]" }
    # Pas lancee du tout (antivirus, dossier en lecture seule) : une erreur, pas un delai depasse
    $r = Wait-McieAPart @{ P = $null; Erreur = 'refuse'; Sortie = 'absent.txt'; Script = 'absent.ps1'; Limite = (Get-Date).AddSeconds(5); Secondes = 5 } 5 -Laisser
    if (-not $r.Fini -or $r.Code -ne 1 -or $r.Sortie -ne 'ERREUR|refuse') { "pas lancee : fini $($r.Fini), code $($r.Code), sortie [$($r.Sortie)]" }
})
# Mises a jour de Defender : jamais dans la boucle ni dans l'installation d'avance (elle a bloque 15 minutes une installation), seulement a part
Resultat 'Defender a part des mises a jour' @(foreach ($n in 'PostInstall.ps1', 'Precharger-Maj.ps1') {
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ("MCIE\Scripts\$n" -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    foreach ($b in $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.ScriptBlockExpressionAst] -and $x.Extent.Text -match '-not \$_\.Bloquee' }, $true)) {
        if ($b.Extent.Text -notmatch '-not \$_\.Defender') { "$n ligne $($b.Extent.StartLineNumber) : tri des mises a jour sans -not `$_.Defender" }
    }
})
# Lignes du rapport ajoutees a la fin (Defender, point de restauration termine par Windows) : enregistrees avant que Verify.ps1 lise actions.csv
Resultat 'Rapport complet a la fin' @(& {
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('MCIE\Scripts\PostInstall.ps1' -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    $notent = @('Add-Action') + @($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Body.Extent.Text -match '\bAdd-Action\b' }, $true) | ForEach-Object Name)
    $appels = @($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $false) | Where-Object { $p = $_.Parent; while ($p -and $p -isnot [Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; -not $p })
    $verify = @($appels | Where-Object { $_.InvocationOperator -eq 'Ampersand' -and $_.CommandElements[0].Extent.Text -match 'Verify\.ps1' })[-1]
    if (-not $verify) { 'appel de Verify.ps1 introuvable'; return }
    $enregistre = @($appels | Where-Object { $_.GetCommandName() -eq 'Export-Csv' -and $_.Extent.StartOffset -lt $verify.Extent.StartOffset })[-1]
    foreach ($a in $appels | Where-Object { $notent -contains $_.GetCommandName() -and $_.Extent.StartOffset -gt $enregistre.Extent.StartOffset -and $_.Extent.StartOffset -lt $verify.Extent.StartOffset }) {
        "PostInstall.ps1 ligne $($a.Extent.StartLineNumber) : $($a.GetCommandName()) apres le dernier Export-Csv, absent du rapport"
    }
})
# Installation d'une mise a jour refusee parce que Windows en installe deja une autre (0x80240016) : on attend son tour, sans compter un
# echec ; si Windows attend un redemarrage, il est demande tout de suite ; une vraie erreur n'est pas retentee sans fin.
Resultat 'Mise a jour refusee puis reprise' @(& {
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('MCIE\Scripts\Common.ps1' -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    . ([scriptblock]::Create(($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Install-McieMaj' }, $true) | Select-Object -First 1).Extent.Text))
    function Write-McieLog { }; function Add-McieEssai { }; function Start-McieGarde { }; function Stop-McieGarde { }; function Test-McieGardeEpuisee { [bool]$etat.Epuisee }
    function Start-Sleep { $etat.Attente++ }
    function New-Object { param([string]$ComObject) if ($ComObject -like '*SystemInfo') { [pscustomobject]@{ RebootRequired = $etat.Redemarrer } } else { [pscustomobject]@{} | Add-Member ScriptMethod Add { param($m) 0 } -PassThru } }
    $occupe = -2145124330; $refus = -2147024891
    foreach ($cas in @(@{ Nom = 'occupe deux fois'; Suite = $occupe, $occupe, 0; Voulu = 'True False 3 essais 2 attentes' }, @{ Nom = 'redemarrage attendu'; Suite = @($occupe); Redemarrer = $true; Voulu = 'False True 1 essais 0 attentes' },
            @{ Nom = 'toujours occupe'; Suite = @($occupe) * 30; Voulu = 'False False 19 essais 18 attentes' }, @{ Nom = 'vraie erreur'; Suite = $refus, 0; Voulu = 'False False 1 essais 0 attentes' },
            @{ Nom = 'garde-temps epuise (4 blocages) : rien n''est lance, rien n''attend'; Suite = @(0); Epuisee = $true; Voulu = 'False False 0 essais 0 attentes' })) {
        $etat = @{ N = 0; Attente = 0; Redemarrer = [bool]$cas.Redemarrer; Suite = @($cas.Suite); Epuisee = [bool]$cas.Epuisee }
        $installeur = [pscustomobject]@{ Updates = $null; ForceQuiet = $false } | Add-Member ScriptMethod Install {
            $h = $etat.Suite[$etat.N]; $etat.N++
            [pscustomobject]@{ ResultCode = $(if ($h) { 4 } else { 2 }); RebootRequired = $false; H = $h } | Add-Member ScriptMethod GetUpdateResult { param($i) [pscustomobject]@{ HResult = $this.H } } -PassThru
        } -PassThru
        $r = Install-McieMaj ([pscustomobject]@{} | Add-Member ScriptMethod CreateUpdateInstaller { $installeur } -PassThru) ([pscustomobject]@{ Id = 'x'; Titre = 'Essai'; Pilote = $false; Maj = [pscustomobject]@{ IsDownloaded = $true } })
        $lu = "$($r.Ok) $($r.Redemarrage) $($etat.N) essais $($etat.Attente) attentes"
        if ($lu -ne $cas.Voulu) { "$($cas.Nom) : $lu au lieu de $($cas.Voulu)" }
    }
})
# Rapport de fin envoye dans GLPI : lu par le plugin MCIE, qui attend exactement ces listes. Une seule ligne reste une liste, un journal
# demesure est laisse de cote plutot que d'empecher l'inventaire du PC
Resultat 'Rapport pour GLPI' @(
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('MCIE\Scripts\Common.ps1' -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    . ([scriptblock]::Create(($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'ConvertTo-McieRapportGlpi' }, $true) | Select-Object -First 1).Extent.Text))
    $hasard = New-Object Random 1; $long = -join (1..90000 | ForEach-Object { [char]$hasard.Next(33, 126) })
    foreach ($detail in 'installé', $long) {
        $val = ConvertTo-McieRapportGlpi ([ordered]@{ v = 1; controles = @(, @('Systeme', 'Edition', 'OK', '', 'é " \ <b>')); durees = @(); actions = @(, @('Aide', 1, $detail)) })
        if ($val -isnot [string] -or $val -notmatch '^[A-Za-z0-9+/=]+$' -or $val.Length -gt 50000) { "variable de $("$val".Length) caracteres" ; continue }
        $gz = New-Object IO.Compression.GZipStream (New-Object IO.MemoryStream (, [Convert]::FromBase64String($val))), ([IO.Compression.CompressionMode]::Decompress)
        $lu = (New-Object IO.StreamReader $gz, ([Text.Encoding]::UTF8)).ReadToEnd()
        $actions = if ($detail -eq $long) { '[]' } else { '[["Aide",1,"installé"]]' }
        $r = $lu | ConvertFrom-Json
        if (-not $lu.Contains('"controles":[["Systeme","Edition","OK","",') -or $r.controles[0][4] -ne 'é " \ <b>' -or -not $lu.Contains('"durees":[]') -or -not $lu.Contains("`"actions`":$actions")) { $lu.Substring(0, [Math]::Min(200, $lu.Length)) }
    }
)
# Ecran de progression : chaque mode demande par PostInstall.ps1 est connu de Progression.cs, et chaque fichier ecrit par un bouton de l'ecran
# (« Continuer sans Internet », « Passer ») est lu par PostInstall.ps1. Sinon l'ecran resterait plein ecran devant une fenetre a utiliser.
Resultat 'Ecran de progression et PostInstall accordes' @(
    $ecran = Lire 'MCIE\Scripts\Progression.cs'; $post = Lire 'MCIE\Scripts\PostInstall.ps1'
    $arbre = [Management.Automation.Language.Parser]::ParseInput($post, [ref]$null, [ref]$null)
    foreach ($c in $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Set-McieProgression' }, $true)) {
        $m = @($c.CommandElements)[4]
        if ($m -is [Management.Automation.Language.StringConstantExpressionAst] -and $m.Value -and $ecran -notmatch "mode == `"$([regex]::Escape($m.Value))`"") { "mode $($m.Value) inconnu de Progression.cs (PostInstall.ps1 ligne $($c.Extent.StartLineNumber))" }
    }
    foreach ($f in @([regex]::Matches($ecran, 'Path\.Combine\(dossier, "([\w-]+\.txt)"\)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)) { if (-not $post.Contains("'$f'")) { "$f (ecran de progression) jamais lu par PostInstall.ps1" } }
)
# Office 365 (PostInstall.ps1, etape 10 a) : Word s'ouvre, le technicien se connecte lui-meme, puis l'installation reprend. Elle ne reste jamais
# bloquee : bouton « Passer », Word ferme, pas d'Internet, Word qui ne s'ouvre pas, personne pendant 2 h. Rien sans Office 365 ou deja fait.
Resultat 'Connexion Microsoft 365 jamais bloquante' @(& {
    $texte = Lire 'MCIE\Scripts\PostInstall.ps1'
    $i = $texte.IndexOf('# ---------------------------------------------------------------- 10 a.'); $j = $texte.IndexOf('# ---------------------------------------------------------------- 10 bis.')
    if ($i -lt 0 -or $j -lt $i) { 'etape 10 a introuvable dans PostInstall.ps1'; return }
    $bloc = [scriptblock]::Create($texte.Substring($i, $j - $i))
    $McieLogs = Join-Path ([IO.Path]::GetTempPath()) "mcie-365-$PID"
    function Get-Date { param([string]$Format) $d = ([datetime]'2026-12-30').AddSeconds($s.T); if ($Format) { $d.ToString($Format) } else { $d } }
    function Start-Sleep { param([double]$Seconds) $s.T += $Seconds; if ($s.Passer -and $s.T -ge $s.Passer) { Set-Content (Join-Path $McieLogs 'office365-passer.txt') 'x' }; if ($s.FermeA -and $s.T -ge $s.FermeA) { $s.Word = $false }; if ($s.OuvertA -and $s.T -ge $s.OuvertA -and -not $s.Ouvert) { $s.Word = $s.Ouvert = $true } }
    function Get-ItemProperty { [pscustomobject]@{ '(default)' = (Join-Path $McieLogs 'WINWORD.EXE') } }
    function Test-McieInternet { -not $s.SansInternet }
    function Set-McieProgression { }; function Save-McieReprise { }; function Write-McieLog { }; function Start-McieEtape { }; function Start-Process { }
    function Add-Action($Etape, $Ok, $Detail) { $s.Action = "$Ok" }
    function Start-McieCommeClient { $s.Word = -not $s.WordMuet }
    function Get-Process { if ($s.Word) { [pscustomobject]@{ Name = 'WINWORD' } | Add-Member ScriptMethod CloseMainWindow { $s.Word = $false } -PassThru } }
    function Stop-Process { $s.Word = $false }
    function Get-McieCompte365 { $c = $null -ne $s.ConnecteA -and $s.T -ge $s.ConnecteA; [pscustomobject]@{ Licences = [int]($c -or $s.LicenceSeule); Comptes = [int]$c; Adresses = @(if ($c) { 'client@exemple.fr' }); Connecte = $c } }
    try {
        foreach ($cas in @(@{ Nom = 'connexion apres 3 min'; S = @{ ConnecteA = 180 }; Voulu = 'CONNECTE True, Word ferme, 3 min' },
                @{ Nom = 'bouton Passer'; S = @{ Passer = 60 }; Voulu = 'PASSE True, Word ferme, 1 min' }, @{ Nom = 'Word ferme sans connexion'; S = @{ FermeA = 120 }; Voulu = 'FERME True, Word ferme, 2 min' },
                @{ Nom = 'pas d''Internet'; S = @{ SansInternet = $true }; Voulu = 'SANS_INTERNET True, Word ferme, 10 min' }, @{ Nom = 'pas d''Internet ni d''ecran'; S = @{ SansInternet = $true }; SansEcran = $true; Voulu = 'SANS_INTERNET True, Word ferme, 0 min' },
                @{ Nom = 'Word ne s''ouvre pas'; S = @{ WordMuet = $true }; Voulu = 'ERREUR False, Word ferme, 15 min' }, @{ Nom = 'Word ouvert a la main apres 2 essais'; S = @{ WordMuet = $true; OuvertA = 400; ConnecteA = 600 }; Voulu = 'CONNECTE True, Word ferme, 10 min' },
                @{ Nom = 'licence sans compte lisible, Word ferme'; S = @{ LicenceSeule = $true; FermeA = 240 }; Voulu = 'CONNECTE True, Word ferme, 4 min' },
                @{ Nom = 'personne pendant 2 h'; S = @{ }; Voulu = 'DELAI True, Word ferme, 120 min' },
                @{ Nom = 'deja connecte (reprise)'; S = @{ ConnecteA = 0 }; Voulu = 'CONNECTE True, Word ferme, 0 min' }, @{ Nom = 'deja fait avant une coupure'; S = @{ }; Fait = $true; Voulu = 'PASSE , Word ferme, 0 min' },
                @{ Nom = 'Office 2021'; S = @{ }; Office = '2021'; Voulu = ' , Word ferme, 0 min' }, @{ Nom = 'mise a niveau'; S = @{ }; SurPlace = $true; Voulu = ' , Word ferme, 0 min' },
                @{ Nom = 'Office 365 en echec (deja dans le rapport)'; S = @{ }; Rate = $true; Voulu = ' , Word ferme, 0 min' })) {
            Remove-Item $McieLogs -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $McieLogs | Out-Null; Set-Content (Join-Path $McieLogs 'WINWORD.EXE') 'x'
            if ($cas.Fait) { Set-Content (Join-Path $McieLogs 'office365.ini') 'STATUT=PASSE' }
            $s = @{ T = 0.0; Word = $false; Action = '' } + $cas.S
            $a = @{ OFFICE = $(if ($cas.Office) { $cas.Office } else { '365' }); POWERSHELL = 'OUI' }; $surPlace = [bool]$cas.SurPlace; $etat = @{}
            $results = @(if ($cas.Rate) { [pscustomobject]@{ Etape = 'Office 365'; Ok = $false; Detail = 'code 30015' } })
            $ecranProgression = if (-not $cas.SansEcran) { [pscustomobject]@{ HasExited = $false } }
            & $bloc
            $lu = "$(@(Get-Content (Join-Path $McieLogs 'office365.ini') -ErrorAction SilentlyContinue) -match '^STATUT=' -replace '^STATUT=') $($s.Action), Word $(if ($s.Word) { 'ouvert' } else { 'ferme' }), $([int][Math]::Floor($s.T / 60)) min"
            if ($lu -ne $cas.Voulu) { "$($cas.Nom) : $lu au lieu de $($cas.Voulu)" }
        }
    } finally { Remove-Item $McieLogs -Recurse -Force -ErrorAction SilentlyContinue }
})
# Rapport (Verify.ps1) : le compte Microsoft 365 n'est jamais une erreur, et une licence presente veut dire Office active
Resultat 'Rapport Office 365 jamais en erreur' @(& {
    $texte = Lire 'MCIE\Scripts\Verify.ps1'
    $i = $texte.IndexOf('# Office 365 : compte connecte dans Word'); $j = $texte.IndexOf("Check-App 'AnyDesk'")
    if ($i -lt 0 -or $j -lt $i) { 'controle « Office 365 : compte » introuvable dans Verify.ps1'; return }
    $bloc = [scriptblock]::Create($texte.Substring($i, $j - $i))
    function Check($Categorie, $Nom, $Etat) { $script:etat = $Etat }
    $McieLogs = [IO.Path]::GetTempPath(); $surPlace = $false; $installed = @('Microsoft 365 Apps pour les entreprises - fr-fr'); $a = @{ OFFICE = '365' }
    foreach ($cas in @(@{ L = 1; C = 1; Voulu = 'OK' }, @{ L = 1; C = 0; Voulu = 'OK' }, @{ L = 0; C = 1; Voulu = 'ATTENTION' }, @{ L = 0; C = 0; Voulu = 'ATTENTION' },
            @{ L = 0; C = 0; I = 'CONNECTE'; Voulu = 'OK' }, @{ L = 0; C = 0; I = 'ERREUR'; Voulu = 'ATTENTION' })) {
        function Get-McieCompte365 { [pscustomobject]@{ Licences = $cas.L; Comptes = $cas.C; Adresses = @(if ($cas.C) { 'client@exemple.fr' }); Connecte = $cas.L -and $cas.C } }
        function Read-McieIni { @{ STATUT = $cas.I; DETAIL = 'detail'; DATE = '30/12/2026' } }
        $script:etat = ''; & $bloc
        if ($script:etat -ne $cas.Voulu) { "licence $($cas.L), compte $($cas.C), office365.ini $($cas.I) : $($script:etat) au lieu de $($cas.Voulu)" }
    }
})
# Office 2021 sans Internet a l'etape Reseau : la cle donnee au debut (effacee avec answers.ini a la fin) est posee avant la fin, et activee si
# Internet est revenu
Resultat 'Cle Office 2021 jamais perdue' @(& {
    $texte = Lire 'MCIE\Scripts\PostInstall.ps1'
    $i = $texte.IndexOf('# Office 2021 : cle donnee au debut mais pas entree'); $j = $texte.IndexOf('# ---------------------------------------------------------------- 10 bis.')
    if ($i -lt 0 -or $j -lt $i) { 'reprise de la cle Office 2021 introuvable dans PostInstall.ps1'; return }
    $bloc = [scriptblock]::Create($texte.Substring($i, $j - $i))
    function Set-McieProgression { }; function Test-McieInternet { $cas.Net }
    function Set-McieCleOffice { param($Cle, [switch]$SansActiver) $script:appel = "$Cle $(if ($SansActiver) { 'sans activer' } else { 'activee' })"; '' }
    function Add-Action($Etape, $Ok, $Detail) { $script:action = "$Ok" }
    $surPlace = $false; $a = @{ OFFICE = '2021' }; $cleOffice = 'CLE'
    foreach ($cas in @(@{ D = 'pas d''Internet : entrer la cle dans Word, Fichier > Compte'; Net = $true; Voulu = 'CLE activee True' },
            @{ D = 'pas d''Internet : entrer la cle dans Word, Fichier > Compte'; Net = $false; Voulu = 'CLE sans activer False' }, @{ D = 'Entree et activee'; Ok = $true; Net = $true; Voulu = ' ' })) {
        $results = @([pscustomobject]@{ Etape = 'Cle Office 2021'; Ok = [bool]$cas.Ok; Detail = $cas.D }); $script:appel = ''; $script:action = ''
        & $bloc
        if ("$($script:appel) $($script:action)" -ne $cas.Voulu) { "$($cas.D), Internet $($cas.Net) : '$($script:appel) $($script:action)' au lieu de '$($cas.Voulu)'" }
    }
})
# Puces lues dans les pilotes : ce que contient l'index de la cle, compare par Ask.cmd aux puces du PC. Un composant de la carte mere (ACPI)
# doit y etre, sinon son pilote irait sur tous les PC ; un numero commun a tous les PC (PNP) n'y est jamais.
Resultat 'Puces lues dans les pilotes' @(
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('tools\Creer-Cle.ps1' -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    foreach ($nom in 'Get-PucesPilote', 'Get-IdsPilote') { . ([scriptblock]::Create(($arbre.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $nom }, $true) | Select-Object -First 1).Extent.Text)) }
    $essai = Join-Path ([IO.Path]::GetTempPath()) "mcie-puces-$PID"
    try {
        foreach ($categorie in 'Divers', 'Video') {
            $dossier = Join-Path (Join-Path $essai $categorie) 'Pilote'; New-Item -ItemType Directory -Force $dossier | Out-Null
            [IO.File]::WriteAllText((Join-Path $dossier 'puces.txt'), $(if ($categorie -eq 'Video') { "VEN_8086&DEV_46A6;ancien.inf`r`n" } else { "VEN_8086&DEV_0000;ancien.inf`r`n" }))
            [IO.File]::WriteAllText((Join-Path $dossier 'essai.inf'), "[Std]`r`n%A%=A,PCI\VEN_8086&DEV_7A84`r`n%B%=B,PCI\VEN_8086&DEV_7A84&SUBSYS_12345678`r`n%C%=C,pci\ven_1022&dev_790b&subsys_11112222`r`n%D%=D,ACPI\AMDI0030`r`n%E%=E,ACPI\VEN_INTC&DEV_1099`r`n%F%=F,ACPI\INT34BB`r`nACPI\INT34C6Desc=x`r`n%G%=G,ACPI\PNP0C0A`r`n")
            $lu = @(Get-IdsPilote $dossier | Sort-Object) -join ' '; $relu = @(Get-IdsPilote $dossier | Sort-Object) -join ' '
            $voulu = @($(if ($categorie -eq 'Video') { 'VEN_8086&DEV_46A6' } else { 'AMDI0030', 'INT34BB', 'INTC1099', 'VEN_1022&DEV_790B&SUBSYS_11112222', 'VEN_8086&DEV_7A84' }) | Sort-Object) -join ' '
            if ($lu -ne $voulu -or $relu -ne $voulu) { "$categorie : $lu, puis $relu, au lieu de $voulu" }
        }
    } finally { Remove-Item $essai -Recurse -Force -ErrorAction SilentlyContinue }
)
# Debut de l'installation (Pro et Famille) : memes noms de compte refuses en mode texte (Ask.cmd) et sur l'ecran (questions.c),
# et Windows n'est copie que si W: et S: sont sur le disque choisi
Resultat 'Debut de l''installation coherent' @(
    $ask = Lire 'MCIE\WinPE\Ask.cmd'; $ecran = Lire 'tools\winpe\questions.c'
    $texte = @([regex]::Match($ask, 'for %%r in \(([^)]*)\)').Groups[1].Value -split '\s+' | Where-Object { $_ -and $_ -notmatch '!' })
    $graphique = @([regex]::Matches([regex]::Match($ecran, 'pris\[\] = \{([^}]*)\}').Groups[1].Value, 'L"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
    if (-not $texte -or -not $graphique) { 'listes des noms reserves introuvables' }
    elseif (Compare-Object $texte $graphique) { "noms reserves differents : Ask.cmd ($($texte -join ' ')), questions.c ($($graphique -join ' '))" }
    if ($ask -notmatch '(?m)^call :PARTS_OK' -or $ask -notmatch '(?m)^if not defined PARTS_OK call :ECHEC') { 'Ask.cmd ne verifie plus que W: et S: sont sur le disque choisi' }
)

# Creation de la cle : jamais le disque de Windows ou de MCIE-CLE ; avant d'effacer la cle (formatage ou mise a jour), son contenu est controle
# et son dossier Rapports mis de cote
Resultat 'Rien d''efface a tort par la creation de cle' @(
    $cc = Lire 'tools\Creer-Cle.ps1'
    foreach ($effacer in 'Clear-Disk -Number', 'Clear-Cle $letter $plan') {
        $fin = $cc.IndexOf($effacer)
        if ($fin -lt 0) { "« $effacer » introuvable dans Creer-Cle.ps1"; continue }
        foreach ($x in @{ Motif = '$usb.IsBoot -or $usb.IsSystem'; Quoi = 'refus du disque de Windows ou de MCIE-CLE' }, @{ Motif = 'Fichiers de la clé incomplets'; Quoi = 'controle du contenu' }, @{ Motif = 'Copy-Rapports "$l`:\Rapports"'; Quoi = 'mise de cote du dossier Rapports' }) {
            $i = $cc.IndexOf($x.Motif); if ($i -lt 0 -or $i -gt $fin) { "$($x.Quoi) absent ou apres « $effacer »" }
        }
    }
)

# Le depot est public
$secrets = 'ghp_[A-Za-z0-9]{20}', 'github_pat_[A-Za-z0-9_]{20}', '-----BEGIN [A-Z ]*PRIVATE KEY', '(?m)^\s*(WIFI_MDP|MDP_ADMIN2|CLE_WINDOWS|CLE_OFFICE2021|LIEN_BITDEFENDER\w*|GLPI_SERVEUR)[ \t]*=[ \t]*[^\s#;$''")]'
Resultat 'Aucun secret dans le depot' @(foreach ($f in $fichiers | Where-Object { $_.Extension -in '.ps1', '.cs', '.c', '.ini', '.txt', '.md', '.xml', '.cmd', '.bat', '.sh', '.py', '.nsi', '.yml' -and $_.Name -notin 'Verifier.ps1', 'config-prive.ini' }) {
    $t = [IO.File]::ReadAllText($f.FullName); foreach ($s in $secrets) { if ($t -cmatch $s) { "$($f.Name) : ressemble a $($s.Substring(0, [Math]::Min(18, $s.Length)))" } }
})

# Sous Windows : les logiciels se compilent avec le compilateur fourni avec Windows, comme l'ecran de progression sur le PC du client
$csc = "$env:WINDIR" + '\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if ($env:WINDIR -and (Test-Path $csc)) {
    $sortie = Join-Path ([IO.Path]::GetTempPath()) "mcie-verif-$PID"; New-Item -ItemType Directory -Force $sortie | Out-Null
    $r = '/r:System.Windows.Forms.dll', '/r:System.Drawing.dll', '/r:System.Management.dll', '/r:System.Security.dll', '/r:System.Xml.dll', '/r:System.Web.Extensions.dll'
    foreach ($a in @('MCIE-CLE', 'tools\app\*.cs', 'MCIE\Scripts\Verre.cs'), @('MCIE-Aide', 'tools\aide\*.cs', 'tools\app\Socle.cs', 'MCIE\Scripts\Verre.cs'), @('MISE-A-NIVEAU', 'tools\miseaniveau\*.cs', 'tools\app\Socle.cs', 'MCIE\Scripts\Verre.cs'), @('MCIE-Transfert', 'tools\transfert\*.cs', 'tools\app\Socle.cs', 'MCIE\Scripts\Verre.cs')) {
        $texte = & $csc /nologo /target:winexe "/out:$sortie\$($a[0]).exe" $r ($a[1..9] | Where-Object { $_ } | ForEach-Object { Join-Path $repo $_ })
        Resultat "Compilation de $($a[0])" @(if ($LASTEXITCODE) { $texte | Where-Object { $_ -match 'error' } })
    }
    foreach ($f in @('tools\Fat32.cs', ''), @('tools\Arret.cs', ''), @('MCIE\Scripts\Verre.cs', 'MCIE\Scripts\Progression.cs')) {
        $err = @(); $sources = @($f | Where-Object { $_ } | ForEach-Object { Join-Path $repo $_ })
        try { Add-Type -IgnoreWarnings -ReferencedAssemblies System.Windows.Forms, System.Drawing -Path $sources } catch { $err = @("$($_.Exception.Message)") }
        Resultat "Compilation de $($f -join ' ')" $err
    }
    # C# de Icones.ps1 (compile par Add-Type sur le PC du client) ; mise a niveau : les icones ajoutees ne vont jamais sur une icone du client
    [IO.File]::WriteAllText("$sortie\Icones.cs", [regex]::Match((Lire 'MCIE\Scripts\Icones.ps1'), "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value)
    $texte = & $csc /nologo /target:library "/out:$sortie\Icones.dll" /r:System.Windows.Forms.dll /r:System.Drawing.dll "$sortie\Icones.cs"
    Resultat 'Compilation du C# de Icones.ps1' @(if ($LASTEXITCODE) { $texte | Where-Object { $_ -match 'error' } })
    if (-not $LASTEXITCODE) {
        Add-Type -Path "$sortie\Icones.dll"
        $pt = { param($x, $y) $p = New-Object McPoint; $p.X = $x; $p.Y = $y; $p }
        $places = [Collections.Generic.List[McPoint]]::new(); foreach ($c in (0, 0), (0, 1), (1, 0)) { $places.Add((& $pt $c[0] $c[1])) }
        $vide = [Collections.Generic.List[McPoint]]::new(); $client = [Collections.Generic.List[McPoint]]::new(); $client.Add((& $pt 4 905))
        $d = @([McieIcones]::Decalage($places, $vide, (& $pt 0 800), (& $pt 75 100), 20), [McieIcones]::Decalage($places, $client, (& $pt 0 800), (& $pt 75 100), 20), [McieIcones]::Decalage($places, $client, (& $pt 0 800), (& $pt 75 100), 2))
        Resultat 'Mise a niveau : icones ajoutees a cote de celles du client' @(if ("$d" -ne '0 1 -1') { "places obtenues : $d (attendu : 0 1 -1)" })
    }
    Remove-Item $sortie -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:ko) { Write-Host "`n$script:ko probleme(s)" -ForegroundColor Red; exit 1 }
Write-Host "`nTout est bon." -ForegroundColor Green
