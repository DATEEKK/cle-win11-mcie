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

# Copie pour le rapport final, sans la cle Office : elle s'efface avec answers.ini a la fin
$a.GetEnumerator() | Where-Object { $_.Key -ne 'CLE_OFFICE2021' } |
    ForEach-Object { '{0}={1}' -f $_.Key, $_.Value } |
    Set-Content -LiteralPath (Join-Path $McieLogs 'attendu.ini') -Encoding UTF8

# --- Nom du PC : donne par unattend.xml (ComputerName ecrit par Ask.cmd) ; PostInstall.ps1 corrige si besoin ---
Write-McieLog "Nom du PC attendu : $pc (actuel : $env:COMPUTERNAME)"

# --- Pas de compte Microsoft ni de reseau obligatoire pendant l'accueil ---
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'BypassNRO' 1
# Premiere ouverture de session : sans l'animation « Bonjour », le bureau arrive plus vite (reglage officiel de Windows)
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' 'EnableFirstLogonAnimation' 0

# --- Reglages de Windows (Common.ps1, les memes pour la mise a niveau d'un PC client) ---
Set-McieReglagesMachine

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

# --- Chrome et Adobe Reader : installes avant la creation du compte pour devenir le navigateur et le lecteur PDF par defaut ---
# Windows protege ces choix : la seule methode officielle est un fichier d'associations, applique a chaque NOUVEAU compte.
# Les logiciels doivent donc etre deja la a la premiere ouverture de session (PostInstall.ps1 les installe s'ils ont manque ici).
# Chrome est lance maintenant et s'installe pendant le retrait des applications Windows ; Adobe ensuite (Windows n'installe qu'un .msi a la fois).
function Start-McieAvantCompte([string]$Motif) {
    $app = Get-McieApps | Where-Object { $_.Nom -match $Motif -and @("$($a.APPS)" -split '\s+') -contains $_.Num } | Select-Object -First 1
    if (-not $app) { return $null }
    $fichier = Join-Path $McieRoot $app.Valeur; $lance = $null
    if (Test-Path $fichier) {
        try {
            # jamais plus de 10 minutes : l'installation de Windows attend ici
            $lance = if ($fichier -match '\.msi$') { Start-McieInstalleur msiexec.exe "/i `"$fichier`" $($app.Args)" 10 -SansAttendre } else { Start-McieInstalleur $fichier $app.Args 10 -SansAttendre }
        } catch { Write-McieLog "$($app.Nom) : $_" ERREUR }
    }
    return @{ Nom = $app.Nom; Lance = $lance }
}
function Wait-McieAvantCompte($Suivi) {
    if (-not $Suivi) { return $false }
    if ($Suivi.Lance) {
        try { $p = Wait-McieInstalleur $Suivi.Lance; Write-McieLog "$($Suivi.Nom) : installeur code $($p.ExitCode)" $(if ($p.ExitCode -in 0, 3010) { 'OK' } else { 'ERREUR' }) }
        catch { Write-McieLog "$($Suivi.Nom) : $_" ERREUR }
    }
    return $true
}
$chromeLance = Start-McieAvantCompte 'Chrome'

# --- Applications Windows retirees ---
Get-AppxProvisionedPackage -Online | Where-Object { $McieAppsRetirees -contains $_.DisplayName } | ForEach-Object {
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
# Pas sur les cles Famille, ni quand il est mis de cote (AIDE_MCIE dans config.ini)
$avecAide = Test-McieAide
if ($avecAide) { try { Write-McieLog "Aide MCIE : $(Install-McieAide)" OK } catch { Write-McieLog "Aide MCIE : $_" ERREUR } }

# --- Barre des taches : seulement l'Explorateur, et Aide MCIE s'il est installe (fichier OEM applique a la premiere ouverture de session) ---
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

# --- Fin de Chrome, puis Adobe Reader : programmes par defaut des comptes crees ensuite ---
$chrome = Wait-McieAvantCompte $chromeLance
$adobe = Wait-McieAvantCompte (Start-McieAvantCompte 'Adobe')
$lignes = @()
if ($chrome) { $lignes += '.htm', '.html', 'http', 'https' | ForEach-Object { "  <Association Identifier=`"$_`" ProgId=`"ChromeHTML`" ApplicationName=`"Google Chrome`" />" } }
if ($adobe) {
    $pdf = Get-McieProgIdAdobe
    if ($pdf) { $lignes += "  <Association Identifier=`".pdf`" ProgId=`"$pdf`" ApplicationName=`"$(Get-McieNomAdobe)`" />" }
    else { Write-McieLog 'Adobe Reader : type de document PDF introuvable, pas d''association' ERREUR }
}
if ($lignes) {
    $assoc = Join-Path $McieRoot 'associations.xml'
    @('<?xml version="1.0" encoding="UTF-8"?>', '<DefaultAssociations>') + $lignes + '</DefaultAssociations>' | Set-Content $assoc -Encoding UTF8
    dism.exe /Online "/Import-DefaultAppAssociations:$assoc" | Out-Null
    Write-McieLog "Applications par defaut : $($lignes.Count) association(s) importee(s) (code $LASTEXITCODE)" $(if ($LASTEXITCODE -eq 0) { 'OK' } else { 'ERREUR' })
}
if ($chrome) { Set-McieChrome }

# --- Installation hors ligne jusqu'au bureau ---
# Reseau coupe : pas d'ecran "Recherche de mises a jour" ni de telechargement pendant l'accueil Windows.
# PostInstall.ps1 rallume tout une fois sur le bureau, puis lance la recherche de mises a jour.
# A part, 2 minutes au plus : le pilote d'une carte qui ne s'arrete pas (Wi-Fi, 2,5 Gb/s) peut faire attendre Disable-NetAdapter sans fin,
# et l'installation de Windows attend ce script. Pas fini : les sorties restent bloquees, PostInstall.ps1 rallume les cartes desactivees.
$r = Start-McieAPart -Secondes 120 -Code {
    $liste = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object Status -ne 'Disabled')
    $liste | ForEach-Object { "CARTE|$($_.Name)" }
    $liste | ForEach-Object { Disable-NetAdapter -Name $_.Name -Confirm:$false -ErrorAction SilentlyContinue }
}
$cartes = @([regex]::Matches("$($r.Sortie)", '(?m)^CARTE\|(.+?)\s*$') | ForEach-Object { [pscustomobject]@{ Name = $_.Groups[1].Value } })
if (-not $r.Fini) { Write-McieLog 'Hors ligne : une carte reseau ne s''est pas arretee en 2 min (pilote), l''installation continue' ERREUR }
# Pare-feu : sorties bloquees aussi, pour une carte reseau qui apparaitrait plus tard
Set-NetFirewallProfile -All -DefaultOutboundAction Block -ErrorAction SilentlyContinue
# Noms des cartes coupees : une carte desactivee n'est plus listee par Get-NetAdapter -Physical, PostInstall les rallume par leur nom
@('# Reseau coupe par Specialize.ps1, rallume par PostInstall.ps1') + @($cartes | ForEach-Object Name) | Set-Content (Join-Path $McieRoot 'hors-ligne.txt') -Encoding UTF8
Write-McieLog "Hors ligne : $($cartes.Count) carte(s) reseau coupee(s), sorties bloquees jusqu'au bureau"

Stop-Transcript | Out-Null
