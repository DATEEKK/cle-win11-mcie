# Premiere ouverture de session : apparence, sauvegarde, applications et Office depuis la cle (hors ligne),
# puis reseau rallume, TOUTES les mises a jour Windows et pilotes installees (avec redemarrages si besoin),
# point de restauration, nettoyage, et rapport de verification a la toute fin.
# -Reprise : relance apres un redemarrage des mises a jour (tache planifiee MCIE-Suite-Installation).
# Sert aussi apres la mise a niveau d'un PC client ($surPlace, lance par MiseANiveau.ps1) : le reseau, les comptes, les logiciels
# deja presents et le bureau du client ne sont alors pas touches.
param([switch]$Reprise)
. "$PSScriptRoot\Common.ps1"
$Host.UI.RawUI.WindowTitle = 'MCIE - Finalisation de l''installation (ne pas fermer)'
# Une seule instance (la tache planifiee et une relance de Windows pourraient se croiser)
$verrou = New-Object Threading.Mutex($false, 'Global\MCIE-PostInstall')
if (-not $verrou.WaitOne(0)) { exit }
Start-Transcript -Path (Join-Path $McieLogs 'postinstall.log') -Append | Out-Null
try { [void][McieSpi]::SetThreadExecutionState([uint32]2147483649) } catch { }   # pas de mise en veille tant que ce script tourne

$a   = Get-McieAnswers
$cfg = Get-McieConfig
$pc  = "$($a.NOMPC)".ToUpper()
$surPlace = $a.MODE -eq 'MISEANIVEAU'
# Etat entre deux redemarrages : numero du tour de mises a jour et pourcentage atteint
$fichierEtat = Join-Path $McieLogs 'etat-maj.txt'
if (Test-Path $fichierEtat) { $Reprise = $true }
$etat = Read-McieIni $fichierEtat
$tour = if ($etat.TOUR) { [int]$etat.TOUR } else { 0 }
$results = [System.Collections.Generic.List[object]]::new()   # journal des actions pour le rapport
$actionsCsv = Join-Path $McieLogs 'actions.csv'
if ($Reprise -and (Test-Path $actionsCsv)) {
    Import-Csv $actionsCsv | ForEach-Object { $results.Add([pscustomobject]@{ Etape = $_.Etape; Ok = ($_.Ok -eq 'True'); Detail = $_.Detail }) }
}
# Ecran de progression plein ecran (Progression.ps1) : tout se termine avant que l'utilisateur ait la main.
# Bareme : compte/apparence 0-2, protection 2-4, applications 4-12, Office ou LibreOffice 12-40, bureau 40-42,
# reseau 42-45, mises a jour Windows et pilotes 45-88, Bitdefender 88-92, GLPI 92-93, point de restauration 93-96, verification 96-100.
$fichierProgression = Join-Path $McieLogs 'progression.txt'
$script:pctMax = 0   # la barre ne recule jamais
function Set-McieProgression([int]$Pct, [int]$Cible, [string]$Texte, [string]$Mode = '') {
    $Pct = [Math]::Max($Pct, $script:pctMax); $script:pctMax = $Pct
    $Texte = $Texte -replace '\|', '/'
    try { [IO.File]::WriteAllText($fichierProgression, "$Pct|$([Math]::Max($Pct, $Cible))|$Texte|$Mode", [Text.Encoding]::UTF8) } catch { }
}
# Logiciels coches au debut de l'installation. Bitdefender est traite a part, apres les mises a jour.
$wanted = @(($a.APPS -split '\s+') | Where-Object { $_ })
$apps = @(Get-McieApps | Where-Object { $wanted -contains $_.Num })
$avecBitdefender = [bool]($cfg.LIEN_BITDEFENDER -and ($apps | Where-Object Type -eq 'bitdefender'))
$apps = @($apps | Where-Object Type -ne 'bitdefender')
$tagGlpi = Get-McieTagGlpi $a
# Liste des etapes affichee a droite de l'ecran : "pourcentage de debut|nom|reporte". Seulement ce qui est prevu sur ce PC.
function Set-McieEtapes([switch]$HorsLigne) {
    $non = [int][bool]$HorsLigne
    $bureautique = switch ("$($a.OFFICE)") { '365' { 'Office 365' } '2021' { 'Office 2021' } 'LIBRE' { 'LibreOffice' } }
    $liste = @('0|Réglages de Windows|0', '4|Applications|0')
    if ($bureautique) { $liste += "12|$bureautique|0" }
    $liste += '40|Bureau et Internet|0', "45|Mises à jour Windows|$non"
    if ($avecBitdefender) { $liste += "88|Bitdefender|$non" }
    if ($tagGlpi -and $a.CLIENT -eq 'CONTRAT') { $liste += '92|GLPI|0' }
    if ($a.TRANSFERT -eq 'OUI') { $liste += '93|Transfert de données|0' }
    $liste += '93|Vérification finale|0'
    try { [IO.File]::WriteAllLines((Join-Path $McieLogs 'etapes.txt'), [string[]]$liste, [Text.Encoding]::UTF8) } catch { }
}
Set-McieEtapes
# Session ouverte toute seule au prochain demarrage, jusqu'au nettoyage final. Mise a niveau : jamais, le compte du client peut avoir un mot de passe.
function Set-McieSessionAuto {
    $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
    Set-McieReg $wl 'AutoAdminLogon' '1' String
    Set-McieReg $wl 'DefaultUserName' $a.UTILISATEUR String
    Set-McieReg $wl 'DefaultDomainName' $pc String
    Set-McieReg $wl 'DefaultPassword' '' String   # le compte n'a pas de mot de passe
    Remove-ItemProperty -Path $wl -Name 'AutoLogonCount' -ErrorAction SilentlyContinue
}
# Installation neuve : Windows ne lance ce script qu'une seule fois. PC coupe ou redemarre pendant les applications ou Office : il est relance
# tout seul a l'ouverture de session suivante (5 fois au plus), et ce qui est deja installe est saute. Mise a niveau : fait par MiseANiveau.ps1.
$depart = 1
if (-not $Reprise -and -not $surPlace) {
    $fichierDepart = Join-Path $McieLogs 'premiere-session.txt'
    $depart = 1 + @(Get-Content -LiteralPath $fichierDepart -ErrorAction SilentlyContinue).Count
    Add-Content -LiteralPath $fichierDepart -Value (Get-Date -Format 'dd/MM/yyyy HH:mm:ss') -Encoding ASCII
    if ($depart -gt 1) { Write-McieLog "Installation interrompue (PC coupe ou redemarre) : reprise, essai $depart" ERREUR }
    try {
        if ($depart -le 5) { Register-McieSuite $PSCommandPath '' $a.UTILISATEUR; Set-McieSessionAuto }
        else { Unregister-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Confirm:$false -ErrorAction SilentlyContinue }
    } catch { Write-McieLog "Reprise automatique indisponible : $_" ERREUR }
}
Start-McieEtape $(if ($Reprise) { 'Reprise après redémarrage' } else { 'Réglages de Windows' })
if ($Reprise) { Set-McieProgression ([int]$etat.PCT) ([int]$etat.PCT + 1) 'Reprise après le redémarrage' }
else { Set-McieProgression 0 2 'Réglages du compte et de l''apparence' }
$ecranProgression = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\Progression.ps1`" -ParentPid $PID"

# Reseau rallume des l'arrivee sur le bureau (coupe par Specialize.ps1 pendant l'installation) : meme si
# la suite echoue, le PC ne reste pas sans reseau. Les mises a jour sont lancees a la fin.
# A part, 2 minutes au plus : le pilote d'une carte qui ne redemarre pas peut faire attendre Enable-NetAdapter sans fin. Pas fini : refait a l'etape Reseau.
function Enable-McieReseau {
    if ($surPlace) { return }   # reseau du client : jamais touche
    $r = Start-McieAPart -Secondes 120 -Valeurs @{ Fichier = (Join-Path $McieRoot 'hors-ligne.txt') } -Code {
        Set-NetFirewallProfile -All -DefaultOutboundAction NotConfigured -ErrorAction SilentlyContinue
        $noms = @(if (Test-Path $Fichier) { Get-Content $Fichier | Where-Object { $_ -and -not $_.StartsWith('#') } })
        # Pas de -Physical : une carte desactivee n'y apparait plus
        Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Disabled' -and ($_.HardwareInterface -or $noms -contains $_.Name) } |
            ForEach-Object { Enable-NetAdapter -Name $_.Name -Confirm:$false -ErrorAction SilentlyContinue }
        foreach ($n in $noms) { Enable-NetAdapter -Name $n -Confirm:$false -ErrorAction SilentlyContinue }
        Remove-Item $Fichier -Force -ErrorAction SilentlyContinue
    }
    if (-not $r.Fini) { Write-McieLog 'Reseau : une carte n''a pas redemarre en 2 min (pilote), l''installation continue' ERREUR }
}
Enable-McieReseau
function Get-EthernetBranche { @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and $_.MediaType -eq '802.3' }) }
# Cles Famille : Wi-Fi de l'atelier, seulement si aucun cable n'est branche. Des maintenant, pour que les mises a jour se telechargent
# pendant l'installation des applications. Les cartes mettent quelques secondes a revenir : le cable a 10 s pour etre reconnu.
# L'essai est refait a l'etape Reseau.
$wifi = $false
if ($cfg.EDITION -eq 'Famille' -and $cfg.WIFI_SSID) {
    for ($i = 0; $i -lt 5 -and -not (Get-EthernetBranche); $i++) { Start-Sleep 2 }
    for ($i = 0; $i -lt 3 -and -not $wifi -and -not (Get-EthernetBranche); $i++) { $wifi = Add-McieWifi $cfg; if (-not $wifi) { Start-Sleep 2 } }
    if ($wifi) { Connect-McieWifi $cfg }
}

function Add-Action($Etape, $Ok, $Detail) {
    $results.Add([pscustomobject]@{ Etape = $Etape; Ok = $Ok; Detail = $Detail })
    Write-McieLog "$Etape : $Detail" ($(if ($Ok) { 'OK' } else { 'ERREUR' }))
}

if ($depart -gt 1) { Add-Action 'Reprise automatique' $true "PC coupe ou redemarre pendant l'installation, reprise $($depart - 1) fois" }
# Un logiciel pendant lequel le PC s'est arrete deux fois est laisse de cote : le reste de l'installation va au bout, et le rapport le dit.
$fichierEnCours = Join-Path $McieLogs 'installations.txt'
function Set-McieEnCours([string]$Nom, [switch]$Fini) {
    $n = Read-McieIni $fichierEnCours
    $n[$Nom] = $(if ($Fini) { 0 } else { [int]$n[$Nom] + 1 })
    @($n.Keys | ForEach-Object { "$_=$($n[$_])" }) | Set-Content -LiteralPath $fichierEnCours -Encoding UTF8
}
function Test-McieALaMain([string]$Nom) {
    if ([int](Read-McieIni $fichierEnCours)[$Nom] -lt 2) { return $false }
    Add-Action $Nom $false "Le PC s'est arrete deux fois pendant son installation : a installer a la main"
    return $true
}
# Protection du systeme sur C: (points de restauration), avec la taille de config.ini. A part, 3 minutes au plus : les cliches instantanes (VSS)
# peuvent attendre sans fin (service occupe, disque lent, pilote de stockage). Pas finie : refaite juste avant le point de restauration.
function Set-McieProtection([switch]$Dernier) {
    Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 0   # pas de limite d'un point par 24 h
    $r = Start-McieAPart -Secondes 180 -Valeurs @{ Max = $cfg.PROTECTION_MAX; SurPlace = [int]$surPlace } -Code {
        Enable-ComputerRestore -Drive 'C:\' -ErrorAction Stop
        # Mise a niveau : une reserve deja reglee reste (la reduire effacerait des points de restauration ou des sauvegardes)
        if ($Max -and ($SurPlace -eq '0' -or -not (Get-CimInstance Win32_ShadowStorage -OperationTimeoutSec 60 -ErrorAction SilentlyContinue))) {
            $t = @(vssadmin.exe Resize ShadowStorage /For=C: /On=C: "/MaxSize=$Max" 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
            if ($LASTEXITCODE) { "TAILLE|code $LASTEXITCODE : $($t[-1])" }
        }
        'FAIT'
    }
    $taille = if ($r.Sortie -match '(?m)^TAILLE\|(.*)$') { " ; taille non reglee ($($Matches[1].Trim()))" } else { " (max $($cfg.PROTECTION_MAX))" }
    if ($r.Fini -and $r.Sortie -match '(?m)^FAIT') { Add-Action 'Protection du systeme' $true "Activee sur C:$taille" }
    elseif (-not $r.Fini) { Add-Action 'Protection du systeme' $false "Windows n'a pas repondu en 3 min (cliches instantanes occupes) : $(if ($Dernier) { 'a activer a la main (Creer un point de restauration)' } else { 'nouvel essai avant le point de restauration' })" }
    else { Add-Action 'Protection du systeme' $false "$($r.Sortie -replace '(?s)^.*ERREUR\|')" }
    return [bool]$r.Fini   # $false : Windows n'a pas repondu a temps
}

# ---------------------------------------------------------------- 0. Compte administrateur de secours (Pro)
# Verifie aussi apres chaque redemarrage. Groupe par SID, independant de la langue.
function Set-McieCompteSecours([string]$Nom, [string]$MotDePasse) {
    $mdp = ConvertTo-SecureString $MotDePasse -AsPlainText -Force
    if (Get-LocalUser -Name $Nom -ErrorAction SilentlyContinue) { Set-LocalUser -Name $Nom -Password $mdp -ErrorAction Stop }
    else { New-LocalUser -Name $Nom -Password $mdp -FullName $Nom -Description 'Compte de secours MCIE' -ErrorAction Stop | Out-Null }
    Set-LocalUser -Name $Nom -PasswordNeverExpires $true -ErrorAction Stop
    Enable-LocalUser -Name $Nom -ErrorAction Stop
    try { Add-LocalGroupMember -SID 'S-1-5-32-544' -Member $Nom -ErrorAction Stop }
    catch { if ($_.FullyQualifiedErrorId -notmatch 'MemberExists') { throw } }
}
if ($a.ADMIN_SECOURS -eq 'NON') {   # decoche au debut de l'installation
    if (-not $Reprise) { Add-Action "Compte administrateur $($cfg.COMPTE_ADMIN2)" $true 'Non cree : decoche au debut de l''installation' }
} elseif ($surPlace -and -not $Reprise -and $cfg.COMPTE_ADMIN2 -and (Get-LocalUser -Name $cfg.COMPTE_ADMIN2 -ErrorAction SilentlyContinue)) {
    Add-Action "Compte administrateur $($cfg.COMPTE_ADMIN2)" $true 'Deja present sur ce PC, laisse tel quel'
} elseif ($cfg.COMPTE_ADMIN2 -and $cfg.MDP_ADMIN2 -and (-not $Reprise -or -not (Get-LocalUser -Name $cfg.COMPTE_ADMIN2 -ErrorAction SilentlyContinue))) {
    try { Set-McieCompteSecours $cfg.COMPTE_ADMIN2 $cfg.MDP_ADMIN2; Add-Action "Compte administrateur $($cfg.COMPTE_ADMIN2)" $true 'Cree, membre des Administrateurs' }
    catch { Add-Action "Compte administrateur $($cfg.COMPTE_ADMIN2)" $false "$_" }
} elseif ($cfg.EDITION -ne 'Famille' -and -not $Reprise -and -not $cfg.MDP_ADMIN2) {
    Add-Action 'Compte administrateur MCIE07' $false 'Mot de passe absent de la cle : verifier le token GitHub dans CREER-CLE puis refaire la cle'
}

# Reponse a Precharger-Maj.ps1 : "oui", il installe les mises a jour en arriere-plan ; "non", ce script le fait plus tard
function Set-McieFeuVert([string]$Reponse) { [IO.File]::WriteAllText((Join-Path $McieLogs 'feu-vert.txt'), $Reponse) }
function Test-McieMajEnCours { "$(Get-Content (Join-Path $McieLogs 'precharge.txt') -Encoding UTF8 -ErrorAction SilentlyContinue)" -like '*;installation' }
function Install-McieMsi([string]$Fichier, [string]$Options) {
    for ($i = 0; $i -lt 10; $i++) {
        $p = Start-McieInstalleur msiexec.exe "/i `"$Fichier`" $Options" 30
        if ($p.ExitCode -ne 1618) { break }   # 1618 : une autre installation est en cours
        Start-Sleep 20
    }
    return $p
}
# Chrome installe par MCIE : premier lancement fait ici (moteur Google, AdBlock visible). Jamais dans le Chrome qu'un client avait deja.
# Fait pendant l'installation d'Office s'il y a deja Internet. -Dernier : a la fin, seulement si ce n'est pas encore bon.
function Set-McieChromePret([switch]$Dernier) {
    # Mise a niveau : seulement si Chrome vient d'etre installe par la cle (un PC deja installe par MCIE a aussi la regle AdBlock, dans le Chrome du client)
    if ($surPlace -and -not @($results | Where-Object { $_.Etape -eq 'Google Chrome' -and $_.Ok -and $_.Detail -like 'installeur*' })) { return }
    if (-not (Test-McieChromeRegle) -or -not (Test-McieInstalle 'Google Chrome') -or @($results | Where-Object { $_.Etape -eq 'Google Chrome' -and $_.Ok -and $_.Detail -notlike 'installeur*' -and $_.Detail -notlike 'deja*' })) { return }
    Set-McieProgression $script:pctMax $script:pctMax 'Réglage de Google Chrome' 'reglage'
    $r = Invoke-McieInterface 'Chrome' 180
    if ($r.Ok -or $Dernier) { Add-Action 'Google Chrome' $r.Ok $r.Detail } else { Write-McieLog "Google Chrome : $($r.Detail)" }
}

