<#
.SYNOPSIS
  Cree la cle USB d'installation Windows 11 Pro MCIE, comme l'outil de creation de media de Microsoft.

.DESCRIPTION
  1. Telecharge la derniere version de Windows 11 directement chez Microsoft (le meme catalogue que
     l'outil de creation de media, renouvele chaque mois), verifie l'empreinte du fichier et le garde en cache.
     La version ne depasse jamais celle de MCIE\config.ini (WINDOWS_MAX), changee a la main apres un essai.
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
  .\tools\Creer-Cle.ps1 -MiseANiveau           # cle qui passe un PC de Windows 10 a 11 sans rien effacer (elle ne demarre pas)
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
    [switch]$FormaterCle,                                          # refait la cle entierement, meme si elle peut etre mise a jour (sinon seuls les fichiers changes sont ecrits)
    [switch]$MiseANiveau,                                          # cle reservee aux mises a niveau de Windows 10, a lancer dans la session du client
    [string]$CatalogUrl = 'https://go.microsoft.com/fwlink/?LinkId=2156292'   # ancien catalogue, fige par Microsoft en juin 2025 : seulement en secours
)
$ErrorActionPreference = 'Stop'
if ($Dossier -or $Preparer) { $PasDeCle = $true }
if ($Suivi -and -not $PasDeCle -and $DiskNumber -lt 0) { throw 'Aucune cle USB choisie.' }
if ($MiseANiveau -and ($Iso -or ($PasDeCle -and -not $Dossier -and -not $Preparer))) { throw 'Une cle de mise a niveau ne demarre pas : pas d''ISO avec -MiseANiveau.' }
# Trois sortes de cles independantes : Pro, Famille et Niveau. Chacune a sa propre image Windows dans le cache, une seule par sorte, et rien des autres
$sorte = if ($MiseANiveau) { 'Niveau' } else { $Edition }
if ($MiseANiveau) { $Edition = 'Pro' }                           # ses reglages sont ceux de l'entreprise ; elle met a niveau les PC sous Pro et sous Famille
# Ce qui doit etre refait meme si une version recente est en cache ("a,b" arrive en un seul morceau depuis un raccourci)
$refaire = @{}
foreach ($x in "$($Rafraichir -join ',')".ToLower() -split '[,\s]+') { if ($x) { $refaire[$x] = $true } }
if ($Reconstruire) { $refaire.image = $refaire.logiciels = $refaire.pilotes = $true }
if ($OfficeNeuf) { $refaire.office = $true }
if ($refaire.windows) { $refaire.image = $true }
# "Fichiers du PC" (-Preparer) : un fichier n'est remplace que si sa version a change. Cle refaite de zero ou -Reconstruire : tout est repris
$forcer = $Reconstruire -or $OfficeNeuf -or -not $Preparer
$script:remplaces = 0; $script:nbAvertis = 0                     # fichiers du PC remplaces ; messages affiches a la fin
# Mise a niveau : le PC garde ses pilotes, la cle n'en a pas
function Test-Etape([string]$Nom) { if ($MiseANiveau -and $Nom -eq 'pilotes') { $false } else { -not $Preparer -or [bool]$refaire[$Nom] } }
# Pro : edition "Professional", compte de secours MCIE07. Famille : edition "Core", sans compte de secours.
$editionId  = @{ Pro = 'Professional'; Famille = 'Core' }[$Edition]
$nomEdition = "Windows 11 $Edition"
$cleGenerique = @{ Pro = 'VK7JG-NPHTM-C97JM-9MPGT-3V66T'; Famille = 'YTMG3-N6DKC-DKB77-7M9GH-8HVX7' }[$Edition]   # cles generiques publiques Microsoft, n'activent pas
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
    elseif ($cleEffacee -and $usb -and "$_" -ne 'ANNULE' -and -not (Get-Disk -Number $usb.Number -ErrorAction SilentlyContinue)) { $raison = "La clé USB a été retirée ou ne répond plus pendant l'écriture. Rebranchez-la (sur un autre port si besoin) et recommencez : son dossier Rapports n'est pas perdu, la prochaine création sur cette clé le garde." }
    if ($officeAvance) { cmd /c "taskkill /PID $($officeAvance.P.Id) /T /F >nul 2>&1" }
    if ($menagePossible) { try { Clear-Restes } catch { } }
    # Arret demande : une etape coupee en route donne souvent une erreur, ce n'en est pas une
    if ($Suivi) { Set-Suivi -Etat $(if ("$_" -eq 'ANNULE' -or (Test-Path (Join-Path $Suivi 'annuler.txt'))) { 'annule' } else { 'erreur' }) -Message $raison }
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
# Creer une cle = copier ce qui est deja sur ce PC : rien n'est recherche ni retelecharge, quel que soit son age. Seul ce qui manque
# est telecharge. Les nouvelles versions se prennent avec "Fichiers du PC" (-Preparer) ; un message le rappelle quand ils sont anciens.
function Test-EnCache([string]$Motif) { Test-Path (Join-Path $cache $Motif) }
if (-not $refaire.logiciels -and (Test-EnCache 'installeurs\*.msi')) { $poids.logiciels = 1 }
if (-not $refaire.pilotes -and (Test-EnCache 'pilotes\*\*\guid.txt')) { $poids.pilotes = 1 }
if (-not $refaire.office -and (Test-EnCache 'office\Office\Data\[0-9]*')) { $poids.office = 1 }
$anciens = @()                                                  # fichiers a rafraichir quand on aura le temps, dit a la fin
function Add-Ancien([string]$Nom, [double]$Age, [int]$Limite) { if ($Age -ge $Limite) { $script:anciens += '{0} ({1:N0} jours)' -f $Nom, $Age } }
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
    $script:nbAvertis++
    if ($Suivi) { try { [IO.File]::AppendAllText((Join-Path $Suivi 'avertissements.txt'), ($Message -replace '\s+', ' ') + "`r`n", [Text.Encoding]::UTF8) } catch { } }
}
$cleEffacee = $false; $menagePossible = $false; $officeAvance = $null
Set-Suivi
# Bouton "Forcer l'arret" du logiciel : le script surveille forcer.txt a part et s'arrete meme si une etape de Windows ne rend pas la main
if ($Suivi) { try { Add-Type -Path (Join-Path $PSScriptRoot 'Arret.cs'); [McieArret]::Surveiller($Suivi) } catch { Write-Host "Arret force indisponible : $_" } }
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
# Telecharge un fichier du depot prive. Rend 200, ou le code d'erreur (401 : token refuse, 404 : absent ou token sans acces, 0 : pas de reponse).
# GitHub donne aussi la date de fin du token : notee dans $script:finToken.
function Get-FichierPrive([string]$Nom, [string]$Cible, [string]$Token) {
    $avant = $ProgressPreference
    try {
        $ProgressPreference = 'SilentlyContinue'
        for ($i = 1; ; $i++) {
            try {
                $r = Invoke-WebRequest "https://api.github.com/repos/$depotPrive/contents/$Nom" -Headers @{ Authorization = "Bearer $Token"; Accept = 'application/vnd.github.raw+json' } `
                    -UserAgent 'MCIE-CLE' -OutFile $Cible -PassThru -UseBasicParsing -TimeoutSec 120
                $fin = [regex]::Match("$(@($r.Headers['github-authentication-token-expiration'])[0])", '^\d{4}-\d\d-\d\d').Value
                if ($fin) { $script:finToken = $fin }
                return 200
            } catch {
                $code = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
                if ($code -in 401, 403, 404 -or $i -ge 3) { return $code }
                Start-Sleep 3   # GitHub ou la connexion hesite : nouvel essai
            }
        }
    } finally { $ProgressPreference = $avant }
}
# Derniers reglages lus sur GitHub, gardes chiffres sur ce PC comme le token : si GitHub ne repond pas, ou si le token est arrive a sa date de fin,
# la cle n'est pas incomplete pour autant. Un token supprime avant sa date (acces retire) les efface.
$fichierReglages = Join-Path $env:LOCALAPPDATA 'MCIE\reglages-prives.txt'
$script:finToken = ''
function Save-ReglagesGardes([string]$Fichier) {
    try {
        $secret = ConvertTo-SecureString ([IO.File]::ReadAllText($Fichier)) -AsPlainText -Force | ConvertFrom-SecureString
        Set-Content $fichierReglages (Get-Date -Format 'yyyy-MM-dd'), $script:finToken, $secret -Encoding ASCII
    } catch { Write-Host "Reglages de l'entreprise non gardes sur ce PC : $_" }
}
# Rend @{ Date; Fin; Texte }, ou rien
function Read-ReglagesGardes {
    if (-not (Test-Path $fichierReglages)) { return }
    try {
        $l = @(Get-Content $fichierReglages)
        @{ Date = [datetime]::ParseExact($l[0], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture); Fin = $l[1]; Texte = ConvertTo-Clair ($l[2] | ConvertTo-SecureString -ErrorAction Stop) }
    } catch { }
}
# Version de Windows 11 la plus recente acceptee sur la cle : un seul endroit, MCIE\config.ini. La suivante ne s'installera plus sur les anciens
# PC (BIOS) et demandera le certificat Secure Boot de 2023 : ces deux lignes changent seulement apres l'avoir essayee.
$publics = Read-Prive (Join-Path $repo 'MCIE\config.ini')
$buildMax = [int]"0$($publics.WINDOWS_MAX)"; $nomMax = "$($publics.WINDOWS_NOM)"
if ($buildMax -lt 26100 -or $nomMax -notmatch '^\d\dH\d$') { throw 'WINDOWS_MAX ou WINDOWS_NOM absent de MCIE\config.ini : mettez le logiciel à jour, puis recommencez.' }
$secrets = Read-Prive
$token = Read-Token; $refuse = ''; $lus = $null; $panne = ''
$iniPrive = Join-Path $travail 'config-prive.tmp'
while (-not $Preparer) {
    if (-not $token -and $Suivi) { break }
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
        Save-ReglagesGardes $iniPrive
        Write-Host "Reglages de l'entreprise lus sur GitHub ($depotPrive)." -ForegroundColor Green
        if ($script:finToken) {
            $reste = ([datetime]::ParseExact($script:finToken, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) - (Get-Date).Date).Days
            if ($reste -le 30) { Write-Warning "Le token GitHub s'arrête dans $reste jour(s). Faites-en un nouveau sur GitHub, puis collez-le avec le bouton « Token » du logiciel." }
        }
        break
    }
    if ($code -notin 401, 403, 404) { $panne = "GitHub ne répond pas (code $code)"; break }
    if ($code -eq 401) { Write-Host 'Token refuse par GitHub : mal copie, expire ou supprime.' -ForegroundColor Red }
    else { Write-Host "Ce token n'a pas acces a $depotPrive, ou config-prive.ini n'y est pas (code $code)." -ForegroundColor Red }
    $refuse = $token; $token = ''
}
Remove-Item $iniPrive -Force -ErrorAction SilentlyContinue
if (-not $Preparer -and -not $lus) {
    $gardes = Read-ReglagesGardes
    if ($refuse -and $gardes) {
        # Refuse apres sa date de fin : expire. Refuse avant : supprime sur GitHub, les reglages gardes ne servent plus
        if ($gardes.Fin -and [datetime]::ParseExact($gardes.Fin, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) -le (Get-Date).Date.AddDays(1)) { $panne = 'Le token GitHub est arrivé à sa date de fin, il en faut un nouveau' }
        elseif ($code -eq 401) { Remove-Item $fichierReglages -Force -ErrorAction SilentlyContinue }
    }
    if ($panne -and $gardes) {
        Set-Content $iniPrive $gardes.Texte -Encoding UTF8 -NoNewline
        try { $anciensLus = Read-Prive $iniPrive } finally { Remove-Item $iniPrive -Force -ErrorAction SilentlyContinue }
        foreach ($n in $anciensLus.Keys) { if ($anciensLus[$n]) { $secrets[$n] = $anciensLus[$n] } }
        Write-Warning "$panne : la clé a reçu les réglages de l'entreprise du $($gardes.Date.ToString('dd/MM/yyyy')), gardés sur ce PC."
    } else {
        Write-Warning "$(if ($panne) { $panne } else { 'Pas de token GitHub valable' }) : $(if ($secrets.Count) { "réglages de l'entreprise pris dans le fichier config-prive.ini de ce PC, peut-être anciens" } else { "mot de passe MCIE07, Bitdefender et AnyDesk de l'entreprise non récupérés" })."
    }
}
if ($secrets.MDP_ADMIN2 -and -not $secrets.COMPTE_ADMIN2) { $secrets.COMPTE_ADMIN2 = 'MCIE07' }

# Suppression d'un dossier, y compris dans un dossier synchronise (OneDrive...) ou Remove-Item
# echoue parfois sur "fichier introuvable" : rd en secours.
function Remove-Dossier([string]$Chemin) {
    if (-not (Test-Path $Chemin)) { return }
    try { Remove-Item $Chemin -Recurse -Force -ErrorAction Stop }
    catch { cmd /c "rd /s /q `"$Chemin`" >nul 2>&1"; if (Test-Path $Chemin) { throw "Impossible de vider $Chemin : $_" } }
}
# Place sur le disque du PC. S'il en manque, efface ce qui ne sert plus dans cache et travail (jamais ailleurs), du moins utile au plus
# utile, et s'arrete des que ca suffit. S'il en manque encore : arret tout de suite, avec la place a liberer.
function Get-Libre { try { [double]([IO.DriveInfo](Split-Path $cache -Qualifier)).AvailableFreeSpace } catch { [double]::MaxValue } }
function Clear-Inutile([double]$Besoin, [scriptblock[]]$Listes) {
    foreach ($liste in $Listes) {
        foreach ($x in @(& $liste)) {
            if ((Get-Libre) -ge $Besoin) { return }
            Write-Host "Disque presque plein : $($x.FullName) efface (ne sert plus)"
            Remove-Item -LiteralPath $x.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
function Confirm-Place([double]$Besoin, [string]$FichierWindows = '') {
    if ((Get-Libre) -ge $Besoin) { return }
    $video = @(Get-Content (Join-Path $repo 'MCIE\pilotes.txt') | Where-Object { $_ -like 'Video;*' } | ForEach-Object { $_.Split(';')[1] -replace '[^\w\-]', '_' })
    $inutiles = @(
        # Restes d'une creation precedente
        { Get-Item (Join-Path $travail 'iso'), (Join-Path $travail 'config'), (Join-Path $cache 'office-neuf'), (Join-Path $cache '*.esd.neuf'), (Join-Path $cache 'pilotes\telechargement*'), (Join-Path $cache 'pilotes\partiel-*'), (Join-Path $cache 'pilotes\*\*.tmp*') -ErrorAction SilentlyContinue }
        # Pilotes graphiques qui ne sont plus dans pilotes.txt
        { if ($video) { Get-ChildItem (Join-Path $cache 'pilotes\Video') -Directory -ErrorAction SilentlyContinue | Where-Object { $video -notcontains $_.Name } } }
        # Ancien Windows, remplace par celui qui est en preparation
        { if ($FichierWindows) { Get-ChildItem $cache -File -Filter '*.esd' | Where-Object { $_.Name -ne $FichierWindows } } }
        { Get-ChildItem $cache -Directory -Filter 'windows-*' | Where-Object { (Get-SorteImage $_.Name) -eq $sorte } }
    )
    Clear-Inutile $Besoin $inutiles
    $libre = Get-Libre
    if ($libre -lt $Besoin) { throw ('Pas assez de place sur le disque {0} de ce PC : libérez encore {1:N0} Go, puis recommencez ({2:N0} Go libres, il en faut {3:N0}).' -f (Split-Path $cache -Qualifier), [math]::Ceiling(($Besoin - $libre) / 1GB), ($libre / 1GB), ($Besoin / 1GB)) }
}
# --- Menage, a chaque creation : le dossier ne garde que ce qui sert a la prochaine cle.
# Montage de boot.wim laisse par un script interrompu : libere avant d'effacer son dossier
function Clear-Montages {
    Get-WindowsImage -Mounted -ErrorAction SilentlyContinue | Where-Object { $_.Path -match '\\mcie-mount|\\travail\\montage' } |
        ForEach-Object { Dismount-WindowsImage -Path $_.Path -Discard -ErrorAction SilentlyContinue | Out-Null }
    Clear-WindowsCorruptMountPoint -ErrorAction SilentlyContinue | Out-Null
    Get-ChildItem $env:TEMP, $travail -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^(mcie-mount|montage)' |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}
# Restes d'une creation annulee ou interrompue (PC eteint...)
function Clear-Restes {
    if (Test-Path (Join-Path $travail 'montage*')) { Clear-Montages }
    # Telechargements abandonnes par Windows (BITS) : leurs morceaux sont des fichiers caches dans le cache
    try {
        Get-BitsTransfer -ErrorAction Stop | Where-Object { @($_.FileList | Where-Object { "$($_.LocalName)".StartsWith("$repo\", 'OrdinalIgnoreCase') }).Count } |
            Remove-BitsTransfer -ErrorAction SilentlyContinue
    } catch { }
    $restes = @(Get-Item (Join-Path $travail 'boot-neuf.wim'), (Join-Path $travail 'iso'), (Join-Path $travail 'niveau'), (Join-Path $travail 'config'), (Join-Path $cache 'office-neuf'), (Join-Path $cache '*.esd.neuf'), (Join-Path $cache 'installeurs\neuf-*'),
        (Join-Path $cache 'installeurs\winget'), (Join-Path $cache 'pilotes\telechargement*'), (Join-Path $cache 'pilotes\*\*.tmp*') -ErrorAction SilentlyContinue)
    # Windows en preparation (environ 12 Go) : garde une semaine s'il ne restait plus que le decoupage, la prochaine creation le reprend
    $media = Get-Item (Join-Path $travail 'media') -ErrorAction SilentlyContinue
    if ($media) {
        $reprise = Join-Path $travail 'media-prete.txt'
        $utile = (Test-Path $reprise) -and ((Get-Date) - (Get-Item $reprise).LastWriteTime).TotalDays -lt 7 -and
            -not (Test-Path (Join-Path $cache "windows-$((Get-Content $reprise -Raw).Trim())\pret.txt"))
        if (-not $utile) { $restes += $media }
    }
    $restes += @(Get-Item (Join-Path $cache 'pilotes\partiel-*') -ErrorAction SilentlyContinue | Where-Object { ((Get-Date) - $_.LastWriteTime).TotalDays -gt 14 })
    foreach ($x in $restes) {
        Write-Host "Menage : $($x.FullName) efface (reste d'une creation precedente)"
        try { Remove-Dossier $x.FullName } catch { Write-Host "$_" }
    }
}
# Fichiers remplaces par une version plus recente ou retires des listes : effaces une fois la creation reussie
function Clear-Perimes {
    $avant = Get-Libre; $perimes = @()
    # Une image Windows par sorte de cle, la plus recente
    $images = @{}; $sortes = 'Pro', 'Famille', 'Niveau'
    foreach ($s in $sortes) { $images[$s] = Get-ImagePrete $s | Sort-Object Version | Select-Object -Last 1 }
    $gardees = @($images.Values | Where-Object { $_ } | ForEach-Object { $_.Dossier }) + @($base | Where-Object { $_ })
    if ($images[$sorte]) { $perimes += @(Get-ChildItem $cache -Directory -Filter 'windows-*' | Where-Object { $gardees -notcontains $_.FullName }) }
    # Fichier Windows de Microsoft (7 Go) : ne sert qu'a construire les images. Efface quand les trois en viennent, apres un mois, ou s'il reste peu de place
    if ($images[$sorte]) {
        foreach ($f in Get-ChildItem $cache -File -Filter '*.esd') {
            $v = Get-VersionFichier $f.Name
            $utilise = $v -and -not @($sortes | Where-Object { -not $images[$_] -or $images[$_].Version -lt $v.Version })
            if ($utilise -or $avant -lt 30GB -or ((Get-Date) - $f.CreationTime).TotalDays -gt 30) { $perimes += $f; $perimes += @(Get-Item "$($f.FullName).verifie" -ErrorAction SilentlyContinue) }
        }
    }
    # Logiciels et pilotes qui ne sont plus dans apps.txt et pilotes.txt. NVIDIA et AMD : seulement une fois les nouveaux en place
    $noms = @($applis | Where-Object { $_.Type -eq 'fichier' } | ForEach-Object { Split-Path $_.Valeur -Leaf })
    if ($noms) { $noms += 'AnyDesk.exe', "GLPI-Agent-$glpiVersion-x64.msi"; $perimes += @(Get-ChildItem $cacheApps -File | Where-Object { $noms -notcontains $_.Name }) }
    if ($lignesPilotes) {
        $voulus = @($lignesPilotes | ForEach-Object { $c = $_.Split(';'); $c[0] + '\' + ($c[1] -replace '[^\w\-]', '_') })
        $manqueVideo = @($lignesPilotes | Where-Object { $_ -match '^Video;[^;]+;(NVIDIA|AMD);' } | Where-Object { -not (Test-Path (Join-Path $cachePil "Video\$($_.Split(';')[1] -replace '[^\w\-]', '_')\guid.txt")) })
        $perimes += @(Get-ChildItem $cachePil -Directory | ForEach-Object { $c = $_.Name; if ($c -ne 'Video' -or -not $manqueVideo) { Get-ChildItem $_.FullName -Directory | Where-Object { $voulus -notcontains "$c\$($_.Name)" } } })
    }
    $perimes += @(Get-ChildItem (Join-Path $cache 'journaux') -File | Sort-Object LastWriteTime -Descending | Select-Object -Skip 30)
    foreach ($x in $perimes) {
        if ($x.Extension -ne '.txt') { Write-Host "Menage : $($x.FullName) efface (ne sert plus)" }
        try { Remove-Dossier $x.FullName } catch { Write-Host "$_" }
    }
    if ($perimes) { Write-Host ('Menage : {0:N1} Go liberes' -f [math]::Max(0.0, ((Get-Libre) - $avant) / 1GB)) }
}
$menagePossible = $true
Clear-Restes
# Dossier du cache "copie" dans la configuration de la cle. Meme disque : simples liens vers les memes fichiers (immediat, pas de
# place perdue ; ces fichiers ne sont jamais modifies ensuite, seulement copies sur la cle). Sinon vraie copie.
if (-not ('McieLien' -as [type])) {
    Add-Type 'using System; using System.Runtime.InteropServices; public static class McieLien { [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool CreateHardLink(string lien, string fichier, IntPtr zero); [DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint etat); }'
}
try { [void][McieLien]::SetThreadExecutionState([uint32]2147483649) } catch { }   # pas de mise en veille pendant la creation
function Copy-Lien([string]$Source, [string]$Cible, [string[]]$Sauf = @()) {
    try {
        $racine = (Resolve-Path -LiteralPath $Source).ProviderPath.TrimEnd('\')
        foreach ($f in Get-ChildItem -LiteralPath $racine -Recurse -File -Force) {
            if ($Sauf -contains $f.Name) { continue }
            $dest = $Cible.TrimEnd('\') + $f.FullName.Substring($racine.Length)
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            if (-not [McieLien]::CreateHardLink($dest, $f.FullName, [IntPtr]::Zero)) { [IO.File]::Copy($f.FullName, $dest, $true) }
        }
    } catch {
        Write-Host "Copie simple de $Source ($_)"
        $options = @('/E', '/MT:8', '/R:3', '/W:2', '/NFL', '/NDL', '/NJH', '/NJS'); if ($Sauf) { $options += @('/XF') + $Sauf }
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
    $racine = (Resolve-Path $Source).Path.TrimEnd('\')
    Copy-Fichiers @(Get-ChildItem $racine -Recurse -File -Force | ForEach-Object { @{ De = $_; Vers = Join-Path $Cible $_.FullName.Substring($racine.Length).TrimStart('\') } }) $Libelle $De $A -Direct:$Direct
}
# Meme chose pour une liste de fichiers : De (fichier du PC) et Vers (son chemin complet sur la cle)
function Copy-Fichiers([object[]]$Liste, [string]$Libelle, [double]$De, [double]$A, [switch]$Direct) {
    $total = [double](($Liste | ForEach-Object { $_.De.Length } | Measure-Object -Sum).Sum)
    if ($total -le 0) { $total = 1 }
    $fait = 0.0
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    $dernier = -1000
    $plein = New-Object byte[] (4MB); $vide = New-Object byte[] (4MB)
    foreach ($x in $Liste) {
        $f = $x.De; $dest = $x.Vers
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))   # New-Item refuse la racine d'un lecteur (D:\)
        # Petits fichiers : par la memoire de Windows, ils sont relus sur la cle a la fin. Gros fichiers : la suite est lue sur le PC pendant l'ecriture
        $options = if ($Direct -and $f.Length -ge 1MB) { [IO.FileOptions]::WriteThrough } else { [IO.FileOptions]::SequentialScan }
        $in = New-Object IO.FileStream($f.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read, 4096, [IO.FileOptions]::SequentialScan)
        try {
            $out = New-Object IO.FileStream($dest, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None, 1MB, $options)
            try {
                if ($f.Length -gt $plein.Length) { $out.SetLength($f.Length) }     # place reservee d'un coup, au lieu d'agrandir le fichier a chaque morceau
                $n = $in.Read($plein, 0, $plein.Length)
                while ($n -gt 0) {
                    $suite = $in.ReadAsync($vide, 0, $vide.Length)
                    $out.Write($plein, 0, $n)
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
                    $n = $suite.GetAwaiter().GetResult(); $plein, $vide = $vide, $plein
                }
            } finally { $out.Dispose() }
        } finally { $in.Dispose() }
    }
    Write-Progress -Id 1 -ParentId 0 -Activity $Libelle -Completed
    $script:pct = $A
    Write-Host ('{0:N2} Go copies en {1}' -f ($total / 1GB), (Format-Duree $chrono.Elapsed.TotalSeconds))
}

# Gros telechargement (BITS : reprend tout seul apres une coupure), avec l'avancement
function Get-GrosFichier([string]$Url, [string]$Cible, [double]$Octets, [string]$Libelle, [double]$De, [double]$A, [int]$Patience = 600) {
    Remove-Item $Cible -Force -ErrorAction SilentlyContinue
    $job = Start-BitsTransfer -Source $Url -Destination $Cible -DisplayName $Libelle -Priority Foreground -Asynchronous
    $fini = $false; $arret = 0; $avant = -1.0; $chrono = [Diagnostics.Stopwatch]::StartNew()
    try {
        while ($true) {
            $job = Get-BitsTransfer -JobId $job.JobId
            $etat = "$($job.JobState)"
            if ($etat -eq 'Transferred') { break }
            if ($etat -in 'Error', 'Cancelled') { throw "téléchargement interrompu : $($job.ErrorDescription)" }
            $fait = [double]$job.BytesTransferred
            # Rien recu pendant $Patience secondes, quel que soit l'etat : BITS peut rester "Queued" ou "Connecting" sans erreur (connexion limitee, proxy)
            if ($etat -eq 'TransientError' -or $fait -le $avant) { $arret++; if ($arret -gt $Patience) { throw "téléchargement impossible : $(if ($job.ErrorDescription) { $job.ErrorDescription } else { "rien reçu depuis $Patience s ($etat)" })" } } else { $arret = 0 }
            $avant = $fait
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
# (nom des dossiers des images ; ne depend en fait que de winpeshl.ini, garde ainsi pour ne pas refaire les images deja pretes)
$empreinteLanceurs = (($lanceurs | ForEach-Object { (Get-FileHash $_ -Algorithm SHA1).Hash }) -join '').Substring(0, 8)
$signatureLanceurs = 'Lanceurs : ' + (($lanceurs | ForEach-Object { (Get-FileHash $_ -Algorithm SHA1).Hash }) -join '-')     # notee dans pret.txt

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
    # Jamais le disque USB qui porte Windows, ce dossier MCIE-CLE (cache compris) ou le dossier temporaire : il serait efface avec eux
    $proteges = @($repo, $env:SystemRoot, $env:TEMP, $Suivi | Where-Object { $_ } | ForEach-Object { try { (Get-Partition -DriveLetter ([IO.Path]::GetPathRoot($_)).Substring(0, 1) -ErrorAction Stop).DiskNumber } catch { } })
    if ($usb.IsBoot -or $usb.IsSystem -or $proteges -contains $usb.Number) { throw "Le disque USB $DiskNumber contient Windows ou les fichiers de MCIE-CLE : il ne sera pas effacé. Choisissez une autre clé." }
    if ($TailleDisque -gt 0 -and [math]::Abs($usb.Size - $TailleDisque) -gt 100MB) { throw 'La clé choisie a changé : rebranchez-la et recommencez.' }
    if ($usb.Size -lt 13GB) { throw 'La clé doit faire au moins 16 Go (32 Go conseillés).' }
    Write-Host "La cle '$($usb.FriendlyName)' ($([math]::Round($usb.Size / 1GB, 1)) Go) va etre effacee, sauf son dossier Rapports." -ForegroundColor Yellow
    if (-not $Suivi -and ((Read-Host 'Taper OUI pour continuer') -replace '[^a-zA-Z]', '') -notin 'OUI', 'O') { throw 'Annule.' }
}

# ------------------------------------------------------------------ 2. Fichiers Windows (cache\windows-*)
function Get-ImageEdition([string]$Image, [string]$Id) {
    foreach ($i in Get-WindowsImage -ImagePath $Image) {
        $d = Get-WindowsImage -ImagePath $Image -Index $i.ImageIndex
        if ($d.EditionId -eq $Id) { return $d }
    }
    throw "Edition $Id introuvable dans $Image"
}
# Cle Pro ou Famille : son edition seulement. Cle de mise a niveau : les deux, car un PC garde la sienne. Presque tout est commun : quelques
# centaines de Mo en plus.
# Compression rapide : image prete deux fois plus vite sur ce PC et un peu plus vite posee sur les autres, pour 7 % de place en plus sur la cle.
function Export-Editions([string]$Source, [string]$Cible, [double]$De, [double]$A, [double]$Octets) {
    $milieu = if ($MiseANiveau) { $De + 0.8 * ($A - $De) } else { $A }
    $i = Get-ImageEdition $Source $editionId
    Write-Host "Edition : $($i.ImageName) - version $($i.Version)"
    Step "Préparation de $nomEdition, l'étape la plus longue" image $De $milieu $Cible $Octets
    Export-WindowsImage -SourceImagePath $Source -SourceIndex $i.ImageIndex -DestinationImagePath $Cible -CompressionType fast | Out-Null
    if ($MiseANiveau) {
        Step 'Ajout de Windows 11 Famille' image $milieu $A
        $i = Get-ImageEdition $Source 'Core'
        Export-WindowsImage -SourceImagePath $Source -SourceIndex $i.ImageIndex -DestinationImagePath $Cible -CompressionType fast | Out-Null
    }
}

# "26300.9711.261011-1601.26h2..." : version et date d'un fichier de Microsoft, ou de l'image construite avec lui
function Get-VersionFichier([string]$Nom) {
    if ($Nom -notmatch '(?<!\d)(\d{5})\.(\d+)\.(\d{6})-\d{4}(?!\d)') { return $null }
    return [pscustomobject]@{ Version = [version]"$($Matches[1]).$($Matches[2])"; Date = [datetime]::ParseExact($Matches[3], 'yyMMdd', [Globalization.CultureInfo]::InvariantCulture) }
}
# Secours : chaque semaine, GitHub essaie tout ce que la cle prend sur Internet (.github\workflows\veille.yml) et note les adresses qui marchent dans
# la branche "veille" de ce depot. Lu seulement quand un site ne repond plus ou a change ; chaque fichier reste controle (empreinte ou signature).
# Lignes : windows;26H2;fichier;taille;empreinte;adresse  logiciel;nom;adresse  pilote;puce|mot;reference;titre;taille;adresse
$adresseSecours = 'https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/veille/secours.txt'
$script:secours = $null
function Get-Secours([string]$Genre, [string]$Nom) {
    if ($null -eq $script:secours) {
        $avant = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
        try { $script:secours = @("$((Invoke-WebRequest $adresseSecours -UseBasicParsing -TimeoutSec 20).Content)" -split '\r?\n' | Where-Object { $_ -match '^(windows|logiciel|pilote);.+;https?://' }) }
        catch { $script:secours = @(); Write-Host "Adresses de secours indisponibles : $($_.Exception.Message)" }
        finally { $ProgressPreference = $avant }
    }
    foreach ($l in $script:secours) { $c = $l.Split(';'); if ($c[0] -eq $Genre -and $c[1] -eq $Nom) { return , $c } }
}
# Catalogue Windows 11 donne par le service Windows Update, comme l'outil de creation de media de Microsoft : il change chaque mois
function Save-Catalogue([string]$Cab, [int]$Delai = 60, [int]$Numero = 26100) {
    $corps = @{ Products = "PN=Windows.Products.Cab.amd64&V=$Numero.0.0.0"; DeviceAttributes = "DUScan=1;OSVersion=10.0.$Numero.1" } | ConvertTo-Json -Compress
    $rep = Invoke-RestMethod 'https://fe3.delivery.mp.microsoft.com/UpdateMetadataService/updates/search/v1/bydeviceinfo' -Method Post `
        -ContentType 'application/json' -Headers @{ Accept = '*/*' } -Body $corps -TimeoutSec $Delai
    if ($rep -is [array]) { $rep = $rep[0] }
    $f = @($rep.FileLocations | Where-Object { $_.FileName -eq 'products.cab' })[0]
    if (-not $f.Url -or -not $f.Digest) { throw 'reponse de Microsoft inattendue' }
    Invoke-WebRequest $f.Url -OutFile $Cab -UseBasicParsing -TimeoutSec (2 * $Delai)
    $sha = [Security.Cryptography.SHA256]::Create()
    if ([Convert]::ToBase64String($sha.ComputeHash([IO.File]::ReadAllBytes($Cab))) -ne $f.Digest) { throw 'catalogue abime pendant le telechargement' }
}
# Fichier Windows 11 le plus recent qui ne depasse pas $buildMax. $null si Microsoft ne repond pas ou ne propose qu'une version pas encore validee.
# -Vite : simple controle, une image est deja prete. Quelques secondes, sans insister si Microsoft ne repond pas.
function Get-FichierWindows([switch]$Vite) {
    $cab = Join-Path $cache 'products.cab'; $liste = Join-Path $cache 'products.xml'
    # secours : dernier fichier valide vu par le controle de chaque semaine, plus recent que l'ancien catalogue
    $sources = if ($ancienCatalogueSeul) { , 'ancien' } elseif ($Vite) { , 'actuel' } else { 'actuel', 'secours', 'ancien' }
    foreach ($source in $sources) {
        try {
            if ($source -eq 'secours') {
                $s = Get-Secours windows $nomMax
                if ($s -and $Langue -eq 'fr-fr' -and $s[4] -match '^[0-9a-fA-F]{64}$' -and $s[5] -match '^https?://[\w.-]+\.microsoft\.com/' -and (Get-VersionFichier $s[2]).Version.Major -le $buildMax) {
                    return [pscustomobject]@{ FileName = $s[2]; Size = $s[3]; Sha256 = $s[4]; FilePath = $s[5] }
                }
                continue
            }
            Remove-Item $cab, $liste -Force -ErrorAction SilentlyContinue
            if ($source -eq 'actuel') {
                if ($Vite) { Save-Catalogue $cab 10 } else { try { Save-Catalogue $cab } catch { Write-Host "Catalogue Microsoft : $_"; Save-Catalogue $cab 60 $buildMax } }
            } else { Invoke-WebRequest $CatalogUrl -OutFile $cab -UseBasicParsing -TimeoutSec 120 }
            & "$env:SystemRoot\System32\expand.exe" $cab $liste | Out-Null   # expand refuse un dossier cible contenant le .cab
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
# Nom court du dossier de l'image : version, date et demarrage MCIE. Le nom complet du fichier de Microsoft (85 lettres), avec
# "famille-" en plus, faisait depasser a certains fichiers les 260 caracteres que Windows accepte pour un chemin.
# Cle de mise a niveau : son image n'a pas de demarrage, donc pas l'empreinte non plus.
function Get-CleImage([string]$Nom, [string]$Pour = $sorte) {
    $prefixe = @{ Pro = ''; Famille = 'famille-'; Niveau = 'niveau-' }[$Pour]; $fin = if ($Pour -eq 'Niveau') { '' } else { "-$empreinteLanceurs" }
    if ($Nom -match '(?<!\d)(\d{5}\.\d+\.\d{6}-\d{4})(?!\d)') { $Nom = $Matches[1] } else { $Nom = $Nom -replace '[^A-Za-z0-9._-]', '_'; $Nom = $Nom.Substring(0, [math]::Min(40, $Nom.Length)) }
    return "$prefixe$Nom$fin"
}
# Sorte de cle a laquelle appartient une image du cache
function Get-SorteImage([string]$Nom) { if ($Nom -match '^(?:windows-)?(famille|niveau)-') { @{ famille = 'Famille'; niveau = 'Niveau' }[$Matches[1]] } else { 'Pro' } }
# Images faites avant avec le nom long : renommees, rien n'est a refaire
foreach ($d in @(Get-ChildItem $cache -Directory -Filter 'windows-*' -ErrorAction SilentlyContinue)) {
    if (-not $d.Name.EndsWith("-$empreinteLanceurs") -or -not (Get-VersionFichier $d.Name)) { continue }
    $court = 'windows-' + (Get-CleImage $d.Name (Get-SorteImage $d.Name))
    if ($court -eq $d.Name -or (Test-Path (Join-Path $cache $court))) { continue }
    try { [IO.Directory]::Move($d.FullName, (Join-Path $cache $court)); Write-Host "Image Windows : dossier renomme en $court (chemin trop long)" }
    catch { Write-Host "Image Windows : $($d.Name) non renomme ($_)" }
}
# Image Windows deja construite sur ce PC pour cette sorte de cle
function Get-ImagePrete([string]$Pour = $sorte) {
    $prefixe = @{ Pro = 'windows-'; Famille = 'windows-famille-'; Niveau = 'windows-niveau-' }[$Pour]
    foreach ($d in Get-ChildItem $cache -Directory -Filter 'windows-*' -ErrorAction SilentlyContinue) {
        if ($d.Name -notmatch "^$prefixe\d{5}\." -or ($Pour -ne 'Niveau' -and -not $d.Name.EndsWith("-$empreinteLanceurs")) -or -not (Test-Path (Join-Path $d.FullName 'pret.txt'))) { continue }
        $v = Get-VersionFichier $d.Name
        if ($v -and $v.Version.Major -le $buildMax) { [pscustomobject]@{ Dossier = $d.FullName; Version = $v.Version; Date = $v.Date } }
    }
}

# Demarrage de l'image du PC (boot.wim) : intact ? Son empreinte est notee dans pret.txt a sa creation. Image d'avant cette verification :
# la signature de Microsoft est controlee une fois dedans, puis l'empreinte est notee. Un doute ne bloque rien, seule une erreur sure compte.
function Test-ImageDemarrage([string]$Dossier) {
    $boot = Join-Path $Dossier 'sources\boot.wim'; $pret = Join-Path $Dossier 'pret.txt'
    if (-not (Test-Path $boot)) { return $true }   # cle de mise a niveau : pas de demarrage
    $empreinte = (Get-FileHash $boot -Algorithm SHA256).Hash
    $notee = Get-Content $pret -Encoding UTF8 | ForEach-Object { if ($_ -match '^Demarrage : (\w{64})') { $Matches[1] } } | Select-Object -First 1
    if ($notee) { return $notee -eq $empreinte }
    $montage = Join-Path $travail ('montage-{0:yyyyMMddHHmmss}' -f (Get-Date))
    try {
        Clear-Montages
        New-Item -ItemType Directory -Path $montage -Force | Out-Null
        Mount-WindowsImage -ImagePath $boot -Index 2 -Path $montage -ReadOnly | Out-Null
        try {
            foreach ($f in "$montage\Windows\System32\Boot\winload.efi", "$montage\Windows\System32\winload.efi", "$montage\Windows\System32\ntoskrnl.exe", "$Dossier\efi\boot\bootx64.efi") {
                $etat = "$((Get-AuthenticodeSignature -LiteralPath $f).Status)"
                Write-Host "Demarrage de l'image, $(Split-Path $f -Leaf) : $etat"
                if ($etat -eq 'HashMismatch') { return $false }
            }
        } finally { Dismount-WindowsImage -Path $montage -Discard | Out-Null; Remove-Item $montage -Recurse -Force -ErrorAction SilentlyContinue }
        $date = (Get-Item $pret).LastWriteTime   # date affichee dans « Fichiers du PC »
        Add-Content $pret "Demarrage : $empreinte" -Encoding UTF8
        (Get-Item $pret).LastWriteTime = $date
    } catch { Write-Host "Demarrage de l'image non controle : $_" }
    return $true
}

# Fichiers de demarrage MCIE changes depuis la fabrication de l'image : remplaces dans son boot.wim, une seule fois, en une ou deux minutes, sans
# refaire l'image. Travail sur une copie : echec ou coupure de courant, l'image reste utilisable avec son demarrage d'avant.
function Update-Lanceurs([string]$Dossier) {
    $boot = Join-Path $Dossier 'sources\boot.wim'; $pret = Join-Path $Dossier 'pret.txt'; $copie = Join-Path $travail 'boot-neuf.wim'
    $lignes = @(Get-Content $pret -Encoding UTF8)
    if (-not (Test-Path $boot) -or $lignes -contains $signatureLanceurs) { return }
    if ((Get-Libre) -lt 3GB) { Write-Host 'Demarrage de l''image : pas assez de place pour le mettre a jour'; return }
    Step 'Mise à jour du démarrage de la clé' recherche 0.9 1
    $montage = Join-Path $travail ('montage-{0:yyyyMMddHHmmss}' -f (Get-Date))
    try {
        Clear-Montages
        Copy-Item $boot $copie -Force
        Set-ItemProperty $copie -Name IsReadOnly -Value $false
        New-Item -ItemType Directory -Path $montage -Force | Out-Null
        Mount-WindowsImage -ImagePath $copie -Index 2 -Path $montage | Out-Null
        try { Copy-Item $lanceurs "$montage\Windows\System32" -Force; Dismount-WindowsImage -Path $montage -Save | Out-Null }
        catch { Dismount-WindowsImage -Path $montage -Discard -ErrorAction SilentlyContinue | Out-Null; throw }
        [void](Get-WindowsImage -ImagePath $copie -Index 2)        # lisible
        $date = (Get-Item $pret).LastWriteTime                     # date affichee dans « Fichiers du PC »
        # L'empreinte est retiree avant l'echange et remise apres : une coupure entre les deux la fait seulement recalculer
        $reste = @($lignes | Where-Object { $_ -notmatch '^(Demarrage|Lanceurs) : ' })
        Set-Content $pret $reste -Encoding UTF8
        Set-ItemProperty $boot -Name IsReadOnly -Value $false
        Move-Item $copie $boot -Force
        Set-Content $pret ($reste + "Demarrage : $((Get-FileHash $boot -Algorithm SHA256).Hash)" + $signatureLanceurs) -Encoding UTF8
        (Get-Item $pret).LastWriteTime = $date
        Write-Host 'Demarrage de l''image mis a jour.'
    } catch { if ("$_" -eq 'ANNULE') { throw }; Write-Host "Demarrage de l'image non mis a jour : $_" }
    finally { Remove-Item $copie, $montage -Recurse -Force -ErrorAction SilentlyContinue }
}

# Image avec les deux editions : celle d'une cle de mise a niveau, ou une image Pro ou Famille du 22/12/2026, avant la separation des cles
function Test-DeuxEditions([string]$Dossier) { [bool](Get-Content (Join-Path $Dossier 'pret.txt') -Encoding UTF8 | Where-Object { $_ -match '^Editions : .+\|' }) }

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

# --- Office : outil officiel de Microsoft (Office Deployment Tool), puis ses fichiers d'installation (environ 3,3 Go), telecharges a part : la version
# en cache n'est remplacee qu'une fois la nouvelle complete. Premiere creation sur ce PC : lance des la preparation de Windows, qui ne sert pas d'Internet.
$cacheOffice = Join-Path $cache 'office'; $neufOffice = Join-Path $cache 'office-neuf'
$odt = Join-Path $cacheOffice 'setup.exe'
function Save-OutilOffice {
    New-Item -ItemType Directory -Force -Path $cacheOffice | Out-Null
    try {
        Invoke-WebRequest 'https://officecdn.microsoft.com/pr/wsus/setup.exe' -OutFile "$odt.tmp" -UseBasicParsing -TimeoutSec 60
        $sig = Get-AuthenticodeSignature "$odt.tmp"
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') { throw "signature Microsoft invalide ($($sig.Status))" }
        Move-Item "$odt.tmp" $odt -Force
    } catch { Remove-Item "$odt.tmp" -Force -ErrorAction SilentlyContinue; throw }
}
# -Suite : apres une coupure, l'outil garde ce qui est deja arrive et ne prend que le reste
function Start-Office([switch]$Suite) {
    if (-not $Suite) { Remove-Dossier $neufOffice }
    New-Item -ItemType Directory -Force -Path $neufOffice | Out-Null
    [xml]$doc = Get-Content (Join-Path $repo 'MCIE\Office\office-365.xml')
    $doc.Configuration.Add.SetAttribute('SourcePath', $neufOffice)
    $doc.Configuration.Add.RemoveAttribute('AllowCdnFallback')
    $xmlDl = Join-Path $cacheOffice 'telechargement.xml'
    $doc.Save($xmlDl)
    $p = Start-Process $odt -ArgumentList "/download `"$xmlDl`"" -PassThru -NoNewWindow
    $null = $p.Handle   # sans cela, PowerShell 5.1 ne donne pas le code de fin
    return @{ P = $p; Chrono = [Diagnostics.Stopwatch]::StartNew() }
}
function Start-OfficeAvance {
    if (-not (Test-Etape office) -or (Test-Path "$cacheOffice\Office\Data") -or (Get-Libre) -lt 40GB) { return }
    $avant = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
    try { Save-OutilOffice; $script:officeAvance = Start-Office; Write-Host "Office : telechargement commence pendant la preparation de Windows" }
    catch { Write-Host "Office : telechargement d'avance impossible ($_), il sera fait plus tard" }
    finally { $ProgressPreference = $avant }
}

$ancienCatalogueSeul = $PSBoundParameters.ContainsKey('CatalogUrl')
if (Test-Etape image) {   # ===== Windows (saute si seuls d'autres fichiers sont a rafraichir)
if ($MiseANiveau -and -not $refaire.image -and -not (Get-ImagePrete)) {
    # Une seule fois : l'image de la cle de mise a niveau part d'une image Pro ou Famille qui avait les deux editions, au lieu de retelecharger
    # Windows. Elle est ensuite independante (l'autre peut etre refaite ou effacee) ; les liens ne prennent pas de place.
    $double = 'Pro', 'Famille' | ForEach-Object { Get-ImagePrete $_ } | Where-Object { Test-DeuxEditions $_.Dossier } | Sort-Object Version | Select-Object -Last 1
    if ($double) {
        $neuf = Join-Path $travail 'niveau'
        try {
            Remove-Dossier $neuf
            Copy-Lien $double.Dossier $neuf 'boot.wim'
            Move-Item $neuf (Join-Path $cache "windows-$(Get-CleImage (Split-Path $double.Dossier -Leaf))")
        } catch { Write-Host "Image de mise a niveau non reprise de $($double.Dossier) : $_" }
    }
}
$prete = $null
if ($SourceIso) {
    $isoItem = Get-Item (Resolve-Path $SourceIso).Path
    $sourceTxt = $isoItem.Name
    $cle = 'iso-{0}-{1}' -f $isoItem.Length, $isoItem.LastWriteTimeUtc.Ticks
} else {
    # Creation d'une cle : l'image deja prete sur ce PC sert telle quelle tant que sa version majeure (26200 = 25H2, 26300 = 26H2) est la bonne,
    # verifiee en quelques secondes. Les mises a jour du mois se font de toute facon sur les PC. Microsoft ne repond pas : elle sert aussi.
    # "Fichiers du PC" : elle est refaite si sa version est differente, mise a jour du mois comprise. Une image Pro ou Famille a deux editions aussi.
    $prete = if ($refaire.image -and $forcer) { $null } else { Get-ImagePrete | Sort-Object Version | Select-Object -Last 1 }
    if ($prete -and -not (Test-ImageDemarrage $prete.Dossier)) {
        Write-Warning 'L''image Windows gardée sur ce PC était abîmée : elle a été refaite.'
        Remove-Item (Join-Path $prete.Dossier 'pret.txt') -Force   # plus reconnue comme prete : remplacee par la nouvelle
        $prete = $null
    }
    $rapide = $prete -and -not $refaire.image
    Step $(if ($rapide) { 'Vérification de la version de Windows 11' } else { 'Recherche de la dernière version de Windows 11' }) recherche 0.3 1
    $ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest est tres lent avec sa barre de progression
    $file = Get-FichierWindows -Vite:$rapide
    $ProgressPreference = 'Continue'
    if ($file) {
        $trouve = Get-VersionFichier $file.FileName
        Write-Host "Version trouvee : $($file.FileName) ($([math]::Round([int64]$file.Size / 1GB, 2)) Go)"
        $sourceTxt = $file.FileName
        $cle = [IO.Path]::GetFileNameWithoutExtension($file.FileName)
    }
    if ($prete -and $file) {
        $aJour = if ($rapide) { $trouve.Version.Major -le $prete.Version.Major }
            else { $trouve.Version -lt $prete.Version -or ($trouve.Version -eq $prete.Version -and ($MiseANiveau -or -not (Test-DeuxEditions $prete.Dossier))) }
        Write-Host "Windows : $($prete.Version) sur ce PC, $($trouve.Version) chez Microsoft : $(if ($aJour) { 'a jour, rien a changer' } else { 'a remplacer' })"
        if (-not $aJour) { $prete = $null }
    }
    if (-not $file -and (-not $prete -or $refaire.image)) { throw 'Microsoft ne donne pas de fichier Windows 11 utilisable pour le moment. Vérifiez la connexion Internet, puis réessayez.' }
    # Seul l'ancien catalogue a repondu : les PC auront beaucoup plus de mises a jour a faire
    if (-not $prete -and ((Get-Date) - $trouve.Date).TotalDays -gt 150) { Write-Warning "Windows de la clé : version du $($trouve.Date.ToString('dd/MM/yyyy')) seulement, les mises à jour seront longues sur les PC. Recréez la clé plus tard pour avoir la version récente." }
}
if ($prete) {
    $base = $prete.Dossier
    Add-Ancien 'Windows' ((Get-Date) - $prete.Date).TotalDays 75
    $sourceTxt = (Get-Content (Join-Path $base 'pret.txt') -Encoding UTF8 | Select-Object -First 1) -replace '^Windows : ' -replace ' - construit le .*$'
} else {
    $cle = Get-CleImage $cle
    $base = Join-Path $cache "windows-$cle"
}
if ($prete -or ((Test-Path (Join-Path $base 'pret.txt')) -and -not $refaire.image)) {
    $poids.windows = 0; $poids.image = 0
    Update-Lanceurs $base
    Step $(if ($refaire.image) { 'Windows 11 est déjà à jour sur ce PC' } else { 'Windows 11 est déjà prêt sur ce PC' }) image 0
} else {
    $media = Join-Path $travail 'media'
    $wim = "$media\sources\install.wim"
    # Reprise : la derniere creation s'est arretee au decoupage (disque plein), tout le reste etait fait
    $reprise = Join-Path $travail 'media-prete.txt'
    $dejaFait = $false
    if ((Test-Path $wim) -and -not ($refaire.image -and $forcer)) {
        if (Test-Path $reprise) {
            $faite = (Get-Content $reprise -Raw).Trim()
            if ($faite.EndsWith("-$empreinteLanceurs") -and (Get-VersionFichier $faite)) { $faite = Get-CleImage $faite (Get-SorteImage $faite) }   # nom long d'avant
            $dejaFait = $faite -eq $cle
        }
        elseif ($file -and -not $MiseANiveau -and (Test-Path "$media\sources\install*.swm")) {   # arret d'avant cette reprise : reconnu au decoupage commence
            try { $v = Get-WindowsImage -ImagePath $wim -Index 1; $dejaFait = "$($v.Version)" -eq "10.0.$($trouve.Version)" -and $v.EditionId -eq $editionId } catch { }
        }
    }
    if ($dejaFait) {
        $poids.windows = 0
        Write-Host 'Fichiers Windows deja prepares par la creation precedente : reprise au decoupage.' -ForegroundColor Green
        Get-Item "$media\sources\install*.swm" -ErrorAction SilentlyContinue | Remove-Item -Force
    } else {   # ===== preparation complete
    Remove-Item $reprise -Force -ErrorAction SilentlyContinue
    Remove-Dossier $media
    New-Item -ItemType Directory -Path $media | Out-Null
    $ProgressPreference = 'Continue'   # barres de progression de BITS et de DISM

    if ($SourceIso) {
        Step "Copie de l'ISO $sourceTxt" windows 0 1
        $img = Mount-DiskImage -ImagePath $isoItem.FullName -PassThru
        try {
            $drive = ($img | Get-Volume).DriveLetter + ':\'
            robocopy $drive $media /E /XF install.wim install.esd /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
            if ($LASTEXITCODE -ge 8) { throw "Erreur de copie de l'ISO (robocopy code $LASTEXITCODE)" }
            $src = @("${drive}sources\install.wim", "${drive}sources\install.esd") | Where-Object { Test-Path $_ } | Select-Object -First 1
            Export-Editions $src "$media\sources\install.wim" 0.1 0.8 ([double](Get-Item $src).Length)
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
        if ($refaire.windows -and $forcer) { $valid = $false }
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
            try { Get-GrosFichier $file.FilePath $neufEsd ([double]$file.Size) 'Téléchargement de Windows 11' (Get-Pct windows 0) (Get-Pct windows 0.92) }
            catch {
                # BITS arrete ou bloque sur ce PC (service desactive par un outil de nettoyage, proxy) : curl de Windows, qui reprend apres une coupure
                $curlWin = "$env:SystemRoot\System32\curl.exe"
                if ("$_" -eq 'ANNULE' -or -not (Test-Path $curlWin)) { throw }
                Write-Host "BITS : $_, telechargement par curl" -ForegroundColor Yellow
                Step 'Téléchargement de Windows 11' windows 0 0.92 $neufEsd ([double]$file.Size)
                Remove-Item $neufEsd -Force -ErrorAction SilentlyContinue
                for ($essai = 1; $true; $essai++) {
                    $dl = Start-Process $curlWin -ArgumentList "--location --fail --silent --show-error --continue-at - --speed-limit 1024 --speed-time 120 --output `"$neufEsd`" `"$($file.FilePath)`"" -WindowStyle Hidden -PassThru; $null = $dl.Handle   # sans cela, ExitCode reste vide en PowerShell 5.1
                    try { while (-not $dl.HasExited) { Test-Annulation; Start-Sleep 1 } } finally { if (-not $dl.HasExited) { try { $dl.Kill() } catch { } } }
                    if ($dl.ExitCode -eq 0) { break }
                    if ($essai -ge 5) { throw "Téléchargement de Windows impossible (curl code $($dl.ExitCode)). Vérifiez la connexion Internet, puis réessayez." }
                    Write-Host "curl code $($dl.ExitCode), nouvel essai dans 10 s"; Start-Sleep 10
                }
            }
            Step 'Vérification du fichier téléchargé' windows 0.92 1
            if ((Get-FileHash $neufEsd -Algorithm $algo).Hash -ne $expected) { Remove-Item $neufEsd -Force; throw 'Fichier Windows corrompu (empreinte incorrecte), recommencez.' }
            Write-Host 'Empreinte correcte.' -ForegroundColor Green
            Get-ChildItem $cache -Filter *.esd | Remove-Item -Force   # anciennes versions
            Get-ChildItem $cache -Filter *.esd.verifie | Remove-Item -Force
            Move-Item $neufEsd $esd -Force
        }
        $i = Get-Item $esd
        '{0}|{1}|{2}' -f $expected, $i.Length, $i.LastWriteTimeUtc.Ticks | Set-Content $marque -Encoding ASCII

        Start-OfficeAvance
        # Le fichier ESD contient : 1 = fichiers du support, 2 = WinPE, 3 = Setup, puis les editions. Reconnus a leur nom, au cas ou l'ordre changerait
        Step "Préparation des fichiers d'installation (1/2)" image 0 0.08
        $contenuEsd = @(Get-WindowsImage -ImagePath $esd)
        $numeroEsd = { param($motif, $habituel) $x = @($contenuEsd | Where-Object { $_.ImageName -match $motif }); if ($x.Count -eq 1) { $x[0].ImageIndex } else { $habituel } }
        $nSupport = & $numeroEsd '^Windows Setup Media' 1; $nPe = & $numeroEsd '^Microsoft Windows PE' 2; $nSetup = & $numeroEsd '^Microsoft Windows Setup' 3
        Write-Host "Contenu du fichier : $(@($contenuEsd | ForEach-Object { "$($_.ImageIndex) $($_.ImageName)" }) -join ', ') ; utilises : $nSupport, $nPe, $nSetup"
        Expand-WindowsImage -ImagePath $esd -Index $nSupport -ApplyPath $media | Out-Null
        if (-not $MiseANiveau) {
            Step "Préparation des fichiers d'installation (2/2)" image 0.08 0.2
            Export-WindowsImage -SourceImagePath $esd -SourceIndex $nPe -DestinationImagePath "$media\sources\boot.wim" -CompressionType max | Out-Null
            Export-WindowsImage -SourceImagePath $esd -SourceIndex $nSetup -DestinationImagePath "$media\sources\boot.wim" -CompressionType max -Setbootable | Out-Null
        }
        Export-Editions $esd "$media\sources\install.wim" 0.2 0.82 ([double]$file.Size)
    }

    # Cle de mise a niveau : elle ne demarre pas, boot.wim (l'installation qui efface le disque) n'y est jamais
    if ($MiseANiveau) { Remove-Item "$media\sources\boot.wim" -Force -ErrorAction SilentlyContinue }
    else {   # ===== demarrage
    # L'installeur 24H2 lance les commandes de autounattend.xml sans fenetre : on remplace son demarrage
    # (index 2 de boot.wim) par mcie-boot.cmd, qui lance MCIE\WinPE\Ask.cmd depuis la cle.
    Step 'Ajout du démarrage MCIE' image 0.82 0.92
    # On monte dans un dossier neuf pour ne jamais dependre d'un ancien montage
    Clear-Montages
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
    }   # ===== fin du demarrage

    foreach ($f in @('setup.exe', 'sources\install.wim') + $(if (-not $MiseANiveau) { 'efi\boot\bootx64.efi', 'efi\microsoft\boot\bcd', 'boot\bcd', 'boot\boot.sdi', 'bootmgr', 'sources\boot.wim' })) {
        if (-not (Test-Path (Join-Path $media $f))) { throw "Fichier manquant dans les fichiers d'installation : $f" }
    }
    Set-Content $reprise $cle -Encoding ASCII
    }   # ===== fin de la preparation complete

    $contenuImage = @(foreach ($x in Get-WindowsImage -ImagePath $wim) { "$($x.ImageIndex);$((Get-WindowsImage -ImagePath $wim -Index $x.ImageIndex).EditionId)" }) -join '|'
    # FAT32 obligatoire pour demarrer en UEFI sur tous les PC : fichiers de 4 Go max, d'ou le decoupage.
    # Ask.cmd et l'installeur savent installer depuis install.swm, y compris dans une ISO.
    if ((Get-Item $wim).Length -ge 4GB - 1MB) {
        Step 'Découpage pour la clé USB' image 0.92 1
        Confirm-Place (1.03 * (Get-Item $wim).Length + 300MB) $(if ($file) { $file.FileName })
        Split-WindowsImage -ImagePath $wim -SplitImagePath "$media\sources\install.swm" -FileSize 3800 | Out-Null
        Remove-Item $wim -Force
    }

    # Mise en cache (simple renommage, meme disque) ; les anciennes versions sont supprimees
    # (chaque sorte de cle garde la sienne : passer de Pro a Famille ne refait plus tout)
    Get-ChildItem $cache -Directory -Filter 'windows-*' | Where-Object { (Get-SorteImage $_.Name) -eq $sorte } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Dossier $base                                        # encore la : la nouvelle serait rangee DEDANS
    Move-Item $media $base
    $script:remplaces++
    Remove-Item $reprise -Force -ErrorAction SilentlyContinue
    $lignesPret = @("Windows : $sourceTxt - construit le $(Get-Date -Format 'dd/MM/yyyy HH:mm')", "Editions : $contenuImage")
    if (-not $MiseANiveau) { $lignesPret += "Demarrage : $((Get-FileHash (Join-Path $base 'sources\boot.wim') -Algorithm SHA256).Hash)", $signatureLanceurs }
    $lignesPret | Set-Content (Join-Path $base 'pret.txt') -Encoding UTF8
}
Write-Progress -Id 1 -ParentId 0 -Activity 'DISM' -Completed

}   # ===== fin de Windows

# ------------------------------------------------------------------ 3. Configuration MCIE (refaite a chaque fois)
Step 'Ajout de la configuration MCIE' logiciels 0
$config = Join-Path $travail 'config'
Remove-Dossier $config
New-Item -ItemType Directory -Path $config | Out-Null
if (-not $Preparer) {   # ===== configuration de la cle (inutile pour rafraichir les fichiers du PC)
if ($MiseANiveau) {
    # Rien de ce qui installe un PC de zero : ni autounattend.xml, ni ecran de demarrage, ni pilotes. Le logiciel de mise a niveau est a la racine
    robocopy (Join-Path $repo 'MCIE') (Join-Path $config 'MCIE') /E /XD Logs WinPE /XF answers.ini setup.exe Specialize.ps1 pilotes.txt /R:3 /W:2 /NFL /NDL /NJH /NJS | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Erreur de copie de la configuration MCIE (robocopy code $LASTEXITCODE)" }
    Copy-Item (Join-Path $repo 'appli\MISE-A-NIVEAU-WIN11.exe') $config -Force
    Copy-Item (Join-Path $repo 'MCIE\Transfert\MCIE-Transfert.exe') (Join-Path $config 'MCIE-TRANSFERT.exe') -Force   # transfert de donnees, portable
    # Ce qu'il doit savoir de la cle, jamais copie sur les PC : editions de l'image, lien Bitdefender des particuliers
    $editionsCle = Get-Content (Join-Path $base 'pret.txt') -Encoding UTF8 | Where-Object { $_ -match '^Editions : (.+)$' } | ForEach-Object { $Matches[1] }
    Set-Content (Join-Path $config 'MCIE\mise-a-niveau.ini') "EDITIONS=$editionsCle", "LIEN_BITDEFENDER_FAMILLE=$($secrets.LIEN_BITDEFENDER_FAMILLE)" -Encoding ASCII
} else {
# Cles Pro et Famille : rien de la mise a niveau
Copy-Item (Join-Path $repo 'autounattend.xml') $config -Force
robocopy (Join-Path $repo 'MCIE') (Join-Path $config 'MCIE') /E /XD Logs /XF answers.ini setup.exe MiseANiveau.ps1 /R:3 /W:2 /NFL /NDL /NJH /NJS | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Erreur de copie de la configuration MCIE (robocopy code $LASTEXITCODE)" }
# Transfert de donnees : aussi a la racine de la cle, pour le lancer a la main sur n'importe quel PC (l'installation utilise MCIE\Transfert)
Copy-Item (Join-Path $repo 'MCIE\Transfert\MCIE-Transfert.exe') (Join-Path $config 'MCIE-TRANSFERT.exe') -Force
# choice.exe (absent de WinPE) : compte a rebours de l'ecran "Windows deja installe" de Ask.cmd, sans reconstruire boot.wim
try {
    $outils = Join-Path $config 'MCIE\WinPE\outils'
    New-Item -ItemType Directory -Force -Path $outils | Out-Null
    Copy-Item (Join-Path $env:WINDIR 'System32\choice.exe') $outils -Force
    foreach ($l in 'fr-FR', 'en-US') {
        $mui = Join-Path $env:WINDIR "System32\$l\choice.exe.mui"
        if (Test-Path $mui) { New-Item -ItemType Directory -Force -Path (Join-Path $outils $l) | Out-Null; Copy-Item $mui (Join-Path $outils $l) -Force }
    }
} catch { Write-Warning "choice.exe non copié : $_" }
}
# Ajout des reglages secrets au config.ini de la cle
$cfgCle = Join-Path $config 'MCIE\config.ini'
$contenu = [Collections.Generic.List[string]](Get-Content $cfgCle)
# Edition notee sur la cle ; Famille : pas de compte de secours ni de cle Pro de l'entreprise
function Set-Reglage([string]$Nom, [string]$Valeur) {
    $i = $contenu.FindIndex({ param($x) $x -match "^$Nom=" })
    if ($i -ge 0) { $contenu[$i] = "$Nom=$Valeur" } else { $contenu.Add("$Nom=$Valeur") }
}
foreach ($nomReglage in $secrets.Keys) { if ($nomReglage -ne 'LIEN_BITDEFENDER_FAMILLE') { Set-Reglage $nomReglage $secrets[$nomReglage] } }
# Bitdefender : un lien GravityZone par edition. config.ini ne recoit que celui de la cle
$nomLien = if ($Edition -eq 'Famille') { 'LIEN_BITDEFENDER_FAMILLE' } else { 'LIEN_BITDEFENDER' }
Set-Reglage 'LIEN_BITDEFENDER' "$($secrets[$nomLien])"
Set-Reglage 'EDITION' $Edition
# Famille : pas d'outil d'aide non plus. Pro et mise a niveau : seulement si config.ini le demande
if ($Edition -eq 'Famille' -or $contenu -notcontains 'AIDE_MCIE=OUI') { Remove-Item (Join-Path $config 'MCIE\Aide') -Recurse -Force -ErrorAction SilentlyContinue }
if ($Edition -eq 'Famille') { Set-Reglage 'COMPTE_ADMIN2' ''; Set-Reglage 'MDP_ADMIN2' ''; Set-Reglage 'GLPI_SERVEUR' '' }
if ($Edition -eq 'Famille' -or $MiseANiveau) { Set-Reglage 'CLE_WINDOWS' '' }   # mise a niveau : le PC garde sa licence
# Wi-Fi de l'atelier : cles Famille seulement
if ($Edition -ne 'Famille') { Set-Reglage 'WIFI_SSID' ''; Set-Reglage 'WIFI_MDP' '' }
elseif (-not $secrets.WIFI_SSID) { Write-Warning 'Wi-Fi : WIFI_SSID absent de config-prive.ini, il faudra un câble Ethernet pour les mises à jour des PC.' }
Set-Content $cfgCle $contenu -Encoding UTF8
if ($Edition -eq 'Pro') {
    if ($secrets.MDP_ADMIN2) { Write-Host "Compte de secours : $($secrets.COMPTE_ADMIN2) sera cree sur les PC." -ForegroundColor Green }
    else { Write-Warning "Compte de secours MCIE07 : pas de mot de passe (MDP_ADMIN2) lu sur GitHub, il ne sera PAS créé sur les PC." }
}
if (-not ($contenu -match '^LIEN_BITDEFENDER=.')) {
    # Sans le lien, Bitdefender n'est pas propose dans la liste des logiciels de la cle
    Write-Warning "Bitdefender : pas de lien ($nomLien) lu sur GitHub, il ne sera pas proposé."
    $f = Join-Path $config 'MCIE\apps.txt'
    Set-Content $f @(Get-Content $f | Where-Object { $_ -notmatch '^\d+;[^;]*;bitdefender;' }) -Encoding ASCII
}
# Lien change ou supprime dans GravityZone : dit maintenant, au lieu de se voir a la fin de l'installation d'un PC. Seule une adresse absente compte.
foreach ($n in $(if ($MiseANiveau) { 'LIEN_BITDEFENDER', 'LIEN_BITDEFENDER_FAMILLE' } else { $nomLien })) {
    if (-not $secrets[$n]) { continue }
    $code = 0
    try {
        $q = [Net.WebRequest]::Create($secrets[$n]); $q.Method = 'HEAD'; $q.Timeout = 10000
        $rep = $q.GetResponse(); $code = [int]$rep.StatusCode; $rep.Close()
    } catch { $x = $_.Exception; while ($x -and -not $x.Response) { $x = $x.InnerException }; if ($x) { $code = [int]$x.Response.StatusCode } }
    Write-Host "Bitdefender, $n : reponse $code"
    if ($code -in 404, 410) { Write-Warning "Bitdefender : le lien ne fonctionne plus (paquet supprimé ou refait dans GravityZone). Mettez le nouveau lien dans config-prive.ini ($n), puis recréez la clé." }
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
    [pscustomobject]@{ Nom = $f[1]; Type = $f[2]; Valeur = $f[3]; Source = $f[6]; Winget = $f[7] }
}
# LibreOffice : propose avec Office au debut de l'installation, meme principe
$applis = @($applis) + [pscustomobject]@{ Nom = 'LibreOffice'; Type = 'fichier'; Valeur = 'LibreOffice\LibreOffice.msi'; Source = 'libreoffice'; Winget = 'TheDocumentFoundation.LibreOffice' }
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
        # Depuis fin 2026, Adobe ne cite plus que la version 32 bits ici : le numero est le meme pour les deux, l'adresse demande la 64 bits
        $n = @($r.products.reader | ForEach-Object { "$($_.version)" -replace '\D', '' } | ForEach-Object { if ($_.Length -eq 12) { $_.Substring(2) } else { $_ } } |   # 2025.001.20521 -> 2500120521
            Where-Object Length -eq 10 | Sort-Object -Descending)[0]
        if (-not $n) { throw 'version d''Adobe Reader introuvable' }
        return "https://ardownload2.adobe.com/pub/adobe/acrobat/win/AcrobatDC/$n/AcroRdrDCx64${n}_fr_FR.exe"
    }
    $page, $motif = $Source.Trim() -split '\s+', 2
    if (-not $motif) { return $page }
    $rep = Invoke-WebRequest $page -UseBasicParsing -TimeoutSec 60
    $m = [regex]::Match($rep.Content, 'href="([^"]*?' + $motif + ')"', 'IgnoreCase')
    if (-not $m.Success) { throw "lien introuvable sur $page" }
    return [Uri]::new($rep.BaseResponse.ResponseUri, $m.Groups[1].Value).AbsoluteUri
}
# Un site qui n'envoie plus rien est abandonne apres 30 secondes et rappele (LibreOffice donne alors un autre serveur), sans reprendre du debut.
# Le dernier essai accepte une connexion tres lente. curl n'aboutit pas (proxy d'entreprise...) : l'autre facon de telecharger.
function Save-Fichier([string]$Url, [string]$Fichier) {
    Remove-Item -LiteralPath $Fichier -Force -ErrorAction SilentlyContinue
    $prog = "$env:SystemRoot\System32\curl.exe"
    if (Test-Path $prog) {
        foreach ($debit in 200000, 200000, 5000) {
            Test-Annulation
            $suite = if (Test-Path -LiteralPath $Fichier) { '--continue-at', '-' } else { @() }
            & $prog --fail --location --silent --connect-timeout 20 --speed-limit $debit --speed-time 30 --user-agent 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)' @suite --output $Fichier $Url
            if ($LASTEXITCODE -eq 0) { return }
            Write-Host "Telechargement interrompu (curl, code $LASTEXITCODE), nouvel essai"
            if ($LASTEXITCODE -notin 18, 28, 56) { Remove-Item -LiteralPath $Fichier -Force -ErrorAction SilentlyContinue }   # seule une coupure en route peut etre reprise
        }
        Remove-Item -LiteralPath $Fichier -Force -ErrorAction SilentlyContinue
    }
    Invoke-WebRequest $Url -OutFile $Fichier -UseBasicParsing -TimeoutSec 60
}
function Test-Signature([string]$Fichier, [string]$Editeur = '.') {
    $sig = Get-AuthenticodeSignature -LiteralPath $Fichier
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch $Editeur) { throw "signature de l'editeur invalide ($($sig.Status))" }
    return $sig.SignerCertificate.GetNameInfo('SimpleName', $false)
}
# Le fichier du site est-il deja celui du PC ? Meme taille, et pas plus recent que le notre. Dans le doute, non : il est retelecharge.
function Test-MemeFichier([string]$Url, [string]$Fichier) {
    try {
        $f = Get-Item -LiteralPath $Fichier -ErrorAction Stop
        $r = Invoke-WebRequest $Url -Method Head -UseBasicParsing -TimeoutSec 20
        $date = [DateTimeOffset]::Parse("$(@($r.Headers['Last-Modified'])[0])", [Globalization.CultureInfo]::InvariantCulture).UtcDateTime
        if ([int64]"$(@($r.Headers['Content-Length'])[0])" -ne $f.Length -or $date -gt $f.LastWriteTimeUtc) { return $false }
        [void](Test-Signature $Fichier)
        return $true
    } catch { return $false }
}
$aPrendre = @($applis | Where-Object { $_.Type -eq 'fichier' -and $_.Source }); $numero = 0
foreach ($app in $aPrendre) {
    $enCache = Join-Path $cacheApps (Split-Path $app.Valeur -Leaf)
    $tmp = Join-Path $cacheApps ('neuf-' + (Split-Path $app.Valeur -Leaf))
    $age = if (Test-Path $enCache) { ((Get-Date) - (Get-Item $enCache).LastWriteTime).TotalDays } else { 9999 }
    Step "$($app.Nom)" logiciels ($numero / ($aPrendre.Count + 1)) (($numero + 1) / ($aPrendre.Count + 1)) $tmp; $numero++
    # Abime sur le disque de ce PC (coupure de courant, secteur defectueux) : la signature ne correspond plus au fichier, il est repris
    if ((Test-Path $enCache) -and -not $refaire.logiciels -and (Get-AuthenticodeSignature -LiteralPath $enCache).Status -in 'HashMismatch', 'NotSigned') {
        Write-Host "$($app.Nom) : fichier du PC abime, telecharge a nouveau"
        Remove-Item -LiteralPath $enCache -Force
    }
    if ((Test-Path $enCache) -and -not $refaire.logiciels) {
        Add-Ancien $app.Nom $age 90
        Write-Host ("{0} : en cache ({1:N0} jours), pas de telechargement" -f $app.Nom, $age)
    } else {
        $source = ''
        try {
            try {
                $source = Get-AdresseAppli $app.Source
                if (-not $forcer -and (Test-MemeFichier $source $enCache)) {
                    (Get-Item $enCache).LastWriteTime = Get-Date
                    Write-Host "$($app.Nom) : meme version sur le site, rien a changer"
                    continue
                }
                Save-Fichier $source $tmp
                $signe = Test-Signature $tmp
            } catch {
                $e = "$_"; if ($e -eq 'ANNULE') { throw }
                # 1er secours : derniere adresse qui marchait
                $signe = ''; $s = Get-Secours logiciel $app.Nom
                if ($s -and $s[2] -ne $source) {
                    Write-Host "$($app.Nom) : $e ; essai avec la derniere adresse connue"
                    try { Save-Fichier $s[2] $tmp; $signe = Test-Signature $tmp } catch { if ("$_" -eq 'ANNULE') { throw }; $e = "$e ; $_" }
                }
                # 2e secours : meme installeur officiel par winget, sur le PC qui cree la cle
                if (-not $signe) {
                    if (-not $app.Winget -or -not (Get-Command winget.exe -ErrorAction SilentlyContinue)) { throw $e }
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
            }
            Move-Item $tmp $enCache -Force
            $script:remplaces++
            (Get-Item $enCache).LastWriteTime = Get-Date
            Write-Host ("{0} : {1:N0} Mo, signe par {2}" -f $app.Nom, ((Get-Item $enCache).Length / 1MB), $signe)
        } catch {
            Remove-Item $tmp -Force -ErrorAction SilentlyContinue
            if (Test-Path $enCache) { Write-Warning "$($app.Nom) : téléchargement impossible ($_), version en cache utilisée." }
            else { Write-Warning "$($app.Nom) : téléchargement impossible ($_). Il manquera sur la clé." }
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
            Write-Warning 'AnyDesk : votre fichier est introuvable dans Téléchargements, version officielle du site utilisée (pour mettre la vôtre : prive\AnyDesk.exe).'
            $neufAny = Join-Path $cacheApps 'neuf-AnyDesk.exe'
            Save-Fichier 'https://download.anydesk.com/AnyDesk.exe' $neufAny
            Move-Item -LiteralPath $neufAny (Join-Path $cacheApps 'AnyDesk.exe') -Force
        }
    }
    $src = if (Test-Path $anydesk) { $anydesk } else { Join-Path $cacheApps 'AnyDesk.exe' }
    [void](Test-Signature $src 'AnyDesk|philandro')
    Copy-Item $src (Join-Path $config 'MCIE\Installeurs\AnyDesk.exe') -Force
    Write-Host 'AnyDesk : sur la cle'
} catch { if ("$_" -eq 'ANNULE') { throw }; Write-Warning "AnyDesk absent de la clé : $_" } }

# GLPI Agent (cles Pro) : la liste des entreprises vient du depot prive, sinon de prive\glpi-agent-tag.txt.
# Elle contient des noms de clients : jamais dans ce depot public, et Ask.cmd ne la copie pas sur les PC.
# acces.ini sert au bouton « Rafraîchir » de l'ecran de la cle, pour relire cette liste par Internet : jamais copie sur les PC non plus.
# Agent officiel, version fixe et empreinte verifiee (pour changer de version : adresse et empreinte ci-dessous).
$glpiVersion = '1.22'
$glpiEmpreinte = 'D8C6DFDD2A6A7A59DF0B84AE848300E7602C4BDF8C6CDC30EDCEEFBC6844BA85'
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
        Save-Fichier "https://github.com/glpi-project/glpi-agent/releases/download/$glpiVersion/GLPI-Agent-$glpiVersion-x64.msi" $msiGlpi
        if ((Get-FileHash $msiGlpi -Algorithm SHA256).Hash -ne $glpiEmpreinte) { Remove-Item $msiGlpi -Force; throw 'fichier telecharge different de la version officielle attendue' }
    }
    $dossierGlpi = Join-Path $config 'MCIE\GLPI'
    New-Item -ItemType Directory -Force -Path $dossierGlpi | Out-Null
    Copy-Item $msiGlpi (Join-Path $dossierGlpi 'GLPI-Agent.msi') -Force
    # Seulement un token limite a ce depot (github_pat_) : un token classique (ghp_) ouvrirait tous les depots du compte a qui trouve la cle
    Remove-Item (Join-Path $dossierGlpi 'acces.ini') -Force -ErrorAction SilentlyContinue
    if ($token -match '^github_pat_\w+$') { Set-Content (Join-Path $dossierGlpi 'acces.ini') "LISTE=https://api.github.com/repos/$depotPrive/contents/glpi-agent-tag.txt", "TOKEN=$token" -Encoding ASCII }
    else { Write-Warning 'Pas de token GitHub limité au dépôt privé : le bouton « Rafraîchir » de la liste des entreprises ne marchera pas sur cette clé.' }
    [IO.File]::WriteAllLines((Join-Path $dossierGlpi 'tags.txt'), [string[]]$tagsGlpi, (New-Object Text.UTF8Encoding($false)))   # en dernier : sa presence fait proposer GLPI
    Write-Host "GLPI Agent $glpiVersion : sur la cle, $($tagsGlpi.Count) entreprises"
} catch { if ("$_" -eq 'ANNULE') { throw }; Write-Warning "GLPI Agent : il ne sera pas proposé sur cette clé ($_)." } }

# Pilotes de MCIE\pilotes.txt (stockage Intel RST/VMD et AMD RAID, Wi-Fi, Ethernet, pave tactile) : dernier pilote du catalogue Microsoft Update pour chaque
# puce de MCIE\pilotes.txt, verifie (signature Microsoft) et garde en cache si le catalogue ne repond pas.
# Ils vont dans \Pilotes a la racine de la cle (pas dans MCIE, pour ne pas les recopier sur le PC).
$cachePil = Join-Path $cache 'pilotes'
New-Item -ItemType Directory -Force -Path $cachePil | Out-Null
$catalogue = 'https://www.catalog.update.microsoft.com'
# Puces prises en charge par un pilote (lues dans ses .inf) : "VEN_xxxx&DEV_xxxx[&SUBSYS_xxxxxxxx]" -> premier .inf qui la contient.
# Sauf pour les pilotes graphiques, aussi les composants de la carte mere (ACPI\AMDI0030, ACPI\INTC1099...) : "AMDI0030", "INTC1099".
# Lire tous les .inf est long : le resultat est garde dans puces.txt ou composants.txt, a cote du pilote (jamais modifie ensuite, le
# dossier est remplace en entier). puces.txt n'a pas les composants de la carte mere : pour un pilote non graphique, il ne sert plus.
function Get-PucesPilote([string]$Chemin) {
    $graphique = (Split-Path (Split-Path $Chemin) -Leaf) -eq 'Video'
    $garde = Join-Path $Chemin $(if ($graphique) { 'puces.txt' } else { 'composants.txt' }); $infDe = @{}
    if (Test-Path -LiteralPath $garde) {
        foreach ($l in [IO.File]::ReadAllLines($garde)) { $id, $inf = $l.Split(';'); if ($inf) { $infDe[$id] = $inf } }
        return $infDe
    }
    foreach ($inf in Get-ChildItem -LiteralPath $Chemin -Recurse -Filter *.inf | Sort-Object { $_.Name -ne 'nv_dispi.inf' }, Name) {
        $texte = Get-Content -LiteralPath $inf.FullName -Raw
        foreach ($m in [regex]::Matches($texte, 'PCI\\(VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4})(&SUBSYS_[0-9A-F]{8})?', 'IgnoreCase')) {
            $id = $m.Value.Substring(4).ToUpper()
            if (-not $infDe[$id]) { $infDe[$id] = $inf.Name }
        }
        if ($graphique) { continue }
        # PNPxxxx : numeros communs a tous les PC, jamais ceux d'un pilote de fabricant
        foreach ($m in [regex]::Matches($texte, 'ACPI\\(?:VEN_)?(?!PNP)([A-Z]{3,4})(?:&DEV_)?([0-9A-F]{4})(?![0-9A-Z])', 'IgnoreCase')) {
            $id = ($m.Groups[1].Value + $m.Groups[2].Value).ToUpper()
            if (-not $infDe[$id]) { $infDe[$id] = $inf.Name }
        }
    }
    try { [IO.File]::WriteAllLines($garde, [string[]]@($infDe.Keys | Sort-Object | ForEach-Object { "$_;$($infDe[$_])" })) } catch { }
    return $infDe
}
# Un identifiant avec SUBSYS n'est garde que si le pilote ne prend pas la puce de facon generale.
function Get-IdsPilote([string]$Chemin) {
    $ids = Get-PucesPilote $Chemin
    return @($ids.Keys | Where-Object { $_.Length -le 17 -or -not $ids[$_.Substring(0, 17)] })
}
# Un pilote graphique decompresse fait plusieurs milliers de petits fichiers, tres lents a ecrire sur une cle USB : l'archive .cab de
# Microsoft va telle quelle sur la cle (un seul fichier, environ deux fois plus petit) et Ask.cmd la decompresse sur le disque du PC.
# En cache : paquet.cab, ses .inf (puces prises en charge) et guid.txt. complet.txt : archive d'un autre format, decompressee entierement.
# NVIDIA et AMD : paquet.wim, refait ici par dism (bien plus rapide que makecab, qui a fait les paquet.cab des premieres versions).
function Get-PaquetPilote([string]$Dossier) { foreach ($f in 'paquet.wim', 'paquet.cab') { $f = Join-Path $Dossier $f; if (Test-Path $f) { return $f } } }

# Les telechargements et la preparation des pilotes se font plusieurs a la fois : chaque travail est un programme lance sans fenetre
# (curl, expand, tar, dism), sans attendre sa fin. Le script surveille, passe chaque pilote a l'etape suivante et affiche l'avancement.
function Start-Fond([string]$Programme, [string]$Arguments) {
    $i = New-Object Diagnostics.ProcessStartInfo $Programme, $Arguments
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.WorkingDirectory = $cachePil
    return [Diagnostics.Process]::Start($i)
}
function Stop-Fond([object[]]$Travaux) {
    foreach ($t in $Travaux) { if ($t.Proc -and -not $t.Proc.HasExited) { try { $t.Proc.Kill(); [void]$t.Proc.WaitForExit(3000) } catch { } } }
}
$sys32 = "$env:SystemRoot\System32"
$curl = "$sys32\curl.exe"
$navigateur = '--user-agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"'
# Pages lues huit a la fois (catalogue Microsoft, NVIDIA, AMD). Une demande : Url, et au besoin Corps (envoye en POST), Origine (page
# d'ou l'on vient) ou Tete (en-tetes seulement). Le texte recu est mis dans Texte ('' si le site n'a pas repondu).
# Valide (facultatif) : ce qu'une bonne reponse contient. Sinon, la page est redemandee plus doucement : le catalogue Microsoft rend une page d'erreur
# quand il recoit trop de demandes a la fois.
function Read-Pages([object[]]$Demandes, [string]$Libelle, [int]$ALaFois = 8) {
    $dossier = Join-Path $cachePil 'telechargement-pages'
    Remove-Item $dossier -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $dossier | Out-Null
    $file = New-Object Collections.Queue; $actifs = @(); $lues = 0
    foreach ($d in $Demandes) { $d.Texte = ''; $d.Proc = $null; $d.Fichier = Join-Path $dossier "$($file.Count).txt"; $file.Enqueue($d) }
    try {
        while ($file.Count -or $actifs) {
            while ($file.Count -and $actifs.Count -lt $ALaFois) {
                $d = $file.Dequeue()
                $options = "--fail --location --silent --retry 2 --connect-timeout 20 --max-time 60 $navigateur"
                if ($d.Origine) { $options += " --referer $($d.Origine)" }
                if ($d.Tete) { $options += ' --head' }
                if ($d.Corps) { [IO.File]::WriteAllText("$($d.Fichier).post", $d.Corps); $options += " --data-urlencode `"$($d.Champ)@$($d.Fichier).post`"" }
                try { $d.Proc = Start-Fond $curl "$options --output `"$($d.Fichier)`" `"$($d.Url)`""; $actifs += $d } catch { $lues++ }
            }
            Start-Sleep -Milliseconds 150
            foreach ($d in @($actifs | Where-Object { $_.Proc.HasExited })) {
                if ($d.Proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $d.Fichier)) { $d.Texte = [IO.File]::ReadAllText($d.Fichier) }
                $lues++
            }
            $actifs = @($actifs | Where-Object { -not $_.Proc.HasExited })
            Set-Detail "$Libelle ($lues sur $($Demandes.Count))" $script:pct
        }
    } finally { Stop-Fond $actifs; Remove-Item $dossier -Recurse -Force -ErrorAction SilentlyContinue }
    if ($ALaFois -lt 8) { return }
    $controlees = @($Demandes | Where-Object { $_.Valide })
    foreach ($pause in 5, 15, 30) {
        $ratees = @($controlees | Where-Object { $_.Texte -notmatch $_.Valide })
        if (-not $ratees -or ($ratees.Count -gt 3 -and $ratees.Count -eq $controlees.Count)) { return }   # tout en echec : pas d'Internet, inutile d'attendre
        $motif = @($ratees | ForEach-Object { [regex]::Match("$($_.Texte)", '(?i)Error number:\s*\w+').Value } | Where-Object { $_ } | Select-Object -Unique) -join ', '
        Write-Host "$Libelle : $($ratees.Count) page(s) sans reponse utilisable$(if ($motif) { " ($motif)" }), nouvel essai dans $pause s"
        for ($i = $pause; $i -gt 0; $i--) { Set-Detail "$Libelle : nouvel essai dans $i s" $script:pct; Start-Sleep 1 }
        Read-Pages $ratees $Libelle 2
    }
}
# Lit le catalogue de Microsoft d'une autre facon si curl n'a pas pu (proxy...). Abandonne vite si Internet est coupe.
$script:pannes = 0
function Get-PageSecours([string]$Url, [string]$Corps = '') {
    if ($script:pannes -ge 3) { return '' }
    Test-Annulation
    try {
        $r = if ($Corps) { Invoke-WebRequest $Url -Method Post -Body @{ updateIDs = $Corps } -UseBasicParsing -TimeoutSec 60 } else { Invoke-WebRequest $Url -UseBasicParsing -TimeoutSec 60 }
        $script:pannes = 0
        return "$($r.Content)"
    } catch { $script:pannes++; Write-Host "Catalogue Microsoft : $($_.Exception.Message)"; return '' }
}
# Telechargement d'un seul fichier, si curl n'a pas pu : BITS, puis Invoke-WebRequest
$script:pannesFichier = 0
function Save-ArchivePilote([string]$Url, [string]$Fichier, [string]$Nom, [double]$Octets) {
    Remove-Item $Fichier -Force -ErrorAction SilentlyContinue
    if ($script:pannesFichier -ge 2) { throw 'téléchargement impossible' }   # Internet coupe : pas la peine d'attendre pour chaque pilote
    $script:pannesFichier++
    if ($Octets -gt 50MB) {
        try { Get-GrosFichier $Url $Fichier $Octets $Nom $script:pct $script:pct 60; $script:pannesFichier = 0; return }
        catch { if ("$_" -eq 'ANNULE') { throw }; Write-Host "$Nom : $_, nouvel essai"; Remove-Item $Fichier -Force -ErrorAction SilentlyContinue }
    }
    Invoke-WebRequest $Url -OutFile $Fichier -UseBasicParsing -TimeoutSec 60
    $script:pannesFichier = 0
}
# Aucune attente sans fin : un programme de fond qui n'avance plus, ou qui depasse 10 minutes pour une etape, est arrete. Il avance si le
# fichier recu grossit (telechargement), ou s'il utilise le processeur ou ecrit son fichier (autres etapes).
function Watch-Pilote($t) {
    if (-not $t.Proc -or $t.Proc -isnot [Diagnostics.Process]) { return }
    $ici = Get-Date
    if ($t.Suivi -ne $t.Proc.Id) {
        $t.Suivi = $t.Proc.Id; $t.Debut = $ici; $t.Avance = $ici; $t.Repere = 0.0
        Write-Host ('{0:HH:mm:ss} {1} : {2} ({3})' -f $ici, $t.P.Nom, $t.Etat, $t.Proc.ProcessName)
    }
    if ($t.Proc.HasExited) { return }
    if ($t.Etat -eq 'telecharge') { $fait = $t.Lu; $pas = 1MB; $limite = [double]::MaxValue }
    else {
        $t.Proc.Refresh(); $fait = 0.0; $pas = 0.2; $limite = $delaiEtape
        try { $fait = $t.Proc.TotalProcessorTime.TotalSeconds } catch { }
        if ($t.Etat -eq 'compresse') { try { $f = [IO.File]::Open("$($t.Neuf)\paquet.wim", 'Open', 'Read', 'ReadWrite,Delete'); $fait += $f.Length / 1MB; $f.Close() } catch { } }
    }
    if ($fait - $t.Repere -ge $pas) { $t.Repere = $fait; $t.Avance = $ici }
    $silence = ($ici - $t.Avance).TotalSeconds; $duree = ($ici - $t.Debut).TotalSeconds
    if ($silence -lt $delaiSilence -and $duree -lt $limite) { return }
    Write-Host ('{0:HH:mm:ss} {1} : {2} arrete, rien depuis {3:N0} s, etape commencee il y a {4:N0} s' -f $ici, $t.P.Nom, $t.Etat, $silence, $duree)
    $t.Bloque = $true; Stop-Fond @($t)
}
$delaiSilence = 120; $delaiEtape = 600
# Resultats d'une recherche dans le catalogue, du plus recent au plus ancien.
# Une ligne de resultat = cellules id="<guid>_C<colonne>_R<ligne>" : 1 titre, 2 produits, 4 date, 5 version, 6 taille
# La version 26H1 (28000) est reservee a quelques nouveaux PC : un pilote fait seulement pour elle est refuse par la 26H2 (26300), de numero
# plus petit. Le catalogue le presente pourtant en premier. $Produits : "Windows 11 Client, version 25H2 and later, Servicing Drivers..."
# De meme pour un pilote fait seulement pour une version plus recente que celle de la cle ($nomMax).
function Test-BonWindows([string]$Produits) {
    $v = @([regex]::Matches($Produits, 'version\s+(\d\dH\d)', 'IgnoreCase') | ForEach-Object { $_.Groups[1].Value.ToUpper() })
    return (-not $v -or [bool]@($v | Where-Object { $_ -le $nomMax -and ($_ -ne '26H1' -or $buildMax -ge 28000) }))
}
# Meme question pour un pilote deja en cache : versions de Windows acceptees par ses .inf ([Manufacturer] ... NTamd64.10.0...22000)
function Test-InfWindows([string]$Dossier) {
    foreach ($inf in Get-ChildItem -LiteralPath $Dossier -Recurse -Filter *.inf -ErrorAction SilentlyContinue) {
        $m = [regex]::Match((Get-Content -LiteralPath $inf.FullName -Raw), '(?ims)^\s*\[Manufacturer\](.*?)(?=^\s*\[|\z)')
        $v = @([regex]::Matches($m.Groups[1].Value, '(?i)NTamd64[\d.]*?(?:\.\.\.(\d+))?(?=[\s,;]|\z)') | ForEach-Object { [int]('0' + $_.Groups[1].Value) })
        if (-not $v -or @($v | Where-Object { $_ -le $buildMax })) { return $true }
        $vu = $true
    }
    return -not $vu
}
function Get-Candidats([string]$Page, [string]$MotTitre) {
    $res = @{}
    foreach ($m in [regex]::Matches($Page, 'id="([0-9a-fA-F-]{36})_C(\d)_R\d+"[^>]*>(.*?)</td>', 'Singleline')) {
        $g = $m.Groups[1].Value
        if (-not $res[$g]) { $res[$g] = @{ Guid = $g } }
        $res[$g][[int]$m.Groups[2].Value] = ([regex]::Replace($m.Groups[3].Value, '<[^>]+>', ' ') -replace '\s+', ' ').Trim()
    }
    $vides = @($res.Values | Where-Object { "$($_[6])" -match '^0 KB' })   # retire par le fabricant : encore dans la liste, sans fichier
    foreach ($r in $vides) { $res.Remove($r.Guid) }
    # Pilote Windows 11 de preference ; sinon pilote "Windows 10 et ulterieur" (beaucoup de puces Ethernet Realtek n'ont que ca)
    $bons = @($res.Values | Where-Object { $_[2] -match 'Windows 11' -and $_[1] -match $MotTitre -and "$($_[1]) $($_[2])" -notmatch 'ARM64' -and (Test-BonWindows $_[2]) })
    if (-not $bons) { $bons = @($res.Values | Where-Object { $_[2] -match 'Windows 10' -and $_[2] -notmatch 'Server' -and $_[1] -match $MotTitre -and "$($_[1]) $($_[2])" -notmatch 'ARM64' }) }
    $bons | ForEach-Object {
        $d = [datetime]::MinValue; [void][datetime]::TryParseExact($_[4], 'M/d/yyyy', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)
        $v = [version]'0.0'; [void][version]::TryParse($_[5], [ref]$v)
        [pscustomobject]@{ Guid = $_.Guid; Titre = $_[1]; Date = $d; Version = $v; Octets = $(if ("$($_[6])" -match '(\d{5,})\s*$') { [double]$Matches[1] } else { 0.0 }) }
    } | Sort-Object Date, Version -Descending
}
# Pilotes generalistes de NVIDIA et d'AMD (lignes NVIDIA et AMD de pilotes.txt) : un seul fichier pour plusieurs generations de
# cartes, au lieu d'un pilote du catalogue Microsoft par modele. NVIDIA : adresse fixe. AMD : page a lire, puis adresse de la derniere version trouvee dedans.
function Get-PageOfficielle([string]$Marque, [string]$Reglage) { if ($Marque -eq 'NVIDIA') { '' } else { ($Reglage -split '\|')[0] } }
function Get-LienOfficiel([string]$Marque, [string]$Reglage, [string]$Texte) {
    if ($Marque -eq 'NVIDIA') { return $Reglage }
    # AMD : page du pilote | fin du nom du fichier | adresse utilisee si la page ne repond pas ou a change. La page d'une carte montre le
    # paquet de sa generation (win11-a ou win11-b) ; celui des deux (win11-c) a la meme adresse, a cette lettre pres.
    $page, $fin, $secours = $Reglage -split '\|'
    $motif = $fin -replace '^win11-\w$', 'win11-\w'
    $lien = [regex]::Match($Texte, "https://drivers\.amd\.com/drivers/whql-amd-software-adrenalin-edition-[\w.\-]*$motif\.exe").Value
    if ($lien) { return $lien -replace "$motif\.exe$", "$fin.exe" }
    Write-Host "Page d'AMD sans lien $fin : version connue utilisee"
    $s = Get-Secours pilote "$Marque|$Reglage"
    if ($s) { return $s[5] }
    return $secours
}
# L'installateur officiel est une archive 7z precedee d'un petit programme : seule l'archive est gardee
function Convert-Archive7z([string]$Fichier, [string]$Archive) {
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
        $ecrit = [IO.File]::Create($Archive); try { $lu.CopyTo($ecrit, 4MB) } finally { $ecrit.Close() }
    } finally { $lu.Close() }
    Remove-Item $Fichier -Force
}
# Travail de fond pour un pilote : Etat = attente, telecharge, lit, ouvre, extrait, compresse, fini ou echec (Watch-Pilote le surveille)
function Start-Extraction($t) {
    # tar de Windows 11 lit le 7z ; sinon 7-Zip ou WinRAR s'ils sont sur ce PC. Seul le pilote d'affichage est sorti. AMD : le paquet commun
    # contient deux pilotes (RX 5000-6000 et RX 7000-9000), d'ou les etoiles : les deux sont pris, quel que soit leur dossier.
    $archive = "$($t.Fichier).7z"; $sortie = "$($t.Neuf).extrait"
    $partie = if ($t.P.Puce -eq 'AMD') { 'Packages\Drivers*\Display*' } else { 'Display.Driver' }
    $t.Racine = Join-Path $sortie (($partie -split '\\')[0])
    $outils = @(
        @("$sys32\tar.exe", "-xf `"$archive`" -C `"$sortie`" $($partie -replace '\\', '/')"),
        @("$env:ProgramFiles\7-Zip\7z.exe", "x -y -o`"$sortie`" `"$archive`" $partie"),
        @("$env:ProgramFiles\WinRAR\WinRAR.exe", "x -ibck -inul -y `"$archive`" $partie\* `"$sortie\\`"")
    )
    while ($t.Outil -lt $outils.Count) {
        $programme, $arguments = $outils[$t.Outil]; $t.Outil++
        if (-not (Test-Path $programme)) { continue }
        Remove-Item $sortie -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force -Path $sortie | Out-Null
        $t.Proc = Start-Fond $programme $arguments; $t.Etat = 'extrait'
        return
    }
    $t.P.Definitif = $true
    throw 'archive illisible sur ce PC (installez 7-Zip, puis rafraîchissez les pilotes)'
}
function Complete-Pilote($t) {
    if (-not (Get-ChildItem $t.Neuf -Recurse -Filter *.inf)) { $t.P.Definitif = $true; throw 'archive sans fichier .inf' }
    Set-Content (Join-Path $t.Neuf 'guid.txt') $t.Guid
    Remove-Dossier $t.P.Dossier
    New-Item -ItemType Directory -Force -Path (Split-Path $t.P.Dossier) | Out-Null
    Move-Item $t.Neuf $t.P.Dossier
    Remove-Item "$($t.Neuf).extrait", "$($t.Neuf).log", "$($t.Fichier).7z" -Recurse -Force -ErrorAction SilentlyContinue
    $t.P.Pret = $true; $t.P.Guid = $t.Guid; $t.Etat = 'fini'; $t.Proc = $null; $script:remplaces++
    Write-Host "$($t.P.Nom) : $($t.Titre)"
}
# Le programme en cours pour ce pilote est termine : etape suivante
function Step-Pilote($t) {
    $code = $t.Proc.ExitCode; $officiel = $t.P.Officiel; $bloque = $t.Bloque; $t.Bloque = $false
    if ($bloque -and $t.Etat -eq 'telecharge') { Save-Partiel $t; throw 'téléchargement bloqué' }
    if ($bloque -and $t.Etat -in 'lit', 'ouvre') { throw 'ouverture du fichier bloquée' }
    if ($t.Etat -eq 'telecharge') {
        if ($code -ne 0) {
            if ($officiel) {
                if ($code -notin 22, 33) { Save-Partiel $t }   # connexion coupee
                elseif ($t.Reprise) { Write-Host "$($t.P.Nom) : reprise refusee par le site, telechargement refait"; Remove-Item $t.Fichier -Force; $t.Etat = 'attente'; $t.Proc = $null; return }
                throw "téléchargement impossible (curl code $code)"
            }
            if ((Get-Libre) -lt 500MB) { $script:pilotesSansPlace = $true; throw 'disque de ce PC presque plein' }   # un autre essai resterait bloque
            Write-Host "$($t.P.Nom) : curl code $code, nouvel essai"
            Save-ArchivePilote $t.Url $t.Fichier $t.P.Nom $t.Octets
        }
        $t.Lu = [math]::Max($t.Octets, 1.0)
        $editeur = if (-not $officiel) { 'Microsoft' } elseif ($t.P.Puce -eq 'AMD') { 'Advanced Micro Devices' } else { 'NVIDIA Corporation' }
        if ($officiel) { Set-Detail "Vérification de $($t.P.Nom)" $script:pct }
        $sig = Get-AuthenticodeSignature $t.Fichier
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch $editeur) { throw "signature $editeur invalide ($($sig.Status))" }
        Remove-Item $t.Neuf -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force -Path $t.Neuf | Out-Null
        if ($officiel) { Convert-Archive7z $t.Fichier "$($t.Fichier).7z"; Start-Extraction $t }
        elseif ($t.P.Cat -ne 'Stockage' -and $t.Fichier -like '*.cab') { $t.Proc = Start-Fond "$sys32\expand.exe" "`"$($t.Fichier)`" -F:*.inf `"$($t.Neuf)`""; $t.Etat = 'lit' }
        else { $t.Proc = Start-Fond "$sys32\expand.exe" "`"$($t.Fichier)`" -F:* `"$($t.Neuf)`""; $t.Etat = 'ouvre' }
    }
    elseif ($t.Etat -eq 'lit') {
        if (Get-ChildItem $t.Neuf -Recurse -Filter *.inf) { Move-Item $t.Fichier (Join-Path $t.Neuf 'paquet.cab'); Complete-Pilote $t }
        else { $t.Proc = Start-Fond "$sys32\expand.exe" "`"$($t.Fichier)`" -F:* `"$($t.Neuf)`""; $t.Etat = 'ouvre' }
    }
    elseif ($t.Etat -eq 'ouvre') {
        Remove-Item $t.Fichier -Force
        Set-Content (Join-Path $t.Neuf 'complet.txt') 'archive decompressee'
        Complete-Pilote $t
    }
    elseif ($t.Etat -eq 'extrait') {
        if ($code -ne 0 -or -not (Test-Path $t.Racine) -or -not (Get-ChildItem $t.Racine -Recurse -Filter *.inf)) { Write-Host "$($t.P.Nom) : archive non ouverte (code $code)"; Start-Extraction $t; return }
        # Une seule archive : un seul fichier a ecrire sur la cle. Ask.cmd la decompresse avec dism, comme Windows lui-meme
        $t.Proc = Start-Fond "$sys32\dism.exe" "/Capture-Image /ImageFile:`"$($t.Neuf)\paquet.wim`" /CaptureDir:`"$($t.Racine)`" /Name:Pilote /Compress:fast /LogPath:`"$($t.Neuf).log`""; $t.Etat = 'compresse'
    }
    elseif ($t.Etat -eq 'compresse') {
        $paquet = Join-Path $t.Neuf 'paquet.wim'
        if ($code -eq 0 -and (Test-Path $paquet)) { Get-ChildItem $t.Racine -Recurse -Filter *.inf | Copy-Item -Destination $t.Neuf }
        else {   # pas d'archive : les fichiers vont tels quels sur la cle, plus lent mais complet
            Write-Host "$($t.P.Nom) : dism code $code, pilote garde en fichiers"
            Remove-Item $paquet -Force -ErrorAction SilentlyContinue
            Get-ChildItem $t.Racine | Move-Item -Destination $t.Neuf
            Set-Content (Join-Path $t.Neuf 'complet.txt') 'fichiers'
        }
        Complete-Pilote $t
    }
}
# NVIDIA ou AMD coupe avant la fin (temps ecoule, annulation) : le telechargement, ou l'archive si elle etait complete, est garde. La
# prochaine fois continue ou il en etait.
function Get-Partiel($t) { Join-Path $cachePil ('partiel-' + (Split-Path $t.P.Dossier -Leaf)) }
function Save-Partiel($t) {
    if (-not $t.P.Officiel) { return }
    $f = Get-Partiel $t
    $de, $vers = if ($t.Etat -eq 'telecharge') { $t.Fichier, "$f.exe" } else { "$($t.Fichier).7z", "$f.7z" }
    if (-not (Test-Path $de)) { return }
    try { Move-Item $de $vers -Force -ErrorAction Stop; Set-Content "$f.txt" $t.Url -Encoding ASCII } catch { }
}
function Restore-Partiel($t) {
    $f = Get-Partiel $t; $t.Reprise = $false; $t.Complet = $false
    if (-not $t.P.Officiel -or -not (Test-Path "$f.txt")) { return }
    if ((Get-Content "$f.txt" -Raw).Trim() -eq $t.Url) {
        if (Test-Path "$f.7z") { Move-Item "$f.7z" "$($t.Fichier).7z" -Force; $t.Complet = $true }
        elseif ((Test-Path "$f.exe") -and (Get-Item "$f.exe").Length -lt $t.Octets) { Move-Item "$f.exe" $t.Fichier -Force; $t.Reprise = $true }
    }
    Remove-Item "$f.*" -Force -ErrorAction SilentlyContinue
}
function Remove-RestesPilote($t) { Remove-Item $t.Fichier, "$($t.Fichier).7z", $t.Neuf, "$($t.Neuf).extrait", "$($t.Neuf).log" -Recurse -Force -ErrorAction SilentlyContinue }
# Place prise sur le disque pendant la preparation d'un pilote : le fichier et ce qui en est extrait. NVIDIA et AMD : installateur,
# archive, fichiers sortis puis paquet refait, environ 5 fois le telechargement.
function Get-PlacePilote($t) { [math]::Max($t.Octets, 1MB) * $(if ($t.P.Officiel) { 5 } elseif ($t.P.Cat -eq 'Stockage') { 4 } else { 1.2 }) }
# Telecharge et prepare tous ces pilotes, plusieurs a la fois
# $MinutesOfficiels : temps donne a NVIDIA et AMD (0 = pas de limite), dont les quatre premiers cinquiemes pour telecharger. Ceux qui ne
# sont pas prets a temps sont laisses de cote.
function Invoke-Pilotes([object[]]$Taches, [double]$De, [double]$A, [double]$MinutesOfficiels = 0) {
    # Disque presque plein : le fichier Windows de Microsoft (7 Go, l'image de la cle est deja faite avec) et les restes sont effaces d'abord
    $marge = 2GB
    $officiels = @($Taches | Where-Object { $_.P.Officiel })
    $besoin = $marge + ($Taches | ForEach-Object { if ($_.P.Officiel) { 1.5 * $_.Octets } else { Get-PlacePilote $_ } } | Measure-Object -Sum).Sum
    if ($officiels) { $besoin += ($officiels | ForEach-Object { Get-PlacePilote $_ } | Measure-Object -Maximum).Maximum }
    Clear-Inutile $besoin @(
        { Get-Item (Join-Path $travail 'media'), (Join-Path $travail 'iso'), (Join-Path $cache 'office-neuf'), (Join-Path $cache '*.esd.neuf') -ErrorAction SilentlyContinue }
        { Get-ChildItem $cache -File -Filter '*.esd' }
    )
    # Un pilote NVIDIA ou AMD prend plusieurs Go pendant sa preparation : moins a la fois si le disque est presque plein
    $maxOfficiels = if ((Get-Libre) -gt 40GB) { 3 } elseif ((Get-Libre) -gt 22GB) { 2 } else { 1 }
    $total = [math]::Max(1.0, ($Taches | ForEach-Object { [math]::Max($_.Octets, 1.0) } | Measure-Object -Sum).Sum)
    $chrono = [Diagnostics.Stopwatch]::StartNew(); $mesures = New-Object Collections.Queue
    # Les plus gros d'abord : ce sont eux qui font la duree totale
    $ordre = @($Taches | Sort-Object { -not $_.P.Officiel }, { -$_.Octets })
    # ... sauf si la place manque : stockage et reseau d'abord (sans eux, Windows ne s'installe pas ou n'a pas Internet), puis les plus petits
    if ((Get-Libre) -lt $besoin) { $ordre = @($Taches | Sort-Object { $_.P.Cat -eq 'Video' }, { $_.Octets }) }
    try {
        while ($true) {
            if ($MinutesOfficiels -and $chrono.Elapsed.TotalMinutes -ge 0.8 * $MinutesOfficiels) {
                foreach ($t in $ordre) {
                    if (-not $t.P.Officiel -or $t.Etat -in 'fini', 'echec') { continue }
                    if ($t.Etat -notin 'attente', 'telecharge' -and $chrono.Elapsed.TotalMinutes -lt $MinutesOfficiels) { continue }
                    Write-Host ('{0:HH:mm:ss} {1} : pas pret en {2:N0} minutes ({3}), laisse de cote' -f (Get-Date), $t.P.Nom, $MinutesOfficiels, $t.Etat)
                    Stop-Fond @($t); Save-Partiel $t; $t.Proc = $null; $t.Etat = 'echec'; $t.P.APreparer = $true; Remove-RestesPilote $t
                }
            }
            foreach ($t in $ordre) {
                Watch-Pilote $t
                if ($t.Proc -and $t.Proc.HasExited) {
                    try { Step-Pilote $t } catch { if ("$_" -eq 'ANNULE') { throw }; $t.Etat = 'echec'; $t.Proc = $null; $t.P.Erreur = "$_"; if ("$_" -match '^signature' -and -not $t.Reprise) { $t.P.Definitif = $true }; Write-Host "$($t.P.Nom) : $_"; Remove-RestesPilote $t }
                }
            }
            foreach ($t in $ordre) {
                if ($t.Etat -ne 'attente') { continue }
                if (@($ordre | Where-Object { $_.Etat -eq 'telecharge' }).Count -ge 6) { break }
                $actifs = @($ordre | Where-Object { $_.Etat -notin 'attente', 'fini', 'echec' })
                if ($t.P.Officiel -and @($actifs | Where-Object { $_.P.Officiel }).Count -ge $maxOfficiels) { continue }
                # Jamais jusqu'au disque plein : ce pilote attend la fin des autres, et s'en passe s'il n'y a toujours pas la place
                $reserve = $marge; foreach ($x in $actifs) { $reserve += [math]::Max(0.0, (Get-PlacePilote $x) - $(if ($x.Etat -eq 'telecharge') { $x.Lu } else { 2 * $x.Lu })) }
                if ((Get-Libre) - $reserve -lt (Get-PlacePilote $t)) {
                    if (-not $actifs) { $t.Etat = 'echec'; $t.P.Erreur = 'disque de ce PC presque plein'; $script:pilotesSansPlace = $true; Write-Host "$($t.P.Nom) : pas assez de place sur le disque" }
                    continue
                }
                Remove-RestesPilote $t; Restore-Partiel $t
                if ($t.Complet) {   # deja telecharge et verifie la derniere fois
                    $t.Lu = [math]::Max($t.Octets, 1.0)
                    New-Item -ItemType Directory -Force -Path $t.Neuf | Out-Null
                    try { Start-Extraction $t } catch { $t.Etat = 'echec'; $t.P.Erreur = "$_"; Remove-RestesPilote $t }
                    continue
                }
                $options = "--fail --location --silent --retry 3 --connect-timeout 30 --speed-limit 1000 --speed-time 120 $navigateur"
                if ($t.Origine) { $options += " --referer $($t.Origine)" }
                if ($t.Reprise) { $options += ' --continue-at -'; Write-Host "$($t.P.Nom) : telechargement continue ou il s'etait arrete" }
                $t.Etat = 'telecharge'
                try { $t.Proc = Start-Fond $curl "$options --output `"$($t.Fichier)`" `"$($t.Url)`"" }
                catch { $t.Proc = [pscustomobject]@{ HasExited = $true; ExitCode = -1 } }   # pas de curl sur ce PC : Step-Pilote prend l'autre methode
            }
            $enCours = @($ordre | Where-Object { $_.Etat -notin 'fini', 'echec' })
            if (-not $enCours) { break }
            foreach ($t in $enCours) { if ($t.Etat -eq 'telecharge') { try { $f = [IO.File]::Open($t.Fichier, 'Open', 'Read', 'ReadWrite'); $t.Lu = [double]$f.Length; $f.Close() } catch { } } }
            $lu = 0.0; foreach ($t in $ordre) { $lu += [math]::Min([math]::Max($t.Octets, 1.0), $(if ($t.Etat -in 'fini', 'echec') { [math]::Max($t.Octets, 1.0) } else { $t.Lu })) }
            $prets = $ordre.Count - $enCours.Count
            $mesures.Enqueue(@($chrono.Elapsed.TotalSeconds, $lu)); if ($mesures.Count -gt 40) { [void]$mesures.Dequeue() }
            $ancien = $mesures.Peek(); $vitesse = [math]::Max(0.0, ($lu - $ancien[1]) / [math]::Max($chrono.Elapsed.TotalSeconds - $ancien[0], 1.0))
            $detail = if (@($enCours | Where-Object { $_.Etat -eq 'telecharge' })) {
                '{0} sur {1} prêts - {2:N2} Go sur {3:N2} Go - {4:N0} Mo/s{5}' -f $prets, $ordre.Count, ($lu / 1GB), ($total / 1GB), ($vitesse / 1MB), $(if ($vitesse -gt 100KB) { " - reste $(Format-Duree (($total - $lu) / $vitesse))" })
            } else {
                $quoi = @($enCours | Where-Object { $_.Etat -ne 'attente' } | Select-Object -First 2 | ForEach-Object { "$(if ($_.Etat -eq 'compresse') { 'compression' } else { 'décompression' }) de $($_.P.Nom)$(if ($_.Debut) { " ($(Format-Duree ((Get-Date) - $_.Debut).TotalSeconds))" })" }) -join ', '
                '{0} sur {1} prêts - {2}' -f $prets, $ordre.Count, $quoi
            }
            if ($MinutesOfficiels -and -not @($enCours | Where-Object { -not $_.P.Officiel })) { $detail += " - NVIDIA et AMD, encore $(Format-Duree ([math]::Max(0.0, 60 * $MinutesOfficiels - $chrono.Elapsed.TotalSeconds))) au plus" }
            Set-Detail $detail ($De + ($A - $De) * (0.8 * $lu / $total + 0.2 * $prets / $ordre.Count))
            Start-Sleep -Milliseconds 400
        }
    } finally { Stop-Fond $ordre; foreach ($t in $ordre) { if ($t.Etat -ne 'fini') { Save-Partiel $t; Remove-RestesPilote $t } } }
}

$indexPilotes = New-Object Collections.Generic.List[string]     # lu par Ask.cmd : seuls les pilotes du PC sont ajoutes a Windows
$lignesPilotes = @(if (Test-Etape pilotes) { Get-Content (Join-Path $repo 'MCIE\pilotes.txt') | Where-Object { $_ -and $_ -notmatch '^\s*#' } })
if ($lignesPilotes) { Step 'Pilotes' pilotes 0 1 }
$pilotes = @(foreach ($ligne in $lignesPilotes) {
    $cat, $nom, $hwid, $motTitre = $ligne.Split(';')
    $d = Join-Path $cachePil ($cat + '\' + ($nom -replace '[^\w\-]', '_'))
    $marque = Join-Path $d 'guid.txt'
    $g = if (Test-Path $marque) { (Get-Content $marque -Raw).Trim() } else { '' }
    # Pilote deja en cache mais decompresse (ancienne methode) : retelecharge une fois pour avoir l'archive. Stockage : charge depuis la cle.
    $bon = $cat -eq 'Stockage' -or (Get-PaquetPilote $d) -or (Test-Path (Join-Path $d 'complet.txt'))
    if ($bon -and $g -and $hwid -notin 'NVIDIA', 'AMD' -and -not (Test-InfWindows $d)) { Write-Host "$nom : pilote d'une autre version de Windows, repris"; $bon = $false }
    @{ Cat = $cat; Nom = $nom; Hwid = $hwid; Mot = $motTitre; Dossier = $d; Officiel = $hwid -in 'NVIDIA', 'AMD'; Guid = $g; Pret = $bon -and $g -ne ''; Erreur = ''; Definitif = $false
       Puce = $(if ($hwid -like 'PCI\*' -and $hwid -notlike '*&REV_*') { $hwid.Substring(4) } elseif ($hwid -like 'ACPI\*') { $hwid.Substring(5) } elseif ($hwid -in 'NVIDIA', 'AMD') { $hwid } else { '' }) }
})
# Cle de 16 Go : Windows, Office et les logiciels la remplissent deja, ces gros pilotes seraient telecharges pour rien
if ($usb -and $usb.Size -lt 20GB -and @($pilotes | Where-Object { $_.Officiel })) {
    $pilotes = @($pilotes | Where-Object { -not $_.Officiel })
    Write-Warning "Clé de 16 Go : sans les pilotes graphiques NVIDIA et AMD, trop gros. Windows Update les installera sur les PC. Prenez une clé de 32 Go pour les avoir dès l'installation."
}
# Pilotes graphiques du catalogue (plusieurs centaines de Mo chacun) : un meme pilote prend souvent toute une generation de puces.
# Le moins de pilotes possible, parmi ceux qui ont moins de 9 mois de retard sur le plus recent de chaque puce.
function Set-PilotesCommuns([object[]]$Reste) {
    while ($Reste) {
        $pour = @{}
        foreach ($p in $Reste) {
            $limite = if ($p.Candidats[0].Date.Year -gt 2000) { $p.Candidats[0].Date.AddMonths(-9) } else { [datetime]::MinValue }
            foreach ($c in $p.Candidats) { if ($c.Date -ge $limite) { if (-not $pour[$c.Guid]) { $pour[$c.Guid] = @{ Nombre = 0; C = $c } }; $pour[$c.Guid].Nombre++ } }
        }
        $meilleur = ($pour.Values | Sort-Object { $_.Nombre }, { $_.C.Date }, { $_.C.Version } -Descending | Select-Object -First 1).C
        foreach ($p in $Reste) { if (@($p.Candidats | Where-Object { $_.Guid -eq $meilleur.Guid })) { $p.Choix = $meilleur } }
        $Reste = @($Reste | Where-Object { $_.Choix.Guid -ne $meilleur.Guid })
    }
}
# Puces deja prises en charge par un pilote du cache de la meme categorie
function Get-PucesCouvertes([switch]$Generales) {
    $c = @{}
    foreach ($p in $pilotes) {
        if (-not $p.Pret -or $p.Officiel) { continue }
        foreach ($id in @((Get-PucesPilote $p.Dossier).Keys)) { if (-not $Generales -or $id.Length -le 17) { $c["$($p.Cat);$($id.Substring(0, [Math]::Min(17, $id.Length)))"] = $true } }
    }
    return $c
}
# Creation d'une cle : les pilotes deja sur le PC sont pris tels quels, sans rien verifier sur Internet ; seuls ceux qui manquent sont
# telecharges. "Fichiers du PC" (-Preparer) cherche les nouvelles versions et ne prend qu'elles. Cle refaite de zero : tout est repris.
# NVIDIA et AMD (environ 1 Go chacun, longs a preparer) : prepares une seule fois, a la premiere cle. Elle leur donne $minutesOfficiels
# minutes au plus, puis continue sans ceux qui manquent (la cle suivante les reprend). "Fichiers du PC" les prepare sans limite de temps.
$minutesOfficiels = $(if ($Preparer) { 0 } else { 10 })
$deZero = $refaire.pilotes -and -not $Preparer
if ($deZero) { foreach ($p in $pilotes) { if (-not $p.Officiel) { $p.Ancien = $p.Pret; $p.Pret = $false } } }
# Pilotes que ce PC n'a pas pu preparer (absent du catalogue, archive illisible...) : pas retentes a chaque cle, sinon plus d'un Go est repris pour rien
$fichierEchecs = Join-Path $cachePil 'echecs.txt'; $echecs = @{}
if (Test-Path $fichierEchecs) { foreach ($l in Get-Content $fichierEchecs) { $q, $jour, $motifEchec = $l.Split("`t"); if ($motifEchec) { $echecs[$q] = @($jour, $motifEchec) } } }
$couvertes = if (@($pilotes | Where-Object { -not $_.Pret })) { Get-PucesCouvertes } else { @{} }
# Meme pilote pour deux lignes : range une seule fois, et retenu ici ("puce|mot" -> pilote) pour ne pas le rechercher a chaque cle.
# Divers : on ne se fie qu'a cette liste. Une fiche de carte mere (INTEL System, un nom sans pilote) cite aussi la puce du pave tactile,
# qui resterait alors sans son vrai pilote.
$fichierMemes = Join-Path $cachePil 'memes.txt'; $memes = @{}
if (Test-Path $fichierMemes) { foreach ($l in Get-Content $fichierMemes) { $q, $g = $l.Split("`t"); if ($g) { $memes[$q] = $g } } }
function Get-GuidsPrets { $r = @{}; foreach ($p in $pilotes) { if ($p.Pret) { $r[$p.Guid] = $true } }; return $r }
function Test-Couvert($p) {
    if ($p.Cat -eq 'Divers') { return [bool]$prisAilleurs["$($memes["$($p.Hwid)|$($p.Mot)"])"] }
    return [bool]$couvertes["$($p.Cat);$($p.Puce)"]
}
$prisAilleurs = Get-GuidsPrets
$aChercher = @(foreach ($p in $pilotes) {
    if ($p.Officiel -and $p.Pret -and -not $Preparer) { continue }
    if ($refaire.pilotes) { $p; continue }
    if ($p.Pret -or (Test-Couvert $p)) { continue }
    $e = $echecs["$($p.Hwid)|$($p.Mot)"]
    if ($e -and ((Get-Date) - [datetime]::ParseExact($e[0], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)).TotalDays -lt 30) { $p.Erreur = $e[1]; $p.DejaDit = $true; continue }
    $p
})
if ($aChercher) {
    $debutPilotes = [Diagnostics.Stopwatch]::StartNew()
    foreach ($p in $aChercher) {
        $p.Url = if ($p.Officiel) { Get-PageOfficielle $p.Hwid $p.Mot } else { "$catalogue/Search.aspx?q=$([Uri]::EscapeDataString($p.Hwid))" }
        $p.Origine = $(if ($p.Hwid -eq 'AMD') { 'https://www.amd.com/' })
        if (-not $p.Officiel) { $p.Valide = '_C1_R\d|noResultText|did not find' }
    }
    Read-Pages @($aChercher | Where-Object { $_.Url }) 'Recherche des pilotes'
    foreach ($p in $aChercher) {
        try {
            if ($p.Officiel) {
                $lien = Get-LienOfficiel $p.Hwid $p.Mot $p.Texte
                if (-not $lien) { throw "site de $($p.Hwid) indisponible" }
                $p.Candidats = @([pscustomobject]@{ Guid = $lien; Titre = ($lien -split '/')[-1]; Date = Get-Date; Version = $null; Octets = 0.0 })
            } else {
                if ($p.Texte -notmatch '_C1_R\d|noResultText|did not find') { $s = Get-PageSecours $p.Url; if ($s) { $p.Texte = $s } }
                $p.Candidats = @(Get-Candidats $p.Texte $p.Mot)
                if (-not $p.Candidats -and ($s = Get-Secours pilote "$($p.Hwid)|$($p.Mot)")) {
                    Write-Host "$($p.Nom) : catalogue Microsoft sans reponse utilisable, dernier pilote connu utilise"
                    $p.Candidats = @([pscustomobject]@{ Guid = $s[2]; Titre = $s[3]; Date = Get-Date; Version = [version]'0.0'; Octets = [double]$s[4]; Lien = $s[5] })
                }
                if (-not $p.Candidats) {
                    $p.Definitif = $p.Texte -match '_C1_R\d|noResultText|did not find'
                    throw $(if ($p.Definitif) { 'aucun pilote trouvé dans le catalogue Microsoft' } else { 'catalogue Microsoft indisponible' })
                }
            }
            $p.Choix = $p.Candidats[0]
        } catch { $p.Erreur = "$_"; $p.Candidats = @() }
    }
    Set-PilotesCommuns @($aChercher | Where-Object { $_.Cat -eq 'Video' -and -not $_.Officiel -and $_.Candidats })
    # Deuxieme tour : puces que le pilote commun ne prend finalement pas, avec leur propre pilote
    foreach ($tour in 1, 2) {
        $taches = [ordered]@{}; $dejaLa = @{}
        foreach ($p in $pilotes) { if ($p.Pret) { $dejaLa[$p.Guid] = $p } }
        if ($tour -eq 2) { $couvertes = Get-PucesCouvertes -Generales }
        $prend = { param($p) $m = $dejaLa[$p.Choix.Guid]; $m -and (Get-PucesPilote $m.Dossier).ContainsKey($p.Puce) }   # le pilote choisi prend bien cette puce
        foreach ($p in $aChercher) {
            if (-not $p.Choix) { continue }
            if ($tour -eq 2) {
                if ($p.Cat -ne 'Video' -or $p.Officiel -or $p.Candidats[0].Guid -eq $p.Choix.Guid -or (& $prend $p) -or (-not $p.Pret -and $couvertes["Video;$($p.Puce)"])) { continue }
                $p.Choix = $p.Candidats[0]
            }
            $g = $p.Choix.Guid
            if ($dejaLa[$g] -and ($p.Puce -or $p.Guid -eq $g)) { (Get-Item (Join-Path $dejaLa[$g].Dossier 'guid.txt')).LastWriteTime = Get-Date; continue }
            $q = if ($p.Puce) { $g } else { "$g $($p.Nom)" }   # puce USB : son pilote ne se reconnait pas a une puce PCI, il garde son dossier
            if ($taches.Contains($q)) { continue }
            $taches[$q] = @{ P = $p; Guid = $g; Titre = $p.Choix.Titre; Octets = $(if ($p.Choix.Octets) { $p.Choix.Octets } elseif ($p.Cat -eq 'Video') { 400MB } else { 15MB }); Etat = 'attente'; Proc = $null; Lu = 0.0; Outil = 0; Suivi = 0; Debut = $null; Avance = $null; Repere = 0.0; Bloque = $false; Neuf = "$($p.Dossier).tmp"; Racine = ''
                Origine = $p.Origine; Fichier = Join-Path $cachePil ("telechargement-$($p.Cat)-$(Split-Path $p.Dossier -Leaf)"); Texte = '' }
        }
        if (-not $taches.Count) { continue }
        # Adresse du fichier (catalogue) ou sa taille (NVIDIA, AMD)
        foreach ($t in $taches.Values) {
            if ($t.P.Officiel) { $t.Demande = @{ Url = $t.Guid; Tete = $true; Origine = $t.Origine } }
            elseif ($t.P.Choix.Lien) { $t.Demande = $null }         # adresse de secours : deja directe
            else { $t.Demande = @{ Url = "$catalogue/DownloadDialog.aspx"; Champ = 'updateIDs'; Corps = '[{"size":0,"languages":"","uidInfo":"' + $t.Guid + '","updateID":"' + $t.Guid + '"}]'; Valide = "url\s*=\s*'https?://" } }
        }
        Read-Pages @($taches.Values | ForEach-Object { $_.Demande } | Where-Object { $_ }) 'Adresses des pilotes'
        foreach ($t in $taches.Values) {
            $texte = if ($t.Demande) { $t.Demande.Texte } else { '' }
            if ($t.P.Officiel) {
                $t.Fichier += '.exe'
                $taille = [regex]::Matches($texte, '(?im)^content-length:\s*(\d+)')
                $connue = ($t.P.Mot -split '\|')[-1]
                if (-not $taille.Count -and $t.Guid -ne $connue) {   # pas de fichier a l'adresse deduite de la page
                    Write-Host "$($t.P.Nom) : rien a l'adresse $($t.Guid), version connue utilisee"
                    $t.Guid = $connue; $t.Titre = ($connue -split '/')[-1]; $t.P.Choix = [pscustomobject]@{ Guid = $connue; Titre = $t.Titre }
                    if ($t.P.Pret -and $t.P.Guid -eq $connue) { continue }   # deja sur ce PC
                }
                $t.Url = $t.Guid
                $t.Octets = if ($taille.Count) { [double]$taille[$taille.Count - 1].Groups[1].Value } else { 900MB }
                continue
            }
            $motif = "url\s*=\s*'(https?://[^']+)'"
            if ($t.P.Choix.Lien) { $t.Url = $t.P.Choix.Lien }
            else {
                if ($texte -notmatch $motif) { $texte = Get-PageSecours $t.Demande.Url $t.Demande.Corps }
                $t.Url = [regex]::Match($texte, $motif).Groups[1].Value
                if (-not $t.Url -and ($s = Get-Secours pilote "$($t.P.Hwid)|$($t.P.Mot)")) {
                    Write-Host "$($t.P.Nom) : pas de lien dans le catalogue Microsoft, dernier pilote connu utilise"
                    $t.Guid = $s[2]; $t.Titre = $s[3]; $t.Url = $s[5]; $t.P.Choix = [pscustomobject]@{ Guid = $s[2]; Titre = $s[3] }
                }
            }
            if ($t.Url) { $t.Fichier += [IO.Path]::GetExtension(([Uri]$t.Url).AbsolutePath) } else { $t.P.Erreur = 'lien de telechargement introuvable' }
        }
        $bonnes = @($taches.Values | Where-Object { $_.Url })
        if ($bonnes) { Write-Host "Pilotes a telecharger : $($bonnes.Count)"; Invoke-Pilotes $bonnes (Get-Pct pilotes $(if ($tour -eq 1) { 0.03 } else { 0.9 })) (Get-Pct pilotes $(if ($tour -eq 1) { 0.9 } else { 0.98 })) $minutesOfficiels }
    }
    # Refait de zero : ce qui n'a pas pu etre repris garde la version d'avant
    foreach ($p in $pilotes) { if ($p.Ancien -and -not $p.Pret -and (Test-Path (Join-Path $p.Dossier 'guid.txt'))) { $p.Pret = $true } }
    # Le nouveau pilote choisi est range avec une autre puce : l'ancien ne sert plus
    $dejaLa = @{}; foreach ($p in $pilotes) { if ($p.Pret) { $dejaLa[$p.Guid] = $p } }
    foreach ($p in $aChercher) {
        if ($p.Choix -and $p.Pret -and $p.Puce -and $p.Guid -ne $p.Choix.Guid -and $dejaLa[$p.Choix.Guid] -and ($p.Cat -ne 'Video' -or (& $prend $p))) { Remove-Item $p.Dossier -Recurse -Force -ErrorAction SilentlyContinue; $p.Pret = $false }
    }
    foreach ($p in $aChercher) {
        $q = "$($p.Hwid)|$($p.Mot)"
        if ($p.Erreur -and $p.Definitif) { $echecs[$q] = @((Get-Date -Format 'yyyy-MM-dd'), $p.Erreur) } else { $echecs.Remove($q) }
    }
    $prisAilleurs = Get-GuidsPrets
    foreach ($p in $aChercher) {
        $q = "$($p.Hwid)|$($p.Mot)"
        if (-not $p.Pret -and $p.Choix -and $prisAilleurs[$p.Choix.Guid]) { $memes[$q] = $p.Choix.Guid } elseif ($p.Pret) { $memes.Remove($q) }
    }
    if ($memes.Count) { Set-Content $fichierMemes @($memes.Keys | Sort-Object | ForEach-Object { "$_`t$($memes[$_])" }) -Encoding UTF8 }
    if ($echecs.Count) { Set-Content $fichierEchecs @($echecs.Keys | Sort-Object | ForEach-Object { "$_`t$($echecs[$_][0])`t$($echecs[$_][1] -replace '\s+', ' ')" }) -Encoding UTF8 }
    else { Remove-Item $fichierEchecs -Force -ErrorAction SilentlyContinue }
    Write-Host "Pilotes : a jour en $(Format-Duree $debutPilotes.Elapsed.TotalSeconds)"
} elseif ($pilotes) { Write-Host 'Pilotes : deja sur ce PC, aucune recherche sur Internet.' -ForegroundColor Green }

# Ajout a la cle et index des puces
$videoCouvert = @{}                                             # puces graphiques deja prises par un pilote de la cle
$dejaPris = @{}
$parTaille = @{}                                                # paquets deja sur la cle, par categorie et taille
$couvertes = if (@($pilotes | Where-Object { -not $_.Pret })) { Get-PucesCouvertes } else { @{} }
$prisAilleurs = Get-GuidsPrets
$absents = @(); $aPreparer = @()
$avertis = [ordered]@{}                                         # meme message pour plusieurs pilotes : une seule ligne
function Add-Averti([string]$Message, [string]$Pilote) { if (-not $avertis.Contains($Message)) { $avertis[$Message] = @() }; $avertis[$Message] += $Pilote }
foreach ($p in $pilotes) {
    $cat = $p.Cat; $nom = $p.Nom; $dossierPilote = $p.Dossier; $officiel = $p.Officiel
    if ($p.Pret -and $p.Erreur) { Add-Averti "$($p.Erreur), version déjà sur le PC utilisée" $nom }
    if (-not $p.Pret) {
        if ((Test-Couvert $p) -or ($p.Choix -and $prisAilleurs[$p.Choix.Guid])) { Write-Host "$nom : pris en charge par un autre pilote de la cle"; continue }
        if ($p.Guid -and (Test-Path (Join-Path $dossierPilote 'guid.txt'))) { if ($p.Erreur) { Add-Averti "$($p.Erreur), version déjà sur le PC utilisée" $nom } }   # ancien format, faute de mieux
        elseif ($p.DejaDit) { $absents += $nom; continue }
        elseif ($p.APreparer) { $aPreparer += $p.Hwid; continue }
        else { Add-Averti "$($p.Erreur), pas sur la clé. Windows Update s'en occupera sur les PC" $nom; continue }
    }
    if ($cat -eq 'Video' -and -not $officiel -and $videoCouvert[$p.Puce]) { Write-Host "$nom : deja pris en charge par un autre pilote de la cle"; continue }
    # Plusieurs puces peuvent avoir le meme pilote : copie une seule fois
    $g = (Get-Content (Join-Path $dossierPilote 'guid.txt') -Raw).Trim()
    # Puce reconnue a sa revision (&REV_) : son audio AMD a la meme reference sur tous les Ryzen, avec un pilote different par generation
    $revision = if ($p.Hwid -like '*&REV_*') { $p.Hwid.Substring(4) }
    if ($dejaPris[$g]) { if ($revision) { $indexPilotes.Add("$revision;$($dejaPris[$g])") }; continue }
    $relatif = $cat + '\' + (Split-Path $dossierPilote -Leaf)
    $paquet = Get-PaquetPilote $dossierPilote
    if ($paquet) { $relatif += [IO.Path]::GetExtension($paquet) }
    # Le catalogue donne parfois le meme fichier sous plusieurs references (Wi-Fi Intel, audio AMD) : une seule copie sur la cle, et un seul ajout par PC
    if ($paquet -and -not $officiel) {
        $q = "$cat;$((Get-Item -LiteralPath $paquet).Length)"
        $jumeau = if ($parTaille[$q]) { $h = (Get-FileHash -LiteralPath $paquet -Algorithm SHA256).Hash; $parTaille[$q] | Where-Object { (Get-FileHash -LiteralPath $_.Paquet -Algorithm SHA256).Hash -eq $h } | Select-Object -First 1 }
        if ($jumeau) {
            Write-Host "$nom : meme fichier que $($jumeau.Nom), une seule copie sur la cle"
            $dejaPris[$g] = $jumeau.Relatif
            if ($revision) { $indexPilotes.Add("$revision;$($jumeau.Relatif)") }
            continue
        }
        $parTaille[$q] = @($parTaille[$q] | Where-Object { $_ }) + @{ Nom = $nom; Paquet = $paquet; Relatif = $relatif }
    }
    $dejaPris[$g] = $relatif
    if (-not $Preparer) {
        $surCle = Join-Path $config "Pilotes\$relatif"
        if ($paquet) {
            New-Item -ItemType Directory -Force -Path (Split-Path $surCle) | Out-Null
            $lien = try { [McieLien]::CreateHardLink($surCle, $paquet, [IntPtr]::Zero) } catch { $false }
            if (-not $lien) { Copy-Item $paquet $surCle -Force }
        } else { Copy-Lien $dossierPilote $surCle 'guid.txt', 'puces.txt', 'composants.txt' }
    }
    if ($officiel) {
        # Pilote NVIDIA : un .inf par marque de PC. Le nom du bon .inf est mis en 3e colonne, sinon Windows prendrait les 40.
        # Les identifiants precis (SUBSYS) passent d'abord ; une puce deja prise par un pilote precedent est ignoree.
        $infDe = Get-PucesPilote $dossierPilote
        $ids = @($infDe.Keys | Where-Object { -not $videoCouvert[$_] -and -not $videoCouvert[$_.Substring(0, 17)] -and
            ($_.Length -le 17 -or $infDe[$_.Substring(0, 17)] -ne $infDe[$_]) } | Sort-Object @{ e = { $_.Length }; Descending = $true }, { $_ })
        foreach ($id in $ids) { $indexPilotes.Add("$id;$relatif" + $(if ($p.Hwid -eq 'NVIDIA') { ";$($infDe[$id])" })); $videoCouvert[$id] = $true }
        Write-Host "$nom : $(@($infDe.Keys | ForEach-Object { $_.Substring(0, 17) } | Sort-Object -Unique).Count) puces prises en charge"
        continue
    }
    $ids = @(if ($revision) { $revision } else { Get-IdsPilote $dossierPilote })
    # Stockage (demarrage du PC) et adaptateurs USB (branches plus tard) : toujours ajoutes
    if ($cat -eq 'Stockage' -or -not $ids) { $indexPilotes.Add("TOUS;$relatif") }
    else { foreach ($id in $ids) { $indexPilotes.Add("$id;$relatif") } }
    if ($cat -eq 'Video') { foreach ($id in $ids) { $videoCouvert[$id] = $true } }
}
if (-not $refaire.pilotes) { $dates = @($pilotes | Where-Object { $_.Pret } | ForEach-Object { (Get-Item (Join-Path $_.Dossier 'guid.txt')).LastWriteTime }); if ($dates) { Add-Ancien 'pilotes' ((Get-Date) - ($dates | Sort-Object)[-1]).TotalDays 180 } }
foreach ($m in $avertis.Keys) { Write-Warning "Pilotes $($avertis[$m] -join ', ') : $m." }
if ($script:pilotesSansPlace) { Write-Warning ("Disque {0} presque plein ({1:N0} Go libres) : la clé est bonne, mais il lui manque des pilotes. Libérez une vingtaine de Go sur ce PC, puis recréez la clé pour les avoir." -f (Split-Path $cache -Qualifier), ((Get-Libre) / 1GB)) }
if ($aPreparer) { Write-Warning "La clé est bonne, sans les gros pilotes graphiques $(@($aPreparer | Select-Object -Unique) -join ' et ') : pas prêts en $minutesOfficiels minutes. Windows Update les installera sur les PC. La prochaine clé reprendra leur préparation là où elle en est ; pour tout préparer d'un coup : « Fichiers du PC », Pilotes, Rafraîchir." }
if ($absents) { Write-Warning "Pilotes absents de la clé, déjà essayés sans succès ce mois-ci : $($absents -join ', '). Windows Update s'en occupera sur les PC. Pour réessayer : « Fichiers du PC », Pilotes, Rafraîchir." }
if ($indexPilotes.Count -and -not $Preparer) { Set-Content (Join-Path $config 'Pilotes\index.txt') $indexPilotes -Encoding ASCII }
# Office 365 / 2021 : fichiers d'installation telecharges ici (Office Deployment Tool de Microsoft), pour que
# l'installation du PC se fasse depuis la cle, sans Internet. Garde en cache : seule une nouvelle version
# d'Office est retelechargee. 365 et 2021 (canal Current) utilisent les memes fichiers.
if (Test-Etape office) {   # ===== Office
Step 'Office' office 0
New-Item -ItemType Directory -Force -Path $cacheOffice | Out-Null
$dejaLa = @(Get-ChildItem "$cacheOffice\Office\Data" -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^\d+\.\d+')
# Derniere version d'Office (canal Current, celui des fichiers office-*.xml), lue dans le petit fichier que l'outil Office consulte lui-meme. '' si illisible.
function Get-VersionOffice {
    $d = Join-Path $travail 'office-version'
    try {
        Remove-Dossier $d; New-Item -ItemType Directory -Force -Path $d | Out-Null
        Invoke-WebRequest 'https://officecdn.microsoft.com/pr/492350f6-3a01-4f97-b9c0-c7c6ddf67d60/Office/Data/v64.cab' -OutFile "$d\v64.cab" -UseBasicParsing -TimeoutSec 30
        & "$env:SystemRoot\System32\expand.exe" "$d\v64.cab" '-F:VersionDescriptor.xml' $d | Out-Null
        # I640Version = version telechargee. Build est parfois celle, bien plus ancienne, des PC sous Windows 7
        $x = Get-Content "$d\VersionDescriptor.xml" -Raw
        $v = [regex]::Match($x, '<Available\s[^>]*\bI640Version="(\d+(?:\.\d+){3})"').Groups[1].Value
        if (-not $v) { $v = [regex]::Match($x, '<Available\s[^>]*\bBuild="(\d+(?:\.\d+){3})"').Groups[1].Value }
        return $v
    } catch { Write-Host "Version d'Office chez Microsoft : $_"; return '' }
    finally { try { Remove-Dossier $d } catch { } }
}
if ($refaire.office -and -not $forcer -and $dejaLa -and (Test-Path $odt)) {
    Step 'Vérification de la version d''Office' office 0
    $versionOffice = Get-VersionOffice
    if ($versionOffice -and $dejaLa[0].Name -eq $versionOffice) {
        Write-Host "Office $versionOffice : meme version chez Microsoft, rien a changer"
        $dejaLa[0].LastWriteTime = Get-Date; $refaire.office = $false
    }
}
# Telechargement d'avance arrete en route (connexion...) : il est refait
if ($officeAvance -and $officeAvance.P.HasExited -and ($officeAvance.P.ExitCode -ne 0 -or -not (Test-Path "$neufOffice\Office\Data"))) { Write-Host "Office : telechargement d'avance arrete (code $($officeAvance.P.ExitCode))"; $officeAvance = $null }
if (-not $officeAvance -and ($refaire.office -or -not $dejaLa -or -not (Test-Path $odt))) { try { Save-OutilOffice } catch {
    if (Test-Path $odt) { Write-Warning "Outil Office : téléchargement impossible ($_), version en cache utilisée." }
    else { Write-Warning "Outil Office : téléchargement impossible ($_)." }
} }
# Taille d'un dossier en cours d'ecriture. La taille donnee par Get-ChildItem n'avance qu'a la fermeture de chaque fichier : lue dans le fichier ouvert
function Get-TailleReelle([string]$Dossier) {
    $s = 0.0
    # Un fichier efface pendant la lecture arrete Get-ChildItem, meme avec SilentlyContinue : une mesure ne doit jamais arreter le telechargement
    try {
        Get-ChildItem $Dossier -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $f = $_
            try { $flux = [IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite, Delete'); $s += $flux.Length; $flux.Close() } catch { $s += $f.Length }
        }
    } catch { }
    return $s
}
# Office se met a jour tout seul sur chaque PC une fois au bureau : inutile de retelecharger
# 3 Go a chaque cle. La version en cache est reutilisee, quel que soit son age.
$ageOffice = if ($dejaLa) { ((Get-Date) - ($dejaLa | Sort-Object LastWriteTime -Descending)[0].LastWriteTime).TotalDays } else { 9999 }
if ($dejaLa -and -not $refaire.office) {
    Add-Ancien 'Office' $ageOffice 120
    Write-Host ("Office en cache ({0}, {1:N0} jours) reutilise : pas de telechargement. Les PC le mettent a jour une fois au bureau." -f $dejaLa[0].Name, $ageOffice)
} elseif (Test-Path $odt) {
    # L'outil Office n'affiche rien : la barre suit la taille du dossier telecharge (environ 3,3 Go)
    Step 'Téléchargement d''Office' office 0 0.95
    Clear-Inutile 5GB @({ Get-Item (Join-Path $travail 'media'), (Join-Path $travail 'iso') -ErrorAction SilentlyContinue }, { Get-ChildItem $cache -File -Filter '*.esd' })
    # Une coupure chez Microsoft ou de la connexion (code 32 par exemple) : trois essais. Sans cela, la cle partait sans Office
    for ($essai = 1; ; $essai++) {
    $bloque = $false; $avant = 0.0; $dernier = Get-Date
    $dl = if ($officeAvance) { $officeAvance } else { Start-Office -Suite:($essai -eq 2) }
    $p = $dl.P; $chrono = $dl.Chrono; $officeAvance = $null
    try {
        while (-not $p.WaitForExit(2000)) {
            $fait = Get-TailleReelle $neufOffice
            if ($fait -gt $avant) { $avant = $fait; $dernier = Get-Date }
            elseif (((Get-Date) - $dernier).TotalMinutes -ge 15) {   # plus rien n'arrive : l'outil Office attendrait sans fin
                $bloque = $true; cmd /c "taskkill /PID $($p.Id) /T /F >nul 2>&1"; [void]$p.WaitForExit(10000); break
            }
            $vitesse = $fait / [math]::Max($chrono.Elapsed.TotalSeconds, 1.0)
            $frac = [math]::Min($fait / 3.3GB, 0.99)
            $detail = '{0:N2} Go sur environ 3,3 Go - {1:N1} Mo/s - reste environ {2}' -f ($fait / 1GB), ($vitesse / 1MB), (Format-Duree ([math]::Max(0.0, 3.3GB - $fait) / [math]::Max($vitesse, 1.0)))
            Write-Progress -Id 1 -ParentId 0 -Activity 'Téléchargement d''Office' -PercentComplete ([int](100 * $frac)) -Status $detail
            Set-Detail $detail (Get-Pct office (0.95 * $frac))
        }
    } catch { cmd /c "taskkill /PID $($p.Id) /T /F >nul 2>&1"; throw }
    Write-Progress -Id 1 -ParentId 0 -Activity 'Téléchargement d''Office' -Completed
    $recu = -not $bloque -and $p.ExitCode -eq 0 -and (Test-Path "$neufOffice\Office\Data")
    if ($recu -or $essai -ge 3 -or ($bloque -and $essai -ge 2) -or (Get-Libre) -lt 1GB) { break }
    Write-Host "Office : telechargement arrete ($(if ($bloque) { 'plus rien recu' } else { "code $($p.ExitCode)" })), essai $($essai + 1)"
    Start-Sleep 15
    }
    if ($recu) {
        Remove-Dossier "$cacheOffice\Office"
        Move-Item "$neufOffice\Office" "$cacheOffice\Office"
        $script:remplaces++
        Get-ChildItem "$cacheOffice\Office\Data" -Directory | ForEach-Object { $_.LastWriteTime = Get-Date }
    } else { Write-Warning "Téléchargement d'Office : $(if ($bloque) { 'plus rien reçu depuis 15 minutes' } elseif ((Get-Libre) -lt 1GB) { 'disque de ce PC plein' } else { "code $($p.ExitCode)" })$(if (Test-Path "$cacheOffice\Office\Data") { ', version déjà sur le PC utilisée' })." }
    Remove-Dossier $neufOffice
}
if (Test-Path $odt) {
    # Une seule version gardee : la plus recente
    $versions = @(Get-ChildItem "$cacheOffice\Office\Data" -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^\d+\.\d+' | Sort-Object { [version]$_.Name } -Descending)
    $versions | Select-Object -Skip 1 | ForEach-Object { Remove-Dossier $_.FullName }
    if ($versions) {
        $trop = @(Get-ChildItem "$cacheOffice\Office" -Recurse -File | Where-Object Length -ge 4GB)
        # Une cle qui demarre partout est en FAT32 : 4 Go au plus par fichier. Sans cela, la copie s'arretait apres avoir efface la cle
        if ($trop) { Write-Warning "Office n'est pas sur la clé : son fichier $($trop[0].Name) dépasse 4 Go, le maximum pour une clé qui démarre un PC." }
        elseif (-not $Preparer) {
            Step 'Ajout d''Office' office 0.95 1
            Copy-Item $odt (Join-Path $config 'MCIE\Office\setup.exe') -Force
            Copy-Lien "$cacheOffice\Office" (Join-Path $config 'MCIE\Office\Office')
        }
        Write-Host ("Office {0} : {1:N1} Go" -f $versions[0].Name, ((Get-ChildItem "$cacheOffice\Office" -Recurse -File | Measure-Object Length -Sum).Sum / 1GB))
    }
}
}   # ===== fin d'Office
if (-not $Preparer -and -not (Test-Path (Join-Path $config 'MCIE\Office\Office\Data'))) { Write-Warning 'Office absent de la clé : il ne pourra pas être installé sans Internet.' }

$ProgressPreference = 'Continue'
if (-not $Preparer) {   # ===== ISO, dossier ou cle
if (-not $MiseANiveau) { try { Set-Demarrage $base } catch { Write-Warning "Secure Boot : $_" } }
$commit = try { $ErrorActionPreference = 'Continue'; $h = (git -c 'safe.directory=*' -C $repo rev-parse --short HEAD 2>&1) -join ''; if ($h -match '^[0-9a-f]{7,40}$') { $h } else { 'inconnu' } } catch { 'inconnu' } finally { $ErrorActionPreference = 'Stop' }
"Cle creee le $(Get-Date -Format 'dd/MM/yyyy HH:mm') - Edition : $(if ($MiseANiveau) { 'MiseANiveau' } else { $Edition }) - Windows : $sourceTxt - config : commit $commit" |
    Set-Content (Join-Path $config 'MCIE\version.txt') -Encoding UTF8
function Copy-Config([string]$Cible) {
    robocopy $config $Cible /E /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Erreur de copie de la configuration MCIE (robocopy code $LASTEXITCODE)" }
}

# --- Cle deja faite par ce logiciel : remise a jour sans etre formatee. Au moindre doute, elle est refaite entierement comme une cle neuve.
# Sa lettre, si elle est en bon etat et utilise toute sa capacite. Sinon ''.
function Get-CleMcie([string]$NomVolume) {
    try {
        $d = Get-Disk -Number $usb.Number; $p = @(Get-Partition -DiskNumber $usb.Number)
        if ($d.PartitionStyle -ne 'MBR' -or $d.IsOffline -or $d.IsReadOnly -or $p.Count -ne 1 -or $p[0].IsActive -eq [bool]$MiseANiveau -or "$($p[0].DriveLetter)" -notmatch '^[A-Z]$') { return '' }
        $l = "$($p[0].DriveLetter)"; $v = Get-Volume -DriveLetter $l
        if ("$($v.FileSystem)" -ne 'FAT32' -or $v.FileSystemLabel -ne $NomVolume -or $v.Size -lt 0.95 * [math]::Min([double]$d.Size, 2TB - 16MB) -or -not (Test-Path "$l`:\MCIE\version.txt")) { return '' }
        $c = Start-Process "$env:SystemRoot\System32\chkdsk.exe" "$l`:" -WindowStyle Hidden -PassThru; $null = $c.Handle
        if (-not $c.WaitForExit(180000)) { $c.Kill(); return '' }
        if ($c.ExitCode -ne 0) { Write-Host "Cle : systeme de fichiers abime (chkdsk $($c.ExitCode)), elle sera formatee"; return '' }
        return $l
    } catch { Write-Host "Cle non reconnue, elle sera formatee : $_"; return '' }
}
# Compare la cle avec ce qu'elle doit contenir. Chaque fichier est relu sur la cle, octet par octet : ni son nom ni sa date ne suffisent.
# Rend ce qu'il faut effacer et ecrire. $null : trop de differences, la refaire entierement est plus rapide.
function Compare-Cle([string]$Lettre) {
    [void][McieFat32]::Relacher($Lettre)
    $limite = (Get-Date).AddSeconds(15)
    while (-not (Test-Path "$Lettre`:\MCIE\version.txt") -and (Get-Date) -lt $limite) { Start-Sleep -Milliseconds 500 }   # Windows remonte la cle
    $prevu = @{}
    foreach ($d in $base, $config) {
        $racine = (Resolve-Path $d).Path.TrimEnd('\'); $sous = if ($d -eq $base) { $sousDossier } else { '' }
        foreach ($f in Get-ChildItem $racine -Recurse -File -Force) { $rel = $f.FullName.Substring($racine.Length); if ($rel -ne '\pret.txt') { $prevu["$sous$rel"] = $f } }
    }
    $plan = @{ Effacer = [Collections.Generic.List[string]]::new(); Ecrire = [Collections.Generic.List[object]]::new(); Relus = @{}; Octets = 0.0 }
    $ajoute = { param($rel) $plan.Ecrire.Add(@{ De = $prevu[$rel]; Vers = "$Lettre`:$rel" }); $plan.Octets += $prevu[$rel].Length }
    $aLire = [Collections.Generic.List[string]]::new(); $vus = @{}
    foreach ($f in @(Get-ChildItem "$Lettre`:\" -Force | Where-Object { $_.Name -notin 'Rapports', 'System Volume Information' } | ForEach-Object { if ($_.PSIsContainer) { Get-ChildItem $_.FullName -Recurse -File -Force } else { $_ } })) {
        $rel = $f.FullName.Substring(2); $vus[$rel] = $true
        if ($prevu[$rel] -and $prevu[$rel].Length -eq $f.Length) { $aLire.Add($rel); continue }
        $plan.Effacer.Add($f.FullName)
        if ($prevu[$rel]) { & $ajoute $rel }
    }
    foreach ($rel in $prevu.Keys) { if (-not $vus[$rel]) { & $ajoute $rel } }
    $total = [math]::Max(1.0, [double](($aLire | ForEach-Object { $prevu[$_].Length } | Measure-Object -Sum).Sum)); $lu = 0.0
    $chrono = [Diagnostics.Stopwatch]::StartNew(); $dernier = -1000
    foreach ($rel in $aLire) {
        if ($plan.Octets -gt 0.6 * $besoin) { Write-Host ('Cle tres differente ({0:N1} Go a ecrire) : elle est refaite entierement' -f ($plan.Octets / 1GB)); return $null }
        $c = New-Object McieComparaison $prevu[$rel].FullName, "$Lettre`:$rel"
        try {
            while ($c.Suite()) {
                if ($chrono.ElapsedMilliseconds - $dernier -lt 500) { continue }
                $dernier = $chrono.ElapsedMilliseconds
                $vitesse = [math]::Max(1.0, ($lu + $c.Lu) / $chrono.Elapsed.TotalSeconds); $frac = ($lu + $c.Lu) / $total
                $detail = '{0:N2} Go relus sur {1:N2} Go - {2:N0} Mo/s - reste {3}' -f (($lu + $c.Lu) / 1GB), ($total / 1GB), ($vitesse / 1MB), (Format-Duree (($total - $lu - $c.Lu) / $vitesse))
                Write-Progress -Id 1 -ParentId 0 -Activity 'Comparaison de la clé avec les fichiers du PC' -PercentComplete ([int](100 * [math]::Min(1.0, $frac))) -Status $detail
                Set-Detail $detail (Get-Pct cle (0.6 * $frac))
            }
            if ($c.Pareil) { $plan.Relus["$Lettre`:$rel"] = $true } else { $plan.Effacer.Add("$Lettre`:$rel"); & $ajoute $rel }
        } finally { $c.Dispose() }
        $lu += $prevu[$rel].Length
    }
    Write-Progress -Id 1 -ParentId 0 -Activity 'Comparaison de la clé avec les fichiers du PC' -Completed
    if ($plan.Octets -gt 0.6 * $besoin) { return $null }
    Write-Host ('{0:N2} Go relus sur la cle en {1} : {2} fichier(s) a effacer, {3} a ecrire ({4:N2} Go)' -f ($total / 1GB), (Format-Duree $chrono.Elapsed.TotalSeconds), $plan.Effacer.Count, $plan.Ecrire.Count, ($plan.Octets / 1GB))
    return $plan
}
# Retire de la cle ce que Compare-Cle a trouve en trop ou different, et les dossiers devenus vides
function Clear-Cle([string]$Lettre, $Plan) {
    foreach ($f in $Plan.Effacer) { [IO.File]::SetAttributes($f, 'Normal'); [IO.File]::Delete($f) }
    $dossiers = @(Get-ChildItem "$Lettre`:\" -Directory -Force | Where-Object { $_.Name -notin 'Rapports', 'System Volume Information' } | ForEach-Object { $_; Get-ChildItem $_.FullName -Recurse -Directory -Force })
    foreach ($d in $dossiers | Sort-Object { $_.FullName.Length } -Descending) { if (-not [IO.Directory]::GetFileSystemEntries($d.FullName).Length) { $d.Attributes = 'Directory'; [IO.Directory]::Delete($d.FullName) } }
}

# ------------------------------------------------------------------ 4. ISO (optionnel)
if ($Iso -or ($PasDeCle -and -not $Dossier)) {
    Step "Fabrication de l'ISO" cle 0
    $oscdimg = @((Join-Path $PSScriptRoot 'oscdimg.exe'),
        "${env:ProgramFiles(x86)}\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $oscdimg) { Write-Warning 'oscdimg.exe introuvable (Windows ADK) : ISO non créée.' }
    else {
        $staging = Join-Path $travail 'iso'
        Remove-Dossier $staging
        Copy-Dossier $base $staging 'Préparation de l''ISO' (Get-Pct cle 0) (Get-Pct cle 0.05)
        Remove-Item (Join-Path $staging 'pret.txt') -Force
        Copy-Config $staging
        $out = Join-Path $repo ('out\Win11-{0}-MCIE-{1:yyyy-MM}.iso' -f $Edition, (Get-Date))
        New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
        & $oscdimg -m -o -u2 -udfver102 -lWIN11_MCIE "-bootdata:2#p0,e,b$staging\boot\etfsboot.com#pEF,e,b$staging\efi\microsoft\boot\efisys.bin" $staging $out
        if ($LASTEXITCODE -eq 0) { Write-Host "ISO : $out" -ForegroundColor Green } else { Write-Warning "oscdimg a échoué (code $LASTEXITCODE)" }
        Remove-Item $staging -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ------------------------------------------------------------------ 5. Ecriture sur la cle ou dans un dossier
# Cle de mise a niveau : Windows va dans un sous-dossier, sans rien a la racine qui puisse demarrer un PC. Le seul programme visible est MISE-A-NIVEAU-WIN11.exe
$sousDossier = if ($MiseANiveau) { '\Windows11' } else { '' }
# Rien d'essentiel ne manque (fichiers du PC effaces depuis leur preparation par un antivirus ou un nettoyage), et rien d'une autre sorte de cle :
# verifie avant de toucher a la cle
if (-not $Preparer -and -not ($PasDeCle -and -not $Dossier)) {
    $voulus = @('setup.exe') + $(if ($MiseANiveau) { @() } else { 'bootmgr', 'boot\bcd', 'boot\boot.sdi', 'efi\boot\bootx64.efi', 'efi\microsoft\boot\bcd', 'sources\boot.wim' })
    $manquants = @($voulus | Where-Object { -not (Test-Path -LiteralPath (Join-Path $base $_)) })
    if (-not @(Get-ChildItem (Join-Path $base 'sources') -Filter 'install.*' -File -ErrorAction SilentlyContinue | Where-Object Extension -in '.wim', '.swm', '.esd')) { $manquants += 'sources\install.wim' }
    $voulus = if ($MiseANiveau) { 'MISE-A-NIVEAU-WIN11.exe', 'MCIE\config.ini', 'MCIE\mise-a-niveau.ini', 'MCIE\Scripts\MiseANiveau.ps1', 'MCIE\Scripts\PostInstall.ps1' } else { 'autounattend.xml', 'MCIE\config.ini', 'MCIE\WinPE\Ask.cmd', 'MCIE\Scripts\PostInstall.ps1', 'MCIE\Scripts\Specialize.ps1' }
    $manquants += @($voulus | Where-Object { -not (Test-Path -LiteralPath (Join-Path $config $_)) })
    $autres = if ($MiseANiveau) { 'autounattend.xml', 'MCIE\WinPE', 'MCIE\Scripts\Specialize.ps1' } else { 'MISE-A-NIVEAU-WIN11.exe', 'MCIE\mise-a-niveau.ini', 'MCIE\Scripts\MiseANiveau.ps1' }
    $autres = @($autres | Where-Object { Test-Path -LiteralPath (Join-Path $config $_) })
    if ($manquants -or $autres) { throw "Fichiers de la clé incomplets ($(@($manquants) + @($autres | ForEach-Object { "$_ en trop" }) -join ', ')). La clé n'a pas été effacée : « Fichiers du PC », cochez tout, Rafraîchir, puis recommencez." }
}
if ($Dossier) {
    Step "Copie dans le dossier $Dossier" cle 0
    Remove-Dossier $Dossier
    Copy-Dossier $base "$Dossier$sousDossier" "Copie dans le dossier $Dossier" (Get-Pct cle 0) (Get-Pct cle 0.98)
    Remove-Item "$Dossier$sousDossier\pret.txt" -Force
    Copy-Config $Dossier
    Write-Host "`nDossier pret : copier TOUT son contenu a la racine d'une cle USB formatee en FAT32." -ForegroundColor Green
}
elseif ($usb) {
    # Tout doit tenir sur la cle : verifie AVANT de l'effacer. Les pilotes graphiques sont retires si elle est trop petite.
    # Rapports des PC deja installes : mis de cote dans le cache. Ils y restent si la creation echoue, et la prochaine creation de cette cle les remet.
    $attente = Join-Path $cache ('rapports\cle-' + ("$($usb.SerialNumber)-$($usb.Size)" -replace '[^\w\-]', ''))
    # Partition sans lettre (montage automatique coupe sur ce PC, lettre deja prise) : une lettre lui est donnee, sinon son dossier Rapports serait efface sans etre vu
    foreach ($p in @(Get-Partition -DiskNumber $usb.Number -ErrorAction SilentlyContinue | Where-Object { "$($_.DriveLetter)" -notmatch '^[A-Z]$' -and $_.Size -gt 100MB })) {
        try { Add-PartitionAccessPath -DiskNumber $usb.Number -PartitionNumber $p.PartitionNumber -AssignDriveLetter -ErrorAction Stop; Start-Sleep 2 } catch { }
    }
    foreach ($l in @(Get-Partition -DiskNumber $usb.Number -ErrorAction SilentlyContinue | Where-Object { "$($_.DriveLetter)" -match '^[A-Z]$' } | ForEach-Object { "$($_.DriveLetter)" })) {
        if (-not (Test-Path -LiteralPath "$l`:\Rapports")) { continue }
        try { Write-Host "Rapports de la cle mis de cote : $(Copy-Rapports "$l`:\Rapports" $attente)" }
        catch { throw "Les rapports de la clé n'ont pas pu être mis de côté ($_). La clé n'a pas été effacée : copiez son dossier Rapports ailleurs, supprimez-le de la clé, puis recommencez." }
    }
    $place = $usb.Size - 300MB
    $mesurer = { [double]((@($base, $config) + @($attente | Where-Object { Test-Path -LiteralPath $_ }) | ForEach-Object { Get-ChildItem $_ -Recurse -File -Force } | Measure-Object Length -Sum).Sum) }
    $besoin = & $mesurer
    # Les plus gros d'abord, et seulement ce qu'il faut
    $index = Join-Path $config 'Pilotes\index.txt'
    $gros = @(Get-ChildItem (Join-Path $config 'Pilotes\Video') -ErrorAction SilentlyContinue |
        Sort-Object { if ($_.PSIsContainer) { (Get-ChildItem $_.FullName -Recurse -File | Measure-Object Length -Sum).Sum } else { $_.Length } } -Descending)
    foreach ($g in $gros) {
        if ($besoin -le $place) { break }
        Write-Warning ("Clé trop petite ({0:N1} Go nécessaires) : pilote graphique « {1} » retiré, Windows Update l'installera. Clé de 32 Go conseillée." -f ($besoin / 1GB), $g.Name)
        Remove-Dossier $g.FullName
        @(Get-Content $index | Where-Object { $_.Split(';')[1] -ne "Video\$($g.Name)" }) | Set-Content $index -Encoding ASCII
        $besoin = & $mesurer
    }
    $trop = @(Get-ChildItem $base, $config -Recurse -File -Force | Where-Object Length -ge 4GB)
    if ($trop) { throw "Le fichier $($trop[0].Name) dépasse 4 Go, le maximum pour une clé qui démarre un PC. La clé n'a pas été effacée." }
    if ($besoin -gt $place) { throw ("cle trop petite : {0:N1} Go necessaires, {1:N1} Go disponibles. Elle n'a pas ete effacee." -f ($besoin / 1GB), ($place / 1GB)) }
    if (-not ('McieFat32' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'Fat32.cs') }
    $nomVolume = if ($MiseANiveau) { 'MCIE_W10W11' } else { 'WIN11_MCIE' }   # 11 lettres au plus en FAT32
    $letter = if ($FormaterCle) { '' } else { Get-CleMcie $nomVolume }; $plan = $null
    if ($letter) {
        Step 'Comparaison de la clé avec les fichiers du PC' cle 0 0.6
        try {
            $plan = Compare-Cle $letter
            if ($plan) { $cleEffacee = $true; Set-Suivi; Clear-Cle $letter $plan }
        } catch { if ("$_" -eq 'ANNULE') { throw }; Write-Host "Cle a refaire entierement : $_"; $plan = $null }
    }
    if (-not $plan) {   # ===== cle neuve, d'une autre sorte ou abimee : formatee
    Step 'Formatage de la clé' cle 0 0.03
    # Cle hors ligne ou protegee par Windows (pas par un interrupteur) : remise en etat avant d'etre effacee
    if ($usb.IsOffline) { Set-Disk -Number $usb.Number -IsOffline $false }
    if ($usb.IsReadOnly) {
        Set-Disk -Number $usb.Number -IsReadOnly $false -ErrorAction SilentlyContinue
        if ((Get-Disk -Number $usb.Number).IsReadOnly) { throw 'La clé est protégée en écriture. Vérifiez son petit interrupteur, ou prenez une autre clé. Elle n''a pas été effacée.' }
    }
    $cleEffacee = $true; Set-Suivi
    if ($usb.PartitionStyle -ne 'RAW') { Clear-Disk -Number $usb.Number -RemoveData -RemoveOEM -Confirm:$false }
    # Clear-Disk laisse parfois la cle deja initialisee (MBR ou GPT) : Initialize-Disk echoue alors
    Start-Sleep 2
    $style = (Get-Disk -Number $usb.Number).PartitionStyle
    if ($style -eq 'RAW') { Initialize-Disk -Number $usb.Number -PartitionStyle MBR }
    elseif ($style -ne 'MBR') { Set-Disk -Number $usb.Number -PartitionStyle MBR }
    $part = $null
    $size = [math]::Min((Get-Disk -Number $usb.Number).LargestFreeExtent, 2TB - 16MB)
    # Lettre de la cle. Windows n'en donne pas quand le montage automatique est coupe sur ce PC : elle est alors demandee
    function Get-LettreCle([int]$Numero) {
        for ($i = 0; $i -lt 8; $i++) {
            $l = "$((Get-Partition -DiskNumber $usb.Number -PartitionNumber $Numero).DriveLetter)"
            if ($l -match '^[A-Z]$') { return $l }
            if ($i -eq 3) { try { Add-PartitionAccessPath -DiskNumber $usb.Number -PartitionNumber $Numero -AssignDriveLetter } catch { Write-Host "Lettre de la cle : $_" } }
            Start-Sleep 1
        }
        throw 'Windows ne donne pas de lettre à la clé. Débranchez-la, rebranchez-la sur un autre port USB, puis recommencez.'
    }
    # Toute la capacite de la cle. Au-dela de 32 Go, Windows refuse de formater en FAT32 (mais lit tres bien le resultat) : fait par Fat32.cs
    if ($size -gt 32GB -and $usb.LogicalSectorSize -eq 512) {
        try {
            $part = New-Partition -DiskNumber $usb.Number -Size $size -IsActive:(-not $MiseANiveau) -AssignDriveLetter -MbrType FAT32
            Start-Sleep 3
            [void](Get-LettreCle $part.PartitionNumber)
            $part = Get-Partition -DiskNumber $usb.Number -PartitionNumber $part.PartitionNumber
            [McieFat32]::Formater($part.DriveLetter, [int64]$part.Size, [int64]$part.Offset, $nomVolume)
            $v = $null
            for ($i = 0; $i -lt 20 -and "$($v.FileSystem)" -ne 'FAT32'; $i++) { Start-Sleep -Milliseconds 700; Update-HostStorageCache; $v = Get-Volume -DriveLetter $part.DriveLetter -ErrorAction SilentlyContinue }
            if ("$($v.FileSystem)" -ne 'FAT32' -or $v.Size -lt 0.95 * $size) { throw "Windows ne reconnait pas la cle formatee ($($v.FileSystem), $($v.Size) octets)" }
            Write-Host ('Cle formatee en FAT32 sur toute sa capacite : {0:N0} Go' -f ($v.Size / 1GB))
        } catch {
            Write-Warning "La clé n'a pas pu être formatée sur toute sa capacité ($_) : elle est limitée à 32 Go, sans conséquence pour l'installation."
            if ($part) { Remove-Partition -DiskNumber $usb.Number -PartitionNumber $part.PartitionNumber -Confirm:$false; $part = $null; Start-Sleep 2 }
            if ($besoin -gt 32GB - 300MB) { throw 'Le contenu de la clé dépasse 32 Go.' }
        }
    }
    if (-not $part) {
        $part = New-Partition -DiskNumber $usb.Number -Size ([math]::Min($size, 32GB)) -IsActive:(-not $MiseANiveau) -AssignDriveLetter
        Start-Sleep 3
        Format-Volume -Partition $part -FileSystem FAT32 -NewFileSystemLabel $nomVolume -Confirm:$false | Out-Null
    }
    $letter = Get-LettreCle $part.PartitionNumber
    }   # ===== fin du formatage
    # Secteur de demarrage pour les anciens PC (BIOS / Legacy / CSM) ; les PC UEFI demarrent sur efi\boot
    $bootsect = Join-Path $base 'boot\bootsect.exe'
    if ($MiseANiveau) { Write-Host 'Cle de mise a niveau : pas de demarrage' }
    elseif (Test-Path $bootsect) { & $bootsect /nt60 "$letter`:" /force /mbr | Out-Null }
    else { Write-Warning 'bootsect.exe introuvable : la clé ne démarrera qu''en UEFI.' }

    if ($plan) {
        Step "Copie des fichiers changés sur la clé ($letter`:)" cle 0.6 0.98
        if ($plan.Ecrire.Count) { Copy-Fichiers $plan.Ecrire.ToArray() "Copie des fichiers changés sur la clé ($letter`:)" (Get-Pct cle 0.6) (Get-Pct cle 0.98) -Direct }
    } else {
    # Les deux copies sont comptees au poids : la barre avance au rythme reel de la cle
    $part = [double]((Get-ChildItem $base -Recurse -File -Force | Measure-Object Length -Sum).Sum) / [math]::Max($besoin, 1.0)
    $milieu = 0.03 + 0.95 * $part
    Step "Copie de Windows sur la clé ($letter`:)" cle 0.03 $milieu
    Copy-Dossier $base "$letter`:$sousDossier\" "Copie de Windows sur la clé ($letter`:)" (Get-Pct cle 0.03) (Get-Pct cle $milieu) -Direct
    Remove-Item "$letter`:$sousDossier\pret.txt" -Force
    $quoi = if ($MiseANiveau) { 'logiciels' } else { 'logiciels et pilotes' }
    Step "Copie des $quoi sur la clé ($letter`:)" cle $milieu 0.98
    Copy-Dossier $config "$letter`:\" "Copie des $quoi sur la clé ($letter`:)" (Get-Pct cle $milieu) (Get-Pct cle 0.98) -Direct
    }
    if (Test-Path -LiteralPath $attente) {
        try { Write-Host "Rapports remis sur la cle : $(Copy-Rapports $attente "$letter`:\Rapports")"; Remove-Dossier $attente }
        catch { Write-Warning "Les rapports n'ont pas pu être remis sur la clé ($_). Ils sont gardés sur ce PC : $attente" }
    }
    # Tout est bien ecrit : nombre de fichiers et taille compares avec l'original. Les fichiers de demarrage et les petits fichiers sont en plus relus sur la
    # cle et compares octet par octet : un seul abime donne un ecran bleu "winload.efi 0xc0000098" sur le PC (le reste est controle par Windows a l'installation).
    # Cle remise a jour sans formatage : tout ce qui n'a pas deja ete relu l'est maintenant.
    Step 'Vérification de la clé' cle 0.98 1
    $aRelire = [Collections.Generic.List[object]]::new()
    foreach ($d in $base, $config) {
        $racine = (Resolve-Path $d).Path.TrimEnd('\'); $sous = if ($d -eq $base) { $sousDossier } else { '' }
        foreach ($f in Get-ChildItem $racine -Recurse -File -Force) {
            $rel = $f.FullName.Substring($racine.Length)
            if ($rel -eq '\pret.txt') { continue }
            $sur = New-Object IO.FileInfo "$letter`:$sous$rel"
            if (-not $sur.Exists) { throw "Fichier absent de la clé juste après sa copie : $rel. Un antivirus l'a peut-être retiré (voir sa quarantaine), sinon la clé est défectueuse." }
            if ($sur.Length -ne $f.Length) { throw "Fichier mal copié sur la clé : $rel. La clé est peut-être défectueuse." }
            if ($plan -and $plan.Relus[$sur.FullName]) { continue }
            if ($plan -or $f.Length -lt 1MB -or $(if ($d -eq $base) { $rel -notmatch '^\\sources\\install' } else { $rel -match '^\\(autounattend\.xml|MCIE\\(WinPE|Scripts)\\.+|[^\\]+\.exe)$' })) { $aRelire.Add(@{ De = $f.FullName; Vers = $sur.FullName; Nom = $rel }) }
        }
    }
    for ($essai = 1; $aRelire.Count; $essai++) {
        if (-not [McieFat32]::Relacher($letter)) { Write-Host 'Cle utilisee par un autre programme : relecture possible depuis la memoire' }
        $limite = (Get-Date).AddSeconds(15)
        while (-not (Test-Path -LiteralPath $aRelire[0].Vers) -and (Get-Date) -lt $limite) { Start-Sleep -Milliseconds 500 }   # Windows remonte la cle
        $abimes = @(foreach ($x in $aRelire) { if (-not [McieFat32]::Identiques($x.De, $x.Vers)) { $x } })
        if (-not $abimes) { Write-Host "$($aRelire.Count) fichier(s) relu(s) sur la cle : identiques$(if ($essai -gt 1) { ' apres une seconde copie' })"; break }
        Write-Host "Relecture $essai : $($abimes.Count) fichier(s) abime(s) : $(@($abimes | Select-Object -First 10 | ForEach-Object { $_.Nom }) -join ', ')"
        if ($essai -ge 2) { throw "La clé USB abîme les fichiers ($($abimes[0].Nom)). Prenez une autre clé, ou un autre port USB de ce PC, puis recommencez." }
        foreach ($x in $abimes) { [IO.File]::Copy($x.De, $x.Vers, $true) }
        $aRelire = @($abimes)
    }
    Write-Host "`nCle $(if ($MiseANiveau) { 'de mise a niveau' } else { $nomEdition }) prete ($letter`:). Version : $sourceTxt" -ForegroundColor Green
}
}   # ===== fin de l'ecriture
if ($anciens -and -not $Preparer) { Write-Warning "La clé est bonne, mais ces fichiers du PC sont anciens : $($anciens -join ', '). Quand vous avez le temps : « Fichiers du PC », cochez-les, puis Rafraîchir." }
try { Remove-Dossier $config } catch { Write-Warning "$_" }
try { Clear-Perimes } catch { Write-Host "Menage : $_" }
Write-Progress -Id 0 -Activity $titre -Completed
$Host.UI.RawUI.WindowTitle = 'MCIE - termine'
Write-Host ("Termine en {0}." -f (Format-Duree ((Get-Date) - $debut).TotalSeconds)) -ForegroundColor Green
$etatSuivi.PCT = 100.0; $etatSuivi.CIBLE = 100.0; $etatSuivi.ETAPE = 'Terminé'; $etatSuivi.DETAIL = if ($Preparer -and -not $script:remplaces -and -not $script:nbAvertis) { 'Tout était déjà à jour, rien n''a été remplacé' } else { 'En ' + (Format-Duree ((Get-Date) - $debut).TotalSeconds) }
Set-Suivi -Etat fini
try { Stop-Transcript | Out-Null } catch { }
