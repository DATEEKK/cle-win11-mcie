# Passe "specialize" : copie des reponses pour le rapport, reglages machine.
# Le nom du PC, le compte administrateur local et l'ouverture de session automatique sont dans unattend.xml
# (passe oobeSystem, nom ecrit par Ask.cmd) : un compte cree ici par script n'est pas reconnu
# par l'accueil Windows, qui ouvre alors la session avec son compte temporaire defaultuser0 et
# reste bloque sur "Veuillez patienter".
. "$PSScriptRoot\Common.ps1"
Start-Transcript -Path (Join-Path $McieLogs 'specialize.log') -Append | Out-Null
Start-McieEtape 'Préparation de Windows'

$a = Get-McieAnswers
# Le PC a bien demarre sur Windows : Ask.cmd pourra de nouveau forcer ce demarrage si la cle reprend la main
Remove-Item (Join-Path $McieLogs 'relance-disque.txt') -Force -ErrorAction SilentlyContinue
$pc = $a.NOMPC.ToUpper()

# Copie pour le rapport final, sans la cle Office ni l'adresse du compte : elles s'effacent avec answers.ini a la fin
$a.GetEnumerator() | Where-Object { $_.Key -notin 'CLE_OFFICE2021', 'COMPTE_365' } |
    ForEach-Object { '{0}={1}' -f $_.Key, $_.Value } |
    Set-Content -LiteralPath (Join-Path $McieLogs 'attendu.ini') -Encoding UTF8

# --- Nom du PC : donne par unattend.xml (ComputerName ecrit par Ask.cmd) ; PostInstall.ps1 corrige si besoin ---
Write-McieLog "Nom du PC attendu : $pc (actuel : $env:COMPUTERNAME)"

# --- Pas de compte Microsoft ni de reseau obligatoire pendant l'accueil ---
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'BypassNRO' 1

# --- Reglages Windows demandes par Val (2026-12-07) ---
# Exigences Windows 11 (TPM, Secure Boot...) : deja ignorees a l'installation (DISM), et aussi
# pour les futures mises a jour de version.
Set-McieReg 'HKLM:\SYSTEM\Setup\MoSetup' 'AllowUpgradesWithUnsupportedTPMOrCPU' 1

# Pas de chiffrement automatique du disque (choix MCIE) : Windows 11 l'active seul a l'installation sur les PC recents.
# BitLocker peut toujours etre active a la main.
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker' 'PreventDeviceEncryption' 1

# Smart App Control desactive (on ne peut plus le reactiver ensuite)
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' 'VerifiedAndReputablePolicyState' 0
# SmartScreen desactive dans Windows et Edge
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' 'SmartScreenEnabled' 'Off' String
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'EnableSmartScreen' 0
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'SmartScreenEnabled' 0
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'SmartScreenPuaEnabled' 0
# Edge : pas de demarrage anticipe ni de fonctionnement en arriere-plan, pas de raccourci bureau
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'StartupBoostEnabled' 0
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'BackgroundModeEnabled' 0
# Pas d'ecrans de bienvenue d'Edge (le rapport final s'ouvre directement)
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'HideFirstRunExperience' 1
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate' 'CreateDesktopShortcutDefault' 0
# Widgets (actualites et meteo en bas a gauche) desactives
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0
# Pas de telechargement d'applications liees au materiel
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata' 'PreventDeviceMetadataFromNetwork' 1
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata' 'PreventDeviceMetadataFromNetwork' 1
# Scripts PowerShell autorises (RemoteSigned)
# (ecrit directement : Set-ExecutionPolicy leve une fausse erreur quand ce script tourne en Bypass)
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell' 'ExecutionPolicy' 'RemoteSigned' String
# Mots de passe sans expiration
net.exe accounts /maxpwage:UNLIMITED | Out-Null

# --- Reglages repris d'Atlas OS, gardes seulement s'ils sont surs pour des PC de bureau et portables ---
# Pas d'applis "suggerees" (jeux, pubs) installees en arriere-plan a la premiere session : plus rapide
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableCloudOptimizedContent' 1
# Recherche du menu Demarrer sans resultats web Bing
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1
# Telemetrie au minimum possible sur Pro (niveau "requis")
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 1
# Recall (captures d'ecran IA) desactive
Set-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
# Demarrage rapide desactive : vrai redemarrage a chaque arret, evite des soucis de pilotes et de mises a jour
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled' 0