# Le menu Demarrer ne s'ouvre plus tout seul a l'arrivee sur le bureau (voir Specialize.ps1)
Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'StartShownOnUpgrade' 1

if (-not $Reprise) {   # ===== Premiere ouverture de session (pas apres un redemarrage des mises a jour)

# Telechargement des mises a jour en arriere-plan pendant les installations depuis la cle. Leur installation commence pendant celle d'Office ou de
# LibreOffice, si le PC peut faire les deux a la fois (4 processeurs, 8 Go de memoire, pas de disque dur).
Remove-Item (Join-Path $McieLogs 'feu-vert.txt'), (Join-Path $McieLogs 'precharge-fait.txt'), (Join-Path $McieLogs 'precharge.txt') -Force -ErrorAction SilentlyContinue
$precharge = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-MTA -NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\Precharger-Maj.ps1`" -Parent $PID"
# Lu a part, 1 minute au plus : avec certains pilotes RAID (Intel RST, AMD RAID), la lecture des disques par Windows peut attendre sans fin
$enMemeTemps = $false
$r = Start-McieAPart -Secondes 60 -Code {
    $m = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $disqueC = (Get-Partition -DriveLetter C -ErrorAction Stop).DiskNumber
    "PC|$($m.NumberOfLogicalProcessors)|$([long]$m.TotalPhysicalMemory)|$([int][bool](Get-PhysicalDisk | Where-Object { $_.DeviceId -eq "$disqueC" -and $_.MediaType -eq 'HDD' }))"
}
if ($r.Sortie -match '(?m)^PC\|(\d+)\|(\d+)\|([01])') { $enMemeTemps = [int]$Matches[1] -ge 4 -and [long]$Matches[2] -ge 7GB -and $Matches[3] -eq '0' }
else { Write-McieLog "Memoire et disque du PC non lus : $(if ($r.Fini) { $r.Sortie -replace '(?s)^.*ERREUR\|' } else { 'pas de reponse de Windows en 1 min' })" }
Write-McieLog "Mises a jour pendant l'installation d'Office : $(if ($enMemeTemps) { 'oui' } else { 'non' })"

if (-not $surPlace) {
# ---------------------------------------------------------------- 0 bis. Compte de l'utilisateur (cree sans mot de passe par unattend.xml)
try {
    $user = $a.UTILISATEUR
    Set-LocalUser -Name $user -PasswordNeverExpires $true -ErrorAction Stop
} catch { Add-Action 'Compte de l''utilisateur' $false "$_" }

# ---------------------------------------------------------------- 0. Nom du PC
$pc = $a.NOMPC.ToUpper()
if ($env:COMPUTERNAME -ne $pc) {
    Rename-Computer -NewName $pc -Force -ErrorAction SilentlyContinue
    Add-Action 'Nom NetBIOS' $true "Renomme en $pc (effectif apres redemarrage)"
}
}

# ---------------------------------------------------------------- 1. Apparence
Write-McieLog 'Apparence' ETAPE
$wallDir = 'C:\Windows\Web\Wallpaper\MCIE'
New-Item -ItemType Directory -Force -Path $wallDir | Out-Null
$logo = Join-Path $wallDir 'logo-mcie-07.jpg'
Copy-Item (Join-Path $McieRoot 'Assets\logo-mcie-07.jpg') $logo -Force
$imageVerrou = Join-Path $wallDir 'verrouillage-mcie.jpg'
Copy-Item (Join-Path $McieRoot 'Assets\verrouillage-mcie.jpg') $imageVerrou -Force

# Arriere-plan : LOGO MCIE 07, centre, fond noir.
# Applique aussi a la fin du script : a la premiere ouverture de session, Windows applique son theme
# en meme temps que ce script et remet le fond en "Remplir" (WallpaperStyle 10).
function Set-McieWallpaper {
    if ($a.FOND -eq 'CLIENT') { return }   # mise a niveau : fond personnalise du client garde
    Set-McieReg 'HKCU:\Control Panel\Desktop' 'WallpaperStyle' '0' String
    Set-McieReg 'HKCU:\Control Panel\Desktop' 'TileWallpaper' '0' String
    Set-McieReg 'HKCU:\Control Panel\Colors' 'Background' '0 0 0' String
    Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers' 'BackgroundType' 0
    try { [McieWallpaper]::Set($logo, 0, 0) }      # centre, fond noir
    catch { Write-McieLog "IDesktopWallpaper indisponible pour l'instant, registre utilise" }   # normal avant le demarrage du bureau
    [void][McieSpi]::SystemParametersInfo(0x0014, 0, $logo, 3)   # SPI_SETDESKWALLPAPER
    Set-McieReg 'HKCU:\Control Panel\Desktop' 'WallpaperStyle' '0' String
}
Set-McieWallpaper

# Couleurs : mode personnalise, Windows sombre + applications claires (Pro, Famille et mise a niveau)
$pers = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
Set-McieReg $pers 'SystemUsesLightTheme' 0
Set-McieReg $pers 'AppsUseLightTheme' 1

# Ecran de verrouillage : image MCIE (reflet en verre), sans Windows a la une. Mise a niveau : celui du client reste s'il est personnalise
$cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
if ($a.VERROU -ne 'CLIENT') {
$csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
Set-McieReg $csp 'LockScreenImagePath' $imageVerrou String
Set-McieReg $csp 'LockScreenImageUrl' $imageVerrou String
Set-McieReg $csp 'LockScreenImageStatus' 1
Set-McieReg $cdm 'RotatingLockScreenEnabled' 0
Set-McieReg $cdm 'RotatingLockScreenOverlayEnabled' 0
}
# Pas d'ecran "Finissons de configurer votre appareil" ni de bienvenue apres les mises a jour et redemarrages
Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0
Set-McieReg $cdm 'SubscribedContent-310093Enabled' 0
Add-Action 'Apparence' $true $(if ($a.FOND -eq 'CLIENT') { "Fond d'ecran du client garde, Windows sombre, applications claires" } else { 'Fond d''ecran centre, Windows sombre, applications claires, ecran de verrouillage' })

# Effets visuels : appliques maintenant, puis une seconde fois a la fin (mises a jour et redemarrages peuvent en defaire)
Set-McieEffets
Set-McieVeille
Add-Action 'Effets visuels' $true 'Parametres personnalises appliques'

# Assistance a distance : desactivee
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance' 'fAllowToGetHelp' 0
Add-Action 'Assistance a distance' $true 'Desactivee'

# Barre des taches : recherche en grand champ. Bureau : Ce PC, Documents, Telechargements et Corbeille seulement.
Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 2
$icones = @{
    '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = 0   # Ce PC
    '{d3162b92-9365-467a-956b-92703aca08af}' = 1   # Documents : remplace par un raccourci (plus bas)
    '{088e3905-0323-4b02-9826-5d99428e115f}' = 1   # Telechargements : remplace par un raccourci (plus bas)
    '{645FF040-5081-101B-9F08-00AA002F954E}' = 0   # Corbeille
    '{59031a47-3f72-44a7-89c5-5595fe6b30ee}' = 1   # Dossier utilisateur
    '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}' = 1   # Reseau
    '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}' = 1   # Panneau de configuration
    '{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}' = 1   # Galerie
    '{f874310e-b6b7-47dc-bc84-b9e6b38f5903}' = 1   # Accueil
    '{2cc5ca98-6485-489a-920e-b3e88a6ccce3}' = 1   # "En savoir plus sur cette image"
}
# Mise a niveau : les icones que le client affiche restent, seules Ce PC et Corbeille sont ajoutees, et pas s'il en a deja un raccourci (ni
# Documents et Telechargements, plus bas, s'il a deja un raccourci vers ces dossiers, sous n'importe quel nom) : pas d'icone en double
# Les icones de Windows deja affichees (Corbeille de Windows 10, sans reglage) ne comptent pas comme un raccourci : le reglage est pose, sinon le rapport la disait absente
$clesBureau = @(if ($surPlace) { try { Get-McieIconesBureau | Where-Object { -not $_.Systeme } | ForEach-Object Cle | Where-Object { $_ } } catch { Write-McieLog "Icones du bureau du client : $_" ERREUR } })
foreach ($k in $icones.Keys) { if ($surPlace -and ($icones[$k] -or $clesBureau -contains "::$k".ToLowerInvariant())) { continue }; Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel' $k $icones[$k] }
Add-Action 'Bureau et barre des taches' $true 'Recherche en grand, icones Ce PC / Documents / Telechargements'

# Barre des taches : seulement l'Explorateur, et Aide MCIE s'il est installe (epingles par defaut retirees, Taskview / Copilot / Chat masques)
$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
Set-McieReg $adv 'ShowTaskViewButton' 0
Set-McieReg $adv 'ShowCopilotButton' 0
Set-McieReg $adv 'TaskbarMn' 0
# (la cle Taskband n'est plus effacee : au redemarrage de l'explorateur, Windows remettait alors Edge et le Store)
# Raccourcis Telechargements et Documents sur le bureau (Ce PC est l'icone systeme ci-dessus)
try {
    $wsh = New-Object -ComObject WScript.Shell
    $bureau = [Environment]::GetFolderPath('Desktop')
    foreach ($r in @(@{ Nom = 'Téléchargements'; Cible = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path; Icone = 'imageres.dll,175' },
                     @{ Nom = 'Documents'; Cible = [Environment]::GetFolderPath('MyDocuments'); Icone = 'imageres.dll,107' })) {
        if ($surPlace -and ((Test-Path (Join-Path $bureau "$($r.Nom).lnk")) -or $clesBureau -contains (ConvertTo-McieCleBureau $r.Cible '' $true))) { continue }
        $l = $wsh.CreateShortcut((Join-Path $bureau "$($r.Nom).lnk"))
        $l.TargetPath = $r.Cible; $l.IconLocation = "%SystemRoot%\System32\$($r.Icone)"; $l.Save()
    }
    Add-Action 'Raccourcis du bureau' $true 'Ce PC, Documents, Telechargements, Corbeille ; barre des taches : programmes par defaut retires'
} catch { Add-Action 'Raccourcis du bureau' $false "$_" }

# ---------------------------------------------------------------- 2. Protection du systeme
Set-McieProgression 2 4 'Protection du système'
Write-McieLog 'Protection du systeme' ETAPE
[void](Set-McieProtection)

# ---------------------------------------------------------------- 3. Activation Windows
if ($cfg.CLE_WINDOWS) {
    $raison = Invoke-McieLicence 'WindowsCle' $cfg.CLE_WINDOWS
    Add-Action 'Activation Windows' (-not $raison) $(if ($raison) { $raison } else { 'Cle de config.ini installee (activation une fois le reseau rallume)' })
}
elseif (-not $surPlace) {
    # Licence du PC dans le BIOS (MSDM, PC de marque Intel ou AMD) : la cle generique de l'installation passe avant elle, et un PC neuf jamais
    # active ne s'active alors pas tout seul. Posee seulement si Windows n'est pas deja active et si c'est la meme edition
    # (une licence Famille n'active pas Windows Pro). Lu a part : le service de licences peut ne plus repondre.
    $bios = Start-McieAPart -Secondes 120 -Valeurs @{ Appli = $McieLicenceWindows } -Code {
        $s = Get-CimInstance SoftwareLicensingService -OperationTimeoutSec 100 -ErrorAction Stop
        "BIOS|$($s.OA3xOriginalProductKey)|$($s.OA3xOriginalProductKeyDescription)"
        "ACTIF|$(@(Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='$Appli' AND PartialProductKey IS NOT NULL AND LicenseStatus=1" -OperationTimeoutSec 100 -ErrorAction SilentlyContinue).Count)"
    }
    $editionId = Get-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'EditionID'
    if ($bios.Sortie -match '(?m)^BIOS\|([A-Z0-9]{5}(-[A-Z0-9]{5}){4})\|(.*?)\s*$') {
        $cleBios = $Matches[1]; $typeBios = $Matches[3]
        if ($bios.Sortie -match '(?m)^ACTIF\|[1-9]') { Write-McieLog "Licence du BIOS ($typeBios) : Windows deja active" }
        elseif ($editionId -and $typeBios -match "^\[[\d.]+\]\s*$([regex]::Escape($editionId))\s") {
            $raison = Invoke-McieLicence 'WindowsCle' $cleBios
            $cleBiosPosee = -not $raison
            Add-Action 'Activation Windows' (-not $raison) $(if ($raison) { "licence du PC (BIOS) : $raison" } else { 'Licence du PC (BIOS) installee (activation une fois le reseau rallume)' })
        } else { Write-McieLog "Licence du BIOS pour une autre edition ($typeBios, Windows $editionId) : pas utilisee" }
    }
}

# ---------------------------------------------------------------- 4. Applications (depuis la cle, sans Internet)
Write-McieLog 'Applications' ETAPE
# Bureau : apparence appliquee, puis messages de « Sécurité et maintenance ». Chrome est regle a la suite s'il y a deja Internet. Fait pendant l'installation
# d'Office, qui n'affiche rien ; sinon juste apres les logiciels.
$bureauFait = $false
function Set-McieBureau {
    $script:bureauFait = $true
    # Redemarrage de l'explorateur pour appliquer l'apparence, puis fond d'ecran remis (voir plus haut)
    # Raccourci Edge supprime du bureau (recree par Edge a sa premiere mise a jour)
    if (-not $surPlace) { Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk', (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue }
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep 10
    Set-McieWallpaper
    # Epingles appliquees (Explorateur, et Aide MCIE s'il est installe) : verrou de la barre des taches leve, l'utilisateur peut epingler ensuite.
    # Les nouveaux comptes gardent la disposition OEM (LayoutXMLPath).
    if (-not $surPlace) { Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer' -Name 'LockedStartLayout', 'StartLayoutFile' -ErrorAction SilentlyContinue }
    # Messages de « Sécurité et maintenance » decoches des maintenant, puis verifies a la fin (un antivirus ou une mise a jour peut en remettre)
    Set-McieProgression $script:pctMax $script:pctMax 'Réglage de « Sécurité et maintenance »' 'reglage'
    $r = Invoke-McieInterface 'Messages' 150
    Write-McieLog "Messages de securite et maintenance : $($r.Detail)" $(if ($r.Ok) { 'OK' } else { 'ERREUR' })
}
Set-McieProgression 4 5 'Installation des applications'
Start-McieEtape 'Applications'
$numApp = 0
$dejaInstalles = @(Get-McieInstalles)
foreach ($app in $apps) {
    if ($dejaInstalles | Where-Object { $_ -match $app.Detection }) { Add-Action $app.Nom $true $(if ($surPlace) { 'deja present sur ce PC, laisse tel quel' } else { 'deja installe' }); $numApp++; continue }   # Chrome et Adobe : faits par Specialize.ps1
    if (Test-McieALaMain $app.Nom) { $numApp++; continue }
    Write-McieLog "Installation de $($app.Nom)"
    $deApp = 4 + [int](7 * $numApp / [Math]::Max(1, @($apps).Count)); $numApp++
    Set-McieProgression $deApp (4 + [int](7 * $numApp / [Math]::Max(1, @($apps).Count))) "Installation de $($app.Nom) ($numApp/$(@($apps).Count))"
    $exe = if ($app.Type -eq 'fichier') { Join-Path $McieRoot $app.Valeur } else { $null }
    if (-not $exe -or -not (Test-Path $exe)) { Add-Action $app.Nom $false "Installeur absent de la cle : MCIE\$($app.Valeur) (relancer CREER-CLE avec Internet)"; continue }
    Set-McieEnCours $app.Nom
    if ([IO.Path]::GetExtension($exe) -eq '.msi') {
        $p = Install-McieMsi $exe $app.Args
    } elseif ($app.Args) {
        $p = Start-McieInstalleur $exe $app.Args
    } else { $p = Start-McieInstalleur $exe -Visible }
    Set-McieEnCours $app.Nom -Fini
    Add-Action $app.Nom ($p.ExitCode -in 0, 3010) "installeur de la cle ($(Split-Path $exe -Leaf)) code $($p.ExitCode)"
    if ($surPlace -and $app.Nom -match 'Chrome' -and $p.ExitCode -in 0, 3010) { Set-McieChrome }   # pas si le client avait deja Chrome
}

# AnyDesk : sur tous les PC. L'identifiant est lu a la fin (il est attribue par Internet) et ecrit dans le rapport.
$exeAny = Join-Path $McieRoot 'Installeurs\AnyDesk.exe'
if ((Get-Service 'AnyDesk*' -ErrorAction SilentlyContinue) -or (Test-McieInstalle '^AnyDesk')) {
    Add-Action 'AnyDesk' $true $(if ($surPlace) { 'deja present sur ce PC, laisse tel quel' } else { 'installe, demarre avec Windows' })
} elseif (Test-McieALaMain 'AnyDesk') {
} elseif (Test-Path $exeAny) {
    Set-McieProgression 11 12 "Installation d'AnyDesk"
    Set-McieEnCours 'AnyDesk'
    try {
        $p = Start-Process $exeAny -ArgumentList "--install `"${env:ProgramFiles(x86)}\AnyDesk`" --start-with-win --create-shortcuts --create-desktop-icon --silent" -PassThru -WindowStyle Hidden
        [void]$p.WaitForExit(180000)
        $limite = (Get-Date).AddSeconds(60)
        while (-not (Get-Service 'AnyDesk*' -ErrorAction SilentlyContinue) -and (Get-Date) -lt $limite) { Start-Sleep 2 }
        $pret = [bool](Get-Service 'AnyDesk*' -ErrorAction SilentlyContinue)
        Add-Action 'AnyDesk' $pret $(if ($pret) { 'installe, demarre avec Windows' } else { 'service AnyDesk introuvable apres l''installation' })
    } catch { Add-Action 'AnyDesk' $false "$_" }
    Set-McieEnCours 'AnyDesk' -Fini
} else { Add-Action 'AnyDesk' $false 'Installeur absent de la cle (voir les avertissements de CREER-CLE)' }

