# Premiere ouverture de session : apparence, sauvegarde, applications et Office depuis la cle (hors ligne),
# puis reseau rallume, TOUTES les mises a jour Windows et pilotes installees (avec redemarrages si besoin),
# point de restauration, nettoyage, et rapport de verification a la toute fin.
# -Reprise : relance apres un redemarrage des mises a jour (tache planifiee MCIE-Suite-Installation).
param([switch]$Reprise)
. "$PSScriptRoot\Common.ps1"
$Host.UI.RawUI.WindowTitle = 'MCIE - Finalisation de l''installation (ne pas fermer)'
# Une seule instance (la tache planifiee et une relance de Windows pourraient se croiser)
$verrou = New-Object Threading.Mutex($false, 'Global\MCIE-PostInstall')
if (-not $verrou.WaitOne(0)) { exit }
Start-Transcript -Path (Join-Path $McieLogs 'postinstall.log') -Append | Out-Null

$a   = Get-McieAnswers
$cfg = Get-McieConfig
$pc  = "$($a.NOMPC)".ToUpper()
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
# Bareme : compte/apparence 0-2, protection 2-4, applications 4-10, Office 10-40, bureau 40-42,
# reseau 42-45, mises a jour Windows et pilotes 45-93, point de restauration 93-96, verification 96-100.
$fichierProgression = Join-Path $McieLogs 'progression.txt'
function Set-McieProgression([int]$Pct, [int]$Cible, [string]$Texte, [string]$Mode = '') {
    $Texte = $Texte -replace '\|', '/'
    try { [IO.File]::WriteAllText($fichierProgression, "$Pct|$([Math]::Max($Pct, $Cible))|$Texte|$Mode", [Text.Encoding]::UTF8) } catch { }
}
if ($Reprise) { Set-McieProgression ([int]$etat.PCT) ([int]$etat.PCT + 1) 'Reprise après le redémarrage' }
else { Set-McieProgression 0 2 'Réglages du compte et de l''apparence' }
$ecranProgression = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\Progression.ps1`" -ParentPid $PID"

# Reseau rallume des l'arrivee sur le bureau (coupe par Specialize.ps1 pendant l'installation) : meme si
# la suite echoue, le PC ne reste pas sans reseau. Les mises a jour sont lancees a la fin.
function Enable-McieReseau {
    Set-NetFirewallProfile -All -DefaultOutboundAction NotConfigured -ErrorAction SilentlyContinue
    $fichier = Join-Path $McieRoot 'hors-ligne.txt'
    $noms = @(if (Test-Path $fichier) { Get-Content $fichier | Where-Object { $_ -and -not $_.StartsWith('#') } })
    # Pas de -Physical : une carte desactivee n'y apparait plus
    Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Disabled' -and ($_.HardwareInterface -or $noms -contains $_.Name) } |
        ForEach-Object { Enable-NetAdapter -Name $_.Name -Confirm:$false -ErrorAction SilentlyContinue }
    foreach ($n in $noms) { Enable-NetAdapter -Name $n -Confirm:$false -ErrorAction SilentlyContinue }
    Remove-Item $fichier -Force -ErrorAction SilentlyContinue
}
Enable-McieReseau

function Add-Action($Etape, $Ok, $Detail) {
    $results.Add([pscustomobject]@{ Etape = $Etape; Ok = $Ok; Detail = $Detail })
    Write-McieLog "$Etape : $Detail" ($(if ($Ok) { 'OK' } else { 'ERREUR' }))
}

if (-not $Reprise) {   # ===== Premiere ouverture de session (pas apres un redemarrage des mises a jour)

# ---------------------------------------------------------------- 0. Compte (cree sans mot de passe par unattend.xml)
try {
    $user = $a.UTILISATEUR
    if ($a.MOTDEPASSE) {
        Set-LocalUser -Name $user -Password (ConvertTo-SecureString $a.MOTDEPASSE -AsPlainText -Force) -ErrorAction Stop
        Add-Action 'Mot de passe du compte' $true "Mot de passe defini pour $user"
    }
    Set-LocalUser -Name $user -PasswordNeverExpires $true -ErrorAction Stop
} catch { Add-Action 'Mot de passe du compte' $false "$_" }

# ---------------------------------------------------------------- 0 bis. Deuxieme compte administrateur (secours)
if ($cfg.COMPTE_ADMIN2 -and $cfg.MDP_ADMIN2) {
    try {
        $nom2 = $cfg.COMPTE_ADMIN2
        $mdp2 = ConvertTo-SecureString $cfg.MDP_ADMIN2 -AsPlainText -Force
        if (Get-LocalUser -Name $nom2 -ErrorAction SilentlyContinue) {
            Set-LocalUser -Name $nom2 -Password $mdp2 -ErrorAction Stop
        } else {
            New-LocalUser -Name $nom2 -Password $mdp2 -FullName $nom2 -Description 'Compte administrateur de secours MCIE' -ErrorAction Stop | Out-Null
        }
        Set-LocalUser -Name $nom2 -PasswordNeverExpires $true -ErrorAction SilentlyContinue
        # Membre des Administrateurs (groupe par SID, independant de la langue)
        if (-not (Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match "\\$([regex]::Escape($nom2))$" })) {
            Add-LocalGroupMember -SID 'S-1-5-32-544' -Member $nom2 -ErrorAction Stop
        }
        Add-Action "Compte administrateur $nom2" $true 'Cree, membre des Administrateurs'
    } catch { Add-Action "Compte administrateur $($cfg.COMPTE_ADMIN2)" $false "$_" }
}

# ---------------------------------------------------------------- 0. Nom du PC
$pc = $a.NOMPC.ToUpper()
if ($env:COMPUTERNAME -ne $pc) {
    Rename-Computer -NewName $pc -Force -ErrorAction SilentlyContinue
    Add-Action 'Nom du PC' $true "Renomme en $pc (effectif apres redemarrage)"
}

# ---------------------------------------------------------------- 1. Apparence
Write-McieLog 'Apparence' ETAPE
$wallDir = 'C:\Windows\Web\Wallpaper\MCIE'
New-Item -ItemType Directory -Force -Path $wallDir | Out-Null
$logo = Join-Path $wallDir 'logo-mcie-07.jpg'
Copy-Item (Join-Path $McieRoot 'Assets\logo-mcie-07.jpg') $logo -Force

# Arriere-plan : LOGO MCIE 07, centre, fond noir.
# Applique aussi a la fin du script : a la premiere ouverture de session, Windows applique son theme
# en meme temps que ce script et remet le fond en "Remplir" (WallpaperStyle 10).
function Set-McieWallpaper {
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

# Couleurs : mode personnalise, Windows sombre + applications sombres
$pers = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
Set-McieReg $pers 'SystemUsesLightTheme' 0
Set-McieReg $pers 'AppsUseLightTheme' 0

# Ecran de verrouillage : LOGO MCIE 07, sans Windows a la une
$csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
Set-McieReg $csp 'LockScreenImagePath' $logo String
Set-McieReg $csp 'LockScreenImageUrl' $logo String
Set-McieReg $csp 'LockScreenImageStatus' 1
$cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
Set-McieReg $cdm 'RotatingLockScreenEnabled' 0
Set-McieReg $cdm 'RotatingLockScreenOverlayEnabled' 0
# Pas d'ecran "Finissons de configurer votre appareil" ni de bienvenue apres les mises a jour et redemarrages
Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0
Set-McieReg $cdm 'SubscribedContent-310093Enabled' 0
Add-Action 'Apparence' $true 'Fond d''ecran centre, mode sombre, ecran de verrouillage'

# Effets visuels : "Parametres personnalises" comme sur la capture
Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 3
foreach ($e in $McieSpiBool.GetEnumerator()) {
    [void][McieSpi]::SystemParametersInfo($e.Value.Set, 0, [IntPtr][int]$e.Value.Value, 3)
}
[void][McieSpi]::SystemParametersInfo(0x0025, 0, [IntPtr]::Zero, 3)  # contenu des fenetres pendant deplacement : non
[void][McieSpi]::SystemParametersInfo(0x004B, 1, [IntPtr]::Zero, 3)  # lisser les polices : oui
$anim = New-Object McieSpi+ANIMATIONINFO
$anim.cbSize = 8; $anim.iMinAnimate = 0                               # animer reduction/agrandissement : non
[void][McieSpi]::SystemParametersInfo(0x0049, 8, [ref]$anim, 3)
Set-McieReg 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' '0' String
$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
Set-McieReg $adv 'TaskbarAnimations' 0      # animations barre des taches : non
Set-McieReg $adv 'ListviewAlphaSelect' 0    # rectangle de selection translucide : non
Set-McieReg $adv 'ListviewShadow' 1         # ombres nom des icones du bureau : oui
Set-McieReg $adv 'IconsOnly' 0              # miniatures au lieu d'icones : oui
Set-McieReg 'HKCU:\Software\Microsoft\Windows\DWM' 'EnableAeroPeek' 1             # Peek : oui
Set-McieReg 'HKCU:\Software\Microsoft\Windows\DWM' 'AlwaysHibernateThumbnails' 0  # miniatures barre des taches : non
Add-Action 'Effets visuels' $true 'Parametres personnalises appliques'

# Assistance a distance : desactivee
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance' 'fAllowToGetHelp' 0
Add-Action 'Assistance a distance' $true 'Desactivee'

# Barre des taches : recherche en grand champ. Bureau : Ce PC, Documents, Telechargements seulement.
Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 2
$icones = @{
    '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = 0   # Ce PC
    '{d3162b92-9365-467a-956b-92703aca08af}' = 1   # Documents : remplace par un raccourci (plus bas)
    '{088e3905-0323-4b02-9826-5d99428e115f}' = 1   # Telechargements : remplace par un raccourci (plus bas)
    '{645FF040-5081-101B-9F08-00AA002F954E}' = 1   # Corbeille
    '{59031a47-3f72-44a7-89c5-5595fe6b30ee}' = 1   # Dossier utilisateur
    '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}' = 1   # Reseau
    '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}' = 1   # Panneau de configuration
    '{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}' = 1   # Galerie
    '{f874310e-b6b7-47dc-bc84-b9e6b38f5903}' = 1   # Accueil
    '{2cc5ca98-6485-489a-920e-b3e88a6ccce3}' = 1   # "En savoir plus sur cette image"
}
foreach ($k in $icones.Keys) { Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel' $k $icones[$k] }
Add-Action 'Bureau et barre des taches' $true 'Recherche en grand, icones Ce PC / Documents / Telechargements'

# Barre des taches : seulement l'Explorateur (epingles par defaut retirees, Taskview / Copilot / Chat masques)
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
        $l = $wsh.CreateShortcut((Join-Path $bureau "$($r.Nom).lnk"))
        $l.TargetPath = $r.Cible; $l.IconLocation = "%SystemRoot%\System32\$($r.Icone)"; $l.Save()
    }
    Add-Action 'Raccourcis du bureau' $true 'Ce PC, Documents, Telechargements ; barre des taches : Explorateur seul'
} catch { Add-Action 'Raccourcis du bureau' $false "$_" }

# ---------------------------------------------------------------- 2. Protection du systeme
Set-McieProgression 2 4 'Protection du système'
Write-McieLog 'Protection du systeme' ETAPE
try {
    Enable-ComputerRestore -Drive 'C:\' -ErrorAction Stop
    vssadmin Resize ShadowStorage /For=C: /On=C: /MaxSize=$($cfg.PROTECTION_MAX) | Out-Null
    Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 0
    Add-Action 'Protection du systeme' $true "Activee sur C: (max $($cfg.PROTECTION_MAX))"
} catch { Add-Action 'Protection du systeme' $false "$_" }

# ---------------------------------------------------------------- 3. Activation Windows
if ($cfg.CLE_WINDOWS) {
    cscript //nologo C:\Windows\System32\slmgr.vbs /ipk $cfg.CLE_WINDOWS | Out-Null
    Add-Action 'Activation Windows' $true 'Cle de config.ini installee (activation une fois le reseau rallume)'
}

# ---------------------------------------------------------------- 4. Applications (depuis la cle, sans Internet)
Write-McieLog 'Applications' ETAPE
Set-McieProgression 4 5 'Installation des applications'
$wanted = @(($a.APPS -split '\s+') | Where-Object { $_ })
$apps = Get-McieApps | Where-Object { $wanted -contains $_.Num }
$numApp = 0
foreach ($app in $apps) {
    Write-McieLog "Installation de $($app.Nom)"
    $deApp = 4 + [int](6 * $numApp / [Math]::Max(1, @($apps).Count)); $numApp++
    Set-McieProgression $deApp (4 + [int](6 * $numApp / [Math]::Max(1, @($apps).Count))) "Installation de $($app.Nom) ($numApp/$(@($apps).Count))"
    $exe = if ($app.Type -eq 'fichier') { Join-Path $McieRoot $app.Valeur } else { $null }
    if (-not $exe -or -not (Test-Path $exe)) { Add-Action $app.Nom $false "Installeur absent de la cle : MCIE\$($app.Valeur) (relancer CREER-CLE avec Internet)"; continue }
    if ([IO.Path]::GetExtension($exe) -eq '.msi') {
        $p = Start-Process msiexec.exe -ArgumentList "/i `"$exe`" $($app.Args)" -Wait -PassThru -WindowStyle Hidden
    } elseif ($app.Args) {
        $p = Start-Process $exe -ArgumentList $app.Args -Wait -PassThru -WindowStyle Hidden
    } else { $p = Start-Process $exe -Wait -PassThru }
    Add-Action $app.Nom ($p.ExitCode -in 0, 3010) "installeur de la cle ($(Split-Path $exe -Leaf)) code $($p.ExitCode)"
}

