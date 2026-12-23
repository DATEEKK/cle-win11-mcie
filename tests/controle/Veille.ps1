# Controle de chaque semaine (.github\workflows\veille.yml), sur un vrai Windows chez GitHub : tout ce que les cles prennent sur Internet marche-t-il
# encore ? Les fonctions sont celles de tools\Creer-Cle.ps1, lues dans le fichier : c'est le meme chemin que sur le PC qui cree la cle.
# Resultat, dans le dossier -Sortie (il contient au depart celui de la semaine d'avant) :
#   etat.txt     lu par le logiciel MCIE-CLE : DATE, RESULTAT, PROBLEME (une ligne chacun), INFO, WINDOWS, WINDOWS_NOUVEAU
#   secours.txt  dernieres adresses qui marchaient, lues par Creer-Cle.ps1 quand un site ne repond plus (Get-Secours)
# Rien de prive ici : le lien Bitdefender et le depot prive ne sont pas controles.
# -Publier : le resultat va sur la branche -Branche, un probleme ouvre une fiche "Issues", et une nouvelle version de Windows lance l'essai complet.
param([Parameter(Mandatory)][string]$Sortie, [int[]]$Pauses = @(0, 300, 900), [switch]$Publier, [switch]$SansAlerte, [string]$Branche = 'veille', [string]$Verifications = 'success')
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$travail = Join-Path ([IO.Path]::GetTempPath()) "mcie-veille-$PID"
$cache = Join-Path $travail 'cache'; $cachePil = Join-Path $cache 'pilotes'
New-Item -ItemType Directory -Force $cachePil, $Sortie | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

if ($Publier) { . "$PSScriptRoot\Etat.ps1"; Get-Etat $Sortie $Branche }

# --- Fonctions et reglages de Creer-Cle.ps1
$arbre = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'tools\Creer-Cle.ps1'), [ref]$null, [ref]$null)
$voulues = 'Read-Prive', 'Remove-Dossier', 'Get-VersionFichier', 'Save-Catalogue', 'Get-AdresseAppli', 'Save-Fichier', 'Test-Signature', 'Start-Fond', 'Stop-Fond', 'Read-Pages', 'Get-PageSecours',
    'Test-BonWindows', 'Get-Candidats', 'Get-PageOfficielle', 'Get-LienOfficiel', 'Set-PilotesCommuns', 'Get-VersionOffice'
foreach ($nom in $voulues) {
    $f = $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $nom }, $true) | Select-Object -First 1
    if (-not $f) { throw "fonction $nom absente de Creer-Cle.ps1" }
    . ([scriptblock]::Create($f.Extent.Text))
}
foreach ($nom in 'glpiVersion', 'glpiEmpreinte', 'catalogue', 'sys32', 'curl', 'navigateur') {
    $a = $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.AssignmentStatementAst] -and "$($x.Left)" -eq "`$$nom" }, $true) | Select-Object -First 1
    if (-not $a) { throw "reglage $nom absent de Creer-Cle.ps1" }
    . ([scriptblock]::Create($a.Extent.Text))
}
function Test-Annulation { }; function Set-Detail { }; function Get-Secours { }       # ici, le vrai chemin seulement : pas de secours
$pannes = 0; $pct = 0.0
$publics = Read-Prive (Join-Path $repo 'MCIE\config.ini')
$buildMax = [int]$publics.WINDOWS_MAX; $nomMax = $publics.WINDOWS_NOM

# --- Resultats
$problemes = [ordered]@{}; $infos = [Collections.Generic.List[string]]::new(); $etat = [ordered]@{}; $secours = [ordered]@{}
$fichierSecours = Join-Path $Sortie 'secours.txt'; $avant = @{}
if (Test-Path $fichierSecours) { foreach ($l in Get-Content $fichierSecours -Encoding UTF8) { $c = $l.Split(';'); if ($c.Count -ge 3) { $avant["$($c[0]);$($c[1])"] = $l } } }
function Net([string]$t) { ($t -replace '[;\r\n]+', ' ').Trim() }
# Une adresse repond-elle ? Rend la taille annoncee (0 si inconnue), -1 si rien
function Test-Adresse([string]$Url, [string]$Origine = '') {
    $o = @('--silent', '--fail', '--location', '--head', '--retry', '2', '--connect-timeout', '20', '--max-time', '60', '--user-agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)')
    if ($Origine) { $o += '--referer', $Origine }
    $r = & $curl @o $Url
    if ($LASTEXITCODE) { return -1 }
    $t = [regex]::Matches(($r -join "`n"), '(?im)^content-length:\s*(\d+)')
    if ($t.Count) { return [double]$t[$t.Count - 1].Groups[1].Value } else { return 0 }
}

