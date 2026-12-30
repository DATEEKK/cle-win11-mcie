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
    $lu = @{}; foreach ($x in $r) { $lu[$x.Id] = "$(if ($x.Bloquee) { 'laissee' } else { 'a installer' })$(if (-not $x.Importante) { ', du jour' })$(if ($x.DejaInstallee) { ', deja installee' })" }
    $voulu = @{ a = 'a installer'; b = 'a installer'; c = 'a installer'; d = 'a installer'; e = 'a installer, du jour'; f = 'laissee'; g = 'laissee, deja installee'; h = 'laissee'; i = $null; j = $null; k = 'a installer'; l = 'a installer'; m = 'a installer' }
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

# Icones du bureau en double (Common.ps1) : une seule par logiciel ou dossier, comparees par leur cible ; une icone du client (mise a niveau,
# bureau dans OneDrive) n'est jamais retiree ; relance, rien ne change. Raccourcis simules d'abord, puis de vrais raccourcis sous Windows.
Resultat 'Icones du bureau sans doublon' @(& {
    $arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo ('MCIE\Scripts\Common.ps1' -replace '\\', [IO.Path]::DirectorySeparatorChar)), [ref]$null, [ref]$null)
    $charger = { param($n) . ([scriptblock]::Create(($arbre.FindAll({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true) | Select-Object -First 1).Extent.Text)) }
    foreach ($n in 'ConvertTo-McieCleBureau', 'Get-McieNomSimple', 'Get-McieIconesBureau', 'Select-McieDoublonsBureau', 'Get-McieDoublonsBureau', 'Remove-McieDoublonsBureau') { . $charger $n }
    . ([scriptblock]::Create(($arbre.FindAll({ param($x) $x -is [Management.Automation.Language.AssignmentStatementAst] -and $x.Left.Extent.Text -eq '$Global:McieIconesSysteme' }, $true) | Select-Object -First 1).Extent.Text))
    function Write-McieLog { }
    function Get-McieReg { param($Chemin, $Nom) $registre[$Nom] }
    function Set-McieReg { param($Chemin, $Nom, $Valeur) $registre[$Nom] = $Valeur }
    function Get-McieAnswers { @{ MODE = $mode } }
    # Raccourci simule : cle, vivant et programme ecrits dans le fichier
    function Get-McieCibleRaccourci([string]$Chemin) { $c = [IO.File]::ReadAllText($Chemin).Split("`t"); [pscustomobject]@{ Cle = $c[0]; Vivant = $c[1] -eq '1'; Exe = $c[2] } }
    $sep = [IO.Path]::DirectorySeparatorChar; $profil = $env:USERPROFILE
    $essai = Join-Path ([IO.Path]::GetTempPath()) "mcie-bureau-$PID"
    $poser = { param($Dossier, $Nom, $Cle, $Vivant = '1', $Exe = '') New-Item -ItemType Directory -Force $Dossier | Out-Null; [IO.File]::WriteAllText((Join-Path $Dossier $Nom), "$Cle`t$Vivant`t$Exe") }
    $reste = { param($Dossier) @(Get-ChildItem -LiteralPath $Dossier -File | ForEach-Object Name | Sort-Object) -join ', ' }
    $cePC = '::{20d04fe0-3aea-1069-a2d8-08002b30309d}'; $excel = 'c:\program files\microsoft office\root\office16\excel.exe|'; $chrome = 'c:\program files\google\chrome\application\chrome.exe|'
    try {
        $env:USERPROFILE = $essai; $McieLogs = Join-Path $essai 'Logs'; New-Item -ItemType Directory -Force $McieLogs | Out-Null
        $bureau = Join-Path $essai 'Desktop'; $public = Join-Path $essai 'Public'
        # 1. Installation neuve (Pro, Famille) apres un transfert de donnees : Public d'abord, Ce PC systeme, raccourcis casses de l'ancien PC
        $mode = ''; $registre = @{ '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = 0 }
        & $poser $public 'Google Chrome.lnk' $chrome; & $poser $public 'Excel.lnk' $excel '1' 'excel.exe|'; & $poser $public 'Outlook.lnk' 'outlook|'; & $poser $public 'Outlook (classique).lnk' 'outlook|'
        & $poser $bureau 'Google Chrome.lnk' $chrome; & $poser $bureau 'Microsoft Excel.lnk' $excel '1' 'excel.exe|'; & $poser $bureau 'Ce PC.lnk' $cePC
        & $poser $bureau 'Excel (ancien PC).lnk' 'c:\program files (x86)\microsoft office\office16\excel.exe|' '0' 'excel.exe|'; & $poser $bureau 'Sauvegarde.lnk' 'dossier|e:\sauvegarde'
        & $poser $bureau 'Vieux logiciel.lnk' 'c:\old\app.exe|' '0' 'app.exe|'; & $poser $bureau 'Documents.lnk' 'dossier|c:\users\val\documents'; & $poser $bureau 'Mon site.url' 'url|https://exemple.fr'
        # deux raccourcis du client vers le meme logiciel metier (pas encore reinstalle) : ce ne sont pas des doublons d'une icone de MCIE
        & $poser $bureau 'Compta societe A.lnk' 'c:\compta\compta.exe|' '0' 'compta.exe|'; & $poser $bureau 'Compta societe B.lnk' 'c:\compta\compta.exe|' '0' 'compta.exe|'
        # celui pose par l'installeur sur le bureau de l'utilisateur, et le meme recopie de l'ancien PC sous « (ancien PC) » : un seul reste
        & $poser $bureau 'AnyDesk.lnk' 'c:\program files (x86)\anydesk\anydesk.exe|'; & $poser $bureau 'AnyDesk (ancien PC).lnk' 'c:\program files (x86)\anydesk\anydesk.exe|'
        $avant = @(Get-McieDoublonsBureau @(Get-McieIconesBureau -Bureau $bureau -Public $public)).Count
        $n = Remove-McieDoublonsBureau $bureau $public; $n2 = Remove-McieDoublonsBureau $bureau $public
        $lu = "$avant groupes, $n retirees, puis $n2 ; Public : $(& $reste $public) ; bureau : $(& $reste $bureau) ; restants : $(@(Get-McieDoublonsBureau @(Get-McieIconesBureau -Bureau $bureau -Public $public)).Count)"
        $voulu = '5 groupes, 6 retirees, puis 0 ; Public : Excel.lnk, Google Chrome.lnk, Outlook.lnk ; bureau : AnyDesk.lnk, Compta societe A.lnk, Compta societe B.lnk, Documents.lnk, Mon site.url, Sauvegarde.lnk, Vieux logiciel.lnk ; restants : 0'
        if ($lu -ne $voulu) { "installation neuve : $lu (attendu : $voulu)" }
        # 2. Mise a niveau : icones du client relevees sous Windows 10 (nom et chemin), jamais retirees ; la notre en double part, sauf si la
        # sienne ne mene pas au meme endroit (Excel casse) : signalee. Sans releve, rien n'est retire
        $mode = 'MISEANIVEAU'
        foreach ($sansReleve in $false, $true) {
            Remove-Item $bureau, $public -Recurse -Force -ErrorAction SilentlyContinue
            & $poser $bureau 'Google Chrome.lnk' $chrome; & $poser $bureau 'Excel.lnk' 'c:\program files (x86)\office\excel.exe|' '0' 'excel.exe|'; & $poser $bureau 'Mes documents.lnk' 'dossier|c:\users\val\documents'
            & $poser $bureau 'Ce PC.lnk' $cePC; & $poser $bureau 'Compta 1.lnk' 'c:\compta.exe|'; & $poser $bureau 'Compta 2.lnk' 'c:\compta.exe|'
            $lignes = @(Get-ChildItem -LiteralPath $bureau | ForEach-Object { "$($_.BaseName)`t$($_.FullName)" }) + "Ce PC`t::{20D04FE0-3AEA-1069-A2D8-08002B30309D}"
            if ($sansReleve) { Remove-Item (Join-Path $McieLogs 'bureau-avant.txt') -ErrorAction SilentlyContinue } else { [IO.File]::WriteAllLines((Join-Path $McieLogs 'bureau-avant.txt'), $lignes, [Text.Encoding]::UTF8) }
            & $poser $public 'Google Chrome.lnk' $chrome; & $poser $public 'Excel.lnk' $excel '1' 'excel.exe|'; & $poser $public 'Outlook.lnk' 'outlook|'; & $poser $public 'Outlook (classique).lnk' 'outlook|'
            & $poser $bureau 'Documents.lnk' 'dossier|c:\users\val\documents'
            $n = Remove-McieDoublonsBureau $bureau $public; $n2 = Remove-McieDoublonsBureau $bureau $public
            # l'icone Ce PC de Windows que le client affichait deja reste, a cote de son raccourci (rien de ce qu'il avait n'est change)
            $lu = "$n retirees, puis $n2 ; Public : $(& $reste $public) ; bureau : $(& $reste $bureau) ; signales : $(@(Get-McieDoublonsBureau @(Get-McieIconesBureau -SurPlace -Bureau $bureau -Public $public) -SurPlace) -join ', ') ; Ce PC de Windows : $($registre['{20D04FE0-3AEA-1069-A2D8-08002B30309D}'])"
            $voulu = if ($sansReleve) { '0 retirees, puis 0 ; Public : Excel.lnk, Google Chrome.lnk, Outlook (classique).lnk, Outlook.lnk ; bureau : Ce PC.lnk, Compta 1.lnk, Compta 2.lnk, Documents.lnk, Excel.lnk, Google Chrome.lnk, Mes documents.lnk ; signales :  ; Ce PC de Windows : 0' }
                     else { '3 retirees, puis 0 ; Public : Excel.lnk, Outlook.lnk ; bureau : Ce PC.lnk, Compta 1.lnk, Compta 2.lnk, Excel.lnk, Google Chrome.lnk, Mes documents.lnk ; signales : Excel (x2) ; Ce PC de Windows : 0' }
            if ($lu -ne $voulu) { "mise a niveau$(if ($sansReleve) { ' sans releve' }) : $lu (attendu : $voulu)" }
        }
        # 3. Bureau deplace dans OneDrive : ses raccourcis sont aussi sur ses autres PC, c'est celui du bureau Public qui part ; son raccourci
        # vers Ce PC reste, l'icone Ce PC de Windows est masquee
        $mode = ''; Remove-Item $bureau, $public -Recurse -Force -ErrorAction SilentlyContinue; $registre = @{ '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = 0 }
        $nuage = Join-Path (Join-Path $essai 'OneDrive') 'Bureau'
        & $poser $nuage 'Excel.lnk' $excel; & $poser $nuage 'Ce PC.lnk' $cePC; & $poser $public 'Excel.lnk' $excel; & $poser $public 'Word.lnk' 'word|'
        $n = Remove-McieDoublonsBureau $nuage $public; $n2 = Remove-McieDoublonsBureau $nuage $public
        $lu = "$n, puis $n2 ; Public : $(& $reste $public) ; OneDrive : $(& $reste $nuage) ; icone Ce PC de Windows : $($registre['{20D04FE0-3AEA-1069-A2D8-08002B30309D}'])"
        if ($lu -ne '2, puis 0 ; Public : Word.lnk ; OneDrive : Ce PC.lnk, Excel.lnk ; icone Ce PC de Windows : 1') { "bureau dans OneDrive : $lu" }
        # 4. Sous Windows, de vrais raccourcis : meme programme sous deux noms, Explorateur ouvert sur Ce PC, programme d'un ancien PC, dossier
        if ($env:WINDIR -and (Test-Path "$env:WINDIR\notepad.exe")) {
            foreach ($n in 'Get-McieCibleRaccourci', 'Get-McieCibleMsi') { . $charger $n }
            Remove-Item $bureau, $public -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $bureau, $public | Out-Null
            $registre = @{ '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = 0 }
            $wsh = New-Object -ComObject WScript.Shell; Copy-Item "$env:WINDIR\notepad.exe" "$essai\Acrobat.exe"   # Reader 64 bits de la cle, et le 32 bits d'un ancien PC
            foreach ($r in @(@($public, 'Bloc-notes', "$env:WINDIR\notepad.exe", ''), @($bureau, 'Notepad', "$env:WINDIR\notepad.exe", ''), @($bureau, 'Ce PC', "$env:WINDIR\explorer.exe", '::{20D04FE0-3AEA-1069-A2D8-08002B30309D}'),
                    @($bureau, 'Ancien', "$env:SystemDrive\Program Files (x86)\MCIE-absent\notepad.exe", ''), @($bureau, 'Dossier', "$env:WINDIR\System32", ''),
                    @($public, 'Adobe Acrobat', "$essai\Acrobat.exe", ''), @($bureau, 'Acrobat Reader DC', "$env:SystemDrive\Program Files (x86)\MCIE-absent\Reader\AcroRd32.exe", ''))) {
                $l = $wsh.CreateShortcut((Join-Path $r[0] "$($r[1]).lnk")); $l.TargetPath = $r[2]; $l.Arguments = $r[3]; $l.Save()
            }
            # Ce PC glisse sur le bureau depuis l'Explorateur : raccourci sans chemin (lu par son nom d'analyse), s'il a pu etre fait ainsi
            try { $l = $wsh.CreateShortcut((Join-Path $bureau 'Ce PC glisse.lnk')); $l.TargetPath = '::{20D04FE0-3AEA-1069-A2D8-08002B30309D}'; $l.Save() } catch { }
            $glisse = (Test-Path (Join-Path $bureau 'Ce PC glisse.lnk')) -and -not $wsh.CreateShortcut((Join-Path $bureau 'Ce PC glisse.lnk')).TargetPath
            if (-not $glisse) { Remove-Item (Join-Path $bureau 'Ce PC glisse.lnk') -ErrorAction SilentlyContinue }
            $icones = @(Get-McieIconesBureau -Bureau $bureau -Public $public)
            $lu = @{}; foreach ($i in $icones) { $lu[$i.Nom] = "$($i.Cle) $($i.Vivant)" }
            if ($lu['Bloc-notes'] -ne $lu['Notepad'] -or $lu['Bloc-notes'] -notlike '*\notepad.exe| True') { "vrais raccourcis Bloc-notes et Notepad lus : $($lu['Bloc-notes']) / $($lu['Notepad'])" }
            if ($lu['Ce PC'] -ne "$cePC True") { "vrai raccourci vers Ce PC lu : $($lu['Ce PC'])" }
            if ($glisse -and $lu['Ce PC glisse'] -ne "$cePC True") { "raccourci Ce PC sans chemin lu : $($lu['Ce PC glisse'])" }
            if ($lu['Ancien'] -notlike '* False') { "vrai raccourci d'un ancien PC lu : $($lu['Ancien'])" }
            if ($lu['Dossier'] -notlike 'dossier|*\system32 True') { "vrai raccourci vers un dossier lu : $($lu['Dossier'])" }
            $partis = @(Select-McieDoublonsBureau $icones | ForEach-Object Nom | Sort-Object) -join ', '
            $attendu = "Acrobat Reader DC, Ancien, Ce PC, $(if ($glisse) { 'Ce PC glisse, ' })Notepad"
            if ($partis -ne $attendu) { "vrais raccourcis : $partis retires (attendu : $attendu)" }
        }
    } finally { $env:USERPROFILE = $profil; Remove-Item $essai -Recurse -Force -ErrorAction SilentlyContinue }
})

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
    # C# de Icones.ps1 (compile par Add-Type sur le PC du client) ; mise a niveau : les icones ajoutees ne vont jamais sur une icone du client.
    # /noconfig : comme Add-Type, seulement les references donnees (pas System.Core : un HashSet empecherait tout rangement)
    [IO.File]::WriteAllText("$sortie\Icones.cs", [regex]::Match((Lire 'MCIE\Scripts\Icones.ps1'), "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value)
    $texte = & $csc /nologo /noconfig /target:library "/out:$sortie\Icones.dll" /r:System.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll "$sortie\Icones.cs"
    Resultat 'Compilation du C# de Icones.ps1' @(if ($LASTEXITCODE) { $texte | Where-Object { $_ -match 'error' } })
    if (-not $LASTEXITCODE) {
        Add-Type -Path "$sortie\Icones.dll"
        $pt = { param($x, $y) $p = New-Object McPoint; $p.X = $x; $p.Y = $y; $p }
        $places = [Collections.Generic.List[McPoint]]::new(); foreach ($c in (0, 0), (0, 1), (1, 0)) { $places.Add((& $pt $c[0] $c[1])) }
        $vide = [Collections.Generic.List[McPoint]]::new(); $client = [Collections.Generic.List[McPoint]]::new(); $client.Add((& $pt 4 905))
        $d = @([McieIcones]::Decalage($places, $vide, (& $pt 0 800), (& $pt 75 100), 20), [McieIcones]::Decalage($places, $client, (& $pt 0 800), (& $pt 75 100), 20), [McieIcones]::Decalage($places, $client, (& $pt 0 800), (& $pt 75 100), 2))
        Resultat 'Mise a niveau : icones ajoutees a cote de celles du client' @(if ("$d" -ne '0 1 -1') { "places obtenues : $d (attendu : 0 1 -1)" })
        # Rangement : meme resultat quel que soit l'ordre donne par l'Explorateur ; une icone au meme nom (pas encore retiree) va avec le reste, sans
        # prendre la place de l'originale ni decaler les colonnes de Val. Mise a niveau : icones du client reconnues par leur chemin, ou par leur nom
        . ([scriptblock]::Create([regex]::Match((Lire 'MCIE\Scripts\Icones.ps1'), '(?m)^\$voulus = .+$').Value))
        $ic = { param($i, $nom, $chemin) $x = New-Object 'McieIcones+McIcone'; $x.Index = $i; $x.Nom = $nom; $x.Chemin = $chemin; $x }
        $pub = 'C:\Users\Public\Desktop'; $usr = 'C:\Users\Val\Desktop'
        $bureauEssai = @((& $ic 0 'Google Chrome' "$usr\Google Chrome.lnk"), (& $ic 1 'Ce PC' "$usr\Ce PC.lnk"), (& $ic 2 'Excel' "$usr\Excel.lnk"), (& $ic 3 'Corbeille' '::{645FF040-5081-101B-9F08-00AA002F954E}'),
            (& $ic 4 'Ce PC' '::{20D04FE0-3AEA-1069-A2D8-08002B30309D}'), (& $ic 5 'Google Chrome' "$pub\Google Chrome.lnk"), (& $ic 6 'Excel' "$pub\Excel.lnk"), (& $ic 7 'Word' "$pub\Word.lnk"),
            (& $ic 8 'PowerPoint' "$pub\PowerPoint.lnk"), (& $ic 9 'Outlook (classique)' "$pub\Outlook (classique).lnk"), (& $ic 10 'Adobe Acrobat' "$pub\Adobe Acrobat.lnk"),
            (& $ic 11 'VLC media player' "$pub\VLC media player.lnk"), (& $ic 12 'AnyDesk' "$pub\AnyDesk.lnk"), (& $ic 13 'Documents' "$usr\Documents.lnk"), (& $ic 14 'Téléchargements' "$usr\Téléchargements.lnk"))
        $voulu = 'Google Chrome~2=3,3 Ce PC~2=3,1 Excel~2=3,2 Corbeille=0,3 Ce PC=0,0 Google Chrome=1,1 Excel=2,1 Word=2,0 PowerPoint=2,2 Outlook (classique)=1,2 Adobe Acrobat=1,0 VLC media player=1,3 AnyDesk=3,0 Documents=0,1 Téléchargements=0,2'
        Resultat 'Rangement des icones : colonnes de Val, toujours les memes' @(foreach ($ordre in @(0..14), @(14..0)) {
            $l = [Collections.Generic.List[McieIcones+McIcone]]::new(); foreach ($k in $ordre) { $l.Add($bureauEssai[$k]) }
            [McieIcones]::Trier($l, $pub)
            $noms = [Collections.Generic.List[string]]::new(); foreach ($x in $l) { $noms.Add($x.Unique) }
            $lignes = 0; $places = [McieIcones]::Grille($noms, [string[]]$voulus, [ref]$lignes)
            $lu = @($l | Sort-Object Index | ForEach-Object { "$($_.Unique)=$($places[$_.Unique].X),$($places[$_.Unique].Y)" }) -join ' '
            if ($lu -ne $voulu -or $lignes -ne 4) { "ordre $($ordre[0]).. : $lu ($lignes lignes)" }
        })
        # Bureau recopie d'un ancien PC (60 icones de plus) sur un petit ecran (12 x 7 cases) : tout reste dans l'ecran, sans chevauchement,
        # les colonnes de Val a leur place (un autre logiciel Adobe ne prend pas la colonne d'Acrobat)
        $noms = [Collections.Generic.List[string]]::new(); foreach ($x in $bureauEssai) { if ($x.Chemin -notlike "$usr*" -or $x.Nom -in 'Documents', 'Téléchargements') { $noms.Add($x.Nom) } }
        foreach ($k in 1..60) { $noms.Add("Fichier $k") }; $noms.Add('Adobe Photoshop 2024')
        $lignes = 0; $places = [McieIcones]::Grille($noms, [string[]]$voulus, 12, 7, [ref]$lignes)
        $cases = @($places.Values | ForEach-Object { "$($_.X),$($_.Y)" })
        $lu = "$(@($places.Values | Where-Object { $_.X -ge 12 -or $_.Y -lt -3 -or $_.Y -gt 3 }).Count) hors ecran, $($cases.Count - @($cases | Sort-Object -Unique).Count) chevauchement(s), Ce PC $($places['Ce PC'].X),$($places['Ce PC'].Y), Corbeille $($places['Corbeille'].X),$($places['Corbeille'].Y), Word $($places['Word'].X),$($places['Word'].Y), Photoshop $(if ($places['Adobe Photoshop 2024'].X -ge 3) { 'avec le reste' } else { $places['Adobe Photoshop 2024'].X })"
        Resultat 'Rangement des icones : petit ecran, beaucoup d''icones' @(if ($lu -ne '0 hors ecran, 0 chevauchement(s), Ce PC 0,0, Corbeille 0,3, Word 2,0, Photoshop avec le reste') { $lu })
        # Raccourcis d'un ancien Office gardes (bureau dans OneDrive) : « Microsoft Excel » a la place d'Excel, pas avec le reste
        $noms = [Collections.Generic.List[string]]::new(); foreach ($n in 'AnyDesk', 'Microsoft PowerPoint', 'Word', 'Microsoft Excel', 'Microsoft Outlook', 'Google Chrome', 'Ce PC') { $noms.Add($n) }
        $lignes = 0; $places = [McieIcones]::Grille($noms, [string[]]$voulus, [ref]$lignes)
        $lu = @($noms | ForEach-Object { "$_=$($places[$_].X),$($places[$_].Y)" }) -join ' '
        $voulu = 'AnyDesk=3,0 Microsoft PowerPoint=2,2 Word=2,0 Microsoft Excel=2,1 Microsoft Outlook=1,1 Google Chrome=1,0 Ce PC=0,0'
        Resultat 'Rangement des icones : Microsoft Excel a la place d''Excel' @(if ($lu -ne $voulu) { "$lu (attendu : $voulu)" })
        # Une icone par place : un second Acrobat ou Outlook (garde chez le client) va avec le reste, la colonne de Word ne bouge pas.
        # LibreOffice : Writer, Calc, Impress a la place de Word, Excel, PowerPoint, l'icone LibreOffice a celle d'Outlook
        foreach ($e in @{ Noms = 'Ce PC', 'Adobe Acrobat', 'Google Chrome', 'Outlook (classique)', 'VLC media player', 'Word', 'Excel', 'PowerPoint', 'AnyDesk', 'Acrobat Reader DC', 'Outlook 2016'
                          Voulu = 'Ce PC=0,0 Adobe Acrobat=1,0 Google Chrome=1,1 Outlook (classique)=1,2 VLC media player=1,3 Word=2,0 Excel=2,1 PowerPoint=2,2 AnyDesk=3,0 Acrobat Reader DC=3,1 Outlook 2016=3,2' },
                       @{ Noms = 'Ce PC - Raccourci', 'Documents - Raccourci', 'Ce PC', 'Documents', 'Téléchargements', 'Corbeille', 'AnyDesk'
                          Voulu = 'Ce PC - Raccourci=1,1 Documents - Raccourci=1,2 Ce PC=0,0 Documents=0,1 Téléchargements=0,2 Corbeille=0,3 AnyDesk=1,0' },
                       @{ Noms = 'AnyDesk', 'Ce PC - Raccourci', 'Téléchargements', 'Corbeille', 'Documents'
                          Voulu = 'AnyDesk=1,0 Ce PC - Raccourci=0,0 Téléchargements=0,2 Corbeille=0,3 Documents=0,1' },
                       @{ Noms = 'Ce PC', 'LibreOffice Impress', 'LibreOffice 24.8', 'LibreOffice Writer', 'LibreOffice Calc', 'Google Chrome', 'AnyDesk'
                          Voulu = 'Ce PC=0,0 LibreOffice Impress=2,2 LibreOffice 24.8=1,1 LibreOffice Writer=2,0 LibreOffice Calc=2,1 Google Chrome=1,0 AnyDesk=3,0' }) {
            $noms = [Collections.Generic.List[string]]::new(); foreach ($n in $e.Noms) { $noms.Add($n) }
            $lignes = 0; $places = [McieIcones]::Grille($noms, [string[]]$voulus, [ref]$lignes)
            $lu = @($noms | ForEach-Object { "$_=$($places[$_].X),$($places[$_].Y)" }) -join ' '
            Resultat "Rangement des icones : une icone par place ($($noms[1]))" @(if ($lu -ne $e.Voulu) { "$lu (attendu : $($e.Voulu))" })
        }
        $ici = [Collections.Generic.List[McieIcones+McIcone]]::new()
        foreach ($x in (& $ic 0 'Excel' "$usr\Excel.lnk"), (& $ic 1 'Excel' "$pub\Excel.lnk"), (& $ic 2 'Ce PC' '::{20D04FE0-3AEA-1069-A2D8-08002B30309D}'), (& $ic 3 'Compta' 'C:\Users\Val\OneDrive\Bureau\Compta.lnk')) { $ici.Add($x) }
        $a = @([McieIcones]::Anciennes($ici, [string[]]@("Excel`t$usr\Excel.lnk", "Compta`t$usr\Compta.lnk", 'Ce PC'))) -join ' '
        Resultat 'Mise a niveau : icones du client reconnues' @(if ($a -ne 'True False True True') { "$a (attendu : True False True True)" })
    }
    Remove-Item $sortie -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:ko) { Write-Host "`n$script:ko probleme(s)" -ForegroundColor Red; exit 1 }
Write-Host "`nTout est bon." -ForegroundColor Green