# ---------------------------------------------------------------- 5. Office (depuis la cle, sans Internet)
if ($a.OFFICE -in '365', '2021') {
    Write-McieLog "Office $($a.OFFICE)" ETAPE
    Set-McieProgression 10 12 "Installation d'Office $($a.OFFICE)"
    $odt = Join-Path $McieRoot 'Office\setup.exe'
    $source = Join-Path $McieRoot 'Office'
    try {
        if (-not (Test-Path $odt)) { throw 'setup.exe absent de la cle (relancer CREER-CLE avec Internet)' }
        if (-not (Test-Path (Join-Path $source 'Office\Data'))) { throw 'fichiers Office absents de la cle (relancer CREER-CLE avec Internet)' }
        [xml]$doc = Get-Content (Join-Path $McieRoot "Office\office-$($a.OFFICE).xml")
        $doc.Configuration.Add.SetAttribute('SourcePath', $source)
        if ($a.OFFICE -eq '2021' -and $cfg.CLE_OFFICE2021) { $doc.Configuration.Add.Product.SetAttribute('PIDKEY', $cfg.CLE_OFFICE2021) }
        $xml = Join-Path $env:TEMP 'mcie-office.xml'
        $doc.Save($xml)
        $debutOffice = Get-Date
        $p = Start-Process $odt -ArgumentList "/configure `"$xml`"" -PassThru -WindowStyle Hidden
        # Avancement reel : taille deja installee comparee a la taille attendue (environ 1,6 fois les fichiers sources)
        $attendu = 1.6 * [double]((Get-ChildItem (Join-Path $source 'Office') -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum)
        $dossierOffice = Join-Path $env:ProgramFiles 'Microsoft Office'
        while (-not $p.HasExited) {
            Start-Sleep 10
            $fait = [double]((Get-ChildItem $dossierOffice -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum)
            $f = if ($attendu -gt 0) { [Math]::Min(0.97, $fait / $attendu) } else { 0 }
            Set-McieProgression (10 + [int](30 * $f)) (10 + [int](30 * $f) + 2) ("Installation d'Office $($a.OFFICE) ({0:N1} Go)" -f ($fait / 1GB))
        }
        $p.WaitForExit()
        Add-Action "Office $($a.OFFICE)" ($p.ExitCode -eq 0) ("installe depuis la cle en {0:N0} min, code {1}" -f ((Get-Date) - $debutOffice).TotalMinutes, $p.ExitCode)
        Remove-Item $xml -Force -ErrorAction SilentlyContinue
    } catch { Add-Action "Office $($a.OFFICE)" $false "$_" }
}
# Fichiers d'installation d'Office supprimes du disque (plusieurs Go)
Remove-Item (Join-Path $McieRoot 'Office\Office') -Recurse -Force -ErrorAction SilentlyContinue

# ---------------------------------------------------------------- 6. Bureau
Set-McieProgression 40 42 'Préparation du bureau'
# Redemarrage de l'explorateur pour appliquer l'apparence, puis fond d'ecran remis (voir plus haut)
# Raccourci Edge supprime du bureau (recree par Edge a sa premiere mise a jour)
Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk', (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Sleep 10
Set-McieWallpaper
# Epingles appliquees (Explorateur seul) : verrou de la barre des taches leve, l'utilisateur peut epingler ensuite.
# Les nouveaux comptes gardent la disposition OEM (LayoutXMLPath).
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer' -Name 'LockedStartLayout', 'StartLayoutFile' -ErrorAction SilentlyContinue
$results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8

}   # ===== fin de la premiere ouverture de session

# ---------------------------------------------------------------- 7. Reseau (cable Ethernet)
Write-McieLog 'Reseau et mises a jour' ETAPE
Set-McieProgression 42 43 'Connexion au réseau'
Enable-McieReseau
if (-not $Reprise) {
    $desactivees = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.HardwareInterface -and $_.Status -eq 'Disabled' })
    Add-Action 'Reseau' ($desactivees.Count -eq 0) $(if ($desactivees) { 'Carte(s) encore desactivee(s) : ' + ($desactivees.Name -join ', ') } else { 'Rallume apres l''installation hors ligne' })
}
$pctReseau = if ($Reprise) { [int]$etat.PCT } else { 43 }

# Il faut un cable Ethernet pour les mises a jour (aucun Wi-Fi n'est configure sur un PC neuf).
# Sans cable branche : l'ecran de progression met l'installation en pause et le demande ;
# elle reprend toute seule des que le cable est branche, ou avec "Continuer sans Internet".
function Get-EthernetBranche { @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and $_.MediaType -eq '802.3' }) }
$sansReseau = Join-Path $McieLogs 'sans-reseau.txt'
Remove-Item $sansReseau -Force -ErrorAction SilentlyContinue
$limite = (Get-Date).AddSeconds(20)
while (-not (Get-EthernetBranche) -and (Get-Date) -lt $limite) { Start-Sleep 2 }
# Sans ecran de progression (il ne s'est pas ouvert ou a ete ferme), pas de pause : personne ne verrait la demande
$finAttente = (Get-Date).AddMinutes(30)   # au-dela, l'installation continue sans Internet
while (-not (Get-EthernetBranche) -and -not (Test-Path $sansReseau) -and $ecranProgression -and -not $ecranProgression.HasExited -and (Get-Date) -lt $finAttente) {
    $cartesEth = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object MediaType -eq '802.3')
    $consigne = if ($cartesEth) { "L'installation reprendra automatiquement dès que le câble sera branché." }
                else { "Aucune carte Ethernet n'est reconnue sur ce PC (pilote manquant). Branchez un adaptateur USB-Ethernet, ou continuez sans Internet." }
    Set-McieProgression $pctReseau $pctReseau $consigne 'cable'
    Start-Sleep 2
}
$enLigne = $false
if (Get-EthernetBranche) {
    Set-McieProgression $pctReseau ($pctReseau + 1) 'Connexion à Internet'
    $limite = (Get-Date).AddSeconds(90)
    while (-not $enLigne -and (Get-Date) -lt $limite) {
        $enLigne = [bool](Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object IPv4Connectivity -eq 'Internet')
        if (-not $enLigne) { Start-Sleep 3 }
    }
}
if ($enLigne -and $cfg.CLE_WINDOWS -and -not $Reprise) { cscript //nologo C:\Windows\System32\slmgr.vbs /ato | Out-Null }

# ---------------------------------------------------------------- 8. Mises a jour Windows et pilotes
# Toutes les mises a jour (securite, cumulatives, Defender, .NET) et les pilotes proposes par Windows Update,
# y compris les pilotes "facultatifs". Pas de nouvelle version de Windows (Upgrades) ni de preversions.
# Avancement : recherche 0-5 %, telechargement 5-50 % (au poids), installation 50-100 % (au poids).
function Install-McieMisesAJour([int]$De, [int]$A) {
    $plage = $A - $De
    $p = { param($f) $De + [int]($plage * $f) }
    Set-McieProgression $De (& $p 0.04) 'Recherche des mises à jour Windows et des pilotes'
    $session = New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID = 'MCIE'
    $recherche = $session.CreateUpdateSearcher()
    $resultat = $recherche.Search("IsInstalled=0 and IsHidden=0")
    $upgrades = '3689bdc8-b205-4af4-8d4a-a63924c5e9d5'
    $liste = @(foreach ($u in $resultat.Updates) {
        if ($u.InstallationBehavior.CanRequestUserInput) { continue }
        if (@($u.Categories | Where-Object { $_.CategoryID -eq $upgrades })) { continue }
        if ($u.Type -eq 2 -or -not $u.BrowseOnly) { $u }   # 2 = pilote
    })
    if ($liste.Count -eq 0) { return @{ Nombre = 0; Redemarrage = $false } }
    $poids = @($liste | ForEach-Object { [Math]::Max(1.0, [double]$_.MaxDownloadSize) })
    $total = ($poids | Measure-Object -Sum).Sum
    $titre = { param($u) $t = "$($u.Title)"; if ($t.Length -gt 60) { $t.Substring(0, 57) + '...' } else { $t } }
    # Telechargement, une mise a jour a la fois pour un avancement precis
    $cumul = 0.0
    for ($i = 0; $i -lt $liste.Count; $i++) {
        $u = $liste[$i]
        Set-McieProgression (& $p (0.05 + 0.45 * $cumul / $total)) (& $p (0.05 + 0.45 * ($cumul + $poids[$i]) / $total)) ("Téléchargement des mises à jour ({0}/{1}) : {2}" -f ($i + 1), $liste.Count, (& $titre $u))
        try {
            if (-not $u.EulaAccepted) { $u.AcceptEula() }
            $coll = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$coll.Add($u)
            $dl = $session.CreateUpdateDownloader(); $dl.Updates = $coll; [void]$dl.Download()
        } catch { Write-McieLog "Telechargement $($u.Title) : $_" ERREUR }
        $cumul += $poids[$i]
    }
    # Installation
    $cumul = 0.0; $ok = 0; $echecs = @(); $redemarrage = $false
    for ($i = 0; $i -lt $liste.Count; $i++) {
        $u = $liste[$i]
        Set-McieProgression (& $p (0.5 + 0.5 * $cumul / $total)) (& $p (0.5 + 0.5 * ($cumul + $poids[$i]) / $total)) ("Installation des mises à jour ({0}/{1}) : {2}" -f ($i + 1), $liste.Count, (& $titre $u))
        $cumul += $poids[$i]
        if (-not $u.IsDownloaded) { $echecs += $u.Title; continue }
        $code = $null
        for ($essai = 1; $essai -le 3 -and $null -eq $code; $essai++) {
            try {
                $coll = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$coll.Add($u)
                $inst = $session.CreateUpdateInstaller(); $inst.Updates = $coll
                try { $inst.ForceQuiet = $true } catch { }
                $r = $inst.Install()
                $code = $r.ResultCode
                if ($r.RebootRequired) { $redemarrage = $true }
            } catch { Write-McieLog "Installation $($u.Title) (essai $essai) : $_" ERREUR; Start-Sleep 30 }   # Windows Update occupe
        }
        if ($code -in 2, 3) { $ok++ } else { $echecs += $u.Title }
    }
    return @{ Nombre = $liste.Count; Installees = $ok; Echecs = $echecs; Redemarrage = $redemarrage }
}

$finMaj = 93
if ($enLigne) {
    Start-Service wuauserv -ErrorAction SilentlyContinue
    $deMaj = if ($Reprise) { [Math]::Max(45, [int]$etat.PCT) } else { 45 }
    try {
        do {
            # Chaque tour prend 70 % de ce qui reste jusqu'a 93 % (on ne sait pas d'avance combien de tours il faudra)
            $aMaj = $deMaj + [int](($finMaj - $deMaj) * 0.7)
            $tour++
            $r = Install-McieMisesAJour $deMaj $aMaj
            if ($r.Nombre -eq 0) {
                Add-Action 'Mises a jour Windows' $true "A jour (tour $tour : aucune mise a jour restante)"
            } else {
                Add-Action "Mises a jour Windows (tour $tour)" ($r.Echecs.Count -eq 0) ("{0} installee(s) sur {1}{2}" -f $r.Installees, $r.Nombre, $(if ($r.Echecs) { ' ; echec : ' + ($r.Echecs -join ' / ') } else { '' }))
            }
            $deMaj = $aMaj
            # Des mises a jour ont ete installees sans redemarrage : nouvelle recherche tout de suite (d'autres arrivent souvent)
        } while ($r.Nombre -gt 0 -and $r.Installees -gt 0 -and -not $r.Redemarrage -and $tour -lt 6)

        # Redemarrage necessaire : on redemarre et ce script reprend ici tout seul (6 tours au plus)
        if ($r.Redemarrage -and $tour -lt 6) {
            Set-McieProgression $aMaj $aMaj 'Redémarrage du PC pour terminer les mises à jour' 'redemarrage'
            @("TOUR=$tour", "PCT=$aMaj") | Set-Content $fichierEtat -Encoding ASCII
            $results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8
            # Reprise automatique : ouverture de session automatique (jusqu'au nettoyage final) + tache planifiee
            $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
            Set-McieReg $wl 'AutoAdminLogon' '1' String
            Set-McieReg $wl 'DefaultUserName' $a.UTILISATEUR String
            Set-McieReg $wl 'DefaultDomainName' $pc String
            Set-McieReg $wl 'DefaultPassword' "$($a.MOTDEPASSE)" String
            Remove-ItemProperty -Path $wl -Name 'AutoLogonCount' -ErrorAction SilentlyContinue
            $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Reprise"
            $declencheur = New-ScheduledTaskTrigger -AtLogOn -User $a.UTILISATEUR
            $principal = New-ScheduledTaskPrincipal -UserId $a.UTILISATEUR -LogonType Interactive -RunLevel Highest
            $reglages = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 8)
            Register-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Action $action -Trigger $declencheur -Principal $principal -Settings $reglages -Force | Out-Null
            Write-McieLog "Redemarrage pour les mises a jour (tour $tour)"
            Start-Sleep 3
            Stop-Transcript | Out-Null
            Restart-Computer -Force
            exit
        }
        if ($r.Redemarrage) { Add-Action 'Mises a jour Windows' $false 'Un redemarrage reste necessaire pour finir les mises a jour' }
    } catch { Add-Action 'Mises a jour Windows' $false "Erreur : $_ (Parametres > Windows Update pour terminer)" }
} else {
    # Ouverture de session suivante : la page Windows Update s'ouvre et lance la recherche
    Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' 'MCIE-MisesAJour' 'explorer.exe ms-settings:windowsupdate-action' -ErrorAction SilentlyContinue
    Add-Action 'Mises a jour Windows' $false 'Pas d''Internet : brancher un cable puis Parametres > Windows Update (la page s''ouvrira a la prochaine ouverture de session)'
}

# ---------------------------------------------------------------- 9. Point de restauration (apres les mises a jour)
Write-McieLog 'Point de restauration' ETAPE
Set-McieProgression 93 96 'Création du point de restauration'
try {
    Checkpoint-Computer -Description $cfg.POINT_RESTAURATION -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
    Add-Action 'Point de restauration' $true $cfg.POINT_RESTAURATION
} catch { Add-Action 'Point de restauration' $false "$_" }

# ---------------------------------------------------------------- 10. Nettoyage
Set-McieProgression 96 97 'Finalisation'
Unregister-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Confirm:$false -ErrorAction SilentlyContinue
Remove-Item $fichierEtat -Force -ErrorAction SilentlyContinue
$wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-McieReg $wl 'AutoAdminLogon' '0' String
Remove-ItemProperty -Path $wl -Name 'DefaultPassword', 'AutoLogonCount' -ErrorAction SilentlyContinue
Remove-Item (Join-Path $McieRoot 'answers.ini') -Force -ErrorAction SilentlyContinue   # contenait le mot de passe
# Le mot de passe du compte de secours ne reste pas en clair sur le PC
$cfgPc = Join-Path $McieRoot 'config.ini'
if (Test-Path $cfgPc) { (Get-Content $cfgPc) -replace '^MDP_ADMIN2=.*', 'MDP_ADMIN2=' | Set-Content $cfgPc -Encoding ASCII }
# Lanceur de la cle inutile sur le PC (et il pourrait etre pris pour la cle lors d'une reinstallation)
Remove-Item (Join-Path $McieRoot 'WinPE') -Recurse -Force -ErrorAction SilentlyContinue
# Raccourci Edge recree par une mise a jour d'Edge pendant les mises a jour
Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk', (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue
$results | Export-Csv $actionsCsv -NoTypeInformation -Encoding UTF8

# ---------------------------------------------------------------- 11. Verification + rapport (a la toute fin)
Write-McieLog 'Verification finale' ETAPE
Set-McieProgression 97 99 'Vérification finale'
& "$PSScriptRoot\Verify.ps1"
Set-McieProgression 100 100 'Terminé'
Start-Sleep 4   # l'ecran de progression se ferme, puis le rapport s'ouvre
$rapport = Get-ChildItem $McieLogs -Filter 'Rapport-MCIE-*.html' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if ($rapport) { Start-Process $rapport.FullName }
Stop-Transcript | Out-Null
