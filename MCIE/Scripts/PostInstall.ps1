# Premiere ouverture de session : apparence, sauvegarde, applications, Office, point de
# restauration puis rapport de verification.
. "$PSScriptRoot\Common.ps1"
$Host.UI.RawUI.WindowTitle = 'MCIE - Finalisation de l''installation (ne pas fermer)'
Start-Transcript -Path (Join-Path $McieLogs 'postinstall.log') -Append | Out-Null

$a   = Get-McieAnswers
$cfg = Get-McieConfig
$results = [System.Collections.Generic.List[object]]::new()   # journal des actions pour le rapport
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
    '{d3162b92-9365-467a-956b-92703aca08af}' = 0   # Documents
    '{088e3905-0323-4b02-9826-5d99428e115f}' = 0   # Telechargements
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

# ---------------------------------------------------------------- 2. Protection du systeme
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
    cscript //nologo C:\Windows\System32\slmgr.vbs /ato | Out-Null
    Add-Action 'Activation Windows' $true 'Cle de config.ini installee'
}

# ---------------------------------------------------------------- 4. Internet
Write-McieLog 'Attente de la connexion Internet' ETAPE
$online = $false
for ($i = 0; $i -lt 60 -and -not $online; $i++) {
    try { $online = (Invoke-WebRequest 'http://www.msftconnecttest.com/connecttest.txt' -UseBasicParsing -TimeoutSec 5).Content -match 'Microsoft' } catch { Start-Sleep 10 }
}
Add-Action 'Connexion Internet' $online ($(if ($online) { 'Disponible' } else { 'Absente apres 10 minutes' }))

# ---------------------------------------------------------------- 5. Applications
Write-McieLog 'Applications' ETAPE
$wanted = @(($a.APPS -split '\s+') | Where-Object { $_ })
$apps = Get-McieApps | Where-Object { $wanted -contains $_.Num }

function Get-Winget {
    for ($i = 0; $i -lt 30; $i++) {
        $w = Get-Command winget.exe -ErrorAction SilentlyContinue
        if ($w) { return $w.Source }
        if ($i -eq 0) { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction SilentlyContinue }
        Start-Sleep 10
    }
    return $null
}
# Installeur sur la cle en priorite ; winget seulement pour le type winget ou en secours
function Get-Installeur($app) {
    if ($app.Type -ne 'fichier') { return $null }
    $f = Join-Path $McieRoot $app.Valeur
    if (Test-Path $f) { return $f } else { return $null }
}
$winget = $null
if ($apps | Where-Object { -not (Get-Installeur $_) -and ($_.Type -eq 'winget' -or $_.Winget) }) {
    $winget = Get-Winget
    if ($winget) { & $winget source update --name winget --disable-interactivity | Out-Null }
    else { Add-Action 'winget' $false 'winget introuvable, applis winget non installees' }
}

foreach ($app in $apps) {
    Write-McieLog "Installation de $($app.Nom)"
    $exe = Get-Installeur $app
    $id = if ($app.Type -eq 'winget') { $app.Valeur } else { $app.Winget }
    if ($exe) {
        if ([IO.Path]::GetExtension($exe) -eq '.msi') {
            $p = Start-Process msiexec.exe -ArgumentList "/i `"$exe`" $($app.Args)" -Wait -PassThru
        } elseif ($app.Args) {
            $p = Start-Process $exe -ArgumentList $app.Args -Wait -PassThru
        } else { $p = Start-Process $exe -Wait -PassThru }
        Add-Action $app.Nom ($p.ExitCode -in 0, 3010) "installeur de la cle ($(Split-Path $exe -Leaf)) code $($p.ExitCode)"
    } elseif ($id -and $winget) {
        # --source winget : sinon winget cherche aussi dans le Microsoft Store (msstore), qui echoue
        # souvent juste apres l'installation (0x8A15005E, certificat), et il refuse alors de choisir.
        & $winget install --id $id --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
        $detail = if ($app.Type -eq 'fichier') { "installeur absent de la cle, winget code $LASTEXITCODE" } else { "winget code $LASTEXITCODE" }
        Add-Action $app.Nom ($LASTEXITCODE -eq 0) $detail
    } else { Add-Action $app.Nom $false "Installeur absent : MCIE\$($app.Valeur)" }
}

# ---------------------------------------------------------------- 6. Office
if ($a.OFFICE -in '365', '2021') {
    Write-McieLog "Office $($a.OFFICE) (peut prendre 15 a 30 minutes)" ETAPE
    $odt = Join-Path $McieRoot 'Office\setup.exe'
    try {
        if (-not (Test-Path $odt)) { Invoke-WebRequest 'https://officecdn.microsoft.com/pr/wsus/setup.exe' -OutFile $odt -UseBasicParsing }
        $xml = Join-Path $McieRoot "Office\office-$($a.OFFICE).xml"
        if ($a.OFFICE -eq '2021' -and $cfg.CLE_OFFICE2021) {
            [xml]$doc = Get-Content $xml
            $doc.Configuration.Add.Product.SetAttribute('PIDKEY', $cfg.CLE_OFFICE2021)
            $xml = Join-Path $McieRoot 'Office\office-2021-cle.xml'
            $doc.Save($xml)
        }
        $p = Start-Process $odt -ArgumentList "/configure `"$xml`"" -Wait -PassThru
        Add-Action "Office $($a.OFFICE)" ($p.ExitCode -eq 0) "Office Deployment Tool code $($p.ExitCode)"
        Remove-Item (Join-Path $McieRoot 'Office\office-2021-cle.xml') -ErrorAction SilentlyContinue
    } catch { Add-Action "Office $($a.OFFICE)" $false "$_" }
}

# ---------------------------------------------------------------- 7. Point de restauration
Write-McieLog 'Point de restauration' ETAPE
try {
    Checkpoint-Computer -Description $cfg.POINT_RESTAURATION -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
    Add-Action 'Point de restauration' $true $cfg.POINT_RESTAURATION
} catch { Add-Action 'Point de restauration' $false "$_" }

# ---------------------------------------------------------------- 8. Nettoyage
$wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-McieReg $wl 'AutoAdminLogon' '0' String
Remove-ItemProperty -Path $wl -Name 'DefaultPassword', 'AutoLogonCount' -ErrorAction SilentlyContinue
Remove-Item (Join-Path $McieRoot 'answers.ini') -Force -ErrorAction SilentlyContinue   # contenait le mot de passe
$results | Export-Csv (Join-Path $McieLogs 'actions.csv') -NoTypeInformation -Encoding UTF8

# Redemarrage de l'explorateur pour appliquer l'apparence, puis fond d'ecran remis (voir plus haut)
# Raccourci Edge supprime du bureau (recree par Edge a sa premiere mise a jour)
Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk', (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Microsoft Edge.lnk') -Force -ErrorAction SilentlyContinue
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Sleep 10
Set-McieWallpaper

# ---------------------------------------------------------------- 9. Verification + rapport
Write-McieLog 'Verification finale' ETAPE
& "$PSScriptRoot\Verify.ps1" -Open
Stop-Transcript | Out-Null