# Windows ouvre tout seul le menu Demarrer a l'arrivee sur le bureau tant qu'il ne l'a pas note comme deja montre :
# note dans le profil par defaut, donc pour tous les comptes crees ensuite (PostInstall.ps1 le refait pour l'utilisateur).
$profilDefaut = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
reg.exe load 'HKLM\MCIE-Defaut' $profilDefaut 2>&1 | Out-Null
if ($LASTEXITCODE -eq 0) {
    reg.exe add 'HKLM\MCIE-Defaut\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' /v StartShownOnUpgrade /t REG_DWORD /d 1 /f 2>&1 | Out-Null
    $noteDemarrer = $LASTEXITCODE
    foreach ($essai in 1..5) { reg.exe unload 'HKLM\MCIE-Defaut' 2>&1 | Out-Null; if ($LASTEXITCODE -eq 0) { break }; Start-Sleep 1 }
    Write-McieLog "Menu Demarrer : pas d'ouverture automatique (code $noteDemarrer, profil par defaut referme : $($LASTEXITCODE -eq 0))"
} else { Write-McieLog "Menu Demarrer : profil par defaut non lu, code $LASTEXITCODE" ERREUR }

# --- Applications Windows retirees ---
$appx = 'MicrosoftCorporationII.MicrosoftFamily', 'Microsoft.WindowsFeedbackHub', 'Microsoft.GetHelp',
        'Microsoft.BingNews', 'Microsoft.OutlookForWindows', 'MicrosoftCorporationII.QuickAssist',
        'Microsoft.SkypeApp', 'Microsoft.MicrosoftSolitaireCollection', 'Microsoft.Wallet'
Get-AppxProvisionedPackage -Online | Where-Object { $appx -contains $_.DisplayName } | ForEach-Object {
    $p = $_
    try { Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction Stop | Out-Null; Write-McieLog "Retire : $($p.DisplayName)" }
    catch { Write-McieLog "Retrait $($p.DisplayName) : $_" ERREUR }
}
# Internet Explorer, Enregistreur d'actions, Quick Assist (ancien) : fonctionnalites a la demande
Get-WindowsCapability -Online | Where-Object { $_.State -eq 'Installed' -and $_.Name -match '^(Browser\.InternetExplorer|App\.StepsRecorder|App\.Support\.QuickAssist)~' } | ForEach-Object {
    $c = $_
    try { Remove-WindowsCapability -Online -Name $c.Name -ErrorAction Stop | Out-Null; Write-McieLog "Retire : $($c.Name)" }
    catch { Write-McieLog "Retrait $($c.Name) : $_" ERREUR }
}
# Fonctionnalites multimedia (ancien Lecteur Windows Media)
try { Disable-WindowsOptionalFeature -Online -FeatureName MediaPlayback -NoRestart -ErrorAction Stop | Out-Null; Write-McieLog 'Retire : MediaPlayback' }
catch { Write-McieLog "Retrait MediaPlayback : $_" ERREUR }

# --- Outil "Aide MCIE" : avant la premiere ouverture de session, sinon Windows ne peut pas l'epingler ---
# Pas sur les cles Famille
$avecAide = (Get-McieConfig).EDITION -ne 'Famille'
if ($avecAide) { try { Write-McieLog "Aide MCIE : $(Install-McieAide)" OK } catch { Write-McieLog "Aide MCIE : $_" ERREUR } }

# --- Barre des taches : seulement l'Explorateur et Aide MCIE (fichier OEM applique a la premiere ouverture de session) ---
$oem = 'C:\Windows\OEM'
New-Item -ItemType Directory -Force -Path $oem | Out-Null
@'
<?xml version="1.0" encoding="utf-8"?>
<LayoutModificationTemplate xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification" xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout" xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout" xmlns:taskbar="http://schemas.microsoft.com/Start/2014/TaskbarLayout" Version="1">
  <CustomTaskbarLayoutCollection PinListPlacement="Replace">
    <defaultlayout:TaskbarLayout>
      <taskbar:TaskbarPinList>
        <taskbar:DesktopApp DesktopApplicationID="Microsoft.Windows.Explorer" />
        <taskbar:DesktopApp DesktopApplicationLinkPath="%ALLUSERSPROFILE%\Microsoft\Windows\Start Menu\Programs\Aide MCIE.lnk" />
      </taskbar:TaskbarPinList>
    </defaultlayout:TaskbarLayout>
  </CustomTaskbarLayoutCollection>
</LayoutModificationTemplate>
'@ -split '\r?\n' | Where-Object { $avecAide -or $_ -notmatch 'Aide MCIE' } | Set-Content (Join-Path $oem 'TaskbarLayoutModification.xml') -Encoding UTF8
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' 'LayoutXMLPath' (Join-Path $oem 'TaskbarLayoutModification.xml') String
# Le fichier OEM seul ne suffisait pas (Edge et Store revenaient) : il est aussi impose par strategie
# pendant la premiere session, puis PostInstall.ps1 leve le verrou pour que l'on puisse epingler ensuite.
$strat = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
Set-McieReg $strat 'StartLayoutFile' (Join-Path $oem 'TaskbarLayoutModification.xml') ExpandString
Set-McieReg $strat 'LockedStartLayout' 1
Write-McieLog "Barre des taches : Explorateur$(if ($avecAide) { ' et Aide MCIE' })"

