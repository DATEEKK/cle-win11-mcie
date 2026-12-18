# Premiere ouverture de session : apparence, sauvegarde, applications et Office depuis la cle (hors ligne),
# point de restauration, puis reseau rallume, mises a jour Windows lancees et rapport de verification.
. "$PSScriptRoot\Common.ps1"
$Host.UI.RawUI.WindowTitle = 'MCIE - Finalisation de l''installation (ne pas fermer)'
Start-Transcript -Path (Join-Path $McieLogs 'postinstall.log') -Append | Out-Null

$a   = Get-McieAnswers
$cfg = Get-McieConfig
$results = [System.Collections.Generic.List[object]]::new()   # journal des actions pour le rapport
# Ecran de progression plein ecran (Progression.ps1) : tout se termine avant que l'utilisateur ait la main
$fichierProgression = Join-Path $McieLogs 'progression.txt'
function Set-McieProgression([int]$Pct, [int]$Cible, [string]$Texte, [string]$Mode = '') {
    try { [IO.File]::WriteAllText($fichierProgression, "$Pct|$Cible|$Texte|$Mode", [Text.Encoding]::UTF8) } catch { }
}
Set-McieProgression 1 8 'Réglages du compte et de l''apparence'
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
Set-McieProgression 8 12 'Protection du système'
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
Set-McieProgression 12 25 'Installation des applications'
$wanted = @(($a.APPS -split '\s+') | Where-Object { $_ })
$apps = Get-McieApps | Where-Object { $wanted -contains $_.Num }
foreach ($app in $apps) {
    Write-McieLog "Installation de $($app.Nom)"
    Set-McieProgression 15 25 "Installation de $($app.Nom)"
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
    Set-McieProgression 25 88 "Installation d'Office $($a.OFFICE) (plusieurs minutes)"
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
        $p = Start-Process $odt -ArgumentList "/configure `"$xml`"" -Wait -PassThru -WindowStyle Hidden
        Add-Action "Office $($a.OFFICE)" ($p.ExitCode -eq 0) ("installe depuis la cle en {0:N0} min, code {1}" -f ((Get-Date) - $debutOffice).TotalMinutes, $p.ExitCode)
        Remove-Item $xml -Force -ErrorAction SilentlyContinue
    } catch { Add-Action "Office $($a.OFFICE)" $false "$_" }
}
# Fichiers d'installation d'Office supprimes du disque (plusieurs Go)
Remove-Item (Join-Path $McieRoot 'Office\Office') -Recurse -Force -ErrorAction SilentlyContinue

# ---------------------------------------------------------------- 6. Point de restauration
Write-McieLog 'Point de restauration' ETAPE
Set-McieProgression 88 93 'Création du point de restauration'
try {
    Checkpoint-Computer -Description $cfg.POINT_RESTAURATION -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
    Add-Action 'Point de restauration' $true $cfg.POINT_RESTAURATION
} catch { Add-Action 'Point de restauration' $false "$_" }

# ---------------------------------------------------------------- 7. Nettoyage
Set-McieProgression 93 93 'Finalisation'
$wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-McieReg $wl 'AutoAdminLogon' '0' String
Remove-ItemProperty -Path $wl -Name 'DefaultPassword', 'AutoLogonCount' -ErrorAction SilentlyContinue
Remove-Item (Join-Path $McieRoot 'answers.ini') -Force -ErrorAction SilentlyContinue   # contenait le mot de passe
# Le mot de passe du compte de secours ne reste pas en clair sur le PC
$cfgPc = Join-Path $McieRoot 'config.ini'
if (Test-Path $cfgPc) { (Get-Content $cfgPc) -replace '^MDP_ADMIN2=.*', 'MDP_ADMIN2=' | Set-Content $cfgPc -Encoding ASCII }
# Lanceur de la cle inutile sur le PC (et il pourrait etre pris pour la cle lors d'une reinstallation)
Remove-Item (Join-Path $McieRoot 'WinPE') -Recurse -Force -ErrorAction SilentlyContinue
$results | Export-Csv (Join-Path $McieLogs 'actions.csv') -NoTypeInformation -Encoding UTF8

# Redemarrage de l'explorateur pour appliquer l'apparence, puis fond d'ecran remis (voir plus haut)
# Raccourci Edge supprime du bureau (recree par Edge a sa premiere mise a jour)
Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk', (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Sleep 10
Set-McieWallpaper
# Epingles appliquees (Explorateur seul) : verrou de la barre des taches leve, l'utilisateur peut epingler ensuite.
# Les nouveaux comptes gardent la disposition OEM (LayoutXMLPath).
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer' -Name 'LockedStartLayout', 'StartLayoutFile' -ErrorAction SilentlyContinue

# ---------------------------------------------------------------- 9. Reseau rallume, puis mises a jour Windows
Write-McieLog 'Reseau et mises a jour' ETAPE
Set-McieProgression 93 97 'Connexion au réseau'
Enable-McieReseau
$desactivees = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.HardwareInterface -and $_.Status -eq 'Disabled' })
Add-Action 'Reseau' ($desactivees.Count -eq 0) $(if ($desactivees) { 'Carte(s) encore desactivee(s) : ' + ($desactivees.Name -join ', ') } else { 'Rallume apres l''installation hors ligne' })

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
    Set-McieProgression 93 93 $consigne 'cable'
    Start-Sleep 2
}
$enLigne = $false
if (Get-EthernetBranche) {
    Set-McieProgression 94 96 'Connexion à Internet'
    $limite = (Get-Date).AddSeconds(90)
    while (-not $enLigne -and (Get-Date) -lt $limite) {
        $enLigne = [bool](Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object IPv4Connectivity -eq 'Internet')
        if (-not $enLigne) { Start-Sleep 3 }
    }
}
Set-McieProgression 96 97 'Lancement des mises à jour Windows'
if ($enLigne -and $cfg.CLE_WINDOWS) { cscript //nologo C:\Windows\System32\slmgr.vbs /ato | Out-Null }
# Recherche lancee dans tous les cas, de trois facons (selon la version de Windows, l'une ou l'autre est
# prise en compte) ; sans Internet, Windows la refait seul des que le PC est connecte.
Start-Service wuauserv, UsoSvc -ErrorAction SilentlyContinue
try { (New-Object -ComObject Microsoft.Update.AutoUpdate).DetectNow() } catch { }
Start-Process UsoClient.exe -ArgumentList 'StartInteractiveScan' -WindowStyle Hidden -ErrorAction SilentlyContinue
if ($enLigne) {
    Start-Process 'ms-settings:windowsupdate-action' -ErrorAction SilentlyContinue   # ouvre Windows Update et clique sur "Rechercher"
    Add-Action 'Mises a jour Windows' $true 'Recherche lancee (Parametres > Windows Update)'
} else {
    # Ouverture de session suivante : la page Windows Update s'ouvre et lance la recherche
    Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' 'MCIE-MisesAJour' 'explorer.exe ms-settings:windowsupdate-action' -ErrorAction SilentlyContinue
    Add-Action 'Mises a jour Windows' $false 'Pas d''Internet : la recherche se relancera a la prochaine ouverture de session (ou Parametres > Windows Update)'
}

# ---------------------------------------------------------------- 10. Verification + rapport
Write-McieLog 'Verification finale' ETAPE
Set-McieProgression 97 99 'Vérification finale'
& "$PSScriptRoot\Verify.ps1" -Open
Set-McieProgression 100 100 'Terminé'
Start-Sleep 4
Stop-Transcript | Out-Null
