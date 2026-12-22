<#
.SYNOPSIS
  Cree la cle USB d'installation Windows 11 Pro MCIE, comme l'outil de creation de media de Microsoft.

.DESCRIPTION
  1. Telecharge la derniere version de Windows 11 directement chez Microsoft (le meme catalogue que
     l'outil de creation de media, renouvele chaque mois), verifie l'empreinte du fichier et le garde en cache.
     La version ne depasse jamais $buildMax, valide a la main (voir plus bas).
  2. Construit les fichiers d'installation en ne gardant que l'edition Pro. Le resultat est garde dans
     cache\ : tant que Microsoft ne publie pas de nouvelle version, les cles suivantes sont creees sans
     refaire cette etape (la plus longue).
  3. Ajoute autounattend.xml et le dossier MCIE (toujours la configuration du moment).
  4. Efface et formate la cle USB choisie, puis copie tout dessus.
  Une barre d'avancement indique l'etape en cours, le pourcentage, la vitesse et le temps restant.
  Option -Iso : fabrique aussi une ISO (necessite oscdimg.exe du Windows ADK ou dans tools\).

  Le plus simple : double-cliquer sur CREER-CLE.bat a la racine du depot.

.EXAMPLE
  .\tools\Creer-Cle.ps1                         # telecharge Windows 11 et cree la cle
  .\tools\Creer-Cle.ps1 -SourceIso D:\Win11.iso  # utilise une ISO deja telechargee
  .\tools\Creer-Cle.ps1 -Iso                     # cree aussi out\Win11-Pro-MCIE-AAAA-MM.iso
  .\tools\Creer-Cle.ps1 -Reconstruire            # refait les fichiers Windows meme s'ils sont en cache
  .\tools\Creer-Cle.ps1 -Preparer -Rafraichir office,pilotes   # retelecharge ces fichiers sur le PC, sans faire de cle
  .\tools\Creer-Cle.ps1 -Demarrage2023         # cle pour un PC tres recent qui refuse la cle normale (Secure Boot)
#>
param(
    [string]$Langue = 'fr-fr',
    [string]$SourceIso,
    [int]$DiskNumber = -1,
    [switch]$Iso,
    [switch]$PasDeCle,                                             # seulement l'ISO, sans ecrire de cle
    [string]$Dossier,                                              # prepare un dossier pret a copier sur une cle, sans toucher aux cles
    [switch]$Reconstruire,                                         # ignore les fichiers Windows deja construits
    [ValidateSet('Pro', 'Famille')][string]$Edition = 'Pro',      # edition de Windows 11 mise sur la cle
    [switch]$OfficeNeuf,                                           # retelecharge Office meme si la version en cache est recente
    [string[]]$Rafraichir = @(),                                   # fichiers a refaire : windows, image, logiciels, pilotes, office
    [switch]$Preparer,                                             # seulement -Rafraichir : met a jour les fichiers du PC, sans cle ni ISO
    [string]$Suivi,                                                # logiciel MCIE-CLE : dossier ou ecrire l'avancement ; aucune question n'est posee
    [double]$TailleDisque = 0,                                     # logiciel MCIE-CLE : taille de la cle choisie, pour ne jamais se tromper de disque
    [switch]$Demarrage2023,                                        # demarrage signe avec le certificat Secure Boot de 2023 au lieu de celui de 2011
    [string]$CatalogUrl = 'https://go.microsoft.com/fwlink/?LinkId=2156292'   # ancien catalogue, fige par Microsoft en juin 2025 : seulement en secours
)
$ErrorActionPreference = 'Stop'
if ($Dossier -or $Preparer) { $PasDeCle = $true }
if ($Suivi -and -not $PasDeCle -and $DiskNumber -lt 0) { throw 'Aucune cle USB choisie.' }
# Ce qui doit etre refait meme si une version recente est en cache ("a,b" arrive en un seul morceau depuis un raccourci)
$refaire = @{}
foreach ($x in "$($Rafraichir -join ',')".ToLower() -split '[,\s]+') { if ($x) { $refaire[$x] = $true } }
if ($Reconstruire) { $refaire.image = $refaire.logiciels = $refaire.pilotes = $true }
if ($OfficeNeuf) { $refaire.office = $true }
if ($refaire.windows) { $refaire.image = $true }
function Test-Etape([string]$Nom) { -not $Preparer -or [bool]$refaire[$Nom] }
# Pro : edition "Professional", compte de secours MCIE07. Famille : edition "Core", sans compte de secours.
$editionId  = @{ Pro = 'Professional'; Famille = 'Core' }[$Edition]
$nomEdition = "Windows 11 $Edition"
$cleGenerique = @{ Pro = 'VK7JG-NPHTM-C97JM-9MPGT-3V66T'; Famille = 'YTMG3-N6DKC-DKB77-7M9GH-8HVX7' }[$Edition]   # cles generiques publiques Microsoft, n'activent pas
# Version de Windows 11 la plus recente acceptee sur la cle : 26300 = 26H2. La suivante ne s'installera plus sur les anciens PC (BIOS)
# et demandera le certificat Secure Boot de 2023 : augmenter ce nombre seulement apres l'avoir essayee sur un PC de test.
$buildMax = 26300
$debut = Get-Date

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Lancer ce script en administrateur (ou double-cliquer sur CREER-CLE.bat).'
}

$repo  = Split-Path $PSScriptRoot -Parent
$cache = Join-Path $repo 'cache'
# Dossiers de travail hors de %TEMP% : le nettoyage automatique de Windows (Assistant stockage)
# y efface les fichiers "anciens", or les fichiers de Windows gardent leur date d'origine.
$travail = Join-Path $repo 'travail'
New-Item -ItemType Directory -Force -Path $cache, $travail | Out-Null

# Journal complet de chaque creation (pour retrouver l'erreur si la fenetre a ete fermee)
$journal = Join-Path $cache ('journaux\creer-cle-{0:yyyy-MM-dd_HH-mm}.txt' -f (Get-Date))
New-Item -ItemType Directory -Force -Path (Split-Path $journal) | Out-Null
try { Start-Transcript -Path $journal -Force | Out-Null } catch { }
trap {
    $raison = "$_"
    if ($raison -match '0x80070070|Espace insuffisant|not enough space') { $raison = "Le disque $(Split-Path $cache -Qualifier) de ce PC est plein. Libérez de la place puis recommencez, la création reprendra où elle en était quand c'est possible." }
    if ($Suivi) { Set-Suivi -Etat $(if ("$_" -eq 'ANNULE') { 'annule' } else { 'erreur' }) -Message $raison }
    Write-Host ''
    Write-Host "ECHEC de la creation de la cle : $_" -ForegroundColor Red
    if ($raison -ne "$_") { Write-Host $raison -ForegroundColor Yellow }
    Write-Host "Ligne $($_.InvocationInfo.ScriptLineNumber) : $($_.InvocationInfo.Line.Trim())" -ForegroundColor Red
    Write-Host "Journal : $journal" -ForegroundColor Yellow
    if ($cleEffacee) { Write-Host 'La cle a peut-etre ete videe : relancez la creation une fois le probleme regle.' -ForegroundColor Yellow }
    try { Stop-Transcript | Out-Null } catch { }
    break
}

# ------------------------------------------------------------------ Affichage de l'avancement
# Chaque phase pese a peu pres sa duree ; celles qui sont deja en cache sont ramenees a presque rien.
$titre = 'Création de la clé Windows 11 MCIE'
$poids = [ordered]@{ recherche = 2; windows = 25; image = 30; logiciels = 5; pilotes = 12; office = 15; cle = 35 }
if ($PasDeCle -and -not $Dossier) { $poids.cle = 0 }
# Deja recent en cache et pas a refaire : presque rien a faire
function Test-Recent([string]$Motif, [int]$Jours) { [bool](Get-Item (Join-Path $cache $Motif) -ErrorAction SilentlyContinue | Where-Object { ((Get-Date) - $_.LastWriteTime).TotalDays -lt $Jours }) }
if (-not $refaire.logiciels -and (Test-Recent 'installeurs\*.msi' 14)) { $poids.logiciels = 1 }
if (-not $refaire.pilotes -and (Test-Recent 'pilotes\*\*\guid.txt' 30)) { $poids.pilotes = 2 }
if (-not $refaire.office -and (Test-Recent 'office\Office\Data\[0-9]*' 60)) { $poids.office = 2 }
foreach ($x in 'image', 'logiciels', 'pilotes', 'office') { if (-not (Test-Etape $x)) { $poids[$x] = 0; if ($x -eq 'image') { $poids.windows = 0 } } }
$script:pct = 0.0
$etatSuivi = @{ ETAT = 'encours'; PHASE = 'recherche'; ETAPE = 'Préparation'; DETAIL = ''; PCT = 0.0; CIBLE = 1.0; FICHIER = ''; OCTETS = 0; MESSAGE = '' }
function Get-Pct([string]$Phase, [double]$Frac = 0) {
    $avant = 0.0; $total = 0.0; $trouve = $false
    foreach ($k in $poids.Keys) { if ($k -eq $Phase) { $trouve = $true }; if (-not $trouve) { $avant += $poids[$k] }; $total += $poids[$k] }
    return [math]::Min(100.0, 100.0 * ($avant + $poids[$Phase] * [math]::Min(1.0, [math]::Max(0.0, $Frac))) / [math]::Max(1.0, $total))
}
# Avancement lu par le logiciel MCIE-CLE : suivi.txt (reecrit a chaque fois, complet quand la derniere ligne est FIN=1)
function Set-Suivi([string]$Etat = 'encours', [string]$Message = '') {
    if (-not $Suivi) { return }
    $etatSuivi.ETAT = $Etat; $etatSuivi.MESSAGE = $Message
    $etatSuivi.PLAN = @($poids.Keys | Where-Object { $_ -ne 'recherche' -and $poids[$_] -gt 0 }) -join ','
    $etatSuivi.PID = $PID; $etatSuivi.JOURNAL = $journal; $etatSuivi.CLEVIDE = [int][bool]$cleEffacee
    $lignes = @(foreach ($k in $etatSuivi.Keys) { $v = $etatSuivi[$k]; if ($v -is [double]) { $v = $v.ToString('0.00', [Globalization.CultureInfo]::InvariantCulture) }; "$k=$("$v" -replace '\s+', ' ')" }) + 'FIN=1'
    try { [IO.File]::WriteAllLines((Join-Path $Suivi 'suivi.txt'), [string[]]$lignes, [Text.Encoding]::UTF8) } catch { }   # le logiciel est en train de le lire : la prochaine fois
}
function Test-Annulation { if ($Suivi -and (Test-Path (Join-Path $Suivi 'annuler.txt'))) { throw 'ANNULE' } }
# Avancement a l'interieur d'une etape
function Set-Detail([string]$Detail, [double]$Pct) {
    Test-Annulation
    $script:pct = $Pct; $etatSuivi.PCT = $Pct; $etatSuivi.CIBLE = $Pct; $etatSuivi.DETAIL = $Detail; $etatSuivi.FICHIER = ''; $etatSuivi.OCTETS = 0
    Set-Suivi
}
# Nouvelle etape : de $Frac a $Jusqua de la phase. $Fichier / $Octets : fichier dont la taille montre l'avancement
function Step([string]$t, [string]$Phase, [double]$Frac = 0, [double]$Jusqua = -1, [string]$Fichier = '', [double]$Octets = 0) {
    Test-Annulation
    $script:pct = Get-Pct $Phase $Frac
    if ($Jusqua -lt 0) { $Jusqua = $Frac }
    Write-Host "`n=== $t ===" -ForegroundColor Cyan
    Write-Progress -Id 0 -Activity $titre -Status ('{0:N0} % - {1}' -f $script:pct, $t) -PercentComplete $script:pct
    $Host.UI.RawUI.WindowTitle = 'MCIE {0:N0} % - {1}' -f $script:pct, $t
    $etatSuivi.PHASE = $Phase; $etatSuivi.ETAPE = $t; $etatSuivi.DETAIL = ''; $etatSuivi.PCT = $script:pct; $etatSuivi.CIBLE = Get-Pct $Phase $Jusqua
    $etatSuivi.FICHIER = $Fichier; $etatSuivi.OCTETS = $Octets
    Set-Suivi
}
# Les avertissements sont aussi montres par le logiciel a la fin
function Write-Warning([string]$Message) {
    Microsoft.PowerShell.Utility\Write-Warning $Message
    if ($Suivi) { try { [IO.File]::AppendAllText((Join-Path $Suivi 'avertissements.txt'), ($Message -replace '\s+', ' ') + "`r`n", [Text.Encoding]::UTF8) } catch { } }
}
$cleEffacee = $false
Set-Suivi
# Une seule creation a la fois
$verrou = New-Object Threading.Mutex($false, 'Global\MCIE-Creer-Cle')
$libre = try { $verrou.WaitOne(0) } catch [Threading.AbandonedMutexException] { $true }
if (-not $libre) { throw 'Une création de clé est déjà en cours sur ce PC.' }