# Outil "Aide MCIE" : deja mis en place par Specialize.ps1 (pour etre epingle), refait ici s'il a manque. Pas sur les cles Famille, ni mis de cote.
if (Test-McieAide) { try { Add-Action 'Aide MCIE' $true (Install-McieAide) } catch { Add-Action 'Aide MCIE' $false "$_" } }

# ---------------------------------------------------------------- 5. Office ou LibreOffice (depuis la cle, sans Internet)
# Mise a niveau : une suite bureautique deja presente n'est jamais remplacee. Office 32 bits : Windows range son « App Paths » dans WOW6432Node,
# sans ce second test Office 365 etait installe par-dessus celui du client
$officeClient = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe' | Where-Object { Test-Path $_ }).Count
if ($surPlace -and (($a.OFFICE -in '365', '2021' -and $officeClient) -or ($a.OFFICE -eq 'LIBRE' -and (Test-McieInstalle 'LibreOffice \d')))) {
    Add-Action 'Bureautique' $true 'deja presente sur ce PC, laissee telle quelle'
    $a.OFFICE = 'AUCUNE'
}
if ($a.OFFICE -eq 'LIBRE') {
    Write-McieLog 'LibreOffice' ETAPE
    Set-McieProgression 12 38 'Installation de LibreOffice'
    Start-McieEtape 'LibreOffice'
    $msi = Join-Path $McieRoot 'LibreOffice\LibreOffice.msi'
    if (Test-McieInstalle 'LibreOffice \d') { Add-Action 'LibreOffice' $true 'deja installe' }
    elseif (Test-McieALaMain 'LibreOffice') { }
    elseif (Test-Path $msi) {
        if ($enMemeTemps) { Set-McieFeuVert 'oui' }
        Set-McieEnCours 'LibreOffice'
        # En francais, ouvre aussi les fichiers Word / Excel / PowerPoint, sans recherche de mise a jour au demarrage
        $p = Install-McieMsi $msi '/qn /norestart ALLUSERS=1 CREATEDESKTOPLINK=1 REGISTER_ALL_MSO_TYPES=1 ISCHECKFORPRODUCTUPDATES=0 UI_LANGS=fr RebootYesNo=No'
        Set-McieEnCours 'LibreOffice' -Fini
        Add-Action 'LibreOffice' ($p.ExitCode -in 0, 3010) "installe depuis la cle, code $($p.ExitCode)"
    } else { Add-Action 'LibreOffice' $false 'Installeur absent de la cle (relancer CREER-CLE avec Internet)' }
}
function Test-McieOfficeLa { Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe' }
# Son installation est-elle finie ? Office le note dans le registre (il peut encore faire des taches de fond, qui bloquent son installeur)
function Test-McieOfficeFini {
    $c2r = 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun'
    if ("$(Get-McieReg $c2r 'LastScenario') $(Get-McieReg $c2r 'LastScenarioResult')" -eq 'INSTALL Success') { return $true }
    $taches = Get-Item "$c2r\Scenario\INSTALL\TasksState" -ErrorAction SilentlyContinue
    return [bool]($taches -and @($taches.GetValueNames() | Where-Object { $_ -like 'LASTRUN:*' -and $taches.GetValue($_) -eq 'TASKSTATE_COMPLETED' }))
}
# Reprise apres une coupure : Office est la et ses fichiers d'installation deja effaces, il n'y a plus rien a faire
$officeFait = $a.OFFICE -in '365', '2021' -and (Test-McieOfficeLa) -and -not (Test-Path (Join-Path $McieRoot 'Office\Office\Data'))
if ($officeFait) { Add-Action "Office $($a.OFFICE)" $true 'deja installe' }
elseif ($a.OFFICE -in '365', '2021' -and -not (Test-McieALaMain "Office $($a.OFFICE)")) {
    Write-McieLog "Office $($a.OFFICE)" ETAPE
    Set-McieProgression 12 14 "Installation d'Office $($a.OFFICE)"
    Start-McieEtape "Office $($a.OFFICE)"
    $odt = Join-Path $McieRoot 'Office\setup.exe'
    $source = Join-Path $McieRoot 'Office'
    try {
        if (-not (Test-Path $odt)) { throw 'setup.exe absent de la cle (relancer CREER-CLE avec Internet)' }
        if (-not (Test-Path (Join-Path $source 'Office\Data'))) { throw 'fichiers Office absents de la cle (relancer CREER-CLE avec Internet)' }
        [xml]$doc = Get-Content (Join-Path $McieRoot "Office\office-$($a.OFFICE).xml")
        $doc.Configuration.Add.SetAttribute('SourcePath', $source)
        if ($a.OFFICE -eq '2021' -and $cfg.CLE_OFFICE2021) { $doc.Configuration.Add.Product.SetAttribute('PIDKEY', $cfg.CLE_OFFICE2021) }
        $xml = Join-Path $source 'installation.xml'
        $doc.Save($xml)
        Set-McieEnCours "Office $($a.OFFICE)"
        # Avancement reel : taille deja installee comparee a la taille attendue (environ 1,6 fois les fichiers sources)
        $attendu = 1.6 * (Get-McieTaille (Join-Path $source 'Office'))
        $dossierOffice = Join-Path $env:ProgramFiles 'Microsoft Office'
        $chronoOffice = [Diagnostics.Stopwatch]::StartNew(); $fait = 0.0; $echecs = 0; $dejaDit = $false; $officeOk = $false
        $attendre = {   # 10 secondes, puis la barre avance
            if ($chronoOffice.Elapsed.TotalMinutes -gt 90) { throw 'installeur encore en cours au bout de 90 min' }
            if ($p.HasExited) { Start-Sleep 10 } else { [void]$p.WaitForExit(10000) }
            # Office efface des fichiers temporaires en route : la barre ne recule pas, et la duree montre que l'installation avance
            $fait = [Math]::Max($fait, (Get-McieTaille $dossierOffice))
            $f = if ($attendu -gt 0) { [Math]::Min(0.97, $fait / $attendu) } else { 0 }
            Set-McieProgression (12 + [int](28 * $f)) (12 + [int](28 * $f) + 2) ("Installation d'Office $($a.OFFICE)" + $(if ($chronoOffice.Elapsed.TotalMinutes -ge 1) { " (depuis $([int][Math]::Floor($chronoOffice.Elapsed.TotalMinutes)) min)" }) + $(if ($precharge -and -not $precharge.HasExited -and (Test-McieMajEnCours)) { ', mises à jour en même temps' }))
        }
        while ($true) {
            $p = Start-Process $odt -ArgumentList "/configure `"$xml`"" -PassThru -WindowStyle Hidden
            $null = $p.Handle   # sans cela, PowerShell 5.1 ne donne pas le code de fin
            # Apres une coupure, il arrive qu'Office soit pret mais que son installeur reste ouvert (tache en ligne) : 3 minutes, puis on continue sans lui
            $pret = $null
            # Office n'affiche rien : le bureau et Chrome sont regles pendant ce temps, puis les mises a jour s'installent en meme temps que lui
            if (-not $bureauFait) {
                # Mise a niveau : juste apres, Windows travaille encore beaucoup et Chrome ne s'ouvre pas a temps pendant Office. Il est regle a la fin
                try { Set-McieBureau; if (-not $surPlace -and (Test-McieInternet)) { Set-McieChromePret } } catch { Write-McieLog "Reglages pendant Office : $_" ERREUR }
                if ($enMemeTemps) { Set-McieFeuVert 'oui' }
            }
            while (-not $p.HasExited) {
                . $attendre
                if (-not ((Test-McieOfficeLa) -and (Test-McieOfficeFini))) { $pret = $null; continue }
                if ($null -eq $pret) { $pret = $chronoOffice.Elapsed.TotalMinutes }
                elseif ($chronoOffice.Elapsed.TotalMinutes - $pret -ge 3) { break }
            }
            if (-not $p.HasExited) { $officeOk = $true; Write-McieLog "Office $($a.OFFICE) : pret, son installeur reste ouvert, on continue sans l'attendre"; break }
            $p.WaitForExit()
            if ($p.ExitCode -eq 0 -and (Test-McieOfficeLa)) { $officeOk = $true; break }
            # 17003 : Office s'installe deja. Apres une coupure de courant, il reprend tout seul des le demarrage : on attend qu'il ait fini
            if ($p.ExitCode -eq 17003) {
                if ((Test-McieOfficeLa) -and (Test-McieOfficeFini)) { $officeOk = $true; break }
                if (-not $dejaDit) { Write-McieLog "Office $($a.OFFICE) : a repris tout seul son installation, attente de la fin"; $dejaDit = $true }
                . $attendre; . $attendre
                continue
            }
            if (++$echecs -ge 2) { break }
            Write-McieLog "Office $($a.OFFICE) : code $($p.ExitCode), deuxieme essai" ERREUR
            # Les mises a jour l'ont peut-etre gene : celles deja en cours finissent d'abord, les autres viendront apres lui. Le deuxieme essai se fait seul
            if ($enMemeTemps -and $precharge -and -not $precharge.HasExited) {
                if (-not (Test-McieMajEnCours)) { Set-McieFeuVert 'non'; Start-Sleep 5 }
                if (Test-McieMajEnCours) {
                    Write-McieLog "Office $($a.OFFICE) : attente de la fin des mises a jour deja lancees"
                    Set-McieProgression $script:pctMax $script:pctMax "Office attend la fin des mises à jour"
                    while (-not $precharge.HasExited -and $chronoOffice.Elapsed.TotalMinutes -lt 85) { Start-Sleep 5 }
                }
                $chronoOffice.Restart()
            }
            # Une cle de produit refusee peut arreter toute l'installation : elle est entree plus loin, une fois Office en place
            $doc.Configuration.Add.Product.RemoveAttribute('PIDKEY'); $doc.Save($xml)
            Start-Sleep 20
        }
        Add-Action "Office $($a.OFFICE)" $officeOk ("installe depuis la cle en {0:N0} min, code {1}" -f $chronoOffice.Elapsed.TotalMinutes, $(if ($p.HasExited) { $p.ExitCode } else { 'en cours' }))
    } catch { Add-Action "Office $($a.OFFICE)" $false "$_" }
    Set-McieEnCours "Office $($a.OFFICE)" -Fini
}
# Raccourcis des applications bureautiques sur le bureau (Office n'en cree pas). Un logiciel deja au bureau, sous ce nom ou un autre (« Outlook »
# et « Outlook (classique) », raccourci du client), n'y est pas mis une seconde fois
$menu = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
$voulus = if ($a.OFFICE -eq 'LIBRE') { 'LibreOffice Writer', 'LibreOffice Calc', 'LibreOffice Impress' } else { 'Word', 'Excel', 'PowerPoint', 'Outlook', 'Outlook (classic)', 'Outlook (classique)' }   # Office 365 en francais : « Outlook (classique) »
if ($surPlace -and $a.OFFICE -notin '365', '2021', 'LIBRE') { $voulus = @() }
$clesBureau = @(if ($voulus) { try { Get-McieIconesBureau | Where-Object { -not ($_.Public -and $voulus -contains $_.Nom) } | ForEach-Object Cle | Where-Object { $_ } } catch { Write-McieLog "Icones du bureau : $_" ERREUR } })
foreach ($f in @(Get-ChildItem $menu -Recurse -Filter *.lnk -ErrorAction SilentlyContinue | Where-Object { $voulus -contains $_.BaseName } | Sort-Object { [array]::IndexOf($voulus, $_.BaseName) }, FullName)) {
    $cle = (Get-McieCibleRaccourci $f.FullName).Cle
    if ($cle -and $clesBureau -contains $cle) { Write-McieLog "Raccourci $($f.BaseName) : ce logiciel est deja au bureau"; continue }
    Copy-Item -LiteralPath $f.FullName 'C:\Users\Public\Desktop' -Force -ErrorAction SilentlyContinue
    if ($cle) { $clesBureau += $cle }
}
# Fichiers d'installation supprimes du disque (plusieurs Go), sauf si l'installation demandee a echoue : elle peut alors etre refaite a la main
if (-not ($a.OFFICE -in '365', '2021' -and @($results | Where-Object { $_.Etape -eq "Office $($a.OFFICE)" -and -not $_.Ok }))) {
    Remove-Item (Join-Path $McieRoot 'Office\Office'), (Join-Path $McieRoot 'Office\installation.xml') -Recurse -Force -ErrorAction SilentlyContinue
} elseif (Test-Path (Join-Path $McieRoot 'Office\Office\Data')) {
    # La cle ne reste pas sur le PC. Office laisse de cote apres deux coupures ($doc absent) : fichier relu depuis le disque, ou refait sans cle
    try {
        $xmlOffice = Join-Path $McieRoot 'Office\installation.xml'
        if (-not $doc) {
            [xml]$doc = Get-Content -LiteralPath $(if (Test-Path $xmlOffice) { $xmlOffice } else { Join-Path $McieRoot "Office\office-$($a.OFFICE).xml" }) -Raw
            $doc.Configuration.Add.SetAttribute('SourcePath', (Join-Path $McieRoot 'Office'))
        }
        $doc.Configuration.Add.Product.RemoveAttribute('PIDKEY'); $doc.Save($xmlOffice)
    } catch { Remove-Item -LiteralPath (Join-Path $McieRoot 'Office\installation.xml') -Force -ErrorAction SilentlyContinue }
    Set-Content -LiteralPath (Join-Path $McieRoot 'Office\Installer-Office.cmd') -Encoding ASCII -Value '@echo off', 'cd /d "%~dp0"', 'echo Installation d''Office, patientez...', 'setup.exe /configure installation.xml', 'pause'
    Add-Action 'Office a refaire' $false "Double-cliquer sur $McieRoot\Office\Installer-Office.cmd"
}
if ($a.OFFICE -ne 'LIBRE' -or (Test-McieInstalle 'LibreOffice \d')) { Remove-Item (Join-Path $McieRoot 'LibreOffice') -Recurse -Force -ErrorAction SilentlyContinue }

# ---------------------------------------------------------------- 6. Bureau
Set-McieProgression 40 42 'Préparation du bureau'
Start-McieEtape 'Bureau'
if (-not $bureauFait) {
    # Pas d'Office : les mises a jour deja telechargees s'installent pendant ces reglages
    if ($enMemeTemps -and -not (Test-Path (Join-Path $McieLogs 'feu-vert.txt'))) { Set-McieFeuVert 'oui' }
    try { Set-McieBureau; if (-not $surPlace -and (Test-McieInternet)) { Set-McieChromePret } } catch { Write-McieLog "Reglages du bureau : $_" ERREUR }
}
$results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8

}   # ===== fin de la premiere ouverture de session

# ---------------------------------------------------------------- 7. Reseau (cable Ethernet, ou Wi-Fi de l'atelier sur les cles Famille)
Write-McieLog 'Reseau et mises a jour' ETAPE
Set-McieProgression 42 43 'Connexion au réseau'
Start-McieEtape 'Connexion à Internet (attente du câble comprise)'
Enable-McieReseau
if (-not $Reprise -and -not $surPlace) {
    $desactivees = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.HardwareInterface -and $_.Status -eq 'Disabled' })
    Add-Action 'Reseau' ($desactivees.Count -eq 0) $(if ($desactivees) { 'Carte(s) encore desactivee(s) : ' + ($desactivees.Name -join ', ') } else { 'Rallume apres l''installation hors ligne' })
}
$pctReseau = if ($Reprise) { [int]$etat.PCT } else { 43 }

# Il faut un cable Ethernet pour les mises a jour (aucun Wi-Fi n'est configure sur un PC neuf), sauf sur les cles Famille :
# le Wi-Fi de l'atelier suffit s'il est connecte.
# Sans cable branche : l'ecran de progression met l'installation en pause et le demande ;
# elle reprend toute seule des que le cable est branche, ou avec "Continuer sans Internet".
# Mise a niveau : n'importe quelle connexion du client convient (cable, Wi-Fi, 4G), elle est utilisee telle quelle.
function Get-ReseauBranche { if ($surPlace) { return @(Get-NetConnectionProfile -ErrorAction SilentlyContinue) }; @(Get-EthernetBranche) + @(if ($wifi) { Get-McieWifi | Where-Object Status -eq 'Up' }) }
$sansReseau = Join-Path $McieLogs 'sans-reseau.txt'
Remove-Item $sansReseau -Force -ErrorAction SilentlyContinue
$limite = (Get-Date).AddSeconds(20)
while (-not (Get-ReseauBranche) -and (Get-Date) -lt $limite) { Start-Sleep 2 }
$essai = 0
if (Get-EthernetBranche) {
    # Le cable suffit : Wi-Fi coupe s'il servait depuis le debut
    if ($cfg.EDITION -eq 'Famille') { Remove-McieWifi $cfg.WIFI_SSID }
    $wifi = $false
} else {
    if (-not $wifi) { $wifi = Add-McieWifi $cfg }
    $limite = (Get-Date).AddSeconds(40)
    while ($wifi -and -not (Get-ReseauBranche) -and (Get-Date) -lt $limite) {
        if ($essai++ % 6 -eq 0) { Connect-McieWifi $cfg }
        Start-Sleep 2
    }
}
# Sans ecran de progression (il ne s'est pas ouvert ou a ete ferme), pas de pause : personne ne verrait la demande
$finAttente = (Get-Date).AddMinutes(30)   # au-dela, l'installation continue sans Internet
while (-not (Get-ReseauBranche) -and -not (Test-Path $sansReseau) -and $ecranProgression -and -not $ecranProgression.HasExited -and (Get-Date) -lt $finAttente) {
    $cartesEth = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object MediaType -eq '802.3')
    $consigne = if ($cartesEth) { "L'installation reprendra automatiquement dès que le câble sera branché." }
                else { "Aucune carte Ethernet n'est reconnue sur ce PC (pilote manquant). Branchez un adaptateur USB-Ethernet, ou continuez sans Internet." }
    if ($surPlace) { $consigne = "Ce PC n'est pas connecté. L'installation reprendra dès que le câble sera branché ou le Wi-Fi revenu." }
    if ($wifi) { $consigne = "Le Wi-Fi « $($cfg.WIFI_SSID) » ne répond pas. " + $consigne; if ($essai++ % 10 -eq 0) { Connect-McieWifi $cfg } }
    Set-McieProgression $pctReseau $pctReseau $consigne 'cable'
    Start-Sleep 2
}
$enLigne = $false
if (Get-ReseauBranche) {
    Set-McieProgression $pctReseau ($pctReseau + 1) 'Connexion à Internet'
    $limite = (Get-Date).AddSeconds(90)
    while (-not $enLigne -and (Get-Date) -lt $limite) {
        $enLigne = Test-McieInternet
        if (-not $enLigne) { Start-Sleep 3 }
    }
}
if ($enLigne -and -not $surPlace) { Set-McieHeure }
if ($wifi -and -not $Reprise) { Add-Action 'Wi-Fi de l''atelier' $true $(if (Get-McieWifi | Where-Object Status -eq 'Up') { 'Connecte, efface du PC a la fin' } else { 'Non connecte (hors de portee ou cable branche ensuite), efface du PC a la fin' }) }
# Cle Office 2021 saisie au debut, sinon celle de config.ini (il faut Internet pour l'activer)
$cleOffice = if ($a.CLE_OFFICE2021) { $a.CLE_OFFICE2021 } else { $cfg.CLE_OFFICE2021 }
if ($a.OFFICE -eq '2021' -and $cleOffice -and -not $Reprise) {
    $raison = if ($enLigne) { Invoke-McieLicence 'OfficeCle' $cleOffice 480 } else { 'pas d''Internet : entrer la cle dans Word, Fichier > Compte' }
    Add-Action 'Cle Office 2021' (-not $raison) $(if ($raison) { $raison } else { 'Entree et activee' })
}
if ($enLigne -and ($cfg.CLE_WINDOWS -or $cleBiosPosee) -and -not $Reprise) { $raison = Invoke-McieLicence 'WindowsActiver'; if ($raison) { Write-McieLog "Activation de Windows : $raison" } }

# ---------------------------------------------------------------- 8. Mises a jour Windows et pilotes
# Le rapport n'est fait qu'apres une recherche qui ne trouve plus rien d'important (voir Get-McieMisesAJour dans Common.ps1).
$session = New-Object -ComObject Microsoft.Update.Session
$session.ClientApplicationID = 'MCIE'
function Find-McieMaj {
    for ($i = 1; ; $i++) {
        try { Start-McieGarde 60 'recherche des mises a jour'; return @(Get-McieMisesAJour $session) }
        catch { Write-McieLog "Recherche de mises a jour (essai $i) : $_" ERREUR; if ($i -ge 4) { throw }; Start-Sleep 45 }
        finally { Stop-McieGarde }
    }
}
# Telecharge puis installe la liste. Avancement au poids : telechargement (s'il en reste) sur la premiere moitie de la plage.
function Install-McieListe([object[]]$Liste, [int]$De, [int]$Jusqua) {
    $total = ($Liste | Measure-Object Taille -Sum).Sum
    $partDl = if (@($Liste | Where-Object { -not $_.Maj.IsDownloaded })) { 0.5 } else { 0.0 }
    $pos = { param($f) $De + [int](($Jusqua - $De) * $f) }
    $court = { param($t) if ($t.Length -gt 90) { $t.Substring(0, 87) + '...' } else { $t } }
    if ($partDl) {
        Start-McieEtape 'Mises à jour : téléchargement'
        $cumul = 0.0; $n = 0
        foreach ($m in $Liste) {
            $n++
            Set-McieProgression (& $pos ($partDl * $cumul / $total)) (& $pos ($partDl * ($cumul + $m.Taille) / $total)) "Téléchargement des mises à jour ($n/$($Liste.Count)) : $(& $court $m.Titre)"
            # Compte comme un essai seulement si le telechargement bloque et que le PC doit redemarrer
            if (-not $m.Maj.IsDownloaded) {
                Add-McieEssai $m.Id 1
                Start-McieGarde 120 "telechargement de $($m.Titre)"
                try { [void](Save-McieMaj $m) } catch { Write-McieLog "Telechargement $($m.Titre) : $_" ERREUR }
                Stop-McieGarde
                Add-McieEssai $m.Id (-1)
            }
            $cumul += $m.Taille
        }
    }
    Start-McieEtape 'Mises à jour : installation'
    $cumul = 0.0; $n = 0; $ok = 0; $echecs = @(); $redemarrage = $false
    foreach ($m in $Liste) {
        $n++
        Set-McieProgression (& $pos ($partDl + (1 - $partDl) * $cumul / $total)) (& $pos ($partDl + (1 - $partDl) * ($cumul + $m.Taille) / $total)) "Installation des mises à jour ($n/$($Liste.Count)) : $(& $court $m.Titre)"
        $cumul += $m.Taille
        $r = Install-McieMaj $session $m
        if ($r.Ok) { $ok++ } else { $echecs += $m.Titre }
        if ($r.Redemarrage) { $redemarrage = $true }
    }
    return @{ Installees = $ok; Echecs = $echecs; Redemarrage = $redemarrage }
}
# Save-McieReprise : apres un redemarrage, ce script reprend tout seul : session ouverte automatiquement (jusqu'au nettoyage final) + tache planifiee
# -Attente : rien a installer mais Windows attend un redemarrage (fait une seule fois de suite, il reste parfois demande a tort)
function Save-McieReprise([int]$Attente, [string]$PowerShellFait) {
    @("TOUR=$tour", "PCT=$script:pctMax", "ATTENTE=$Attente", "POWERSHELL=$PowerShellFait") | Set-Content $fichierEtat -Encoding ASCII
    $results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8
    # Mise a niveau : le compte du client peut avoir un mot de passe, sa session se rouvre a la main (ou toute seule, verrouillee : shutdown /g)
    if ($surPlace) { Register-McieSuite $PSCommandPath '-Reprise' $a.COMPTE_SID; return }
    Set-McieSessionAuto
    Register-McieSuite $PSCommandPath '-Reprise' $a.UTILISATEUR
}
function Restart-McieInstallation([switch]$Attente) {
    $suite = if ($surPlace) { " : ouvrez ensuite la session « $($a.UTILISATEUR) », l'installation reprendra toute seule." } else { '' }
    Set-McieProgression $script:pctMax $script:pctMax "Redémarrage du PC pour terminer les mises à jour$suite" 'redemarrage'
    Save-McieReprise ([int][bool]$Attente) "$($etat.POWERSHELL)"
    Start-McieEtape 'Redémarrages pour les mises à jour'
    Write-McieLog "Redemarrage pour les mises a jour (tour $tour)"
    Start-Sleep 3
    try { Stop-Transcript | Out-Null } catch { }
    # shutdown.exe plutot que Restart-Computer, qui passe par WMI : si WMI ne repond plus (apres certaines mises a jour), Restart-Computer echoue ou attend
    shutdown.exe $(if ($surPlace) { '/g' } else { '/r' }) /f /t 0
    if ($LASTEXITCODE -and -not $surPlace) { Restart-Computer -Force -ErrorAction SilentlyContinue }
    exit
}
# Bitdefender (console GravityZone de l'entreprise) : installe apres les mises a jour, qu'il ralentirait
$motifBitdefender = 'Bitdefender Endpoint Security'
function Install-McieBitdefender {
    Set-McieProgression 88 92 'Installation de Bitdefender'
    Start-McieEtape 'Bitdefender'
    $lien = $cfg.LIEN_BITDEFENDER
    $dossier = Join-Path $McieRoot 'Bitdefender'
    try {
        New-Item -ItemType Directory -Force -Path $dossier | Out-Null
        # Le nom du fichier contient la configuration de l'entreprise : il doit etre garde tel quel, crochets compris
        $exe = Join-Path $dossier $lien.Substring($lien.LastIndexOf('/') + 1)
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        for ($i = 1; ; $i++) {
            try { (New-Object Net.WebClient).DownloadFile($lien, $exe); break }
            catch { if ($i -ge 3) { throw }; Write-McieLog "Telechargement de Bitdefender (essai $i) : $_"; Start-Sleep 20 }
        }
        $sig = Get-AuthenticodeSignature -LiteralPath $exe
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Bitdefender') { throw "signature Bitdefender invalide ($($sig.Status))" }
        $info = New-Object Diagnostics.ProcessStartInfo $exe, '/bdparams /silent'
        $info.UseShellExecute = $false
        $p = [Diagnostics.Process]::Start($info)
        $limite = (Get-Date).AddMinutes(30)
        while ((Get-Date) -lt $limite) {
            if ($p.HasExited -and ((Test-McieInstalle $motifBitdefender) -or $p.ExitCode -ne 0)) { break }
            Start-Sleep 10
        }
        if (Test-McieInstalle $motifBitdefender) { Add-Action 'Bitdefender' $true 'installe (console GravityZone)' }
        else { Add-Action 'Bitdefender' $false "non installe au bout de l'attente ($(if ($p.HasExited) { "code $($p.ExitCode)" } else { 'installeur encore en cours' }))" }
    } catch { Add-Action 'Bitdefender' $false "$_" }
    Remove-Item -LiteralPath $dossier -Recurse -Force -ErrorAction SilentlyContinue
}
# Microsoft Defender (definitions et plateforme) et l'outil de suppression de logiciels malveillants (KB890830, qui analyse le PC en s'installant) :
# a part, en arriere-plan, 15 minutes au plus en tout. Avec Bitdefender, seulement l'outil. Dans la boucle, une de ses mises a jour a bloque
# 15 minutes une installation Famille : des que le reseau revient, Defender se met deja a jour tout seul et analyse ce qui vient d'etre installe.
# D'abord par Windows Update, sinon directement aupres de Microsoft (MpCmdRun). Rien ne l'attend ; pas finie a temps : Windows la termine tout
# seul ensuite, ce n'est pas une erreur. Jamais desactive : un autre antivirus (Bitdefender) le met lui-meme en veille, il n'y a alors rien a faire.
function Start-McieDefender([switch]$OutilSeul) {
    Start-McieAPart -SansAttendre -Secondes 900 -Valeurs @{ Motif = $McieMotifDefender; MotifOutil = $McieMotifOutilMrt; OutilSeul = [int][bool]$OutilSeul } -Code {
        $etat = { try { $m = Get-MpComputerStatus -ErrorAction Stop; "$($m.AMRunningMode)|$($m.AntivirusSignatureVersion)|$($m.AMProductVersion)|$([int]$m.AntivirusSignatureAge)" } catch { 'absent|||' } }
        $avant = & $etat; "AVANT|$avant"
        $veille = $OutilSeul -eq '1' -or $avant -notmatch '^Normal'
        if ($veille) { "VEILLE|$avant" }   # remplace par un autre antivirus (Bitdefender) : seulement l'outil de suppression
        try {
            $session = New-Object -ComObject Microsoft.Update.Session; $session.ClientApplicationID = 'MCIE'
            $trouvees = $session.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
            # Definitions d'abord, plateforme ensuite, l'outil de suppression (le plus long) en dernier
            $rang = { $k = "$(@($_.KBArticleIDs) -join ' ') $($_.Title)"; if ($k -match $MotifOutil) { 2 } elseif ($k -match '4052623') { 1 } else { 0 } }
            foreach ($u in @(@($trouvees.Updates) | Where-Object { "$(@($_.KBArticleIDs) -join ' ') $($_.Title)" -match $Motif } | Where-Object { -not $veille -or "$(@($_.KBArticleIDs) -join ' ') $($_.Title)" -match $MotifOutil } | Sort-Object $rang)) {
                "DEBUT|$($u.Title)"
                if (-not $u.EulaAccepted) { $u.AcceptEula() }
                $lot = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$lot.Add($u)
                if (-not $u.IsDownloaded) { $d = $session.CreateUpdateDownloader(); $d.Updates = $lot; [void]$d.Download() }
                $i = $session.CreateUpdateInstaller(); $i.Updates = $lot; try { $i.ForceQuiet = $true } catch { }
                "MAJ|$($i.Install().ResultCode)|$($u.Title)"
            }
        } catch { "WU|$_" }
        # Definitions encore anciennes (Windows Update refuse ou occupe) : directement aupres de Microsoft, comme Defender le fait seul
        if (-not $veille -and [int]"0$((& $etat).Split('|')[3])" -ge 1) {
            $outil = Join-Path $env:ProgramFiles 'Windows Defender\MpCmdRun.exe'
            if (Test-Path $outil) { $t = @(& $outil -SignatureUpdate -MMPC 2>&1 | Where-Object { "$_".Trim() }); "MMPC|$LASTEXITCODE|$("$($t[-1])".Trim())" }
        }
        "APRES|$(& $etat)"
    }
}
# Attend sa fin $Secondes au plus (-1 : jusqu'a sa limite), l'arrete sinon, et met le resultat dans le rapport, sans erreur : Defender se met a
# jour tout seul ensuite.
function Stop-McieDefender($Lance, [int]$Secondes) {
    if (-not $Lance -or $Lance.Vu) { return }
    $Lance.Vu = $true
    $r = Wait-McieAPart $Lance $Secondes
    $l = @{}; foreach ($x in $r.Sortie -split "`r?`n") { if ($x -match '^(\w+)\|(.*)$') { $l[$Matches[1]] += @($Matches[2]) } }
    Write-McieLog "Microsoft Defender : $($r.Sortie -replace "`r?`n", ' ; ')"
    $apres = "$(@($l.APRES)[-1])".Split('|')
    $faites = @($l.MAJ | Where-Object { $_ -match '^[23]\|' } | ForEach-Object { ($_ -split '\|', 2)[1] })
    $minutes = [int][Math]::Min([Math]::Ceiling($Lance.Secondes / 60), [Math]::Ceiling(((Get-Date) - $Lance.Limite.AddSeconds(-$Lance.Secondes)).TotalMinutes))   # fenetre PowerShell restee ouverte : sa limite
    # Outil de suppression de logiciels malveillants : sa propre ligne. Pas fini a temps : Windows Update le reprend plus tard, ce n'est pas une erreur
    $outil = @($l.DEBUT | Where-Object { $_ -match $McieMotifOutilMrt })[-1]
    if ($outil) {
        Add-Action 'Outil de suppression de logiciels malveillants' $true $(if ($faites -contains $outil) { "installe ($outil)" } else { "pas fini en $minutes min (analyse du PC), laisse a Windows Update : $outil" })
    }
    $faites = @($faites | Where-Object { $_ -notmatch $McieMotifOutilMrt })
    if ($l.VEILLE) { return }   # un autre antivirus remplace Defender
    $texte = if ($Lance.Erreur) { "mise a jour non lancee ($($Lance.Erreur)) : Windows la fera tout seul" }
             elseif (-not $r.Fini) { "mise a jour pas finie en $minutes min, arretee : Windows la termine tout seul" }
             elseif ($apres.Count -ge 4 -and $apres[1] -and [int]"0$($apres[3])" -lt 1) { "a jour (definitions $($apres[1]), version $($apres[2]))" }
             else { "pas encore a jour$(if ($apres.Count -ge 4 -and $apres[1]) { " (definitions $($apres[1]))" }) : Windows le fera tout seul des que possible" }
    if ($faites) { $texte += " ; installees : $($faites -join ' / ')" }
    Add-Action 'Microsoft Defender' $true $texte
}

# La premiere partie est finie : a partir d'ici, un PC coupe ou redemarre reprend aux mises a jour, sans refaire les applications
if (-not $Reprise) { try { Save-McieReprise 0 "$($etat.POWERSHELL)" } catch { Write-McieLog "Reprise automatique indisponible : $_" ERREUR } }

$finMaj = 88
$majVerifiees = $false; $majRestantes = @(); $majReposees = @()
if ($enLigne) {
    [void](Start-McieService wuauserv 60)
    # Fin de ce qui a commence en arriere-plan : telechargement, et installation si elle a eu le feu vert
    if (-not $Reprise -and $precharge) {
        if (-not (Test-Path (Join-Path $McieLogs 'feu-vert.txt'))) { Set-McieFeuVert 'oui' }   # tout le reste est installe : il finit, sans nouvelle recherche
        Start-McieEtape 'Mises à jour : téléchargement'
        $limite = (Get-Date).AddMinutes(60); $installe = $false
        $finRecherche = (Get-Date).AddMinutes(20)   # recherche commencee au debut des logiciels : au-dela, elle est bloquee, la boucle plus bas a son garde-temps
        while (-not $precharge.HasExited -and (Get-Date) -lt $limite) {
            $n, $sur, $quoi, $phase = "$(Get-Content (Join-Path $McieLogs 'precharge.txt') -Encoding UTF8 -ErrorAction SilentlyContinue)" -split ';', 4
            # Jamais arretee en route : son propre garde-temps redemarre le PC si une mise a jour bloque
            if ($phase -and -not $installe) { $installe = $true; $limite = (Get-Date).AddHours(6); Start-McieEtape 'Mises à jour : installation' }
            if ($phase) { $x = 57 + [int](18 * ([int]$n - 1) / [int]$sur); Set-McieProgression $x ($x + 1) "Installation des mises à jour ($n/$sur) : $quoi" }
            elseif ([int]$sur -gt 0) { $x = 45 + [int](12 * ([int]$n - 1) / [int]$sur); Set-McieProgression $x ($x + 1) "Téléchargement des mises à jour ($n/$sur) : $quoi" }
            else {
                Set-McieProgression 45 46 'Recherche des mises à jour Windows et des pilotes'
                if ((Get-Date) -gt $finRecherche) { Write-McieLog 'Recherche d''avance sans resultat au bout de 20 min : arretee, recherche refaite ici' ERREUR; break }
            }
            Start-Sleep 3
        }
        if (-not $precharge.HasExited) { Stop-Process -Id $precharge.Id -Force -ErrorAction SilentlyContinue }
        $avance = Read-McieIni (Join-Path $McieLogs 'precharge-fait.txt')
        if ($avance.TOTAL) {
            $tour = 1
            Add-Action "Mises a jour Windows et pilotes (tour 1)" (-not $avance.ECHECS) ("{0} installee(s) sur {1} pendant les logiciels{2}" -f $avance.INSTALLEES, $avance.TOTAL, $(if ($avance.ECHECS) { " ; a reessayer : $($avance.ECHECS)" }))
            if ($avance.REDEMARRAGE -eq '1') { Restart-McieInstallation }
        }
    }
    $bitdefenderFait = -not $avecBitdefender -or (Test-McieInstalle $motifBitdefender)
    if (-not $bitdefenderFait -and $surPlace) {
        $autre = Get-McieAutreAntivirus
        if ($autre) { $bitdefenderFait = $true; Add-Action 'Bitdefender' $false "non installe : $autre est deja sur ce PC (le retirer d'abord)" }
    }
    try {
        while ($tour -lt 15) {
            $de = [Math]::Max(45, $script:pctMax)
            $jusqua = $de + [int](($finMaj - $de) * 0.7)   # on ne sait pas d'avance combien de tours il faudra
            Set-McieProgression $de ($de + 1) 'Recherche des mises à jour Windows et des pilotes'
            Start-McieEtape 'Mises à jour : recherche'
            $toutes = @(Find-McieMaj)
            $tour++
            # Celles du jour (outil de suppression) : deux essais au plus, elles ne doivent pas faire tourner la boucle. Defender : a part (9 bis)
            $aFaire = @($toutes | Where-Object { -not $_.Bloquee -and -not $_.Defender -and ($_.Importante -or $_.Essais -lt 2) })
            if ($aFaire.Count -eq 0) {
                # Plus rien a installer. Un redemarrage en attente peut cacher la suite : on redemarre et on recherche encore.
                if ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired -and $etat.ATTENTE -ne '1') { Restart-McieInstallation -Attente }
                if (-not $bitdefenderFait) { Install-McieBitdefender; $bitdefenderFait = $true; continue }   # puis derniere recherche
                $majRestantes = @($toutes | Where-Object { $_.Importante -and -not $_.DejaInstallee } | ForEach-Object Titre)
                $majReposees = @($toutes | Where-Object { $_.Importante -and $_.DejaInstallee } | ForEach-Object Titre)
                $majVerifiees = $true
                break
            }
            $r = Install-McieListe $aFaire $de ([Math]::Max($jusqua, $de))
            Add-Action "Mises a jour Windows et pilotes (tour $tour)" ($r.Echecs.Count -eq 0) ("{0} installee(s) sur {1}{2}" -f $r.Installees, $aFaire.Count, $(if ($r.Echecs) { ' ; a reessayer : ' + ($r.Echecs -join ' / ') } else { '' }))
            if ($r.Redemarrage) { Restart-McieInstallation }
            if ($r.Installees -eq 0) { Start-Sleep 60 }
        }
        if (-not $majVerifiees) { Add-Action 'Mises a jour Windows et pilotes' $false 'Encore des mises a jour apres 15 tours : terminer dans Parametres > Windows Update' }
        elseif ($majRestantes) { Add-Action 'Mises a jour Windows et pilotes' $false ('Refusees par Windows apres 3 essais : ' + ($majRestantes -join ' / ')) }
        else { Add-Action 'Mises a jour Windows et pilotes' $true "Derniere recherche a $(Get-Date -Format 'HH:mm') : plus rien a installer$(if ($McieFacultatifs -eq 'oui') { ', pilotes facultatifs compris' })$(if ($majReposees) { " ; installees, mais Windows les propose encore : $($majReposees -join ' / ')" })" }
    } catch { Add-Action 'Mises a jour Windows et pilotes' $false "Erreur : $_ (Parametres > Windows Update pour terminer)" }
    if (-not $bitdefenderFait) { Install-McieBitdefender }
    # Materiel que Windows Update a laisse sans pilote : cherche dans le catalogue de Microsoft avec l'identifiant de la puce
    try {
        . "$PSScriptRoot\Pilotes.ps1"
        if (Get-McieSansPilote) {
            Start-McieEtape 'Pilotes manquants'
            Set-McieProgression 92 92 'Recherche des pilotes manquants'
            $b = Install-McieManquants { param($nom) Set-McieProgression 92 92 "Recherche du pilote manquant : $nom" }
            $texte = @($(if ($b.Installes) { "Trouves dans le catalogue Microsoft : $($b.Installes -join ' / ')" }), $(if ($b.Restants) { "Encore sans pilote : $($b.Restants -join ' / ')" })) -ne $null -join ' ; '
            if ($texte) { Add-Action 'Pilotes manquants' (-not $b.Restants) $texte }
            if ($b.Redemarrer -and $etat.ATTENTE -ne '1') { Restart-McieInstallation -Attente }
        }
    } catch { Add-Action 'Pilotes manquants' $false "$_" }
} else {
    Set-McieEtapes -HorsLigne
    # Ouverture de session suivante : la page Windows Update s'ouvre et lance la recherche
    Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' 'MCIE-MisesAJour' 'explorer.exe ms-settings:windowsupdate-action' -ErrorAction SilentlyContinue
    Add-Action 'Mises a jour Windows et pilotes' $false 'Pas d''Internet : brancher un cable puis Parametres > Windows Update (la page s''ouvrira a la prochaine ouverture de session)'
    if ($avecBitdefender) { Add-Action 'Bitdefender' $false 'Pas d''Internet : non installe' }
}
# Lu par Verify.ps1 : sans feu vert, le rapport est marque "provisoire"
function Save-McieEtatMaj([datetime]$Quand = (Get-Date)) {
    @("VERIFIEES=$(if ($majVerifiees) { 'oui' } else { 'non' })", "RESTANTES=$($majRestantes -join ' / ')", "REPOSEES=$($majReposees -join ' / ')", "FACULTATIFS=$McieFacultatifs", "DATE=$($Quand.ToString('dd/MM/yyyy HH:mm'))") |
        Set-Content (Join-Path $McieLogs 'maj-etat.txt') -Encoding UTF8
}
Save-McieEtatMaj
# La page Windows Update garde l'ancienne liste apres une installation faite par ce script : comme un clic sur « Rechercher des mises a jour »,
# en arriere-plan. Elle affiche alors « Vous etes a jour », et ce que Microsoft reserve a ce bouton est vu par la derniere recherche plus bas.
function Update-MciePageMaj { try { Start-Process "$env:SystemRoot\System32\UsoClient.exe" -ArgumentList 'StartInteractiveScan' -WindowStyle Hidden -ErrorAction Stop } catch { Write-McieLog "Page Windows Update non actualisee : $_" } }
if ($majVerifiees) { Update-MciePageMaj }

# ---------------------------------------------------------------- 8 bis. GLPI (entreprise choisie dans la liste). Client sous contrat : l'agent
# Memes parametres que le script d'installation de MCIE, avec le TAG de l'entreprise choisi au debut : le PC arrive dans la bonne
# entite de GLPI. Apres les mises a jour et les logiciels, pour que le premier inventaire (RUNNOW) soit complet.
if ($tagGlpi -and $a.CLIENT -eq 'CONTRAT' -and -not (Test-McieInstalle '^GLPI Agent')) {
    Write-McieLog 'Agent GLPI' ETAPE
    Set-McieProgression 92 93 'Installation de l''agent GLPI'
    Start-McieEtape 'Agent GLPI'
    try {
        $msi = Join-Path $McieRoot 'GLPI\GLPI-Agent.msi'
        if (-not (Test-Path $msi)) { throw 'installeur absent de la cle (refaire la cle)' }
        if ($tagGlpi -match '"' -or $cfg.GLPI_SERVEUR -notmatch '^https?://[^\s"]+$') { throw 'TAG ou adresse du serveur GLPI invalide' }
        $p = Install-McieMsi $msi ("/quiet /norestart /l*v `"$(Join-Path $McieLogs 'glpi-agent.log')`" SERVER=`"$($cfg.GLPI_SERVEUR)`" TAG=`"$tagGlpi`" " +
            'ADDLOCAL="feat_AGENT,feat_NETINV,feat_DEPLOY,feat_COLLECT,feat_WOL" RUNNOW=1 EXECMODE=1 AGENTMONITOR=1 ADD_FIREWALL_EXCEPTION=1 NO_SSL_CHECK=0')
        if ($p.ExitCode -notin 0, 3010) { throw "code $($p.ExitCode) (voir glpi-agent.log)" }
        if (-not (Start-McieService glpi-agent 60)) { Write-McieLog 'Service de l''agent GLPI pas encore demarre au bout d''une minute' }
        Add-Action 'Agent GLPI' $true "installe, TAG $tagGlpi$(if (-not $enLigne) { ' ; pas d''Internet : le PC apparaitra dans GLPI une fois connecte' })"
    } catch { Add-Action 'Agent GLPI' $false "$_" }
}
# Client sans contrat : pas d'agent. Verify.ps1 enverra une seule fois le nom du PC, le code AnyDesk et le rapport.
if ($tagGlpi -and $a.CLIENT -ne 'CONTRAT' -and @(Get-Content -LiteralPath $McieEnvoi -Encoding UTF8 -ErrorAction SilentlyContinue) -notcontains "TAG=$tagGlpi") {   # deja pret : reprise apres un redemarrage
    try {
        if ($cfg.GLPI_SERVEUR -notmatch '^https?://[^\s"]+$') { throw 'adresse du serveur GLPI invalide' }
        Save-McieEnvoiGlpi $cfg.GLPI_SERVEUR $tagGlpi
        Add-Action 'Envoi a GLPI' $true "TAG $tagGlpi, sans agent : nom du PC, code AnyDesk et ce rapport$(if (-not $enLigne) { ' ; pas d''Internet : il partira a la premiere connexion' })"
    } catch { Add-Action 'Envoi a GLPI' $false "$_" }
}

# ---------------------------------------------------------------- 9. Point de restauration (apres les mises a jour)
# Derniere recherche de mises a jour : un pilote peut n'etre propose qu'une fois celui d'un autre composant en place, ou quelques minutes apres le
# reste. Elle se fait en arriere-plan pendant le point de restauration et les etapes du technicien (elle ne change rien au PC), et sert au 10 bis.
# 10 secondes d'abord : la recherche de la page Windows Update, lancee plus haut, passe la premiere et celle-ci en voit le resultat.
# A part (PowerShell sans fenetre) : elle est arretee si elle n'a pas fini a temps, sans jamais bloquer la suite.
if ($majVerifiees) {
    $recherche = Start-McieAPart -Common -SansAttendre -Secondes 21600 -Code {
        Start-Sleep 10
        $s = New-Object -ComObject Microsoft.Update.Session; $s.ClientApplicationID = 'MCIE'
        $liste = @(Get-McieMisesAJour $s | Select-Object Titre, Bloquee, Importante, Essais, DejaInstallee, Defender)
        @{ Liste = $liste; Facultatifs = "$McieFacultatifs"; Date = (Get-Date).ToString('s') } | ConvertTo-Json -Depth 3 -Compress
    }
}
Write-McieLog 'Point de restauration' ETAPE
Set-McieProgression 93 96 'Création du point de restauration'
Start-McieEtape 'Point de restauration'
# Fait a part, 10 minutes au plus : Windows peut attendre sans fin les cliches instantanes (service VSS occupe ou arrete, disque lent, Defender
# qui analyse, pilote de stockage). Pas fini a temps : l'installation continue et le rapport le dit ; Windows peut encore le finir seul (relu
# avant le rapport). PC coupe ou redemarre deux fois pendant cette etape : elle est laissee de cote, la reprise ne bloque jamais ici.
if ([int](Read-McieIni $fichierEnCours)['Point de restauration'] -ge 2) {
    Add-Action 'Point de restauration' $false 'Le PC s''est arrete deux fois pendant sa creation : a creer a la main (Panneau de configuration > Recuperation)'
} elseif (-not @($results | Where-Object { $_.Etape -eq 'Protection du systeme' -and $_.Ok }) -and -not (Set-McieProtection -Dernier)) {
    # Windows n'a pas repondu non plus pour la protection du systeme : le point de restauration attendrait de meme, 10 minutes pour rien
    Add-Action 'Point de restauration' $false 'Non cree : Windows ne repondait pas pour la protection du systeme (cliches instantanes) : a creer a la main'
} else {
    Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 0   # sinon un seul point par 24 h, sans erreur
    Set-McieEnCours 'Point de restauration'
    $l = Start-McieAPart -SansAttendre -Secondes 600 -Valeurs @{ Description = $cfg.POINT_RESTAURATION } -Code {
        # Un seul point par 24 h malgre le reglage (strategie de l'entreprise...) : Windows ne cree rien et le dit seulement par un avertissement
        Checkpoint-Computer -Description $Description -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable avis
        if ($avis) { "NON|$($avis[-1])" } else { 'FAIT' }
    }
    do {   # l'ecran montre que Windows y travaille encore
        $r = Wait-McieAPart $l 5 -Laisser
        $min = [Math]::Floor(($l.Secondes - ($l.Limite - (Get-Date)).TotalSeconds) / 60)
        if (-not $r.Fini -and $min -ge 1) { Set-McieProgression 93 96 "Création du point de restauration (depuis $min min, 10 min au plus)" }
    } while (-not $r.Fini -and $l.P -and (Get-Date) -lt $l.Limite)
    if (-not $r.Fini) { $r = Wait-McieAPart $l 0 }   # pas fini a temps : arrete
    Set-McieEnCours 'Point de restauration' -Fini
    if ($r.Fini -and $r.Sortie -match '(?m)^FAIT') { Add-Action 'Point de restauration' $true $cfg.POINT_RESTAURATION }
    elseif ($r.Sortie -match '(?m)^NON\|(.*)$') { Add-Action 'Point de restauration' $false "Non cree par Windows : $($Matches[1].Trim())" }
    elseif (-not $r.Fini) { Add-Action 'Point de restauration' $false 'Windows ne l''a pas termine en 10 min (cliches instantanes occupes) : a creer a la main s''il manque' }
    else { Add-Action 'Point de restauration' $false "$($r.Sortie -replace '(?s)^.*ERREUR\|')" }
}
# ---------------------------------------------------------------- 9 bis. Microsoft Defender, en arriere-plan (apres le point de restauration)
# Bitdefender vient d'etre installe : il met Defender en veille, sa mise a jour ne servirait a rien et se ferait en meme temps que son demarrage
# L'outil de suppression de logiciels malveillants est lance dans tous les cas (seul avec Bitdefender)
$defender = if ($enLigne) { Start-McieDefender -OutilSeul:(Test-McieInstalle $motifBitdefender) }

# ---------------------------------------------------------------- 10. Etapes du technicien, toutes ensemble a la fin (demande de Val, 30/12)
# Tout ce qui se fait seul est fini (mises a jour, Bitdefender, GLPI, point de restauration) : le technicien n'est appele qu'une fois. Ordre :
# tests du son et de la camera, compte Microsoft 365, fenetre PowerShell, transfert de donnees. La derniere recherche de mises a jour tourne
# en arriere-plan pendant ce temps (10 bis, apres). Un son et le bandeau disent que le PC attend le technicien.
$pourTechnicien = (-not $surPlace -and -not (Test-Path (Join-Path $McieLogs 'tests-materiel.ini'))) -or
    (-not $surPlace -and $a.OFFICE -eq '365' -and -not (Test-Path (Join-Path $McieLogs 'office365.ini'))) -or
    ($a.POWERSHELL -eq 'OUI' -and $etat.POWERSHELL -ne 'fait') -or ($a.TRANSFERT -eq 'OUI' -and -not (Test-Path (Join-Path $McieLogs 'transfert.ini')))
if ($pourTechnicien) {
    Write-McieLog 'Le PC est pret pour le technicien' ETAPE
    Set-McieProgression 96 96 'Le PC est prêt pour vous : à vous de jouer' 'reglage'
    try {
        $carillon = Join-Path $env:SystemRoot 'Media\Windows Notify System Generic.wav'
        if (Test-Path $carillon) { $lecteur = New-Object Media.SoundPlayer $carillon; for ($i = 0; $i -lt 3; $i++) { $lecteur.PlaySync(); Start-Sleep -Milliseconds 300 } }
        else { for ($i = 0; $i -lt 3; $i++) { [Media.SystemSounds]::Asterisk.Play(); Start-Sleep 1 } }
    } catch { }
}

# ---------------------------------------------------------------- 10 a. Tests du son, du casque et de la camera (demande de Val, 30/12)
# Premiere des etapes du technicien. Cles Pro et Famille, pas la mise a niveau. Le technicien fait chaque test et le valide (TestsMateriel.ps1). Jamais bloquant : bouton
# « Passer les tests », et 2 h au plus. Fait une seule fois : apres un redemarrage, le fichier de resultat existe deja.
$testsMateriel = Join-Path $McieLogs 'tests-materiel.ini'
if (-not $surPlace -and -not (Test-Path $testsMateriel)) {
    Write-McieLog 'Tests du son, du casque et de la camera : attente du technicien' ETAPE
    Start-McieEtape 'Tests du son et de la caméra (attente du technicien)'
    try {
        Save-McieReprise 1 "$($etat.POWERSHELL)"
        Set-McieProgression 96 96 'Testez le son, le casque et la caméra, puis validez' 'reglage'
        Start-Sleep 2   # l'ecran de progression se reduit en un bandeau
        $pTests = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ErrorAction Stop -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\TestsMateriel.ps1`" -Sortie `"$testsMateriel`""
        if (-not $pTests.WaitForExit(7200000)) { Stop-Process -Id $pTests.Id -Force -ErrorAction SilentlyContinue }
        if (-not (Test-Path $testsMateriel)) { @('HAUTPARLEURS=PASSE', 'CASQUE=PASSE', 'CAMERA=PASSE', "DATE=$(Get-Date -Format 'dd/MM/yyyy HH:mm')") | Set-Content $testsMateriel -Encoding UTF8 }
        Write-McieLog "Tests du materiel : $((Get-Content $testsMateriel -Encoding UTF8 | Where-Object { $_ -notmatch '^DATE=' }) -join ', ')" OK
    } catch { Write-McieLog "Tests du son et de la camera : $_" ERREUR }
}

# ---------------------------------------------------------------- 10 b. Compte Microsoft 365 (Office 365 choisi au debut, et installe)
# Le technicien ou le client se connecte lui-meme a son compte, dans Word, sur la page officielle de Microsoft : le script n'entre jamais d'adresse
# ni de mot de passe (connexion automatique abandonnee par Val le 22/12). L'ecran de progression se reduit en un bandeau avec un bouton « Passer »,
# et l'installation reprend toute seule des qu'Office a sa licence (Get-McieCompte365), ou si Word est ferme. Pas d'Internet : le bandeau le dit,
# et Word s'ouvre des qu'il revient (10 min au plus). PC coupe pendant l'attente : la session suivante revient ici, sans rouvrir la fenetre
# PowerShell. Resultat dans Logs\office365.ini et dans le rapport (Verify.ps1) : jamais une erreur, au pire « a faire par le client ».
function Close-McieWord {
    if (-not (Get-Process WINWORD -ErrorAction SilentlyContinue)) { return }
    foreach ($p in @(Get-Process WINWORD -ErrorAction SilentlyContinue)) { try { [void]$p.CloseMainWindow() } catch { } }   # comme un clic sur la croix
    $limite = (Get-Date).AddSeconds(20)
    while ((Get-Process WINWORD -ErrorAction SilentlyContinue) -and (Get-Date) -lt $limite) { Start-Sleep 1 }
    Get-Process WINWORD -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue   # fenetre de connexion encore ouverte
}
$statut365 = Join-Path $McieLogs 'office365.ini'
$exeWord = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe' -ErrorAction SilentlyContinue).'(default)')".Trim().Trim('"')
$officeRate = @($results | Where-Object { $_.Etape -eq 'Office 365' } | Select-Object -Last 1 | Where-Object { -not $_.Ok }).Count -gt 0   # deja dans le rapport
if (-not $surPlace -and $a.OFFICE -eq '365' -and -not $officeRate -and $exeWord -and (Test-Path -LiteralPath $exeWord) -and -not (Test-Path $statut365)) {
    Write-McieLog 'Compte Microsoft 365 : attente de la connexion dans Word' ETAPE
    Start-McieEtape 'Compte Microsoft 365 (attente du technicien)'
    $passer365 = Join-Path $McieLogs 'office365-passer.txt'   # ecrit par le bouton « Passer » du bandeau (Progression.cs)
    Remove-Item $passer365 -Force -ErrorAction SilentlyContinue
    $statut = ''; $detail = ''; $lance = $null
    try { Save-McieReprise 1 "$($etat.POWERSHELL)" } catch { Write-McieLog "Reprise automatique indisponible : $_" ERREUR }
    try {
        $limite = (Get-Date).AddHours(2); $limiteReseau = (Get-Date).AddMinutes(10)
        $vu = $false; $relance = $false; $ferme = $null; $sansLicence = $null
        while (-not $statut) {
            $lu = Get-McieCompte365
            if ($lu.Connecte) { $statut = 'CONNECTE'; if ($lance) { Start-Sleep 10 }; break }   # Office finit d'enregistrer le compte
            if (Test-Path $passer365) { $statut = 'PASSE'; $detail = 'passe par le technicien'; break }
            if ((Get-Date) -gt $limite) { $statut = 'DELAI'; $detail = 'pas de connexion au bout de 2 h'; break }
            if (-not $lance) {
                if (Test-McieInternet) {
                    Set-McieProgression 96 96 'Connectez-vous à votre compte Microsoft 365 dans la fenêtre Office' 'office'
                    Start-Sleep 2   # l'ecran de progression se reduit en un bandeau : il ne cache pas Word
                    Start-McieCommeClient $exeWord   # droits normaux, comme quand le client ouvre Word
                    $lance = Get-Date
                }
                # Sans ecran de progression, personne ne verrait la demande
                elseif ((Get-Date) -gt $limiteReseau -or -not $ecranProgression -or $ecranProgression.HasExited) { $statut = 'SANS_INTERNET'; $detail = 'pas d''Internet'; break }
                else { Set-McieProgression 96 96 'Pas d''Internet : branchez un câble pour connecter Microsoft 365' 'office' }
            } elseif (Get-Process WINWORD -ErrorAction SilentlyContinue) {
                $vu = $true; $ferme = $null
                # Compte connecte, mais toujours pas de licence au bout d'une minute (pas d'abonnement, ou d'un autre type) : le bandeau le dit
                if (-not ($lu.Comptes -and -not $lu.Licences)) { $sansLicence = $null }
                elseif (-not $sansLicence) { $sansLicence = Get-Date }
                elseif (((Get-Date) - $sansLicence).TotalSeconds -ge 60) { Set-McieProgression 96 96 'Compte connecté, mais sans licence Microsoft 365' 'office' }
            }
            elseif ($vu) {
                # Word ferme : la licence peut encore s'ecrire quelques secondes, puis l'installation continue
                if (-not $ferme) { $ferme = Get-Date } elseif (((Get-Date) - $ferme).TotalSeconds -ge 15) { $statut = 'FERME'; $detail = 'Word ferme sans connexion'; break }
            } elseif (-not $relance) {
                if (((Get-Date) - $lance).TotalSeconds -ge 90) {
                    Write-McieLog 'Compte Microsoft 365 : Word ne s''est pas ouvert, deuxieme essai' ERREUR
                    # Encore par l'explorateur : lance directement, Word serait administrateur, et la connexion au compte peut y echouer
                    try { Start-McieCommeClient $exeWord } catch { Start-Process -FilePath $exeWord -ErrorAction SilentlyContinue }
                    $relance = Get-Date
                }
            } elseif (((Get-Date) - $lance).TotalMinutes -ge 15) { $statut = 'ERREUR'; $detail = 'Word ne s''est pas ouvert'; break }
            # Toujours rien (Office peut finir une mise a jour avant d'ouvrir Word) : le technicien peut l'ouvrir lui-meme, 15 min au plus
            elseif (((Get-Date) - $relance).TotalSeconds -ge 90) { Set-McieProgression 96 96 'Word ne s''ouvre pas : ouvrez-le depuis le bureau' 'office' }
            Start-Sleep 2
        }
    } catch { $statut = 'ERREUR'; $detail = "$_" }
    $c = $null
    try {
        if ($lance) { Set-McieProgression 96 96 'Fermeture de Word' 'reglage'; Close-McieWord }   # seulement le Word ouvert ici
        $c = Get-McieCompte365   # lu apres la fermeture : le technicien a pu se connecter puis fermer Word lui-meme
        $adresse = if ($c.Adresses) { $c.Adresses -join ', ' } else { 'adresse non lue' }
        # Licence la : Office est active, meme si le compte n'a pas pu etre lu (le technicien a alors ferme Word ou passe lui-meme)
        if ($c.Licences) { $statut = 'CONNECTE'; $detail = $(if ($c.Comptes) { "compte connecte ($adresse)" } else { 'Office active (licence Microsoft 365), adresse du compte non lue' }) }
        else {
            if ($statut -eq 'CONNECTE') { $statut = 'FERME' }   # licence disparue entre-temps
            if ($c.Comptes) { $detail = "compte $adresse connecte, mais sans licence Microsoft 365 ; $detail" }
        }
    } catch { $statut = 'ERREUR'; $detail = "$detail $_".Trim() }
    try {
        if ("$((Get-LocalUser -Name $env:USERNAME -ErrorAction Stop).PrincipalSource)" -eq 'MicrosoftAccount') {
            Write-McieLog 'Compte Windows lie au compte Microsoft pendant la connexion a Office : son mot de passe sera demande a l''ouverture de session' ERREUR
        }
    } catch { }
    @("STATUT=$statut", "COMPTE=$(if ($statut -eq 'CONNECTE' -and $c.Adresses) { $adresse })", "DETAIL=$detail", "DATE=$(Get-Date -Format 'dd/MM/yyyy HH:mm')") | Set-Content $statut365 -Encoding UTF8
    Remove-Item $passer365 -Force -ErrorAction SilentlyContinue
    Add-Action 'Compte Microsoft 365' ($statut -ne 'ERREUR') $(if ($statut -eq 'CONNECTE') { $detail } else { "non connecte, a faire par le client : $detail" })
}
# Office 2021 : cle donnee au debut mais pas entree, faute d'Internet a l'etape Reseau. answers.ini, seul endroit ou elle est gardee, est efface
# a la fin : elle est posee maintenant, et activee si Internet est revenu entre-temps (cable branche pendant l'installation)
if (-not $surPlace -and $a.OFFICE -eq '2021' -and $cleOffice -and @($results | Where-Object { $_.Etape -eq 'Cle Office 2021' } | Select-Object -Last 1 | Where-Object { -not $_.Ok -and $_.Detail -like 'pas d''Internet*' }).Count) {
    Set-McieProgression 96 96 'Clé Office 2021'
    $enLigneFin = Test-McieInternet
    $raison = try { if ($enLigneFin) { Set-McieCleOffice $cleOffice } else { Set-McieCleOffice $cleOffice -SansActiver } } catch { "$_" }
    if (-not $enLigneFin -and -not $raison) { $raison = 'cle entree, pas d''Internet : activer avec Internet dans Word, Fichier > Compte' }
    Add-Action 'Cle Office 2021' (-not $raison) $(if ($raison) { $raison } else { 'Entree et activee a la fin (Internet revenu)' })
}

# ---------------------------------------------------------------- 10 c. Fenetre PowerShell administrateur pour le technicien (avant le transfert, demande de Val)
# Seulement si la case a ete cochee au debut. Vide, sur toutes les editions. L'installation attend qu'elle soit fermee, puis fait la verification et le rapport.
# Si le PC est redemarre depuis cette fenetre, l'installation se termine toute seule ensuite, sans la rouvrir.
if ($a.POWERSHELL -eq 'OUI' -and $etat.POWERSHELL -ne 'fait') {
    Write-McieLog 'Fenetre PowerShell administrateur : attente de sa fermeture' ETAPE
    try {
        Save-McieReprise 1 'fait'; $etat.POWERSHELL = 'fait'   # un redemarrage plus loin (10 bis) ne la rouvre pas
        Set-McieProgression 96 96 'Fermez la fenêtre PowerShell quand vous avez terminé.' 'powershell'
        Start-McieEtape 'Fenêtre PowerShell (attente du technicien)'
        Start-Sleep 2   # l'ecran de progression se reduit en un bandeau
        $fenetre = Start-Process powershell.exe -Verb RunAs -WorkingDirectory "$env:SystemRoot\System32" -PassThru -ErrorAction Stop
        $fenetre.WaitForExit()
        Add-Action 'Fenetre PowerShell' $true 'Ouverte en administrateur, puis fermee'
    } catch { Add-Action 'Fenetre PowerShell' $false "$_" }
}

# ---------------------------------------------------------------- 10 d. Transfert de donnees d'un ancien disque
# Seulement si la case a ete cochee au debut. L'utilitaire s'ouvre sur le bureau, dans la session du compte installe ; l'installation attend qu'il
# soit ferme (transfert fait, ou « Ne pas faire de transfert »), puis fait la verification et le rapport. Son resultat (transfert.ini) est lu par
# Verify.ps1, donc il est dans le rapport et dans ce qui part a GLPI. Deja fait avant un redemarrage : pas relance.
$statutTransfert = Join-Path $McieLogs 'transfert.ini'
$exeTransfert = Join-Path $McieRoot 'Transfert\MCIE-Transfert.exe'
if ($a.TRANSFERT -eq 'OUI' -and -not (Test-Path $statutTransfert)) {
    Write-McieLog 'Transfert de donnees : attente du technicien' ETAPE
    try {
        if (-not (Test-Path $exeTransfert)) { throw "MCIE-Transfert.exe absent de la cle : refaire la cle avec MCIE-CLE" }
        Save-McieReprise 1 $(if ($a.POWERSHELL -eq 'OUI') { 'fait' } else { "$($etat.POWERSHELL)" })
        Set-McieProgression 96 96 'Transfert de données : fermez l''utilitaire quand vous avez terminé.' 'transfert'
        Start-McieEtape 'Transfert de données (attente du technicien)'
        Start-Sleep 2   # l'ecran de progression se reduit en un bandeau
        $p = Start-Process $exeTransfert -ArgumentList "/installation /statut `"$statutTransfert`" /destination `"$env:USERPROFILE`" /journal `"$McieLogs`"" -Verb RunAs -PassThru -ErrorAction Stop
        $p.WaitForExit()
        $t = Read-McieIni $statutTransfert
        switch ("$($t.STATUT)") {
            'FAIT'    { Add-Action 'Transfert de donnees' $true "$($t.TAILLE) depuis $($t.SOURCE) : $($t.ELEMENTS) ($($t.FICHIERS))" }
            'IGNORE'  { Add-Action 'Transfert de donnees' $true "Non fait : $($t.DETAIL)" }
            'ANNULE'  { Add-Action 'Transfert de donnees' $false "Arrete par le technicien apres $($t.TAILLE)" }
            'ERREURS' { Add-Action 'Transfert de donnees' $false "$($t.ERREURS) erreur(s), $($t.TAILLE) copies : $($t.DETAIL)" }
            default   { Add-Action 'Transfert de donnees' $false 'L''utilitaire s''est ferme sans donner de resultat' }
        }
    } catch {
        Add-Action 'Transfert de donnees' $false "$_"
        if (-not (Test-Path $statutTransfert)) { @('STATUT=ERREURS', "DETAIL=$_") | Set-Content $statutTransfert -Encoding UTF8 }
    }
}

# ---------------------------------------------------------------- 10 bis. Fin de la derniere recherche de mises a jour, apres les etapes du technicien
# Faite en arriere-plan depuis le point de restauration, pendant les etapes du technicien. Rien a installer : c'est fini. Sinon, ou si elle n'a pas abouti : recherche et installation ici.
if ($majVerifiees) {
    Set-McieProgression 96 96 'Dernière recherche de mises à jour et de pilotes'
    Start-McieEtape 'Mises à jour : dernière recherche'
    $utiles = { -not $_.Bloquee -and -not $_.Defender -and ($_.Importante -or $_.Essais -lt 2) }   # Defender : a part (9 bis)
    $fond = $null
    try {
        $r = Wait-McieAPart $recherche 240
        if (-not $r.Fini) { throw 'pas finie au bout de 4 minutes' }
        $fond = @($r.Sortie -split "`r?`n" | Where-Object { "$_" -like '{*' })[-1] | ConvertFrom-Json
    } catch { Write-McieLog "Derniere recherche en arriere-plan : $_" }
    $rien = $fond -and $fond.Facultatifs -eq 'oui' -and -not @($fond.Liste | Where-Object $utiles)
    try {
        for ($i = 1; $i -le 3; $i++) {
            $toutes = @(if ($rien) { $fond.Liste } else { Find-McieMaj })
            $aFaire = @($toutes | Where-Object $utiles)
            if (-not $aFaire) { break }
            Stop-McieDefender $defender -1   # Windows n'installe qu'une mise a jour a la fois
            $r = Install-McieListe $aFaire 96 96
            Add-Action 'Mises a jour Windows et pilotes (derniere recherche)' ($r.Echecs.Count -eq 0) ("{0} installee(s) sur {1} : {2}" -f $r.Installees, $aFaire.Count, (@($aFaire | ForEach-Object Titre) -join ' / '))
            if ($r.Redemarrage) { Restart-McieInstallation }
            Update-MciePageMaj
        }
        $majRestantes = @($toutes | Where-Object { $_.Importante -and -not $_.DejaInstallee } | ForEach-Object Titre)
        $majReposees = @($toutes | Where-Object { $_.Importante -and $_.DejaInstallee } | ForEach-Object Titre)
        if ($rien) { $Global:McieFacultatifs = 'oui'; Save-McieEtatMaj ([datetime]$fond.Date) } else { Save-McieEtatMaj }
    } catch { Write-McieLog "Derniere recherche de mises a jour : $_" ERREUR }
}

# ---------------------------------------------------------------- 10 ter. Redemarrage encore en attente a la toute fin (demande de Val, 30/12)
# Une mise a jour, un pilote, Defender ou Office peut encore attendre un redemarrage : sans lui, Windows Update montrerait « Redemarrage requis »
# chez le client. Le PC redemarre alors avant le rapport ; a la reprise, la derniere recherche de mises a jour est refaite (10 bis). Deux fois
# au plus : ensuite le rapport le signale. Les etapes du technicien ne sont pas refaites (leurs resultats sont deja notes).
function Get-McieRedemarrageAttendu {
    $raisons = @()
    try { if ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired) { $raisons += 'Windows Update' } } catch { }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $raisons += 'composants de Windows' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $raisons += 'mises a jour' }
    return ($raisons | Select-Object -Unique) -join ', '
}
$fichierRedemFin = Join-Path $McieLogs 'redemarrage-fin.txt'
$attenteFin = Get-McieRedemarrageAttendu
if ($attenteFin) {
    $toursFin = 0; [void][int]::TryParse("$(Get-Content -LiteralPath $fichierRedemFin -ErrorAction SilentlyContinue)".Trim(), [ref]$toursFin)
    if ($toursFin -lt 2) {
        Set-Content -LiteralPath $fichierRedemFin ($toursFin + 1) -Encoding ASCII
        Write-McieLog "Redemarrage en attente a la fin ($attenteFin) : le PC redemarre avant le rapport" ETAPE
        Restart-McieInstallation
    }
    Add-Action 'Redemarrage en attente' $false "Windows demande encore un redemarrage ($attenteFin) apres deux redemarrages : redemarrer le PC une fois de plus"
}

# ---------------------------------------------------------------- 11. Nettoyage
Set-McieProgression 96 97 'Finalisation'
Start-McieEtape 'Finalisation'
# PC coupe pendant la derniere minute : tout est installe, la session suivante fait seulement le rapport
$suite = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSScriptRoot\Verify.ps1`" -Open"
try { Set-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Action $suite -ErrorAction Stop | Out-Null }
catch { Unregister-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Confirm:$false -ErrorAction SilentlyContinue }
Remove-Item $fichierEtat -Force -ErrorAction SilentlyContinue
Clear-McieSecrets $surPlace
# Lanceur de la cle inutile sur le PC (et il pourrait etre pris pour la cle lors d'une reinstallation)
Remove-Item (Join-Path $McieRoot 'WinPE') -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $McieRoot 'Installeurs'), (Join-Path $McieRoot 'GLPI'), (Join-Path $McieRoot 'Transfert'), $McieEssaisMaj, (Join-Path $McieLogs 'precharge.txt'), (Join-Path $McieLogs 'precharge-fait.txt'), (Join-Path $McieLogs 'feu-vert.txt') -Recurse -Force -ErrorAction SilentlyContinue
if ($surPlace) {
    icacls.exe $McieRoot /reset /T /C /Q 2>&1 | Out-Null   # dossier reserve aux administrateurs pendant la migration
    Remove-Item (Join-Path $McieRoot 'MISE-A-NIVEAU-WIN11.exe'), (Join-Path $McieRoot 'MiseANiveau') -Recurse -Force -ErrorAction SilentlyContinue
}
# Raccourci Edge recree par une mise a jour d'Edge pendant les mises a jour
if (-not $surPlace) { Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk', (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue }
# Applications Windows revenues pendant l'installation : Office 365 ramene le nouvel Outlook. A part, 5 minutes au plus : le service des
# applications attend la fin de ce que le Microsoft Store installe ou met a jour au meme moment. Ce qui reste est dans le rapport.
if (-not $surPlace) {
    $r = Start-McieAPart -Common -Secondes 300 -Code {
        foreach ($p in @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object { $McieAppsRetirees -contains $_.Name })) {
            try {
                Get-AppxProvisionedPackage -Online | Where-Object DisplayName -eq $p.Name | Remove-AppxProvisionedPackage -Online -AllUsers -ErrorAction Stop | Out-Null
                Remove-AppxPackage -AllUsers -Package $p.PackageFullName -ErrorAction Stop; Write-McieLog "Retire de nouveau : $($p.Name)"
            } catch { Write-McieLog "Retrait $($p.Name) : $_" ERREUR }
        }
    }
    if (-not $r.Fini) { Write-McieLog 'Retrait des applications Windows revenues : arrete au bout de 5 min (Windows occupe)' ERREUR }
}
# Options de performances et mise en veille
Set-McieEffets
Set-McieVeille
# Messages de « Sécurité et maintenance » : toutes les cases decochees (Interface.ps1), et pas de notification de sa part
Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.SecurityAndMaintenance' 'Enabled' 0
# Mise a niveau : apres un redemarrage des mises a jour, Windows peut rouvrir la session du client toute seule mais verrouillee (mot de passe).
# Les reglages qui suivent se font a l'ecran : on attend qu'elle soit ouverte (30 min au plus, puis on essaie quand meme)
if ($surPlace) {
    $sessionPs = (Get-Process -Id $PID).SessionId; $limite = (Get-Date).AddMinutes(30)
    while ((Get-Process LogonUI -ErrorAction SilentlyContinue | Where-Object SessionId -eq $sessionPs) -and (Get-Date) -lt $limite) {
        Set-McieProgression 97 97 "Ouvrez la session « $($a.UTILISATEUR) » pour terminer les réglages."; Start-Sleep 5
    }
}
Set-McieProgression 97 97 'Réglage de « Sécurité et maintenance »' 'reglage'
$r = Invoke-McieInterface 'Messages' 240
Add-Action 'Messages de securite et maintenance' $r.Ok $r.Detail
# Chrome : deja regle pendant Office, sauf s'il n'y avait pas encore Internet
Set-McieChromePret -Dernier
# Adobe Reader pour les .pdf, si Windows n'a pas pris le choix fait pendant l'installation. Mise a niveau : le choix du client reste.
if (-not $surPlace -and (Get-McieProgIdAdobe) -and (Get-McieProgId '.pdf') -ne (Get-McieProgIdAdobe)) {
    Set-McieProgression 97 97 'Réglage du lecteur PDF' 'reglage'
    $r = Invoke-McieInterface 'Pdf' 120
    Add-Action 'Lecteur PDF' $r.Ok $r.Detail
}
Set-McieProgression 97 97 'Finalisation'
Remove-Item (Join-Path $PSScriptRoot 'Interface.ps1'), (Join-Path $PSScriptRoot 'Pilotes.ps1'), (Join-Path $PSScriptRoot 'Envoi-GLPI.ps1') -Force -ErrorAction SilentlyContinue   # plus utiles : ne restent pas chez le client
$veille = Get-McieVeille
Add-Action 'Mise en veille' (-not $veille) $(if ($veille) { "Encore active : $veille" } else { 'Jamais, sur secteur et sur batterie' })
# Mise a niveau d'un PC professionnel : ce reglage reste celui du client
if (-not $surPlace -or $cfg.EDITION -eq 'Famille') {
    try { Set-McieDemarrage; Add-Action 'Demarrage et recuperation' $true 'Pas de liste au demarrage, pas de redemarrage automatique, pas de fichier de vidage' }
    catch { Add-Action 'Demarrage et recuperation' $false "$_" }
}
# Icones toujours visibles a cote de l'heure
$heure = @(Get-McieIconesHeure)
# Mise a niveau : l'Aide MCIE vient d'etre installee, son icone ne s'ouvrirait qu'a la prochaine ouverture de session
$exeAide = Join-Path $env:ProgramFiles 'MCIE Aide\MCIE-Aide.exe'
if (($heure | Where-Object Nom -eq 'Aide MCIE') -and (Test-Path $exeAide) -and -not (Get-Process MCIE-Aide -ErrorAction SilentlyContinue)) { Start-McieCommeClient $exeAide '/barre' }
$vues = @(Show-McieIconesHeure $heure)
$absentes = @($heure | Where-Object { $vues -notcontains $_.Nom } | ForEach-Object Nom)
if ($heure) { Add-Action "Icones a cote de l'heure" ($absentes.Count -eq 0) ($(if ($absentes) { "Pas encore apparues : $($absentes -join ', ') (Parametres > Personnalisation > Barre des taches)" } else { $vues -join ', ' })) }
$results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------- 12. Verification + rapport (a la toute fin)
Write-McieLog 'Verification finale' ETAPE
if ($defender -and -not $defender.Vu) { Set-McieProgression 97 98 'Fin de la mise à jour de Microsoft Defender'; Stop-McieDefender $defender 120 }
# Point de restauration pas fini a temps : Windows a pu le terminer depuis
if (@($results | Where-Object Etape -eq 'Point de restauration')[-1].Detail -like '*pas termine en*') {
    $lecture = Get-McieRestaurations 60
    if (@($lecture.Points | Where-Object Description -eq $cfg.POINT_RESTAURATION)) { Add-Action 'Point de restauration' $true "$($cfg.POINT_RESTAURATION) (termine par Windows apres le delai)" }
}
$results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8   # Defender et point de restauration ci-dessus : lus par Verify.ps1
if ($enLigne) { Set-McieProgression 97 98 'Lecture de l''identifiant AnyDesk'; [void](Get-McieAnyDesk 90) }
Set-McieProgression 98 99 'Vérification finale'
Start-McieEtape '#FIN'
# Une seule icone par logiciel ou dossier au bureau (transfert de donnees, raccourcis recopies...) avant le rapport ; refait au rangement des icones
try { $doublons = Remove-McieDoublonsBureau; if ($doublons) { Add-Action 'Icones en double' $true "$doublons retiree(s) du bureau (voir mcie.log)"; $results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8 } }
catch { Write-McieLog "Icones en double : $_" ERREUR }
& "$PSScriptRoot\Verify.ps1"
if ($cfg.EDITION -eq 'Famille') { Remove-McieWifi $cfg.WIFI_SSID }   # plus besoin d'Internet : le PC part chez le client sans le Wi-Fi de l'atelier
# Icones rangees en dernier : la resolution de l'ecran est definitive. Mise a niveau : les icones du client restent ou elles sont, seules celles
# ajoutees (Ce PC, Documents, Telechargements, Corbeille, nos logiciels) sont rangees de la meme facon, sur des places libres (releve fait sous Windows 10)
$releveBureau = Join-Path $McieLogs 'bureau-avant.txt'
if (-not $surPlace -or (Test-Path -LiteralPath $releveBureau)) {
    $p = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList ("-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\Icones.ps1`"" + $(if ($surPlace) { " -Avant `"$releveBureau`"" }))
    [void]$p.WaitForExit(60000)
}
# Apres le rangement : PC coupe pendant celui-ci, la tache (Verify.ps1 -Open) refait le rapport puis le rangement a la session suivante
Unregister-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Confirm:$false -ErrorAction SilentlyContinue
Set-McieProgression 100 100 'Terminé'
Start-Sleep 4   # l'ecran de progression se ferme, puis le rapport s'ouvre
$rapport = Get-ChildItem $McieLogs -Filter 'Rapport-MCIE-*.html' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if ($rapport) {
    # Ouvert dans Chrome, sinon dans Edge : apres une mise a niveau, Windows demanderait d'abord avec quel programme ouvrir le fichier
    $nav = 'chrome.exe', 'msedge.exe' | ForEach-Object { "$((Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$_" -ErrorAction SilentlyContinue).'(default)')".Trim('"') } |
        Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if ($nav) { Start-McieCommeClient $nav "`"$($rapport.FullName)`"" } else { Start-Process $rapport.FullName }
}
# Windows n'a pas pris Chrome ou Adobe par defaut : page des parametres ouverte, il reste un clic a faire
$aChoisir = @()
if ((Test-McieInstalle 'Google Chrome') -and (Get-McieReg 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' 'ProgId') -ne 'ChromeHTML') { $aChoisir += 'Google Chrome' }
if ((Get-McieProgIdAdobe) -and (Get-McieProgId '.pdf') -ne (Get-McieProgIdAdobe)) {
    $aChoisir += Get-McieNomAdobe
}
if ($aChoisir -and -not $surPlace) {   # mise a niveau : les programmes par defaut du client restent
    $page = if ($aChoisir.Count -eq 1) { "?registeredAppMachine=$([Uri]::EscapeDataString($aChoisir[0]))" } else { '' }   # les deux : page generale
    Start-Process "ms-settings:defaultapps$page" -ErrorAction SilentlyContinue
}
Stop-Transcript | Out-Null