# --- Chrome et Adobe Reader : installes avant la creation du compte pour devenir le navigateur et le lecteur PDF par defaut ---
# Windows protege ces choix : la seule methode officielle est un fichier d'associations, applique a chaque NOUVEAU compte.
# Les logiciels doivent donc etre deja la a la premiere ouverture de session (PostInstall.ps1 les installe s'ils ont manque ici).
function Install-McieAvantCompte([string]$Motif) {
    $app = Get-McieApps | Where-Object { $_.Nom -match $Motif -and @("$($a.APPS)" -split '\s+') -contains $_.Num } | Select-Object -First 1
    if (-not $app) { return $false }
    $fichier = Join-Path $McieRoot $app.Valeur
    if (Test-Path $fichier) {
        try {
            # jamais plus de 10 minutes : l'installation de Windows attend ici
            $p = if ($fichier -match '\.msi$') { Start-McieInstalleur msiexec.exe "/i `"$fichier`" $($app.Args)" 10 } else { Start-McieInstalleur $fichier $app.Args 10 }
            Write-McieLog "$($app.Nom) : installeur code $($p.ExitCode)" $(if ($p.ExitCode -in 0, 3010) { 'OK' } else { 'ERREUR' })
        } catch { Write-McieLog "$($app.Nom) : $_" ERREUR }
    }
    return $true
}
$chrome = Install-McieAvantCompte 'Chrome'
$adobe = Install-McieAvantCompte 'Adobe'
$lignes = @()
if ($chrome) { $lignes += '.htm', '.html', 'http', 'https' | ForEach-Object { "  <Association Identifier=`"$_`" ProgId=`"ChromeHTML`" ApplicationName=`"Google Chrome`" />" } }
if ($adobe) {
    $pdf = Get-McieProgIdAdobe
    if ($pdf) { $lignes += "  <Association Identifier=`".pdf`" ProgId=`"$pdf`" ApplicationName=`"Adobe Acrobat`" />" }
    else { Write-McieLog 'Adobe Reader : type de document PDF introuvable, pas d''association' ERREUR }
}
if ($lignes) {
    $assoc = Join-Path $McieRoot 'associations.xml'
    @('<?xml version="1.0" encoding="UTF-8"?>', '<DefaultAssociations>') + $lignes + '</DefaultAssociations>' | Set-Content $assoc -Encoding UTF8
    dism.exe /Online "/Import-DefaultAppAssociations:$assoc" | Out-Null
    Write-McieLog "Applications par defaut : $($lignes.Count) association(s) importee(s) (code $LASTEXITCODE)" $(if ($LASTEXITCODE -eq 0) { 'OK' } else { 'ERREUR' })
}
if ($chrome) {
    Set-McieReg 'HKLM:\SOFTWARE\Policies\Google\Chrome' 'BookmarkBarEnabled' 1   # barre de favoris toujours visible
    # AdBlock (Chrome Web Store) : installe au premier lancement de Chrome et epingle a droite de la barre d'adresse.
    # normal_installed : l'utilisateur peut le desactiver.
    Set-McieReg 'HKLM:\SOFTWARE\Policies\Google\Chrome' 'ExtensionSettings' '{"gighmmpiobklfepjocnamgkkbiglidom":{"installation_mode":"normal_installed","update_url":"https://clients2.google.com/service/update2/crx","toolbar_pin":"force_pinned"}}' String
}

# --- Installation hors ligne jusqu'au bureau ---
# Reseau coupe : pas d'ecran "Recherche de mises a jour" ni de telechargement pendant l'accueil Windows.
# PostInstall.ps1 rallume tout une fois sur le bureau, puis lance la recherche de mises a jour.
$cartes = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object Status -ne 'Disabled')
$cartes | ForEach-Object { Disable-NetAdapter -Name $_.Name -Confirm:$false -ErrorAction SilentlyContinue }
# Pare-feu : sorties bloquees aussi, pour une carte reseau qui apparaitrait plus tard
Set-NetFirewallProfile -All -DefaultOutboundAction Block -ErrorAction SilentlyContinue
# Noms des cartes coupees : une carte desactivee n'est plus listee par Get-NetAdapter -Physical, PostInstall les rallume par leur nom
@('# Reseau coupe par Specialize.ps1, rallume par PostInstall.ps1') + @($cartes | ForEach-Object Name) | Set-Content (Join-Path $McieRoot 'hors-ligne.txt') -Encoding UTF8
Write-McieLog "Hors ligne : $($cartes.Count) carte(s) reseau coupee(s), sorties bloquees jusqu'au bureau"

Stop-Transcript | Out-Null