# Reglages secrets (mot de passe du compte de secours, lien Bitdefender, cles de licence) et AnyDesk de l'entreprise :
# ils sont dans un depot GitHub PRIVE, lu avec le token de l'utilisateur (demande une seule fois par PC, garde chiffre
# dans sa session Windows). Fichiers attendus a la racine de ce depot : config-prive.ini, AnyDesk.exe et glpi-agent-tag.txt.
# Un config-prive.ini a la racine de ce dossier (jamais envoye sur GitHub) sert de secours.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$prive = Join-Path $repo 'config-prive.ini'
$depotPrive = 'DATEEKK/cle-win11-mcie-prive'
$fichierToken = Join-Path $env:LOCALAPPDATA 'MCIE\token-github.txt'
function Read-Prive([string]$Fichier = $prive) {
    $h = @{}
    if (Test-Path -LiteralPath $Fichier) {
        foreach ($l in @(Get-Content -LiteralPath $Fichier -Encoding UTF8)) { if ($l -match '^\s*([A-Z0-9_]+)=(.*)$') { $h[$Matches[1]] = $Matches[2].Trim() } }
    }
    return $h
}
function ConvertTo-Clair([Security.SecureString]$Secret) { (New-Object Management.Automation.PSCredential 'x', $Secret).GetNetworkCredential().Password }
function Read-Token {
    if (-not (Test-Path $fichierToken)) { return '' }
    try { ConvertTo-Clair ((Get-Content $fichierToken -Raw).Trim() | ConvertTo-SecureString -ErrorAction Stop) } catch { '' }
}
function Read-Ligne { [Console]::ReadLine() }   # pas Read-Host : le token serait ecrit dans le journal, et Ctrl+V ne marche pas en saisie masquee
# Telecharge un fichier du depot prive. Rend 200, ou le code d'erreur (401 : token refuse, 404 : absent ou token sans acces, 0 : pas de reponse)
function Get-FichierPrive([string]$Nom, [string]$Cible, [string]$Token) {
    $avant = $ProgressPreference
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest "https://api.github.com/repos/$depotPrive/contents/$Nom" -Headers @{ Authorization = "Bearer $Token"; Accept = 'application/vnd.github.raw+json' } `
            -UserAgent 'MCIE-CLE' -OutFile $Cible -UseBasicParsing -TimeoutSec 120
        return 200
    } catch { if ($_.Exception.Response) { return [int]$_.Exception.Response.StatusCode } else { return 0 } }
    finally { $ProgressPreference = $avant }
}
$secrets = Read-Prive
$token = Read-Token; $refuse = ''
$iniPrive = Join-Path $travail 'config-prive.tmp'
while (-not $Preparer) {
    if (-not $token -and $Suivi) { Write-Warning "Pas de token GitHub valable : mot de passe MCIE07, Bitdefender et AnyDesk de l'entreprise non récupérés."; break }
    if (-not $token) {
        Write-Host ''
        Write-Host 'Token GitHub MCIE (il commence par github_pat_). Demande une seule fois sur ce PC.' -ForegroundColor Yellow
        Write-Host 'Copiez-le, collez-le ici (Ctrl+V) puis Entree. Entree seule : continuer sans.'
        $token = "$(Read-Ligne)".Trim()
        if (-not $token) {   # copie mais pas colle : pris dans le presse-papiers
            $copie = "$(try { Get-Clipboard -ErrorAction Stop | Select-Object -First 1 } catch { })".Trim()
            if ($copie -match '^(github_pat_|ghp_)\w+$' -and $copie -ne $refuse) { $token = $copie } else { break }
        }
    }
    $code = Get-FichierPrive 'config-prive.ini' $iniPrive $token
    if ($code -eq 200) {
        $lus = Read-Prive $iniPrive
        foreach ($n in $lus.Keys) { if ($lus[$n]) { $secrets[$n] = $lus[$n] } }
        New-Item -ItemType Directory -Force -Path (Split-Path $fichierToken) | Out-Null
        ConvertTo-SecureString $token -AsPlainText -Force | ConvertFrom-SecureString | Set-Content $fichierToken -Encoding ASCII
        Write-Host "Reglages de l'entreprise lus sur GitHub ($depotPrive)." -ForegroundColor Green
        break
    }
    if ($code -notin 401, 403, 404) { Write-Warning "GitHub ne repond pas (code $code) : reglages de l'entreprise non lus."; break }
    if ($code -eq 401) { Write-Host 'Token refuse par GitHub : mal copie, expire ou supprime.' -ForegroundColor Red }
    else { Write-Host "Ce token n'a pas acces a $depotPrive, ou config-prive.ini n'y est pas (code $code)." -ForegroundColor Red }
    $refuse = $token; $token = ''
}
Remove-Item $iniPrive -Force -ErrorAction SilentlyContinue
if ($secrets.MDP_ADMIN2 -and -not $secrets.COMPTE_ADMIN2) { $secrets.COMPTE_ADMIN2 = 'MCIE07' }

# Suppression d'un dossier, y compris dans un dossier synchronise (OneDrive...) ou Remove-Item
# echoue parfois sur "fichier introuvable" : rd en secours.
function Remove-Dossier([string]$Chemin) {
    if (-not (Test-Path $Chemin)) { return }
    try { Remove-Item $Chemin -Recurse -Force -ErrorAction Stop }
    catch { cmd /c "rd /s /q `"$Chemin`"" 2>$null; if (Test-Path $Chemin) { throw "Impossible de vider $Chemin : $_" } }
}
# Place sur le disque du PC. S'il en manque, efface ce qui ne sert plus dans cache et travail (jamais ailleurs), du moins utile au plus
# utile, et s'arrete des que ca suffit. S'il en manque encore : arret tout de suite, avec la place a liberer.
function Get-Libre { try { [double]([IO.DriveInfo](Split-Path $cache -Qualifier)).AvailableFreeSpace } catch { [double]::MaxValue } }
function Confirm-Place([double]$Besoin, [string]$FichierWindows = '') {
    if ((Get-Libre) -ge $Besoin) { return }
    $video = @(Get-Content (Join-Path $repo 'MCIE\pilotes.txt') | Where-Object { $_ -like 'Video;*' } | ForEach-Object { $_.Split(';')[1] -replace '[^\w\-]', '_' })
    $inutiles = @(
        # Restes d'une creation precedente
        { Get-Item (Join-Path $travail 'iso'), (Join-Path $travail 'config'), (Join-Path $cache 'office-neuf'), (Join-Path $cache '*.esd.neuf'), (Join-Path $cache 'pilotes\telechargement*'), (Join-Path $cache 'pilotes\*\*.tmp*') -ErrorAction SilentlyContinue }
        # Pilotes graphiques qui ne sont plus dans pilotes.txt
        { if ($video) { Get-ChildItem (Join-Path $cache 'pilotes\Video') -Directory -ErrorAction SilentlyContinue | Where-Object { $video -notcontains $_.Name } } }
        # Ancien Windows, remplace par celui qui est en preparation
        { if ($FichierWindows) { Get-ChildItem $cache -File -Filter '*.esd' | Where-Object { $_.Name -ne $FichierWindows } } }
        { Get-ChildItem $cache -Directory -Filter 'windows-*' | Where-Object { ($_.Name -like 'windows-famille-*') -eq ($Edition -eq 'Famille') } }
    )
    foreach ($liste in $inutiles) {
        foreach ($x in @(& $liste)) {
            if ((Get-Libre) -ge $Besoin) { return }
            Write-Host "Disque presque plein : $($x.FullName) efface (ne sert plus)"
            Remove-Item -LiteralPath $x.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    $libre = Get-Libre
    if ($libre -lt $Besoin) { throw ('Pas assez de place sur le disque {0} de ce PC : libérez encore {1:N0} Go, puis recommencez ({2:N0} Go libres, il en faut {3:N0}).' -f (Split-Path $cache -Qualifier), [math]::Ceiling(($Besoin - $libre) / 1GB), ($libre / 1GB), ($Besoin / 1GB)) }
}
# Dossier du cache "copie" dans la configuration de la cle. Meme disque : simples liens vers les memes fichiers (immediat, pas de
# place perdue ; ces fichiers ne sont jamais modifies ensuite, seulement copies sur la cle). Sinon vraie copie.
if (-not ('McieLien' -as [type])) {
    Add-Type 'using System; using System.Runtime.InteropServices; public static class McieLien { [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool CreateHardLink(string lien, string fichier, IntPtr zero); [DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint etat); }'
}
try { [void][McieLien]::SetThreadExecutionState([uint32]2147483649) } catch { }   # pas de mise en veille pendant la creation
function Copy-Lien([string]$Source, [string]$Cible, [string]$Sauf = '') {
    try {
        $racine = (Resolve-Path -LiteralPath $Source).ProviderPath.TrimEnd('\')
        foreach ($f in Get-ChildItem -LiteralPath $racine -Recurse -File -Force) {
            if ($f.Name -eq $Sauf) { continue }
            $dest = $Cible.TrimEnd('\') + $f.FullName.Substring($racine.Length)
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            if (-not [McieLien]::CreateHardLink($dest, $f.FullName, [IntPtr]::Zero)) { [IO.File]::Copy($f.FullName, $dest, $true) }
        }
    } catch {
        Write-Host "Copie simple de $Source ($_)"
        $options = @('/E', '/MT:8', '/NFL', '/NDL', '/NJH', '/NJS'); if ($Sauf) { $options += '/XF', $Sauf }
        robocopy $Source $Cible @options | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Erreur de copie de $Source (robocopy code $LASTEXITCODE)" }
    }
}
# Dossier Rapports de la cle : mis de cote sur ce PC avant le formatage, puis remis sur la cle. Chaque copie est controlee.
function Copy-Rapports([string]$Source, [string]$Cible) {
    $racine = (Resolve-Path -LiteralPath $Source).ProviderPath.TrimEnd('\'); $nombre = 0
    foreach ($f in Get-ChildItem -LiteralPath $racine -Recurse -File -Force -ErrorAction Stop) {
        $dest = $Cible.TrimEnd('\') + $f.FullName.Substring($racine.Length)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        Copy-Item -LiteralPath $f.FullName -Destination $dest -Force -ErrorAction Stop
        if ((New-Object IO.FileInfo $dest).Length -ne $f.Length) { throw "copie incomplete de $($f.Name)" }
        $nombre++
    }
    return $nombre
}
function Format-Duree([double]$s) {
    if ($s -lt 0 -or [double]::IsInfinity($s) -or [double]::IsNaN($s)) { return '?' }
    $t = [TimeSpan]::FromSeconds([math]::Round($s))
    if ($t.TotalHours -ge 1) { '{0}h{1:00}' -f [int][math]::Floor($t.TotalHours), $t.Minutes } else { '{0} min {1:00} s' -f $t.Minutes, $t.Seconds }
}

# Copie un dossier fichier par fichier avec une barre d'avancement (Go copies, vitesse, temps restant).
# $De / $A : pourcentage global de debut et de fin de l'etape. -Direct : ecriture sans cache Windows
# (cle USB) : la barre suit la vraie vitesse de la cle et rien ne reste en attente a la fin.
function Copy-Dossier([string]$Source, [string]$Cible, [string]$Libelle, [double]$De, [double]$A, [switch]$Direct) {
    $fichiers = @(Get-ChildItem $Source -Recurse -File -Force)
    $total = [double](($fichiers | Measure-Object Length -Sum).Sum)
    if ($total -le 0) { $total = 1 }
    $fait = 0.0
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    $dernier = -1000
    $buffer = New-Object byte[] (4MB)
    $options = if ($Direct) { [IO.FileOptions]::WriteThrough } else { [IO.FileOptions]::SequentialScan }
    $racine = (Resolve-Path $Source).Path.TrimEnd('\')
    foreach ($f in $fichiers) {
        $dest = Join-Path $Cible $f.FullName.Substring($racine.Length).TrimStart('\')
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))   # New-Item refuse la racine d'un lecteur (D:\)
        $in = [IO.File]::OpenRead($f.FullName)
        try {
            $out = New-Object IO.FileStream($dest, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None, 1MB, $options)
            try {
                while (($n = $in.Read($buffer, 0, $buffer.Length)) -gt 0) {
                    $out.Write($buffer, 0, $n)
                    $fait += $n
                    if ($chrono.ElapsedMilliseconds - $dernier -ge 500) {
                        $dernier = $chrono.ElapsedMilliseconds
                        $vitesse = $fait / [math]::Max($chrono.Elapsed.TotalSeconds, 0.1)
                        $frac = $fait / $total
                        $glob = [math]::Round($De + ($A - $De) * $frac, 1)
                        $detail = '{0:N2} Go sur {1:N2} Go - {2:N0} Mo/s - reste {3}' -f ($fait / 1GB), ($total / 1GB), ($vitesse / 1MB), (Format-Duree (($total - $fait) / [math]::Max($vitesse, 1.0)))
                        Write-Progress -Id 0 -Activity $titre -Status "$glob % - $Libelle" -PercentComplete $glob
                        Write-Progress -Id 1 -ParentId 0 -Activity $Libelle -PercentComplete ([int](100 * $frac)) -Status $detail
                        Set-Detail $detail ($De + ($A - $De) * $frac)
                        $Host.UI.RawUI.WindowTitle = "MCIE $glob % - $Libelle"
                    }
                }
            } finally { $out.Dispose() }
        } finally { $in.Dispose() }
    }
    Write-Progress -Id 1 -ParentId 0 -Activity $Libelle -Completed
    $script:pct = $A
    Write-Host ('{0:N2} Go copies en {1}' -f ($total / 1GB), (Format-Duree $chrono.Elapsed.TotalSeconds))
}

# Gros telechargement (BITS : reprend tout seul apres une coupure), avec l'avancement
function Get-GrosFichier([string]$Url, [string]$Cible, [double]$Octets, [string]$Libelle, [double]$De, [double]$A) {
    Remove-Item $Cible -Force -ErrorAction SilentlyContinue
    $job = Start-BitsTransfer -Source $Url -Destination $Cible -DisplayName $Libelle -Priority Foreground -Asynchronous
    $fini = $false; $arret = 0; $chrono = [Diagnostics.Stopwatch]::StartNew()
    try {
        while ($true) {
            $job = Get-BitsTransfer -JobId $job.JobId
            $etat = "$($job.JobState)"
            if ($etat -eq 'Transferred') { break }
            if ($etat -in 'Error', 'Cancelled') { throw "téléchargement interrompu : $($job.ErrorDescription)" }
            if ($etat -eq 'TransientError') { $arret++; if ($arret -gt 600) { throw "téléchargement impossible : $($job.ErrorDescription)" } } else { $arret = 0 }
            $fait = [double]$job.BytesTransferred
            $vitesse = $fait / [math]::Max($chrono.Elapsed.TotalSeconds, 1.0)
            $detail = if ($arret -gt 5) { 'Connexion perdue, nouvel essai...' } else { '{0:N2} Go sur {1:N2} Go - {2:N0} Mo/s - reste {3}' -f ($fait / 1GB), ($Octets / 1GB), ($vitesse / 1MB), (Format-Duree (($Octets - $fait) / [math]::Max($vitesse, 1.0))) }
            $frac = [math]::Min(1.0, $fait / [math]::Max($Octets, 1.0))
            Write-Progress -Id 1 -ParentId 0 -Activity $Libelle -Status $detail -PercentComplete ([int](100 * $frac))
            Set-Detail $detail ($De + ($A - $De) * $frac)
            Start-Sleep 1
        }
        Complete-BitsTransfer $job; $fini = $true
    } finally { if (-not $fini) { Remove-BitsTransfer $job -ErrorAction SilentlyContinue } }
    Write-Progress -Id 1 -ParentId 0 -Activity $Libelle -Completed
}

# Fichiers de demarrage MCIE ajoutes a boot.wim : s'ils changent, les fichiers Windows sont reconstruits
$lanceurs = (Join-Path $repo 'MCIE\WinPE\winpeshl.ini'), (Join-Path $repo 'MCIE\WinPE\mcie-boot.cmd')
$empreinteLanceurs = (($lanceurs | ForEach-Object { (Get-FileHash $_ -Algorithm SHA1).Hash }) -join '').Substring(0, 8)

# ------------------------------------------------------------------ 1. Choix de la cle USB
$usb = $null
if (-not $PasDeCle) {
    Step 'Vérification de la clé USB' recherche 0
    $disks = @(Get-Disk | Where-Object BusType -eq 'USB')
    if (-not $disks) { throw 'Aucune cle USB detectee. Branchez une cle de 32 Go (16 Go minimum).' }
    $disks | Format-Table Number, FriendlyName, @{ n = 'Taille (Go)'; e = { [math]::Round($_.Size / 1GB, 1) } } -AutoSize | Out-Host
    if ($DiskNumber -lt 0) {
        $DiskNumber = if ($disks.Count -eq 1) { $disks[0].Number } else { [int](Read-Host 'Numero de la cle a utiliser') }
    }
    $usb = $disks | Where-Object Number -eq $DiskNumber
    if (-not $usb) { throw "Le disque $DiskNumber n'est pas une cle USB." }
    if ($TailleDisque -gt 0 -and [math]::Abs($usb.Size - $TailleDisque) -gt 100MB) { throw 'La clé choisie a changé : rebranchez-la et recommencez.' }
    if ($usb.Size -lt 13GB) { throw 'La clé doit faire au moins 16 Go (32 Go conseillés).' }
    Write-Host "La cle '$($usb.FriendlyName)' ($([math]::Round($usb.Size / 1GB, 1)) Go) va etre effacee, sauf son dossier Rapports." -ForegroundColor Yellow
    if (-not $Suivi -and ((Read-Host 'Taper OUI pour continuer') -replace '[^a-zA-Z]', '') -notin 'OUI', 'O') { throw 'Annule.' }
}

# ------------------------------------------------------------------ 2. Fichiers Windows (cache\windows-*)
function Get-ProIndex([string]$Image) {
    foreach ($i in Get-WindowsImage -ImagePath $Image) {
        $d = Get-WindowsImage -ImagePath $Image -Index $i.ImageIndex
        if ($d.EditionId -eq $editionId) { return $d }
    }
    throw "Edition $Edition introuvable dans $Image"
}

# "26300.9711.261011-1601.26h2..." : version et date d'un fichier de Microsoft, ou de l'image construite avec lui
function Get-VersionFichier([string]$Nom) {
    if ($Nom -notmatch '(?<!\d)(\d{5})\.(\d+)\.(\d{6})-\d{4}(?!\d)') { return $null }
    return [pscustomobject]@{ Version = [version]"$($Matches[1]).$($Matches[2])"; Date = [datetime]::ParseExact($Matches[3], 'yyMMdd', [Globalization.CultureInfo]::InvariantCulture) }
}
# Catalogue Windows 11 donne par le service Windows Update, comme l'outil de creation de media de Microsoft : il change chaque mois
function Save-Catalogue([string]$Cab) {
    $corps = @{ Products = 'PN=Windows.Products.Cab.amd64&V=26100.0.0.0'; DeviceAttributes = 'DUScan=1;OSVersion=10.0.26100.1' } | ConvertTo-Json -Compress
    $rep = Invoke-RestMethod 'https://fe3.delivery.mp.microsoft.com/UpdateMetadataService/updates/search/v1/bydeviceinfo' -Method Post `
        -ContentType 'application/json' -Headers @{ Accept = '*/*' } -Body $corps -TimeoutSec 60
    if ($rep -is [array]) { $rep = $rep[0] }
    $f = @($rep.FileLocations | Where-Object { $_.FileName -eq 'products.cab' })[0]
    if (-not $f.Url -or -not $f.Digest) { throw 'reponse de Microsoft inattendue' }
    Invoke-WebRequest $f.Url -OutFile $Cab -UseBasicParsing -TimeoutSec 120
    $sha = [Security.Cryptography.SHA256]::Create()
    if ([Convert]::ToBase64String($sha.ComputeHash([IO.File]::ReadAllBytes($Cab))) -ne $f.Digest) { throw 'catalogue abime pendant le telechargement' }
}
# Fichier Windows 11 le plus recent qui ne depasse pas $buildMax. $null si Microsoft ne repond pas ou ne propose qu'une version pas encore validee.
function Get-FichierWindows {
    $cab = Join-Path $cache 'products.cab'; $liste = Join-Path $cache 'products.xml'
    $sources = if ($ancienCatalogueSeul) { , 'ancien' } else { 'actuel', 'ancien' }
    foreach ($source in $sources) {
        try {
            Remove-Item $cab, $liste -Force -ErrorAction SilentlyContinue
            if ($source -eq 'actuel') { Save-Catalogue $cab } else { Invoke-WebRequest $CatalogUrl -OutFile $cab -UseBasicParsing -TimeoutSec 120 }
            & expand.exe $cab $liste | Out-Null   # expand refuse un dossier cible contenant le .cab
            [xml]$catalog = Get-Content $liste -Raw
            $tous = @($catalog.SelectNodes('//File') | Where-Object { $_.LanguageCode -eq $Langue -and $_.Architecture -eq 'x64' -and $_.FileName -match 'CLIENTCONSUMER' })
            if (-not $tous) { throw "aucun fichier Windows 11 x64 '$Langue'" }
            $tous = @($tous | Where-Object { Get-VersionFichier $_.FileName })
            $choix = $tous | Where-Object { (Get-VersionFichier $_.FileName).Version.Major -le $buildMax } | Sort-Object { (Get-VersionFichier $_.FileName).Version } -Descending | Select-Object -First 1
            if ($choix) { return $choix }
            if (-not $tous) { throw 'noms de fichiers inattendus' }
            Write-Warning "Microsoft propose une nouvelle version de Windows 11 ($((Get-VersionFichier $tous[0].FileName).Version)), pas encore validée pour la clé : elle garde la version précédente."
        } catch { Write-Host "Catalogue Microsoft ($source) : $_" -ForegroundColor Yellow }
    }
    return $null
}
# Image Windows deja construite sur ce PC pour cette edition, la plus recente
function Get-ImagePrete {
    $prefixe = if ($Edition -eq 'Pro') { 'windows-' } else { "windows-$($Edition.ToLower())-" }
    foreach ($d in Get-ChildItem $cache -Directory -Filter 'windows-*' -ErrorAction SilentlyContinue) {
        if ($d.Name -notmatch "^$prefixe\d{5}\." -or -not $d.Name.EndsWith("-$empreinteLanceurs") -or -not (Test-Path (Join-Path $d.FullName 'pret.txt'))) { continue }
        $v = Get-VersionFichier $d.Name
        if ($v -and $v.Version.Major -le $buildMax) { [pscustomobject]@{ Dossier = $d.FullName; Version = $v.Version; Date = $v.Date } }
    }
}

# --- Secure Boot. Microsoft signe le demarrage avec son certificat de 2011 ou celui de 2023 : un PC qui n'a pas le bon refuse la cle.
# Les deux versions sont gardees dans efi\mcie\2011 et efi\mcie\2023 ; efi\boot recoit celle qui est choisie (2011 si rien n'est demande).
function Get-AnneeSignature([string]$Fichier) {
    # Signature contenue dans le fichier : Get-AuthenticodeSignature peut donner a la place celle du catalogue de Windows
    $emetteur = try { [Security.Cryptography.X509Certificates.X509Certificate]::CreateFromSignedFile($Fichier).Issuer } catch { '' }
    if ($emetteur -match 'UEFI CA 2023') { '2023' } elseif ($emetteur -match 'PCA 2011') { '2011' } else { '' }
}
# $Boot : dossier Windows\Boot de boot.wim. Memes fichiers que le script officiel de Microsoft (Make2023BootableMedia.ps1)
function Save-Demarrages([string]$Media, [string]$Boot) {
    $jeux = @(
        @{ Efi = "$Media\efi\boot\bootx64.efi"; Mgr = "$Media\bootmgr.efi"; Polices = "$Media\efi\microsoft\boot\fonts"; Stl = "$Media\efi\microsoft\boot\boot.stl" },
        @{ Efi = "$Boot\EFI\bootmgfw.efi"; Mgr = "$Boot\EFI\bootmgr.efi"; Polices = "$Boot\Fonts"; Stl = "$Boot\EFI\boot.stl" },
        @{ Efi = "$Boot\EFI_EX\bootmgfw_EX.efi"; Mgr = "$Boot\EFI_EX\bootmgr_EX.efi"; Polices = "$Boot\FONTS_EX"; Stl = "$Boot\EFI\boot.stl" })
    foreach ($j in $jeux) {
        if (-not (Test-Path $j.Efi)) { continue }
        $annee = Get-AnneeSignature $j.Efi
        $cible = "$Media\efi\mcie\$annee"
        if (-not $annee -or (Test-Path $cible)) { continue }
        New-Item -ItemType Directory -Force -Path "$cible\fonts" | Out-Null
        Copy-Item $j.Efi "$cible\bootx64.efi" -Force
        if (Test-Path $j.Mgr) { Copy-Item $j.Mgr "$cible\bootmgr.efi" -Force }
        if (Test-Path $j.Stl) { Copy-Item $j.Stl "$cible\boot.stl" -Force }
        foreach ($p in Get-ChildItem $j.Polices -Filter *.ttf -ErrorAction SilentlyContinue) { Copy-Item $p.FullName "$cible\fonts\$($p.Name -replace '_EX\.ttf$', '.ttf')" -Force }
        Write-Host "Demarrage Secure Boot $annee garde."
    }
}
function Set-Demarrage([string]$Media) {
    $voulu = if ($Demarrage2023) { '2023' } else { '2011' }
    $jeu = "$Media\efi\mcie\$voulu"
    if (-not (Test-Path "$jeu\bootx64.efi")) {
        $actuel = Get-AnneeSignature "$Media\efi\boot\bootx64.efi"
        if ($actuel -and $actuel -ne $voulu) { Write-Warning "Secure Boot : ce Windows ne contient pas le démarrage signé $voulu, la clé utilise celui de $actuel. Si un PC la refuse, désactivez Secure Boot le temps de l'installation." }
        return
    }
    foreach ($f in @{ De = 'bootx64.efi'; Vers = 'efi\boot\bootx64.efi' }, @{ De = 'bootmgr.efi'; Vers = 'bootmgr.efi' }, @{ De = 'boot.stl'; Vers = 'efi\microsoft\boot\boot.stl' }) {
        if (-not (Test-Path "$jeu\$($f.De)")) { continue }
        $vers = "$Media\$($f.Vers)"
        if (Test-Path $vers) { Set-ItemProperty $vers -Name IsReadOnly -Value $false }
        Copy-Item "$jeu\$($f.De)" $vers -Force
    }
    New-Item -ItemType Directory -Force -Path "$Media\efi\microsoft\boot\fonts" | Out-Null
    foreach ($p in Get-ChildItem "$jeu\fonts" -Filter *.ttf) {
        $vers = "$Media\efi\microsoft\boot\fonts\$($p.Name)"
        if (Test-Path $vers) { Set-ItemProperty $vers -Name IsReadOnly -Value $false }
        Copy-Item $p.FullName $vers -Force
    }
    Write-Host "Demarrage de la cle : signature Secure Boot $voulu."
}

$ancienCatalogueSeul = $PSBoundParameters.ContainsKey('CatalogUrl')
if (Test-Etape image) {   # ===== Windows (saute si seuls d'autres fichiers sont a rafraichir)
$prete = $null
if ($SourceIso) {
    $isoItem = Get-Item (Resolve-Path $SourceIso).Path
    $sourceTxt = $isoItem.Name
    $cle = 'iso-{0}-{1}' -f $isoItem.Length, $isoItem.LastWriteTimeUtc.Ticks
} else {
    Step 'Recherche de la dernière version de Windows 11' recherche 0.3 1
    $ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest est tres lent avec sa barre de progression
    $file = Get-FichierWindows
    $ProgressPreference = 'Continue'
    if ($file) {
        $trouve = Get-VersionFichier $file.FileName
        Write-Host "Version trouvee : $($file.FileName) ($([math]::Round([int64]$file.Size / 1GB, 2)) Go)"
        $sourceTxt = $file.FileName
        $cle = [IO.Path]::GetFileNameWithoutExtension($file.FileName)
    }
    # Microsoft publie un nouveau Windows chaque mois : l'image deja prete ressert tant qu'elle a moins de 45 jours de retard sur lui
    # (tout refaire est long, et les PC ont de toute facon les dernieres mises a jour a installer).
    $prete = if ($refaire.image) { $null } else { Get-ImagePrete | Sort-Object Version | Select-Object -Last 1 }
    if ($prete -and $file -and $trouve.Version -gt $prete.Version -and ($trouve.Date - $prete.Date).TotalDays -ge 45) { $prete = $null }
    if (-not $file -and -not $prete) { throw 'Microsoft ne donne pas de fichier Windows 11 utilisable pour le moment. Vérifiez la connexion Internet, puis réessayez.' }
    # Seul l'ancien catalogue a repondu : les PC auront beaucoup plus de mises a jour a faire
    if (-not $prete -and ((Get-Date) - $trouve.Date).TotalDays -gt 150) { Write-Warning "Windows de la clé : version du $($trouve.Date.ToString('dd/MM/yyyy')) seulement, les mises à jour seront longues sur les PC. Recréez la clé plus tard pour avoir la version récente." }
}
if ($prete) {
    $base = $prete.Dossier
    $sourceTxt = (Get-Content (Join-Path $base 'pret.txt') -Encoding UTF8 | Select-Object -First 1) -replace '^Windows : ' -replace ' - construit le .*$'
} else {
    $cle = ($cle -replace '[^A-Za-z0-9._-]', '_') + "-$empreinteLanceurs"
    if ($Edition -ne 'Pro') { $cle = "$($Edition.ToLower())-$cle" }   # Pro garde le nom de cache d'avant
    $base = Join-Path $cache "windows-$cle"
}
if ((Test-Path (Join-Path $base 'pret.txt')) -and -not $refaire.image) {
    $poids.windows = 0; $poids.image = 0
    Step 'Windows 11 est déjà prêt sur ce PC' image 0
} else {
    $media = Join-Path $travail 'media'
    $wim = "$media\sources\install.wim"
    # Reprise : la derniere creation s'est arretee au decoupage (disque plein), tout le reste etait fait
    $reprise = Join-Path $travail 'media-prete.txt'
    $dejaFait = $false
    if ((Test-Path $wim) -and -not $refaire.image) {
        if (Test-Path $reprise) { $dejaFait = (Get-Content $reprise -Raw).Trim() -eq $cle }
        elseif ($file -and (Test-Path "$media\sources\install*.swm")) {   # arret d'avant cette reprise : reconnu au decoupage commence
            try { $v = Get-WindowsImage -ImagePath $wim -Index 1; $dejaFait = "$($v.Version)" -eq "10.0.$($trouve.Version)" -and $v.EditionId -eq $editionId } catch { }
        }
    }
    if ($dejaFait) {
        $poids.windows = 0
        Write-Host 'Fichiers Windows deja prepares par la creation precedente : reprise au decoupage.' -ForegroundColor Green
        Get-Item "$media\sources\install*.swm" -ErrorAction SilentlyContinue | Remove-Item -Force
    } else {   # ===== preparation complete
    Remove-Item $reprise -Force -ErrorAction SilentlyContinue
    if (Test-Path $media) { Remove-Item $media -Recurse -Force }
    New-Item -ItemType Directory -Path $media | Out-Null
    $ProgressPreference = 'Continue'   # barres de progression de BITS et de DISM

    if ($SourceIso) {
        Step "Copie de l'ISO $sourceTxt" windows 0 1
        $img = Mount-DiskImage -ImagePath $isoItem.FullName -PassThru
        try {
            $drive = ($img | Get-Volume).DriveLetter + ':\'
            robocopy $drive $media /E /XF install.wim install.esd /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
            $src = @("${drive}sources\install.wim", "${drive}sources\install.esd") | Where-Object { Test-Path $_ } | Select-Object -First 1
            $pro = Get-ProIndex $src
            Write-Host "Edition : $($pro.ImageName) - version $($pro.Version)"
            Step "Extraction de l'édition $Edition" image 0.1 0.8 "$media\sources\install.wim" ([double](Get-Item $src).Length)
            Export-WindowsImage -SourceImagePath $src -SourceIndex $pro.ImageIndex -DestinationImagePath "$media\sources\install.wim" -CompressionType max | Out-Null
        } finally { Dismount-DiskImage -ImagePath $isoItem.FullName | Out-Null }
    } else {
        $esd = Join-Path $cache $file.FileName
        # Le catalogue actuel donne une empreinte SHA-256, l'ancien une SHA-1
        $algo = if ($file.Sha256) { 'SHA256' } else { 'SHA1' }
        $expected = "$($file.$algo)".ToUpper()
        if (-not $expected) { throw 'Le catalogue de Microsoft ne donne pas l''empreinte du fichier Windows.' }
        # L'empreinte d'un fichier deja verifie est notee a cote : pas besoin de relire 6 Go a chaque fois
        $marque = "$esd.verifie"
        $signature = '{0}|{1}|{2}' -f $expected, (Get-Item $esd -ErrorAction SilentlyContinue).Length, (Get-Item $esd -ErrorAction SilentlyContinue).LastWriteTimeUtc.Ticks
        $valid = (Test-Path $esd) -and (Test-Path $marque) -and ((Get-Content $marque -Raw).Trim() -eq $signature)
        if ($refaire.windows) { $valid = $false }
        elseif (-not $valid -and (Test-Path $esd)) {
            Step 'Vérification du fichier Windows déjà téléchargé' windows 0 0.1
            $valid = (Get-FileHash $esd -Algorithm $algo).Hash -eq $expected
        }
        # Place : le fichier de Microsoft, puis l'image, puis l'image decoupee pour la cle (les deux en meme temps)
        $manque = 2.4 * [double]$file.Size + 2GB; if (-not $valid) { $manque += [double]$file.Size }
        Confirm-Place $manque $file.FileName
        if ($valid) { $poids.windows = 0; Write-Host 'Deja telechargee (cache), empreinte verifiee.' -ForegroundColor Green }
        else {
            # L'ancien fichier n'est remplace qu'une fois le nouveau telecharge et verifie
            $neufEsd = "$esd.neuf"
            Step 'Téléchargement de Windows 11' windows 0 0.92
            Get-GrosFichier $file.FilePath $neufEsd ([double]$file.Size) 'Téléchargement de Windows 11' (Get-Pct windows 0) (Get-Pct windows 0.92)
            Step 'Vérification du fichier téléchargé' windows 0.92 1
            if ((Get-FileHash $neufEsd -Algorithm $algo).Hash -ne $expected) { Remove-Item $neufEsd -Force; throw 'Fichier Windows corrompu (empreinte incorrecte), recommencez.' }
            Write-Host 'Empreinte correcte.' -ForegroundColor Green
            Get-ChildItem $cache -Filter *.esd | Remove-Item -Force   # anciennes versions
            Get-ChildItem $cache -Filter *.esd.verifie | Remove-Item -Force
            Move-Item $neufEsd $esd -Force
        }
        $i = Get-Item $esd
        '{0}|{1}|{2}' -f $expected, $i.Length, $i.LastWriteTimeUtc.Ticks | Set-Content $marque -Encoding ASCII

        # Le fichier ESD contient : 1 = fichiers du support, 2 = WinPE, 3 = Setup, puis les editions
        Step "Préparation des fichiers d'installation (1/3)" image 0 0.08
        Expand-WindowsImage -ImagePath $esd -Index 1 -ApplyPath $media | Out-Null
        Step "Préparation des fichiers d'installation (2/3)" image 0.08 0.2
        Export-WindowsImage -SourceImagePath $esd -SourceIndex 2 -DestinationImagePath "$media\sources\boot.wim" -CompressionType max | Out-Null
        Export-WindowsImage -SourceImagePath $esd -SourceIndex 3 -DestinationImagePath "$media\sources\boot.wim" -CompressionType max -Setbootable | Out-Null
        $pro = Get-ProIndex $esd
        Write-Host "Edition : $($pro.ImageName) - version $($pro.Version)"
        Step "Préparation de $nomEdition (3/3), l'étape la plus longue" image 0.2 0.82 "$media\sources\install.wim" ([double]$file.Size)
        Export-WindowsImage -SourceImagePath $esd -SourceIndex $pro.ImageIndex -DestinationImagePath "$media\sources\install.wim" -CompressionType max | Out-Null
    }

    # L'installeur 24H2 lance les commandes de autounattend.xml sans fenetre : on remplace son demarrage
    # (index 2 de boot.wim) par mcie-boot.cmd, qui lance MCIE\WinPE\Ask.cmd depuis la cle.
    Step 'Ajout du démarrage MCIE' image 0.82 0.92
    # Un montage reste parfois enregistre apres un script interrompu : on le libere, puis on monte
    # dans un dossier neuf pour ne jamais dependre d'un ancien montage.
    Get-WindowsImage -Mounted -ErrorAction SilentlyContinue | Where-Object { $_.Path -match '\\mcie-mount|\\travail\\montage' } |
        ForEach-Object { Dismount-WindowsImage -Path $_.Path -Discard -ErrorAction SilentlyContinue | Out-Null }
    Clear-WindowsCorruptMountPoint -ErrorAction SilentlyContinue | Out-Null
    Get-ChildItem $env:TEMP, $travail -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^(mcie-mount|montage)' |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $mount = Join-Path $travail ('montage-{0:yyyyMMddHHmmss}' -f (Get-Date))
    New-Item -ItemType Directory -Path $mount | Out-Null
    Set-ItemProperty "$media\sources\boot.wim" -Name IsReadOnly -Value $false
    Mount-WindowsImage -ImagePath "$media\sources\boot.wim" -Index 2 -Path $mount | Out-Null
    try {
        Copy-Item $lanceurs "$mount\Windows\System32" -Force
        try { Save-Demarrages $media "$mount\Windows\Boot" } catch { Write-Warning "Secure Boot : choix du démarrage impossible ($_), la clé garde celui de Microsoft." }
        Dismount-WindowsImage -Path $mount -Save | Out-Null
    } catch { Dismount-WindowsImage -Path $mount -Discard | Out-Null; throw }
    Remove-Item $mount -Recurse -Force -ErrorAction SilentlyContinue

    foreach ($f in 'efi\boot\bootx64.efi', 'bootmgr', 'sources\boot.wim', 'sources\install.wim') {
        if (-not (Test-Path (Join-Path $media $f))) { throw "Fichier manquant dans les fichiers d'installation : $f" }
    }
    Set-Content $reprise $cle -Encoding ASCII
    }   # ===== fin de la preparation complete

    # FAT32 obligatoire pour demarrer en UEFI sur tous les PC : fichiers de 4 Go max, d'ou le decoupage.
    # Ask.cmd et l'installeur savent installer depuis install.swm, y compris dans une ISO.
    if ((Get-Item $wim).Length -ge 4GB - 1MB) {
        Step 'Découpage pour la clé USB' image 0.92 1
        Confirm-Place (1.03 * (Get-Item $wim).Length + 300MB) $(if ($file) { $file.FileName })
        Split-WindowsImage -ImagePath $wim -SplitImagePath "$media\sources\install.swm" -FileSize 3800 | Out-Null
        Remove-Item $wim -Force
    }

    # Mise en cache (simple renommage, meme disque) ; les anciennes versions sont supprimees
    # (l'autre edition garde la sienne : passer de Pro a Famille ne refait plus tout)
    Get-ChildItem $cache -Directory -Filter 'windows-*' | Where-Object { ($_.Name -like 'windows-famille-*') -eq ($Edition -eq 'Famille') } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    Move-Item $media $base
    Remove-Item $reprise -Force -ErrorAction SilentlyContinue
    "Windows : $sourceTxt - construit le $(Get-Date -Format 'dd/MM/yyyy HH:mm')" | Set-Content (Join-Path $base 'pret.txt') -Encoding UTF8
}
Write-Progress -Id 1 -ParentId 0 -Activity 'DISM' -Completed

}   # ===== fin de Windows

# ------------------------------------------------------------------ 3. Configuration MCIE (refaite a chaque fois)
Step 'Ajout de la configuration MCIE' logiciels 0
$config = Join-Path $travail 'config'
Remove-Dossier $config
New-Item -ItemType Directory -Path $config | Out-Null
if (-not $Preparer) {   # ===== configuration de la cle (inutile pour rafraichir les fichiers du PC)
Copy-Item (Join-Path $repo 'autounattend.xml') $config -Force
robocopy (Join-Path $repo 'MCIE') (Join-Path $config 'MCIE') /E /XD Logs /XF answers.ini setup.exe /NFL /NDL /NJH /NJS | Out-Null
# choice.exe (absent de WinPE) : compte a rebours de l'ecran "Windows deja installe" de Ask.cmd, sans reconstruire boot.wim
try {
    $outils = Join-Path $config 'MCIE\WinPE\outils'
    New-Item -ItemType Directory -Force -Path $outils | Out-Null
    Copy-Item (Join-Path $env:WINDIR 'System32\choice.exe') $outils -Force
    foreach ($l in 'fr-FR', 'en-US') {
        $mui = Join-Path $env:WINDIR "System32\$l\choice.exe.mui"
        if (Test-Path $mui) { New-Item -ItemType Directory -Force -Path (Join-Path $outils $l) | Out-Null; Copy-Item $mui (Join-Path $outils $l) -Force }
    }
} catch { Write-Warning "choice.exe non copie : $_" }
# Ajout des reglages secrets au config.ini de la cle
$cfgCle = Join-Path $config 'MCIE\config.ini'
$contenu = [Collections.Generic.List[string]](Get-Content $cfgCle)
# Edition notee sur la cle ; Famille : pas de compte de secours ni de cle Pro de l'entreprise
function Set-Reglage([string]$Nom, [string]$Valeur) {
    $i = $contenu.FindIndex({ param($x) $x -match "^$Nom=" })
    if ($i -ge 0) { $contenu[$i] = "$Nom=$Valeur" } else { $contenu.Add("$Nom=$Valeur") }
}
foreach ($nomReglage in $secrets.Keys) { if ($nomReglage -ne 'LIEN_BITDEFENDER_FAMILLE') { Set-Reglage $nomReglage $secrets[$nomReglage] } }
# Bitdefender : un lien GravityZone par edition. La cle ne recoit que le sien, jamais celui de l'autre edition
$nomLien = if ($Edition -eq 'Famille') { 'LIEN_BITDEFENDER_FAMILLE' } else { 'LIEN_BITDEFENDER' }
Set-Reglage 'LIEN_BITDEFENDER' "$($secrets[$nomLien])"
Set-Reglage 'EDITION' $Edition
# Famille : pas d'outil d'aide non plus. Sans lui, Ask.cmd ne demande pas le type de client
if ($Edition -eq 'Famille') { Remove-Item (Join-Path $config 'MCIE\Aide') -Recurse -Force -ErrorAction SilentlyContinue }
if ($Edition -eq 'Famille') { Set-Reglage 'COMPTE_ADMIN2' ''; Set-Reglage 'MDP_ADMIN2' ''; Set-Reglage 'CLE_WINDOWS' '' }
# Wi-Fi de l'atelier : cles Famille seulement
if ($Edition -ne 'Famille') { Set-Reglage 'WIFI_SSID' ''; Set-Reglage 'WIFI_MDP' '' }
elseif (-not $secrets.WIFI_SSID) { Write-Warning 'Wi-Fi : WIFI_SSID absent de config-prive.ini, il faudra un câble Ethernet pour les mises à jour des PC.' }
Set-Content $cfgCle $contenu -Encoding UTF8
if ($Edition -eq 'Pro') {
    if ($secrets.MDP_ADMIN2) { Write-Host "Compte de secours : $($secrets.COMPTE_ADMIN2) sera cree sur les PC." -ForegroundColor Green }
    else { Write-Warning "Compte de secours MCIE07 : pas de mot de passe (MDP_ADMIN2) lu sur GitHub, il ne sera PAS cree sur les PC." }
}
if (-not ($contenu -match '^LIEN_BITDEFENDER=.')) {
    # Sans le lien, Bitdefender n'est pas propose dans la liste des logiciels de la cle
    Write-Warning "Bitdefender : pas de lien ($nomLien) lu sur GitHub, il ne sera pas propose."
    $f = Join-Path $config 'MCIE\apps.txt'
    Set-Content $f @(Get-Content $f | Where-Object { $_ -notmatch '^\d+;[^;]*;bitdefender;' }) -Encoding ASCII
}
if ($Edition -ne 'Pro') {
    # Cle generique et textes de l'edition choisie dans le fichier de reponses et l'ecran de questions
    $f = Join-Path $config 'autounattend.xml'
    (Get-Content $f -Raw) -replace 'VK7JG-NPHTM-C97JM-9MPGT-3V66T', $cleGenerique -replace 'Windows 11 Pro', $nomEdition | Set-Content $f -Encoding ASCII -NoNewline
    $f = Join-Path $config 'MCIE\WinPE\Ask.cmd'
    (Get-Content $f -Raw) -replace 'Windows 11 Pro', $nomEdition | Set-Content $f -Encoding ASCII -NoNewline
}
}   # ===== fin de la configuration
# Installeurs des applications : derniere version telechargee chez l'editeur au moment de creer la cle,
# pour que l'installation se fasse depuis la cle, sans winget. Garde en cache si le site ne repond pas.
# Meme lecture de apps.txt que MCIE\Scripts\Common.ps1 (Get-McieApps)
$applis = Get-Content (Join-Path $repo 'MCIE\apps.txt') | Where-Object { $_ -and $_ -notmatch '^\s*#' } | ForEach-Object {
    $f = $_.Split(';')
    [pscustomobject]@{ Nom = $f[1]; Type = $f[2]; Valeur = $f[3]; Source = $f[6]; Winget = $f[7]; Jours = 14 }
}
# LibreOffice : propose avec Office au debut de l'installation, meme principe (sur la cle, garde 60 jours en cache)
$applis = @($applis) + [pscustomobject]@{ Nom = 'LibreOffice'; Type = 'fichier'; Valeur = 'LibreOffice\LibreOffice.msi'; Source = 'libreoffice'; Winget = 'TheDocumentFoundation.LibreOffice'; Jours = 60 }
if (-not (Test-Etape logiciels)) { $applis = @() }
$cacheApps = Join-Path $cache 'installeurs'
New-Item -ItemType Directory -Force -Path $cacheApps, (Join-Path $config 'MCIE\Installeurs'), (Join-Path $config 'MCIE\LibreOffice') | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

# Adresse de telechargement d'une application (colonne Source de apps.txt)
function Get-AdresseAppli([string]$Source) {
    if ($Source -eq 'libreoffice') {
        $racine = 'https://download.documentfoundation.org/libreoffice/stable/'
        $v = [regex]::Matches((Invoke-WebRequest $racine -UseBasicParsing -TimeoutSec 60).Content, 'href="(\d+(?:\.\d+)+)/"') |
            ForEach-Object { [version]$_.Groups[1].Value } | Sort-Object -Descending | Select-Object -First 1
        if (-not $v) { throw 'version de LibreOffice introuvable' }
        return "$racine$v/win/x86_64/LibreOffice_${v}_Win_x86-64.msi"
    }
    if ($Source -eq 'adobe-reader') {
        # Service utilise par la page de telechargement d'Adobe pour les entreprises (installeur complet, sans offre McAfee)
        $q = 'lang=fr&site=enterprise&os=Windows%2011&country=FR&nativeOs=Windows%2010&api_key=dc-get-adobereader-cdn'
        $r = Invoke-RestMethod "https://rdc.adobe.io/reader/products?$q" -Headers @{ 'x-api-key' = 'dc-get-adobereader-cdn' } -TimeoutSec 60
        $prod = @($r.products.reader | Where-Object { $_.displayName -match '64' })[0]
        if (-not $prod) { throw 'version d''Adobe Reader introuvable' }
        $n = "$($prod.version)" -replace '\D', ''
        if ($n.Length -eq 12) { $n = $n.Substring(2) }   # 2025.001.20521 -> 2500120521
        return "https://ardownload2.adobe.com/pub/adobe/acrobat/win/AcrobatDC/$n/AcroRdrDCx64${n}_fr_FR.exe"
    }
    $page, $motif = $Source.Trim() -split '\s+', 2
    if (-not $motif) { return $page }
    $rep = Invoke-WebRequest $page -UseBasicParsing -TimeoutSec 60
    $m = [regex]::Match($rep.Content, 'href="([^"]*?' + $motif + ')"', 'IgnoreCase')
    if (-not $m.Success) { throw "lien introuvable sur $page" }
    return [Uri]::new($rep.BaseResponse.ResponseUri, $m.Groups[1].Value).AbsoluteUri
}
function Test-Signature([string]$Fichier, [string]$Editeur = '.') {
    $sig = Get-AuthenticodeSignature -LiteralPath $Fichier
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch $Editeur) { throw "signature de l'editeur invalide ($($sig.Status))" }
    return $sig.SignerCertificate.GetNameInfo('SimpleName', $false)
}
$aPrendre = @($applis | Where-Object { $_.Type -eq 'fichier' -and $_.Source }); $numero = 0
foreach ($app in $aPrendre) {
    $enCache = Join-Path $cacheApps (Split-Path $app.Valeur -Leaf)
    $tmp = Join-Path $cacheApps ('neuf-' + (Split-Path $app.Valeur -Leaf))
    $age = if (Test-Path $enCache) { ((Get-Date) - (Get-Item $enCache).LastWriteTime).TotalDays } else { 9999 }
    Step "$($app.Nom)" logiciels ($numero / ($aPrendre.Count + 1)) (($numero + 1) / ($aPrendre.Count + 1)) $tmp; $numero++
    if ($age -lt $app.Jours -and -not $refaire.logiciels) {
        Write-Host ("{0} : en cache ({1:N0} jours), pas de telechargement" -f $app.Nom, $age)
    } else {
        try {
            try {
                $source = Get-AdresseAppli $app.Source
                Invoke-WebRequest $source -OutFile $tmp -UseBasicParsing
                $signe = Test-Signature $tmp
            } catch {
                # Secours : meme installeur officiel par winget, sur le PC qui cree la cle
                $e = "$_"
                if (-not $app.Winget -or -not (Get-Command winget.exe -ErrorAction SilentlyContinue)) { throw }
                Write-Host "$($app.Nom) : $e ; essai avec winget"
                $dw = Join-Path $cacheApps 'winget'
                Remove-Dossier $dw
                & winget.exe download --id $app.Winget --exact --source winget --architecture x64 --download-directory $dw --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Null
                $f = Get-ChildItem $dw -Recurse -File -ErrorAction SilentlyContinue | Where-Object Extension -eq ([IO.Path]::GetExtension($app.Valeur)) | Sort-Object Length -Descending | Select-Object -First 1
                if (-not $f) { throw "$e ; winget n'a rien telecharge" }
                Move-Item -LiteralPath $f.FullName $tmp -Force
                Remove-Dossier $dw
                $signe = Test-Signature $tmp
            }
            Move-Item $tmp $enCache -Force
            (Get-Item $enCache).LastWriteTime = Get-Date
            Write-Host ("{0} : {1:N0} Mo, signe par {2}" -f $app.Nom, ((Get-Item $enCache).Length / 1MB), $signe)
        } catch {
            Remove-Item $tmp -Force -ErrorAction SilentlyContinue
            if (Test-Path $enCache) { Write-Warning "$($app.Nom) : telechargement impossible ($_), version en cache utilisee." }
            else { Write-Warning "$($app.Nom) : telechargement impossible ($_). Il manquera sur la cle." }
        }
    }
    if (-not $Preparer -and (Test-Path $enCache)) { Copy-Item $enCache (Join-Path $config "MCIE\$($app.Valeur)") -Force }
}

# AnyDesk : le fichier fourni par MCIE (il peut etre personnalise, il n'est donc pas dans le depot public). Il est pris
# dans le depot GitHub prive ; sinon prive\AnyDesk.exe, puis dans Telechargements / Bureau / Documents ; sinon version officielle du site AnyDesk.
$anydesk = Join-Path $repo 'prive\AnyDesk.exe'
$empreinteFournie = '12EAA51C45EDD1EA95CA6808D96FE1E7E33485A90F601B5CC138226A3B222041'
if (-not $Preparer) { try {
    Step 'AnyDesk' logiciels ($numero / ($aPrendre.Count + 1)) 1
    New-Item -ItemType Directory -Force -Path (Split-Path $anydesk) | Out-Null
    $neufAny = "$anydesk.tmp"
    if ($token -and (Get-FichierPrive 'AnyDesk.exe' $neufAny $token) -eq 200) {
        [void](Test-Signature $neufAny 'AnyDesk|philandro')
        Move-Item $neufAny $anydesk -Force
        Write-Host "AnyDesk : lu sur GitHub ($depotPrive)"
    }
    Remove-Item $neufAny -Force -ErrorAction SilentlyContinue
    if (-not (Test-Path $anydesk)) {
        $trouves = @(Get-ChildItem (Join-Path $env:SystemDrive 'Users\*\Downloads\AnyDesk*.exe'), (Join-Path $env:SystemDrive 'Users\*\Desktop\AnyDesk*.exe'), (Join-Path $env:SystemDrive 'Users\*\Documents\AnyDesk*.exe') -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending)
        $pris = $trouves | Where-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash -eq $empreinteFournie } | Select-Object -First 1
        if (-not $pris) { $pris = $trouves | Where-Object { try { [void](Test-Signature $_.FullName 'AnyDesk|philandro'); $true } catch { $false } } | Select-Object -First 1 }
        if ($pris) { Copy-Item -LiteralPath $pris.FullName $anydesk; Write-Host "AnyDesk : $($pris.FullName) garde dans prive\AnyDesk.exe" }
        else {
            Write-Warning 'AnyDesk : votre fichier est introuvable dans Telechargements, version officielle du site utilisee (pour mettre la votre : prive\AnyDesk.exe).'
            Invoke-WebRequest 'https://download.anydesk.com/AnyDesk.exe' -OutFile (Join-Path $cacheApps 'AnyDesk.exe') -UseBasicParsing
        }
    }
    $src = if (Test-Path $anydesk) { $anydesk } else { Join-Path $cacheApps 'AnyDesk.exe' }
    [void](Test-Signature $src 'AnyDesk|philandro')
    Copy-Item $src (Join-Path $config 'MCIE\Installeurs\AnyDesk.exe') -Force
    Write-Host 'AnyDesk : sur la cle'
} catch { if ("$_" -eq 'ANNULE') { throw }; Write-Warning "AnyDesk absent de la cle : $_" } }

# GLPI Agent (cles Pro, propose au client "Contrat") : la liste des entreprises vient du depot prive, sinon de prive\glpi-agent-tag.txt.
# Elle contient des noms de clients : jamais dans ce depot public, et Ask.cmd ne la copie pas sur les PC.
# Agent officiel, version fixe et empreinte verifiee (pour changer de version : adresse et empreinte ci-dessous).
$glpiVersion = '1.20'
$glpiEmpreinte = '3767A04DE4267B7F67C2CDD6EF9AD383187143BCBD030CB4683D7D678E4970B4'
# "TAG;Description" par ligne ; ecarte les lignes "Non utilise", les doublons et les tags avec un guillemet
function Read-TagsGlpi([string]$Fichier) {
    $octets = [IO.File]::ReadAllBytes($Fichier)
    $texte = try { (New-Object Text.UTF8Encoding($false, $true)).GetString($octets) } catch { [Text.Encoding]::GetEncoding(1252).GetString($octets) }
    $vus = @{}
    foreach ($l in $texte.TrimStart([char]0xFEFF) -split '\r?\n') {
        if (-not $l.Trim() -or $l -match '^\s*#') { continue }
        $tag, $nom = @($l -split ';', 2 | ForEach-Object { $_.Trim() })
        if (-not $tag -or $tag -match '["\p{Cc}]' -or $tag.Length -gt 100 -or "$tag;$nom" -match '(^|;)\s*non utilis' -or $vus[$tag]) { continue }
        $vus[$tag] = $true
        if ($nom) { "$tag;$nom" } else { $tag }
    }
}
if (-not $Preparer -and $Edition -eq 'Pro') { try {
    $listeGlpi = Join-Path $repo 'prive\glpi-agent-tag.txt'
    New-Item -ItemType Directory -Force -Path (Split-Path $listeGlpi) | Out-Null
    $neufGlpi = "$listeGlpi.tmp"
    if ($token -and (Get-FichierPrive 'glpi-agent-tag.txt' $neufGlpi $token) -eq 200) { Move-Item $neufGlpi $listeGlpi -Force }
    Remove-Item $neufGlpi -Force -ErrorAction SilentlyContinue
    if (-not (Test-Path $listeGlpi)) { throw "glpi-agent-tag.txt absent de $depotPrive" }
    if (-not $secrets.GLPI_SERVEUR) { throw 'GLPI_SERVEUR absent de config-prive.ini' }
    $tagsGlpi = @(Read-TagsGlpi $listeGlpi)
    if (-not $tagsGlpi) { throw 'glpi-agent-tag.txt ne contient aucun tag' }
    $msiGlpi = Join-Path $cacheApps "GLPI-Agent-$glpiVersion-x64.msi"
    if (-not (Test-Path $msiGlpi) -or (Get-FileHash $msiGlpi -Algorithm SHA256).Hash -ne $glpiEmpreinte) {
        Set-Detail 'GLPI Agent' $script:pct
        Invoke-WebRequest "https://github.com/glpi-project/glpi-agent/releases/download/$glpiVersion/GLPI-Agent-$glpiVersion-x64.msi" -OutFile $msiGlpi -UseBasicParsing
        if ((Get-FileHash $msiGlpi -Algorithm SHA256).Hash -ne $glpiEmpreinte) { Remove-Item $msiGlpi -Force; throw 'fichier telecharge different de la version officielle attendue' }
    }
    $dossierGlpi = Join-Path $config 'MCIE\GLPI'
    New-Item -ItemType Directory -Force -Path $dossierGlpi | Out-Null
    Copy-Item $msiGlpi (Join-Path $dossierGlpi 'GLPI-Agent.msi') -Force
    [IO.File]::WriteAllLines((Join-Path $dossierGlpi 'tags.txt'), [string[]]$tagsGlpi, (New-Object Text.UTF8Encoding($false)))   # en dernier : sa presence fait proposer GLPI
    Write-Host "GLPI Agent $glpiVersion : sur la cle, $($tagsGlpi.Count) entreprises"
} catch { if ("$_" -eq 'ANNULE') { throw }; Write-Warning "GLPI Agent : il ne sera pas propose sur cette cle ($_)." } }

# Pilotes de MCIE\pilotes.txt (stockage Intel RST/VMD et AMD RAID, Wi-Fi, Ethernet, pave tactile) : dernier pilote du catalogue Microsoft Update pour chaque
# puce de MCIE\pilotes.txt, verifie (signature Microsoft) et garde en cache si le catalogue ne repond pas.
# Ils vont dans \Pilotes a la racine de la cle (pas dans MCIE, pour ne pas les recopier sur le PC).
$cachePil = Join-Path $cache 'pilotes'
New-Item -ItemType Directory -Force -Path $cachePil | Out-Null
$catalogue = 'https://www.catalog.update.microsoft.com'
$dejaPris = @{}
# Identifiants PCI geres par un pilote (lus dans ses .inf). Un identifiant avec SUBSYS n'est garde que si le pilote
# ne prend pas la puce de facon generale.
function Get-IdsPilote([string]$Chemin) {
    $ids = @{}
    foreach ($inf in Get-ChildItem $Chemin -Recurse -Filter *.inf) {
        foreach ($m in [regex]::Matches((Get-Content -LiteralPath $inf.FullName -Raw), 'PCI\\(VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4})(&SUBSYS_[0-9A-F]{8})?', 'IgnoreCase')) { $ids[$m.Value.Substring(4).ToUpper()] = $true }
    }
    return @($ids.Keys | Where-Object { $_.Length -le 17 -or -not $ids[$_.Substring(0, 17)] })
}
# Un pilote graphique decompresse fait plusieurs milliers de petits fichiers, tres lents a ecrire sur une cle USB : l'archive .cab de
# Microsoft va telle quelle sur la cle (un seul fichier, environ deux fois plus petit) et Ask.cmd la decompresse sur le disque du PC.
# En cache : paquet.cab, ses .inf (puces prises en charge) et guid.txt. complet.txt : archive d'un autre format, decompressee entierement.
function Save-ArchivePilote([string]$Url, [string]$Fichier, [string]$Nom, [double]$De, [double]$A, [string]$Origine = '') {
    $octets = 0.0
    try { $q = [Net.WebRequest]::Create($Url); $q.Method = 'HEAD'; $q.Timeout = 30000; if ($Origine) { $q.Referer = $Origine }; $r = $q.GetResponse(); $octets = [double]$r.ContentLength; $r.Close() } catch { }
    if ($Origine) {   # drivers.amd.com ne donne le fichier que depuis une page d'amd.com, ce que BITS ne sait pas indiquer
        Remove-Item $Fichier -Force -ErrorAction SilentlyContinue
        $chrono = [Diagnostics.Stopwatch]::StartNew()
        $code = Invoke-Cache "$env:SystemRoot\System32\curl.exe" "--fail --location --silent --retry 3 --connect-timeout 30 --speed-limit 1000 --speed-time 120 --referer $Origine --output `"$Fichier`" $Url" {
            $fait = 0.0
            try { $f = [IO.File]::Open($Fichier, 'Open', 'Read', 'ReadWrite'); $fait = [double]$f.Length; $f.Close() } catch { }
            $vitesse = $fait / [math]::Max($chrono.Elapsed.TotalSeconds, 1.0)
            Set-Detail ('{0:N2} Go sur {1:N2} Go - {2:N0} Mo/s' -f ($fait / 1GB), ($octets / 1GB), ($vitesse / 1MB)) ($De + ($A - $De) * [math]::Min(1.0, $fait / [math]::Max($octets, 1GB)))
        }
        if ($code -ne 0) { throw "téléchargement impossible (curl code $code)" }
        return
    }
    if ($octets -gt 50MB) {   # gros fichier : BITS, avec la vitesse affichee
        try { Get-GrosFichier $Url $Fichier $octets $Nom $De $A; return }
        catch { if ("$_" -eq 'ANNULE') { throw }; Write-Host "$Nom : $_, nouvel essai"; Remove-Item $Fichier -Force -ErrorAction SilentlyContinue }
    }
    Invoke-WebRequest $Url -OutFile $Fichier -UseBasicParsing
}
# Lance un programme sans fenetre ; $Suivre est appele toutes les secondes (annulation comprise). Renvoie son code de sortie.
function Invoke-Cache([string]$Programme, [string]$Arguments, [scriptblock]$Suivre = { Test-Annulation }) {
    $p = Start-Process -FilePath $Programme -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    $null = $p.Handle                                           # sans cela, ExitCode reste vide
    try { while (-not $p.WaitForExit(1000)) { & $Suivre } } finally { if (-not $p.HasExited) { try { $p.Kill() } catch { } } }
    return $p.ExitCode
}
# Pilotes generalistes de NVIDIA et d'AMD (lignes NVIDIA et AMD de pilotes.txt) : un seul fichier pour toute une generation de
# cartes, au lieu d'un pilote du catalogue Microsoft par modele. Renvoie l'adresse de la derniere version.
function Get-LienOfficiel([string]$Marque, [string]$Reglage) {
    if ($Marque -eq 'NVIDIA') {
        $serie, $modele = $Reglage -split '/'
        $r = Invoke-RestMethod "https://gfwsl.geforce.com/services_toolkit/services/com/nvidia/services/AjaxDriverService.php?func=DriverManualLookup&psfid=$serie&pfid=$modele&osID=135&languageCode=1033&dch=1&isWHQL=1&numberOfResults=5" -UseBasicParsing -TimeoutSec 60
        $lien = @($r.IDS | ForEach-Object { [Uri]::UnescapeDataString("$($_.downloadInfo.DownloadURL)") } | Where-Object { $_ -match '^https://[\w.]+\.nvidia\.com/\S+-dch-whql\.exe$' })[0]
        if (-not $lien) { throw 'lien absent de la reponse de NVIDIA' }
        return $lien
    }
    # AMD : page du pilote | fin du nom du fichier | adresse utilisee si la page ne repond pas ou a change
    $page, $fin, $secours = $Reglage -split '\|'
    try {
        $html = (Invoke-WebRequest $page -UseBasicParsing -TimeoutSec 60).Content
        $lien = [regex]::Match($html, "https://drivers\.amd\.com/drivers/whql-amd-software-adrenalin-edition-[\w.\-]*$fin\.exe").Value
        if ($lien) { return $lien }
        Write-Host "Page d'AMD sans lien $fin : version connue utilisee"
    } catch { Write-Host "Page d'AMD indisponible ($_) : version connue utilisee" }
    return $secours
}
# Sort le seul pilote d'affichage ($Partie) de l'installateur officiel et le range dans $Cible : paquet.cab + ses .inf
function Convert-PiloteOfficiel([string]$Fichier, [string]$Partie, [string]$Cible) {
    # L'installateur est une archive 7z precedee d'un petit programme : seule l'archive est gardee
    $archive = "$Fichier.7z"; $sortie = "$Cible.extrait"
    try {
        $lu = [IO.File]::OpenRead($Fichier)
        try {
            $octets = New-Object byte[] ([int][math]::Min($lu.Length, 32MB)); $n = 0
            while ($n -lt $octets.Length) { $k = $lu.Read($octets, $n, $octets.Length - $n); if ($k -le 0) { break }; $n += $k }
            $texte = [Text.Encoding]::GetEncoding(28591).GetString($octets)
            $marque = '7z' + [char]0xBC + [char]0xAF + [char]0x27 + [char]0x1C
            $pos = $texte.IndexOf($marque, [StringComparison]::Ordinal)
            # Le programme peut contenir la meme suite d'octets : l'archive est celle dont l'en-tete tombe juste
            while ($pos -ge 0) {
                if ($pos + 32 -le $octets.Length -and $octets[$pos + 6] -eq 0) {
                    $fin = [double]$pos + 32 + [BitConverter]::ToUInt64($octets, $pos + 12) + [BitConverter]::ToUInt64($octets, $pos + 20)
                    if ($fin -le $lu.Length -and $fin -gt $lu.Length / 2) { break }
                }
                $pos = $texte.IndexOf($marque, $pos + 1, [StringComparison]::Ordinal)
            }
            if ($pos -lt 0) { throw 'installateur de format inconnu' }
            [void]$lu.Seek($pos, 'Begin')
            $ecrit = [IO.File]::Create($archive); try { $lu.CopyTo($ecrit, 4MB) } finally { $ecrit.Close() }
        } finally { $lu.Close() }
        # tar de Windows 11 lit le 7z ; sinon 7-Zip ou WinRAR s'ils sont sur ce PC
        $outils = @(
            @("$env:SystemRoot\System32\tar.exe", "-xf `"$archive`" -C `"$sortie`" $($Partie -replace '\\', '/')"),
            @("$env:ProgramFiles\7-Zip\7z.exe", "x -y -o`"$sortie`" `"$archive`" $Partie"),
            @("$env:ProgramFiles\WinRAR\WinRAR.exe", "x -ibck -inul -y `"$archive`" $Partie\* `"$sortie\\`"")
        )
        $racine = Join-Path $sortie $Partie; $bon = $false
        foreach ($o in $outils) {
            if (-not (Test-Path $o[0])) { continue }
            Remove-Item $sortie -Recurse -Force -ErrorAction SilentlyContinue
            New-Item -ItemType Directory -Force -Path $sortie | Out-Null
            $code = Invoke-Cache $o[0] $o[1]
            if ($code -eq 0 -and (Test-Path $racine) -and (Get-ChildItem $racine -Recurse -Filter *.inf)) { $bon = $true; break }
            Write-Host "$(Split-Path $o[0] -Leaf) n'a pas pu ouvrir l'archive (code $code)"
        }
        if (-not $bon) { throw 'archive illisible sur ce PC : installer 7-Zip, puis recommencer' }
        Remove-Item $archive -Force
        # Une seule archive .cab : un seul fichier a ecrire sur la cle, et Ask.cmd sait deja l'ouvrir
        $racine = (Get-Item $racine).FullName
        $ddf = "$Cible.ddf"
        $lignes = @('.OPTION EXPLICIT', '.Set CabinetNameTemplate=paquet.cab', ".Set DiskDirectory1=`"$Cible`"", '.Set MaxDiskSize=0', '.Set Cabinet=on', '.Set Compress=on',
            '.Set CompressionType=MSZIP', '.Set FolderSizeThreshold=500000000', '.Set UniqueFiles=off', '.Set RptFileName=nul', '.Set InfFileName=nul')
        $lignes += Get-ChildItem $racine -Recurse -File | ForEach-Object { "`"$($_.FullName)`" `"$($_.FullName.Substring($racine.Length + 1))`"" }
        Set-Content $ddf $lignes -Encoding Default
        $code = Invoke-Cache "$env:SystemRoot\System32\makecab.exe" "/F `"$ddf`""
        $paquet = Join-Path $Cible 'paquet.cab'
        if ($code -eq 0 -and (Test-Path $paquet)) { Get-ChildItem $racine -Recurse -Filter *.inf | Copy-Item -Destination $Cible }
        else {   # pas d'archive : les fichiers vont tels quels sur la cle, plus lent mais complet
            Write-Host "makecab code $code : pilote garde en fichiers"
            Remove-Item $paquet -Force -ErrorAction SilentlyContinue
            Get-ChildItem $racine | Move-Item -Destination $Cible
            Set-Content (Join-Path $Cible 'complet.txt') 'fichiers'
        }
    } finally { Remove-Item $archive, $sortie, "$Cible.ddf" -Recurse -Force -ErrorAction SilentlyContinue }
}
$videoCouvert = @{}                                             # puces graphiques deja prises par un pilote de la cle
$indexPilotes = [Collections.Generic.List[string]]::new()       # lu par Ask.cmd : seuls les pilotes du PC sont ajoutes a Windows
$lignesPilotes = @(if (Test-Etape pilotes) { Get-Content (Join-Path $repo 'MCIE\pilotes.txt') | Where-Object { $_ -and $_ -notmatch '^\s*#' } })
$numero = 0; $petiteCle = $false
foreach ($ligne in $lignesPilotes) {
    $cat, $nom, $hwid, $motTitre = $ligne.Split(';')
    Step 'Pilotes' pilotes ($numero / $lignesPilotes.Count) (($numero + 1) / $lignesPilotes.Count); $numero++
    Set-Detail "$nom ($numero sur $($lignesPilotes.Count))" $script:pct
    $dossierPilote = Join-Path $cachePil ($cat + '\' + ($nom -replace '[^\w\-]', '_'))
    $officiel = $hwid -in 'NVIDIA', 'AMD'
    if ($cat -eq 'Video' -and -not $officiel -and $videoCouvert[$hwid.Substring(4)]) { Write-Host "$nom : deja pris en charge par un autre pilote de la cle"; continue }
    $marquePilote = Join-Path $dossierPilote 'guid.txt'
    # Pilote deja en cache mais decompresse (ancienne methode) : retelecharge une fois pour avoir l'archive. Stockage : charge depuis la cle.
    $enArchive = $cat -ne 'Stockage'
    $bonFormat = -not $enArchive -or (Test-Path (Join-Path $dossierPilote 'paquet.cab')) -or (Test-Path (Join-Path $dossierPilote 'complet.txt'))
    $recent = $bonFormat -and (Test-Path $marquePilote) -and ((Get-Date) - (Get-Item $marquePilote).LastWriteTime).TotalDays -lt $(if ($officiel) { 90 } else { 30 }) -and -not $refaire.pilotes
    # Cle de 16 Go : Windows, Office et les logiciels la remplissent deja, ces gros pilotes seraient telecharges pour rien
    if ($officiel -and $usb -and $usb.Size -lt 20GB) {
        if (-not $petiteCle) { $petiteCle = $true; Write-Warning "Clé de 16 Go : sans les pilotes graphiques NVIDIA et AMD, trop gros. Windows Update les installera sur les PC. Prenez une clé de 32 Go pour les avoir dès l'installation." }
        continue
    }
    if ($recent) { Write-Host "$nom : en cache" }
    elseif ($officiel) { try {
        $url = Get-LienOfficiel $hwid $motTitre
        if ($bonFormat -and -not $refaire.pilotes -and (Test-Path $marquePilote) -and (Get-Content $marquePilote -Raw).Trim() -eq $url) {
            (Get-Item $marquePilote).LastWriteTime = Get-Date
            Write-Host "$nom : deja a jour (cache)"
        } else {
            $fichier = Join-Path $cachePil 'telechargement.exe'
            $neuf = "$dossierPilote.tmp"
            $etatSuivi.ETAPE = "Pilotes : $nom"
            $arrivee = Get-Pct pilotes ($numero / $lignesPilotes.Count)
            try {
                Save-ArchivePilote $url $fichier $nom $script:pct $arrivee $(if ($hwid -eq 'AMD') { 'https://www.amd.com/' })
                $sig = Get-AuthenticodeSignature $fichier
                $editeur = @{ NVIDIA = 'NVIDIA Corporation'; AMD = 'Advanced Micro Devices' }[$hwid]
                if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch $editeur) { throw "signature $hwid invalide ($($sig.Status))" }
                Set-Detail 'Préparation du pilote pour la clé...' $arrivee
                Remove-Item $neuf -Recurse -Force -ErrorAction SilentlyContinue
                New-Item -ItemType Directory -Force -Path $neuf | Out-Null
                Convert-PiloteOfficiel $fichier $(if ($hwid -eq 'AMD') { 'Packages\Drivers\Display' } else { 'Display.Driver' }) $neuf
                Set-Content (Join-Path $neuf 'guid.txt') $url
                Remove-Item $dossierPilote -Recurse -Force -ErrorAction SilentlyContinue
                Move-Item $neuf $dossierPilote
            } finally { Remove-Item $fichier, $neuf -Recurse -Force -ErrorAction SilentlyContinue }
            Write-Host "$nom : $(($url -split '/')[-1])"
        }
    } catch {
        if ("$_" -eq 'ANNULE') { throw }
        if (Test-Path $marquePilote) { Write-Warning "$nom : site du fabricant indisponible ($_), version en cache utilisee." }
        else { Write-Warning "$nom : pilote non telecharge ($_). Windows Update l'installera sur le PC." ; continue }
    } }
    else { try {
        $page = (Invoke-WebRequest "$catalogue/Search.aspx?q=$([Uri]::EscapeDataString($hwid))" -UseBasicParsing -TimeoutSec 60).Content
        # Une ligne de resultat = cellules id="<guid>_C<colonne>_R<ligne>" : 1 titre, 2 produits, 4 date, 5 version
        $res = @{}
        foreach ($m in [regex]::Matches($page, 'id="([0-9a-fA-F-]{36})_C(\d)_R\d+"[^>]*>(.*?)</td>', 'Singleline')) {
            $g = $m.Groups[1].Value
            if (-not $res[$g]) { $res[$g] = @{ Guid = $g } }
            $res[$g][[int]$m.Groups[2].Value] = ([regex]::Replace($m.Groups[3].Value, '<[^>]+>', ' ') -replace '\s+', ' ').Trim()
        }
        # Pilote Windows 11 de preference ; sinon pilote "Windows 10 et ulterieur" (beaucoup de puces Ethernet Realtek n'ont que ca)
        $candidats = @($res.Values | Where-Object { $_[2] -match 'Windows 11' -and $_[1] -match $motTitre -and "$($_[1]) $($_[2])" -notmatch 'ARM64' })
        if (-not $candidats) { $candidats = @($res.Values | Where-Object { $_[2] -match 'Windows 10' -and $_[2] -notmatch 'Server' -and $_[1] -match $motTitre -and "$($_[1]) $($_[2])" -notmatch 'ARM64' }) }
        $choix = $candidats | ForEach-Object {
            $d = [datetime]::MinValue; [void][datetime]::TryParseExact($_[4], 'M/d/yyyy', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)
            $v = [version]'0.0'; [void][version]::TryParse($_[5], [ref]$v)
            [pscustomobject]@{ Guid = $_.Guid; Titre = $_[1]; Date = $d; Version = $v }
        } | Sort-Object Date, Version -Descending | Select-Object -First 1
        if (-not $choix) { throw 'aucun pilote Windows 10/11 trouve dans le catalogue' }
        $deja = Join-Path $dossierPilote 'guid.txt'
        if ($bonFormat -and -not $refaire.pilotes -and (Test-Path $deja) -and (Get-Content $deja -Raw).Trim() -eq $choix.Guid) {
            (Get-Item $deja).LastWriteTime = Get-Date
            Write-Host "$nom : $($choix.Titre) (cache)"
        } else {
            $corps = @{ updateIDs = '[{"size":0,"languages":"","uidInfo":"' + $choix.Guid + '","updateID":"' + $choix.Guid + '"}]' }
            $dl = (Invoke-WebRequest "$catalogue/DownloadDialog.aspx" -Method Post -Body $corps -UseBasicParsing -TimeoutSec 60).Content
            $url = [regex]::Match($dl, "url\s*=\s*'(https?://[^']+)'").Groups[1].Value
            if (-not $url) { throw 'lien de telechargement introuvable' }
            $fichier = Join-Path $cachePil "telechargement$([IO.Path]::GetExtension(([Uri]$url).AbsolutePath))"
            $etatSuivi.ETAPE = "Pilotes : $nom"
            Save-ArchivePilote $url $fichier $nom $script:pct (Get-Pct pilotes ($numero / $lignesPilotes.Count))
            $sig = Get-AuthenticodeSignature $fichier
            if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') { Remove-Item $fichier -Force; throw "signature Microsoft invalide ($($sig.Status))" }
            $neuf = "$dossierPilote.tmp"
            Remove-Item $neuf -Recurse -Force -ErrorAction SilentlyContinue
            New-Item -ItemType Directory -Force -Path $neuf | Out-Null
            if ($enArchive -and $fichier -like '*.cab') { & expand.exe $fichier -F:*.inf $neuf | Out-Null }
            if (Get-ChildItem $neuf -Recurse -Filter *.inf) { Move-Item $fichier (Join-Path $neuf 'paquet.cab') }
            else {
                & expand.exe $fichier -F:* $neuf | Out-Null
                Remove-Item $fichier -Force
                Set-Content (Join-Path $neuf 'complet.txt') 'archive decompressee'
            }
            if (-not (Get-ChildItem $neuf -Recurse -Filter *.inf)) { throw 'archive sans fichier .inf' }
            Set-Content (Join-Path $neuf 'guid.txt') $choix.Guid
            Remove-Item $dossierPilote -Recurse -Force -ErrorAction SilentlyContinue
            Move-Item $neuf $dossierPilote
            Write-Host "$nom : $($choix.Titre) du $($choix.Date.ToString('dd/MM/yyyy'))"
        }
    } catch {
        if ("$_" -eq 'ANNULE') { throw }
        if (Test-Path $marquePilote) { Write-Warning "$nom : catalogue Microsoft indisponible ($_), version en cache utilisee." }
        else { Write-Warning "$nom : pilote non telecharge ($_)." ; continue }
    } }
    # Plusieurs puces peuvent avoir le meme pilote : copie une seule fois
    $g = (Get-Content (Join-Path $dossierPilote 'guid.txt') -Raw).Trim()
    if ($dejaPris[$g]) { continue }
    $dejaPris[$g] = $true
    $relatif = $cat + '\' + (Split-Path $dossierPilote -Leaf)
    $paquet = Join-Path $dossierPilote 'paquet.cab'
    if (Test-Path $paquet) { $relatif += '.cab' }
    if (-not $Preparer) {
        $surCle = Join-Path $config "Pilotes\$relatif"
        if (Test-Path $paquet) {
            New-Item -ItemType Directory -Force -Path (Split-Path $surCle) | Out-Null
            $lien = try { [McieLien]::CreateHardLink($surCle, $paquet, [IntPtr]::Zero) } catch { $false }
            if (-not $lien) { Copy-Item $paquet $surCle -Force }
        } else { Copy-Lien $dossierPilote $surCle 'guid.txt' }
    }
    if ($officiel) {
        # Pilote NVIDIA : un .inf par marque de PC. Le nom du bon .inf est mis en 3e colonne, sinon Windows prendrait les 40.
        # Les identifiants precis (SUBSYS) passent d'abord ; une puce deja prise par un pilote precedent est ignoree.
        $infDe = @{}
        foreach ($inf in Get-ChildItem $dossierPilote -Recurse -Filter *.inf | Sort-Object { $_.Name -ne 'nv_dispi.inf' }, Name) {
            foreach ($m in [regex]::Matches((Get-Content -LiteralPath $inf.FullName -Raw), 'PCI\\(VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4})(&SUBSYS_[0-9A-F]{8})?', 'IgnoreCase')) {
                $id = $m.Value.Substring(4).ToUpper()
                if (-not $infDe[$id]) { $infDe[$id] = $inf.Name }
            }
        }
        $ids = @($infDe.Keys | Where-Object { -not $videoCouvert[$_] -and -not $videoCouvert[$_.Substring(0, 17)] -and
            ($_.Length -le 17 -or $infDe[$_.Substring(0, 17)] -ne $infDe[$_]) } | Sort-Object @{ e = { $_.Length }; Descending = $true }, { $_ })
        foreach ($id in $ids) { $indexPilotes.Add("$id;$relatif" + $(if ($hwid -eq 'NVIDIA') { ";$($infDe[$id])" })); $videoCouvert[$id] = $true }
        Write-Host "$nom : $(@($infDe.Keys | ForEach-Object { $_.Substring(0, 17) } | Sort-Object -Unique).Count) puces prises en charge"
        continue
    }
    $ids = @(Get-IdsPilote $dossierPilote)
    # Stockage (demarrage du PC) et adaptateurs USB (branches plus tard) : toujours ajoutes
    if ($cat -eq 'Stockage' -or -not $ids) { $indexPilotes.Add("TOUS;$relatif") }
    else { foreach ($id in $ids) { $indexPilotes.Add("$id;$relatif") } }
    if ($cat -eq 'Video') { foreach ($id in $ids) { $videoCouvert[$id] = $true } }
}
# Anciens pilotes graphiques du cache qui ne sont plus dans pilotes.txt (environ 1 Go chacun) : effaces une fois les nouveaux en place
$dossiersVideo = @($lignesPilotes | Where-Object { $_ -like 'Video;*' } | ForEach-Object { $_.Split(';')[1] -replace '[^\w\-]', '_' })
if ($dossiersVideo -and -not @($lignesPilotes | Where-Object { $_ -match '^Video;[^;]+;(NVIDIA|AMD);' } | Where-Object { -not (Test-Path (Join-Path $cachePil "Video\$($_.Split(';')[1] -replace '[^\w\-]', '_')\guid.txt")) })) {
    Get-ChildItem (Join-Path $cachePil 'Video') -Directory -ErrorAction SilentlyContinue | Where-Object { $dossiersVideo -notcontains $_.Name } |
        ForEach-Object { Write-Host "Ancien pilote retire du cache : $($_.Name)"; Remove-Item $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($indexPilotes.Count -and -not $Preparer) { Set-Content (Join-Path $config 'Pilotes\index.txt') $indexPilotes -Encoding ASCII }
# Office 365 / 2021 : fichiers d'installation telecharges ici (Office Deployment Tool de Microsoft), pour que
# l'installation du PC se fasse depuis la cle, sans Internet. Garde en cache : seule une nouvelle version
# d'Office est retelechargee. 365 et 2021 (canal Current) utilisent les memes fichiers.
if (Test-Etape office) {   # ===== Office
Step 'Office' office 0
$cacheOffice = Join-Path $cache 'office'
New-Item -ItemType Directory -Force -Path $cacheOffice | Out-Null
$odt = Join-Path $cacheOffice 'setup.exe'
try {
    Invoke-WebRequest 'https://officecdn.microsoft.com/pr/wsus/setup.exe' -OutFile "$odt.tmp" -UseBasicParsing
    $sig = Get-AuthenticodeSignature "$odt.tmp"
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') { throw "signature Microsoft invalide ($($sig.Status))" }
    Move-Item "$odt.tmp" $odt -Force
} catch {
    Remove-Item "$odt.tmp" -Force -ErrorAction SilentlyContinue
    if (Test-Path $odt) { Write-Warning "Outil Office : telechargement impossible ($_), version en cache utilisee." }
    else { Write-Warning "Outil Office : telechargement impossible ($_)." }
}
# Office se met a jour tout seul sur chaque PC une fois au bureau : inutile de retelecharger
# 3 Go a chaque cle. La version en cache est reutilisee tant qu'elle a moins de 60 jours.
$dejaLa = @(Get-ChildItem "$cacheOffice\Office\Data" -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^\d+\.\d+')
$ageOffice = if ($dejaLa) { ((Get-Date) - ($dejaLa | Sort-Object LastWriteTime -Descending)[0].LastWriteTime).TotalDays } else { 9999 }
if ($ageOffice -lt 60 -and -not $refaire.office) {
    Write-Host ("Office en cache ({0}, {1:N0} jours) reutilise : pas de telechargement. Les PC le mettent a jour une fois au bureau." -f $dejaLa[0].Name, $ageOffice)
} elseif (Test-Path $odt) {
    # Telecharge a part : la version en cache n'est remplacee qu'une fois la nouvelle complete
    $neufOffice = Join-Path $cache 'office-neuf'
    Remove-Dossier $neufOffice
    New-Item -ItemType Directory -Force -Path $neufOffice | Out-Null
    [xml]$doc = Get-Content (Join-Path $repo 'MCIE\Office\office-365.xml')
    $doc.Configuration.Add.SetAttribute('SourcePath', $neufOffice)
    $doc.Configuration.Add.RemoveAttribute('AllowCdnFallback')
    $xmlDl = Join-Path $cacheOffice 'telechargement.xml'
    $doc.Save($xmlDl)
    # L'outil Office n'affiche rien : la barre suit la taille du dossier telecharge (environ 3,3 Go)
    Step 'Téléchargement d''Office' office 0 0.95
    $p = Start-Process $odt -ArgumentList "/download `"$xmlDl`"" -PassThru -NoNewWindow
    $null = $p.Handle   # sans cela, PowerShell 5.1 ne donne pas le code de fin
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    try {
        while (-not $p.WaitForExit(2000)) {
            $fait = [double]((Get-ChildItem $neufOffice -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum)
            $vitesse = $fait / [math]::Max($chrono.Elapsed.TotalSeconds, 1.0)
            $frac = [math]::Min($fait / 3.3GB, 0.99)
            $detail = '{0:N2} Go sur environ 3,3 Go - {1:N1} Mo/s - reste environ {2}' -f ($fait / 1GB), ($vitesse / 1MB), (Format-Duree ([math]::Max(0.0, 3.3GB - $fait) / [math]::Max($vitesse, 1.0)))
            Write-Progress -Id 1 -ParentId 0 -Activity 'Téléchargement d''Office' -PercentComplete ([int](100 * $frac)) -Status $detail
            Set-Detail $detail (Get-Pct office (0.95 * $frac))
        }
    } catch { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; throw }
    Write-Progress -Id 1 -ParentId 0 -Activity 'Téléchargement d''Office' -Completed
    if ($p.ExitCode -eq 0 -and (Test-Path "$neufOffice\Office\Data")) {
        Remove-Dossier "$cacheOffice\Office"
        Move-Item "$neufOffice\Office" "$cacheOffice\Office"
        Get-ChildItem "$cacheOffice\Office\Data" -Directory | ForEach-Object { $_.LastWriteTime = Get-Date }
    } else { Write-Warning "Telechargement d'Office : code $($p.ExitCode)$(if (Test-Path "$cacheOffice\Office\Data") { ', version en cache utilisee' })" }
    Remove-Dossier $neufOffice
}
if (Test-Path $odt) {
    # Une seule version gardee : la plus recente
    $versions = @(Get-ChildItem "$cacheOffice\Office\Data" -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^\d+\.\d+' | Sort-Object { [version]$_.Name } -Descending)
    $versions | Select-Object -Skip 1 | ForEach-Object { Remove-Dossier $_.FullName }
    if ($versions) {
        $trop = Get-ChildItem "$cacheOffice\Office" -Recurse -File | Where-Object Length -ge 4GB
        if ($trop) { Write-Warning "Office : $($trop.Name) depasse 4 Go, impossible sur une cle FAT32." }
        if (-not $Preparer) {
            Step 'Ajout d''Office' office 0.95 1
            Copy-Item $odt (Join-Path $config 'MCIE\Office\setup.exe') -Force
            Copy-Lien "$cacheOffice\Office" (Join-Path $config 'MCIE\Office\Office')
        }
        Write-Host ("Office {0} : {1:N1} Go" -f $versions[0].Name, ((Get-ChildItem "$cacheOffice\Office" -Recurse -File | Measure-Object Length -Sum).Sum / 1GB))
    }
}
}   # ===== fin d'Office
if (-not $Preparer -and -not (Test-Path (Join-Path $config 'MCIE\Office\Office\Data'))) { Write-Warning 'Office absent de la cle : il ne pourra pas etre installe sans Internet.' }

$ProgressPreference = 'Continue'
if (-not $Preparer) {   # ===== ISO, dossier ou cle
try { Set-Demarrage $base } catch { Write-Warning "Secure Boot : $_" }
$commit = try { $ErrorActionPreference = 'Continue'; (git -C $repo rev-parse --short HEAD 2>&1) -join '' } catch { 'inconnu' } finally { $ErrorActionPreference = 'Stop' }
"Cle creee le $(Get-Date -Format 'dd/MM/yyyy HH:mm') - Edition : $Edition - Windows : $sourceTxt - config : commit $commit" |
    Set-Content (Join-Path $config 'MCIE\version.txt') -Encoding UTF8
function Copy-Config([string]$Cible) {
    robocopy $config $Cible /E /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Erreur de copie de la configuration MCIE (robocopy code $LASTEXITCODE)" }
}

# ------------------------------------------------------------------ 4. ISO (optionnel)
if ($Iso -or ($PasDeCle -and -not $Dossier)) {
    Step "Fabrication de l'ISO" cle 0
    $oscdimg = @((Join-Path $PSScriptRoot 'oscdimg.exe'),
        "${env:ProgramFiles(x86)}\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $oscdimg) { Write-Warning 'oscdimg.exe introuvable (Windows ADK) : ISO non creee.' }
    else {
        $staging = Join-Path $travail 'iso'
        if (Test-Path $staging) { Remove-Item $staging -Recurse -Force }
        Copy-Dossier $base $staging 'Préparation de l''ISO' (Get-Pct cle 0) (Get-Pct cle 0.05)
        Remove-Item (Join-Path $staging 'pret.txt') -Force
        Copy-Config $staging
        $out = Join-Path $repo ('out\Win11-{0}-MCIE-{1:yyyy-MM}.iso' -f $Edition, (Get-Date))
        New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
        & $oscdimg -m -o -u2 -udfver102 -lWIN11_MCIE "-bootdata:2#p0,e,b$staging\boot\etfsboot.com#pEF,e,b$staging\efi\microsoft\boot\efisys.bin" $staging $out
        if ($LASTEXITCODE -eq 0) { Write-Host "ISO : $out" -ForegroundColor Green } else { Write-Warning "oscdimg a echoue (code $LASTEXITCODE)" }
        Remove-Item $staging -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ------------------------------------------------------------------ 5. Ecriture sur la cle ou dans un dossier
if ($Dossier) {
    Step "Copie dans le dossier $Dossier" cle 0
    Remove-Dossier $Dossier
    Copy-Dossier $base $Dossier "Copie dans le dossier $Dossier" (Get-Pct cle 0) (Get-Pct cle 0.98)
    Remove-Item (Join-Path $Dossier 'pret.txt') -Force
    Copy-Config $Dossier
    Write-Host "`nDossier pret : copier TOUT son contenu a la racine d'une cle USB formatee en FAT32." -ForegroundColor Green
}
elseif ($usb) {
    # Tout doit tenir sur la cle : verifie AVANT de l'effacer. Les pilotes graphiques sont retires si elle est trop petite.
    # Rapports des PC deja installes : mis de cote dans le cache. Ils y restent si la creation echoue, et la prochaine creation de cette cle les remet.
    $attente = Join-Path $cache ('rapports\cle-' + ("$($usb.SerialNumber)-$($usb.Size)" -replace '[^\w\-]', ''))
    foreach ($l in @(Get-Partition -DiskNumber $usb.Number -ErrorAction SilentlyContinue | Where-Object { "$($_.DriveLetter)" -match '^[A-Z]$' } | ForEach-Object { "$($_.DriveLetter)" })) {
        if (-not (Test-Path -LiteralPath "$l`:\Rapports")) { continue }
        try { Write-Host "Rapports de la cle mis de cote : $(Copy-Rapports "$l`:\Rapports" $attente)" }
        catch { throw "Les rapports de la clé n'ont pas pu être mis de côté ($_). La clé n'a pas été effacée : copiez son dossier Rapports ailleurs, supprimez-le de la clé, puis recommencez." }
    }
    $place = [math]::Min($usb.Size, 32GB) - 300MB
    $mesurer = { [double]((Get-ChildItem (@($base, $config) + @($attente | Where-Object { Test-Path -LiteralPath $_ })) -Recurse -File -Force | Measure-Object Length -Sum).Sum) }
    $besoin = & $mesurer
    # Les plus gros d'abord, et seulement ce qu'il faut
    $index = Join-Path $config 'Pilotes\index.txt'
    $gros = @(Get-ChildItem (Join-Path $config 'Pilotes\Video') -ErrorAction SilentlyContinue |
        Sort-Object { if ($_.PSIsContainer) { (Get-ChildItem $_.FullName -Recurse -File | Measure-Object Length -Sum).Sum } else { $_.Length } } -Descending)
    foreach ($g in $gros) {
        if ($besoin -le $place) { break }
        Write-Warning ("Cle trop petite ({0:N1} Go necessaires) : pilote graphique '{1}' retire, Windows Update l'installera. Cle de 32 Go conseillee." -f ($besoin / 1GB), $g.Name)
        Remove-Dossier $g.FullName
        @(Get-Content $index | Where-Object { $_.Split(';')[1] -ne "Video\$($g.Name)" }) | Set-Content $index -Encoding ASCII
        $besoin = & $mesurer
    }
    if ($besoin -gt $place) { throw ("cle trop petite : {0:N1} Go necessaires, {1:N1} Go disponibles. Elle n'a pas ete effacee." -f ($besoin / 1GB), ($place / 1GB)) }
    Step 'Formatage de la clé' cle 0 0.03
    $cleEffacee = $true; Set-Suivi
    if ($usb.PartitionStyle -ne 'RAW') { Clear-Disk -Number $usb.Number -RemoveData -RemoveOEM -Confirm:$false }
    # Clear-Disk laisse parfois la cle deja initialisee (MBR ou GPT) : Initialize-Disk echoue alors
    Start-Sleep 2
    $style = (Get-Disk -Number $usb.Number).PartitionStyle
    if ($style -eq 'RAW') { Initialize-Disk -Number $usb.Number -PartitionStyle MBR }
    elseif ($style -ne 'MBR') { Set-Disk -Number $usb.Number -PartitionStyle MBR }
    $size = [math]::Min((Get-Disk -Number $usb.Number).LargestFreeExtent, 32GB)   # FAT32 limite a 32 Go par Windows
    $part = New-Partition -DiskNumber $usb.Number -Size $size -IsActive -AssignDriveLetter
    Start-Sleep 3
    Format-Volume -Partition $part -FileSystem FAT32 -NewFileSystemLabel 'WIN11_MCIE' -Confirm:$false | Out-Null
    $letter = (Get-Partition -DiskNumber $usb.Number -PartitionNumber $part.PartitionNumber).DriveLetter
    # Secteur de demarrage pour les anciens PC (BIOS / Legacy / CSM) ; les PC UEFI demarrent sur efi\boot
    $bootsect = Join-Path $base 'boot\bootsect.exe'
    if (Test-Path $bootsect) { & $bootsect /nt60 "$letter`:" /force /mbr | Out-Null }
    else { Write-Warning 'bootsect.exe introuvable : la cle ne demarrera qu''en UEFI.' }

    # Les deux copies sont comptees au poids : la barre avance au rythme reel de la cle
    $part = [double]((Get-ChildItem $base -Recurse -File -Force | Measure-Object Length -Sum).Sum) / [math]::Max($besoin, 1.0)
    $milieu = 0.03 + 0.95 * $part
    Step "Copie de Windows sur la clé ($letter`:)" cle 0.03 $milieu
    Copy-Dossier $base "$letter`:\" "Copie de Windows sur la clé ($letter`:)" (Get-Pct cle 0.03) (Get-Pct cle $milieu) -Direct
    Remove-Item "$letter`:\pret.txt" -Force
    Step "Copie des logiciels et pilotes sur la clé ($letter`:)" cle $milieu 0.98
    Copy-Dossier $config "$letter`:\" "Copie des logiciels et pilotes sur la clé ($letter`:)" (Get-Pct cle $milieu) (Get-Pct cle 0.98) -Direct
    if (Test-Path -LiteralPath $attente) {
        try { Write-Host "Rapports remis sur la cle : $(Copy-Rapports $attente "$letter`:\Rapports")"; Remove-Dossier $attente }
        catch { Write-Warning "Les rapports n'ont pas pu être remis sur la clé ($_). Ils sont gardés sur ce PC : $attente" }
    }
    # Tout est bien ecrit : nombre de fichiers et taille compares avec l'original
    Step 'Vérification de la clé' cle 0.98 1
    foreach ($d in $base, $config) {
        $racine = (Resolve-Path $d).Path.TrimEnd('\')
        foreach ($f in Get-ChildItem $racine -Recurse -File -Force) {
            $rel = $f.FullName.Substring($racine.Length)
            if ($rel -eq '\pret.txt') { continue }
            $sur = New-Object IO.FileInfo "$letter`:$rel"
            if (-not $sur.Exists -or $sur.Length -ne $f.Length) { throw "Fichier mal copié sur la clé : $rel. La clé est peut-être défectueuse." }
        }
    }
    Write-Host "`nCle $nomEdition prete ($letter`:). Version : $sourceTxt" -ForegroundColor Green
}
}   # ===== fin de l'ecriture
try { Remove-Dossier $config } catch { Write-Warning "$_" }
Write-Progress -Id 0 -Activity $titre -Completed
$Host.UI.RawUI.WindowTitle = 'MCIE - termine'
Write-Host ("Termine en {0}." -f (Format-Duree ((Get-Date) - $debut).TotalSeconds)) -ForegroundColor Green
$etatSuivi.PCT = 100.0; $etatSuivi.CIBLE = 100.0; $etatSuivi.ETAPE = 'Terminé'; $etatSuivi.DETAIL = 'En ' + (Format-Duree ((Get-Date) - $debut).TotalSeconds)
Set-Suivi -Etat fini
try { Stop-Transcript | Out-Null } catch { }