# --- Les controles. Chacun rend la liste de ses problemes (vide : tout va bien) ; une erreur compte comme un probleme. Refaits plus tard s'ils
# echouent : un site peut etre en panne quelques minutes.
$controles = [ordered]@{}
$controles['Windows 11 chez Microsoft'] = {
    $trouve = $null; $vues = @{}; $erreurs = @()
    foreach ($numero in 26100, $buildMax) {
        try {
            $cab = Join-Path $cache 'products.cab'; $liste = Join-Path $cache 'products.xml'
            Remove-Item $cab, $liste -Force -ErrorAction SilentlyContinue
            Save-Catalogue $cab 60 $numero
            & "$sys32\expand.exe" $cab $liste | Out-Null
            [xml]$x = Get-Content $liste -Raw
            foreach ($f in $x.SelectNodes('//File')) {
                if ($f.LanguageCode -ne 'fr-fr' -or $f.Architecture -ne 'x64' -or $f.FileName -notmatch 'CLIENTCONSUMER') { continue }
                $v = Get-VersionFichier $f.FileName
                if (-not $v) { continue }
                $nom = [regex]::Match($f.FileName, '(?i)\.(\d\dh\d)[_.]').Groups[1].Value.ToUpper()
                $vues[$v.Version.Major] = $nom
                if ($v.Version.Major -le $buildMax -and (-not $trouve -or $v.Version -gt (Get-VersionFichier $trouve.FileName).Version)) { $trouve = $f }
            }
            Write-Host "   catalogue $numero : $(@($vues.Keys | Sort-Object | ForEach-Object { "$_ $($vues[$_])" }) -join ', ')"
            if ($trouve) { break }
        } catch { $erreurs += "catalogue $numero : $($_.Exception.Message)" }
    }
    $nouvelles = @($vues.Keys | Where-Object { $_ -gt $buildMax -and $vues[$_] -notmatch 'H1$' } | Sort-Object)
    if ($nouvelles) { $script:nouvelleWindows = "$($vues[$nouvelles[-1]]);$($nouvelles[-1])" }
    if ($trouve) {
        $v = Get-VersionFichier $trouve.FileName
        $script:versionWindows = "$nomMax;$($v.Version);$($v.Date.ToString('yyyy-MM-dd'))"
        if (-not $trouve.Sha256) { 'Microsoft ne donne plus l''empreinte du fichier Windows' }
        $taille = Test-Adresse $trouve.FilePath
        if ($taille -ne [double]$trouve.Size) { "le fichier Windows $nomMax ne se télécharge pas (taille $taille au lieu de $($trouve.Size))" }
        elseif ($trouve.Sha256) { $secours["windows;$nomMax"] = "windows;$nomMax;$(Net $trouve.FileName);$($trouve.Size);$($trouve.Sha256);$($trouve.FilePath)" }
        if (((Get-Date) - $v.Date).TotalDays -gt 120) { "Microsoft ne met plus à jour le fichier Windows $nomMax (il date du $($v.Date.ToString('dd/MM/yyyy')))" }
    } else {
        $ancien = $avant["windows;$nomMax"]
        if ($ancien -and (Test-Adresse $ancien.Split(';')[5]) -gt 1GB) {
            $secours["windows;$nomMax"] = $ancien
            "Microsoft ne propose plus la version $nomMax$(if ($vues.Count) { " (seulement $(@($vues.Values) -join ', '))" } else { " ($($erreurs -join ' ; '))" }) : les clés utilisent le dernier fichier connu, il faut valider la version suivante"
        } else { "aucun fichier Windows $nomMax à télécharger : $($erreurs -join ' ; ')" }
    }
}
$controles['Fin de support de Windows'] = {
    $page = (Invoke-WebRequest 'https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information' -UseBasicParsing -TimeoutSec 60).Content
    $noms = @()
    foreach ($tr in [regex]::Matches($page, '(?is)<tr[^>]*>(.*?)</tr>')) {
        $c = @([regex]::Matches($tr.Groups[1].Value, '(?is)<t[dh][^>]*>(.*?)</t[dh]>') | ForEach-Object { ($_.Groups[1].Value -replace '<[^>]+>', '').Trim() })
        if ($c.Count -lt 3 -or $c[0] -notmatch '^\d\dH\d$') { continue }
        $dates = @($c | Where-Object { $_ -match '^\d{4}-\d\d-\d\d$' })
        if (-not $dates) { continue }
        $noms += $c[0]
        if ($c[0] -eq $nomMax -and $c[1] -match 'General Availability') {
            # Dates de sortie, de la derniere revision, de fin pour Famille et Pro, de fin pour Entreprise (plus tard) : la premiere a venir est la bonne
            Write-Host "   $($c -join ' | ')"
            $aVenir = @($dates | Where-Object { $_ -gt (Get-Date -Format 'yyyy-MM-dd') } | Sort-Object)
            $script:finWindows = if ($aVenir) { $aVenir[0] } else { Get-Date -Format 'yyyy-MM-dd' }
            $finSupport = [datetime]::ParseExact($script:finWindows, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        }
    }
    if (-not $noms) { 'la page des versions de Microsoft a changé : la carte « Versions de Windows 11 » du logiciel sera vide'; return }
    if ($finSupport -and ($finSupport - (Get-Date)).TotalDays -lt 180) { "Windows $nomMax n'aura plus de mises à jour à partir du $($finSupport.ToString('dd/MM/yyyy')) : il faut valider la version suivante" }
}
$controles['Logiciels'] = {
    $applis = @(Get-Content (Join-Path $repo 'MCIE\apps.txt') | Where-Object { $_ -and $_ -notmatch '^\s*#' } | ForEach-Object { $f = $_.Split(';'); if ($f[2] -eq 'fichier') { @{ Nom = $f[1]; Source = $f[6]; Fichier = Split-Path $f[3] -Leaf } } })
    $applis += @{ Nom = 'LibreOffice'; Source = 'libreoffice'; Fichier = 'LibreOffice.msi' }
    foreach ($a in $applis) {
        if ($secours["logiciel;$($a.Nom)"]) { continue }                             # deja bon a l'essai d'avant
        $f = Join-Path $cache $a.Fichier
        try {
            $adresse = Get-AdresseAppli $a.Source
            Save-Fichier $adresse $f
            $signe = Test-Signature $f
            $mo = (Get-Item $f).Length / 1MB
            if ($mo -lt 2) { throw "fichier de $([int]$mo) Mo seulement" }
            Write-Host ("   {0} : {1:N0} Mo, {2}" -f $a.Nom, $mo, $signe)
            $secours["logiciel;$($a.Nom)"] = "logiciel;$($a.Nom);$adresse"
        } catch {
            "$($a.Nom) : $($_.Exception.Message)"
            $ancien = $avant["logiciel;$($a.Nom)"]
            if ($ancien -and (Test-Adresse $ancien.Split(';')[2]) -ge 0) { $script:gardees["logiciel;$($a.Nom)"] = $ancien }
        } finally { Remove-Item $f -Force -ErrorAction SilentlyContinue }
    }
}
$controles['AnyDesk'] = {
    $f = Join-Path $cache 'AnyDesk.exe'
    try { Save-Fichier 'https://download.anydesk.com/AnyDesk.exe' $f; [void](Test-Signature $f 'AnyDesk|philandro') } finally { Remove-Item $f -Force -ErrorAction SilentlyContinue }
}
$controles['GLPI Agent'] = {
    $f = Join-Path $cache 'glpi.msi'
    try {
        Save-Fichier "https://github.com/glpi-project/glpi-agent/releases/download/$glpiVersion/GLPI-Agent-$glpiVersion-x64.msi" $f
        if ((Get-FileHash $f -Algorithm SHA256).Hash -ne $glpiEmpreinte) { "le fichier de la version $glpiVersion a changé" }
    } finally { Remove-Item $f -Force -ErrorAction SilentlyContinue }
}
$controles['Office'] = {
    $f = Join-Path $cache 'office-setup.exe'
    try { Save-Fichier 'https://officecdn.microsoft.com/pr/wsus/setup.exe' $f; [void](Test-Signature $f 'Microsoft') } finally { Remove-Item $f -Force -ErrorAction SilentlyContinue }
    $v = Get-VersionOffice
    if ($v) { Write-Host "   Office $v" } else { 'la version d''Office chez Microsoft n''est plus lisible' }
}
$controles['Bloqueur de publicités de Chrome'] = {
    $r = (Invoke-WebRequest 'https://clients2.google.com/service/update2/crx?response=updatecheck&prodversion=140.0.0.0&acceptformat=crx3&x=id%3Dgighmmpiobklfepjocnamgkkbiglidom%26uc' -UseBasicParsing -TimeoutSec 60).Content
    if ($r -is [byte[]]) { $r = [Text.Encoding]::UTF8.GetString($r) }
    if ($r -notmatch '<updatecheck[^>]*status="ok"') { 'AdBlock n''est plus dans la boutique de Chrome' }
}
$controles['Pilotes'] = {
    $lignes = @(foreach ($l in Get-Content (Join-Path $repo 'MCIE\pilotes.txt') | Where-Object { $_ -and $_ -notmatch '^\s*#' }) {
        $cat, $nom, $hwid, $mot = $l.Split(';')
        if ($secours["pilote;$hwid|$mot"]) { continue }                              # deja bon a l'essai d'avant
        $officiel = $hwid -in 'NVIDIA', 'AMD'
        @{ Cat = $cat; Nom = $nom; Hwid = $hwid; Mot = $mot; Officiel = $officiel; Erreur = ''; Choix = $null; Candidats = @(); Origine = $(if ($hwid -eq 'AMD') { 'https://www.amd.com/' })
           Valide = $(if (-not $officiel) { '_C1_R\d|noResultText|did not find' }); Url = $(if ($officiel) { Get-PageOfficielle $hwid $mot } else { "$catalogue/Search.aspx?q=$([Uri]::EscapeDataString($hwid))" }) }
    })
    Read-Pages @($lignes | Where-Object { $_.Url }) 'Recherche'
    foreach ($p in $lignes) {
        if ($p.Officiel) {
            $lien = Get-LienOfficiel $p.Hwid $p.Mot $p.Texte
            $connue = ($p.Mot -split '\|')[-1]
            # Repli de Creer-Cle.ps1 sur la version connue : la cle marche encore, mais avec un pilote qui vieillit
            # (elle peut etre la meme que celle de la page : seule la page elle-meme dit si l'adresse y est encore)
            $motif = (($p.Mot -split '\|')[1] -replace '^win11-\w$', 'win11-\w') + '\.exe'
            if ($p.Hwid -eq 'AMD' -and $p.Texte -notmatch "https://drivers\.amd\.com/drivers/[\w.\-]*$motif") { $infos.Add("Pilotes : $($p.Nom) : la page d'AMD ne donne plus d'adresse, version connue utilisée") }
            elseif ($p.Hwid -eq 'AMD' -and (Test-Adresse $lien $p.Origine) -lt 0) { $infos.Add("Pilotes : $($p.Nom) : rien à l'adresse lue sur la page d'AMD, version connue utilisée"); $lien = $connue }
            $p.Choix = @{ Guid = $lien; Titre = ($lien -split '/')[-1]; Octets = 0; Lien = $lien }
            continue
        }
        if ($p.Texte -notmatch '_C1_R\d|noResultText|did not find') { $s = Get-PageSecours $p.Url; if ($s) { $p.Texte = $s } }
        $p.Candidats = @(Get-Candidats $p.Texte $p.Mot)
        if ($p.Candidats) { $p.Choix = $p.Candidats[0] }
        else { $p.Erreur = if ($p.Texte -match '_C1_R\d|noResultText|did not find') { 'plus aucun pilote dans le catalogue de Microsoft' } else { 'le catalogue de Microsoft ne répond pas, ou sa page a changé' } }
    }
    Set-PilotesCommuns @($lignes | Where-Object { $_.Cat -eq 'Video' -and -not $_.Officiel -and $_.Candidats })
    # Adresse de chaque fichier, puis ce fichier existe-t-il ?
    $dialogues = @{}
    foreach ($p in $lignes) {
        if (-not $p.Choix -or $p.Officiel -or $dialogues["$($p.Choix.Guid)"]) { continue }
        $g = $p.Choix.Guid; $dialogues[$g] = @{ Url = "$catalogue/DownloadDialog.aspx"; Champ = 'updateIDs'; Corps = '[{"size":0,"languages":"","uidInfo":"' + $g + '","updateID":"' + $g + '"}]'; Valide = "url\s*=\s*'https?://" }
    }
    Read-Pages @($dialogues.Values) 'Adresses'
    $liens = @{}
    foreach ($p in $lignes) {
        if (-not $p.Choix) { continue }
        $u = if ($p.Officiel) { $p.Choix.Lien } else {
            $t = $dialogues[$p.Choix.Guid].Texte; if ($t -notmatch "url\s*=\s*'https?://") { $t = Get-PageSecours "$catalogue/DownloadDialog.aspx" $dialogues[$p.Choix.Guid].Corps; $dialogues[$p.Choix.Guid].Texte = $t }
            [regex]::Match($t, "url\s*=\s*'(https?://[^']+)'").Groups[1].Value
        }
        if (-not $u) { $p.Erreur = 'pas d''adresse de téléchargement dans le catalogue de Microsoft'; continue }
        $p.Lien = $u; if (-not $liens[$u]) { $liens[$u] = @{ Url = $u; Tete = $true; Origine = $p.Origine } }
    }
    Read-Pages @($liens.Values) 'Fichiers'
    $parErreur = [ordered]@{}
    foreach ($p in $lignes) {
        $cle = "pilote;$($p.Hwid)|$($p.Mot)"
        if (-not $p.Erreur -and -not $liens[$p.Lien].Texte -and (Test-Adresse $p.Lien $p.Origine) -lt 0) { $p.Erreur = "le fichier du pilote n'est plus à son adresse" }
        if (-not $p.Erreur) {
            $o = [regex]::Matches("$($liens[$p.Lien].Texte)", '(?im)^content-length:\s*(\d+)')
            $secours[$cle] = "$cle;$($p.Choix.Guid);$(Net $p.Choix.Titre);$(if ($o.Count) { $o[$o.Count - 1].Groups[1].Value } else { [int64]$p.Choix.Octets });$($p.Lien)"
            continue
        }
        $ancien = $avant[$cle]
        if ($ancien -and (Test-Adresse $ancien.Split(';')[5] $p.Origine) -ge 0) { $script:gardees[$cle] = $ancien }
        if (-not $parErreur[$p.Erreur]) { $parErreur[$p.Erreur] = @() }
        $parErreur[$p.Erreur] += $p.Nom
    }
    Write-Host "   $(@($lignes | Where-Object { -not $_.Erreur }).Count) pilotes sur $($lignes.Count)"
    foreach ($e in $parErreur.Keys) { $n = $parErreur[$e]; "$e : $(@($n | Select-Object -First 8) -join ', ')$(if ($n.Count -gt 8) { " et $($n.Count - 8) autres" })" }
}
$controles['Mises à jour des logiciels MCIE'] = {
    $brut = 'https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie'
    $v = "$((Invoke-WebRequest "$brut/main/appli/version.txt" -UseBasicParsing -TimeoutSec 60).Content)".Trim()
    if ($v -notmatch '^\d+\.\d+\.\d+$') { "version de MCIE-CLE illisible sur GitHub ($v)" }
    if ((Test-Adresse "$brut/main/appli/MCIE-CLE-Setup.exe") -lt 0) { 'l''installateur de MCIE-CLE n''est plus à son adresse' }
    # Aide MCIE : ce que verifient les PC des clients avant de se mettre a jour (tools\aide\MiseAJour.cs)
    $m = @{}; foreach ($l in "$((Invoke-WebRequest "$brut/main/MCIE/Aide/maj.txt" -UseBasicParsing -TimeoutSec 60).Content)" -split '\r?\n') { $k, $x = $l.Split('=', 2); if ($x) { $m[$k] = $x } }
    $f = Join-Path $cache 'aide.exe'
    Save-Fichier "$brut/$($m.commit)/MCIE/Aide/MCIE-Aide-Setup.exe" $f
    if ((Get-FileHash $f -Algorithm SHA256).Hash -ne $m.sha256) { 'l''installateur d''Aide MCIE ne correspond pas à maj.txt : les PC des clients refusent la mise à jour' }
    $cleMcie = [regex]::Match([IO.File]::ReadAllText((Join-Path $repo 'tools\aide\MiseAJour.cs')), '<RSAKeyValue>.+?</RSAKeyValue>').Value
    $rsa = New-Object Security.Cryptography.RSACryptoServiceProvider; $rsa.FromXmlString($cleMcie)
    $texte = [Text.Encoding]::ASCII.GetBytes("MCIE-Aide`n$($m.version)`n$($m.commit)`n$($m.sha256)`n")
    if (-not $rsa.VerifyData($texte, 'SHA256', [Convert]::FromBase64String($m.signature))) { 'la signature de maj.txt est fausse : les PC des clients refusent la mise à jour' }
}

# --- Execution
$gardees = @{}; $nouvelleWindows = ''; $versionWindows = ''; $finWindows = ''; $sauves = $true
$aFaire = @($controles.Keys)
foreach ($pause in $Pauses) {
    if (-not $aFaire) { break }
    if ($pause) { Write-Host "Nouvel essai dans $pause s : $($aFaire -join ', ')"; Start-Sleep $pause }
    $script:pannes = 0
    $aFaire = @(foreach ($nom in $aFaire) {
        Write-Host $nom
        foreach ($x in @($infos | Where-Object { $_.StartsWith("$nom : ") })) { [void]$infos.Remove($x) }   # remarques de l'essai d'avant
        $r = @(try { & $controles[$nom] } catch { "$($_.Exception.Message)" })
        $problemes.Remove($nom)
        if ($r) { $problemes[$nom] = $r; foreach ($x in $r) { Write-Host "   KO $x" -ForegroundColor Red }; $nom } else { Write-Host '   OK' -ForegroundColor Green }
    })
}
foreach ($k in $gardees.Keys) { if (-not $secours.Contains($k)) { $secours[$k] = $gardees[$k] } }
if ($Verifications -ne 'success') { $problemes['Vérifications'] = 'un script ou un logiciel ne passe plus les vérifications automatiques' }

# --- Etat : les lignes de l'essai complet (ESSAI...) restent, elles viennent de essai-complet.yml
$fichierEtat = Join-Path $Sortie 'etat.txt'
$reste = @(if (Test-Path $fichierEtat) { Get-Content $fichierEtat -Encoding UTF8 | Where-Object { $_ -match '^ESSAI' } })
$lignes = @("DATE=$(Get-Date -Format 'yyyy-MM-dd')", "RESULTAT=$(if ($problemes.Count) { 'PROBLEME' } else { 'OK' })")
foreach ($k in $problemes.Keys) { foreach ($x in $problemes[$k]) { $lignes += "PROBLEME=$k : $(Net $x)" } }
foreach ($x in $infos) { $lignes += "INFO=$(Net $x)" }
$lignes += "WINDOWS=$versionWindows", "WINDOWS_FIN=$finWindows", "WINDOWS_NOUVEAU=$nouvelleWindows"
$utf8 = New-Object Text.UTF8Encoding $false
[IO.File]::WriteAllText($fichierEtat, ((@($lignes) + $reste) -join "`n") + "`n", $utf8)
if ($secours.Count) { [IO.File]::WriteAllText($fichierSecours, ((@($secours.Values)) -join "`n") + "`n", $utf8) }
Remove-Item $travail -Recurse -Force -ErrorAction SilentlyContinue
Get-Content $fichierEtat -Encoding UTF8 | Write-Host
Write-Host "$($secours.Count) adresses de secours"
if (-not $Publier) { return }

Publish-Etat -Branche $Branche -Message "Controle du $(Get-Date -Format 'dd/MM/yyyy')" -Changer {
    param($d)
    # L'essai complet a pu ecrire son resultat pendant ce controle : ses lignes sont reprises de la branche
    $essai = @(Get-Content "$d\etat.txt" -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match '^ESSAI' })
    [IO.File]::WriteAllText("$d\etat.txt", ((@($lignes) + $essai) -join "`n") + "`n", $utf8)
    if (Test-Path $fichierSecours) { Copy-Item $fichierSecours $d -Force }
}
if ($SansAlerte) { return }
Update-Alerte 'Contrôle automatique des clés : un point à voir' @($lignes | Where-Object { $_ -like 'PROBLEME=*' } | ForEach-Object { $_.Substring(9) })
# Nouvelle version de Windows 11 : installee toute seule dans une machine virtuelle, pour savoir si les cles la supportent avant de la valider
$nom, $numero = $nouvelleWindows.Split(';')
if ($nom -and -not @($reste -like "ESSAI_NOUVEAU=$nom;*")) {   # pas encore de resultat pour elle
    $corps = @{ ref = 'main'; inputs = @{ nom = $nom; numero = $numero } } | ConvertTo-Json
    Invoke-RestMethod "https://api.github.com/repos/$($env:GITHUB_REPOSITORY)/actions/workflows/essai-complet.yml/dispatches" -Method Post -Headers @{ Authorization = "Bearer $($env:JETON)"; Accept = 'application/vnd.github+json' } `
        -UserAgent 'MCIE' -ContentType 'application/json' -Body $corps
    Write-Host "Essai complet lance pour Windows 11 $nom"
}
