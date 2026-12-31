# Verification complete de l'installation et rapport HTML (bureau + C:\MCIE\Logs + cle USB).
# Peut etre relance a tout moment : clic droit > Executer avec PowerShell (en administrateur).
param([switch]$Open)
. "$PSScriptRoot\Common.ps1"

$a   = Get-McieAnswers
$cfg = Get-McieConfig
$surPlace = $a.MODE -eq 'MISEANIVEAU'   # mise a niveau d'un PC client : ses comptes, son bureau et ses logiciels ne sont pas juges
# Lance seul a l'ouverture de session : PC coupe pendant la derniere minute de l'installation (PostInstall.ps1). Une coupure peut faire perdre
# les derniers changements : le nettoyage est refait avant de controler.
$repris = "$((Get-ScheduledTask -TaskName 'MCIE-Suite-Installation' -ErrorAction SilentlyContinue).Actions.Arguments)" -like '*Verify.ps1*' -and $Open
if ($repris) {
    Write-McieLog 'PC coupe pendant la derniere minute : nettoyage refait, puis rapport'; Clear-McieSecrets $surPlace
    try { [void](Remove-McieDoublonsBureau) } catch { Write-McieLog "Icones en double : $_" ERREUR }   # fait juste avant le rapport par PostInstall.ps1
}
$checks = [System.Collections.Generic.List[object]]::new()
function Check($Categorie, $Nom, $Etat, $Attendu, $Constate) {
    # Etat : OK, ATTENTION ou ERREUR
    $checks.Add([pscustomobject]@{ Categorie = $Categorie; Nom = $Nom; Etat = $Etat; Attendu = "$Attendu"; Constate = "$Constate" })
}
function Check-Eq($Categorie, $Nom, $Attendu, $Constate) {
    Check $Categorie $Nom ($(if ("$Constate" -eq "$Attendu") { 'OK' } else { 'ERREUR' })) $Attendu $Constate
}

# ------------------------------------------------------------ Systeme
$os = Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 60
$edition = if ($cfg.EDITION -eq 'Famille') { 'Famille' } else { 'Pro' }
# Mise a niveau : l'edition de Windows reste celle du PC, quel que soit le profil (Pro, Contrat ou Particulier)
$editionWin = if (-not $surPlace) { $edition } elseif ($a.EDITION_WINDOWS -eq 'Core') { 'Famille' } else { 'Pro' }
$motif = if ($editionWin -eq 'Famille') { 'Windows 11 (Famille|Home)' } else { 'Windows 11 Pro' }
Check 'Systeme' 'Edition' ($(if ($os.Caption -match $motif) { 'OK' } else { 'ERREUR' })) "Windows 11 $editionWin" $os.Caption
$validee = [int]"0$($cfg.WINDOWS_MAX)"
if ($validee -and [int]$os.BuildNumber -gt $validee) { Check 'Systeme' 'Version' 'ATTENTION' "$($cfg.WINDOWS_NOM) au plus (validee par MCIE)" "$($os.Version) (build $($os.BuildNumber)), plus recente" }
else { Check 'Systeme' 'Version' 'OK' '' "$($os.Version) (build $($os.BuildNumber))" }
# Seulement Windows et l'etat demande : lire toutes les licences en detail prenait plus de 20 secondes une fois Office installe
$lic = Get-CimInstance -Query "SELECT ID, Name, LicenseStatus FROM SoftwareLicensingProduct WHERE ApplicationID='$McieLicenceWindows' AND PartialProductKey IS NOT NULL" -OperationTimeoutSec 120 | Where-Object Name -like 'Windows*' | Select-Object -First 1
$licTxt = @{ 0 = 'Sans licence'; 1 = 'Active'; 2 = 'Periode de grace'; 3 = 'Grace supplementaire'; 4 = 'Non authentique'; 5 = 'Notification'; 6 = 'Grace etendue' }[[int]$lic.LicenseStatus]
# Pas active : la licence du PC dans le BIOS (MSDM) est-elle d'une autre edition ? (PC vendu en Famille installe en Pro, ou l'inverse)
if ($lic.LicenseStatus -ne 1) {
    $typeBios = "$((Get-CimInstance SoftwareLicensingService -OperationTimeoutSec 60 -ErrorAction SilentlyContinue).OA3xOriginalProductKeyDescription)"
    $editionId = Get-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'EditionID'
    if ($typeBios -match '^\[[\d.]+\]\s*(\S+)' -and $editionId -and $Matches[1] -ne $editionId) {
        $nomBios = switch ($Matches[1]) { 'Core' { 'Famille' } 'CoreSingleLanguage' { 'Famille Langue unique' } 'Professional' { 'Pro' } default { $_ } }
        $licTxt += " ; licence du PC (BIOS) pour Windows $nomBios : elle n'active pas cette edition, une cle $editionWin est necessaire (Parametres > Activation)"
    }
}
Check 'Systeme' 'Activation Windows' ($(if ($lic.LicenseStatus -eq 1) { 'OK' } else { 'ATTENTION' })) 'Active' $licTxt
# UUID du PC (SMBIOS, celui du BIOS de la carte mere : demande de Val, 30/12). Pas celui envoye a GLPI sans contrat, qui est un GUID tire au sort
$uuidPc = "$((Get-CimInstance Win32_ComputerSystemProduct -OperationTimeoutSec 60 -ErrorAction SilentlyContinue).UUID)".Trim()
$uuidGenerique = $uuidPc -match '^(F{8}-F{4}-F{4}-F{4}-F{12}|0{8}-0{4}-0{4}-0{4}-0{12}|03000200-0400-0500-0006-000700080009)$'
Check 'Systeme' 'UUID du PC' 'OK' 'Lu dans le BIOS' $(if (-not $uuidPc) { 'Non lu' } elseif ($uuidGenerique) { "$uuidPc (generique : la carte mere n'a pas d'UUID propre)" } else { $uuidPc })
$expectedPc = "$($a.NOMPC)".ToUpper()
$pendingPc = Get-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' 'ComputerName'
if ($env:COMPUTERNAME -eq $expectedPc) { Check 'Systeme' 'Nom NetBIOS' 'OK' $expectedPc $env:COMPUTERNAME }
elseif ($pendingPc -eq $expectedPc) { Check 'Systeme' 'Nom NetBIOS' 'ATTENTION' $expectedPc "$env:COMPUTERNAME (devient $pendingPc apres redemarrage)" }
else { Check 'Systeme' 'Nom NetBIOS' 'ERREUR' $expectedPc $env:COMPUTERNAME }

if (-not $surPlace) {
$u = Get-LocalUser -Name $a.UTILISATEUR -ErrorAction SilentlyContinue
Check 'Systeme' 'Compte utilisateur' ($(if ($u -and $u.Enabled) { 'OK' } else { 'ERREUR' })) $a.UTILISATEUR ($(if ($u) { "$($u.Name) (actif : $($u.Enabled))" } else { 'introuvable' }))
# Compte local devenu compte Microsoft (Windows le propose a la connexion a Office) : son mot de passe est demande a l'ouverture de session
if ("$($u.PrincipalSource)" -eq 'MicrosoftAccount') { Check 'Systeme' 'Compte utilisateur : compte local' 'ATTENTION' 'Compte local, sans mot de passe' 'Lie a un compte Microsoft (connexion a Office ?) : son mot de passe est demande a l''ouverture de session' }
$isAdmin = Test-McieAdmin $a.UTILISATEUR
Check 'Systeme' 'Compte administrateur' ($(if ($isAdmin) { 'OK' } else { 'ERREUR' })) 'Membre des Administrateurs' ($(if ($isAdmin) { 'Oui' } else { 'Non' }))
}
if ($a.ADMIN_SECOURS -eq 'NON') { Check 'Systeme' "Compte admin de secours ($($cfg.COMPTE_ADMIN2))" 'OK' 'Non demande' 'Non demande' }
elseif ($cfg.COMPTE_ADMIN2) {
    $u2 = Get-LocalUser -Name $cfg.COMPTE_ADMIN2 -ErrorAction SilentlyContinue
    $u2Admin = Test-McieAdmin $cfg.COMPTE_ADMIN2
    Check 'Systeme' "Compte admin de secours ($($cfg.COMPTE_ADMIN2))" ($(if ($u2 -and $u2.Enabled -and $u2Admin) { 'OK' } else { 'ERREUR' })) 'Cree et administrateur' ($(if ($u2) { "actif : $($u2.Enabled), admin : $u2Admin" } else { 'introuvable' }))
}
elseif ($edition -eq 'Pro' -and -not $surPlace) { Check 'Systeme' 'Compte admin de secours (MCIE07)' 'ERREUR' 'Cree et administrateur' 'Absent de la cle : refaire la cle avec son mot de passe' }
if (-not $surPlace) {
$kb = (Get-WinUserLanguageList).InputMethodTips -join ', '
Check 'Systeme' 'Clavier' ($(if ($kb -match '040C:0000040C') { 'OK' } else { 'ERREUR' })) 'Francais AZERTY (040C:0000040C)' $kb
Check-Eq 'Systeme' 'Fuseau horaire' 'Romance Standard Time' (Get-TimeZone).Id
$autologon = Get-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' 'DefaultPassword'
Check 'Systeme' 'Mot de passe auto-logon efface' ($(if ($null -eq $autologon) { 'OK' } else { 'ERREUR' })) 'Absent' ($(if ($null -eq $autologon) { 'Absent' } else { 'Encore present' }))
}

# ------------------------------------------------------------ Mise a niveau : ce que le client avait doit etre reste
if ($surPlace) {
    $avant = try { Get-Content -LiteralPath $McieEtatAvant -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { $null }
    if (-not $avant) { Check 'Conserve' 'Comparaison avant / apres' 'ATTENTION' 'Releve fait avant la migration' 'Releve absent : verifier le reseau et les logiciels a la main' }
    else {
        $apres = Get-McieEtatClient
        foreach ($c in @($avant.Reseau)) {
            $n = @($apres.Reseau | Where-Object Mac -eq $c.Mac)[0]
            $voulu = "adresse $($c.Adresse) ; DNS $($c.Dns)"
            $fixe = $c.Adresse -ne 'automatique' -or $c.Dns -ne 'automatique'
            $vu = if ($n) { "adresse $($n.Adresse) ; DNS $($n.Dns)" } else { 'carte absente' }
            # Carte absente sans reglage particulier (adaptateur USB, station d'accueil debranchee) : rien de perdu
            if ($n -or $fixe) { Check 'Conserve' "Reseau : $($c.Nom)" ($(if ($vu -eq $voulu) { 'OK' } else { 'ERREUR' })) $voulu $vu }
        }
        $perdus = @($avant.Lecteurs | Where-Object { $_ -and @($apres.Lecteurs) -notcontains $_ })
        Check 'Conserve' 'Lecteurs reseau' ($(if ($perdus) { 'ERREUR' } else { 'OK' })) $(if (@($avant.Lecteurs)) { @($avant.Lecteurs) -join ' / ' } else { 'Aucun' }) ($(if ($perdus) { "Absents : $($perdus -join ' / ')" } elseif (@($avant.Lecteurs)) { 'Tous presents' } else { 'Aucun' }))
        $sansNumero = { param($x) ("$x" -replace '[\d.]+', '').Trim() }   # un logiciel mis a jour entre-temps compte comme present
        $noms = @($apres.Logiciels | ForEach-Object { & $sansNumero $_ })
        $perdus = @($avant.Logiciels | Where-Object { $_ -and $noms -notcontains (& $sansNumero $_) })
        Check 'Conserve' 'Logiciels du client' ($(if ($perdus) { 'ATTENTION' } else { 'OK' })) "$(@($avant.Logiciels).Count) avant la migration" ($(if ($perdus) { "Absents : $($perdus -join ', ')" } else { 'Tous presents' }))
        if ($a.FOND -eq 'CLIENT') { Check-Eq 'Conserve' 'Fond d''ecran du client' $avant.Fond (Get-McieReg 'HKCU:\Control Panel\Desktop' 'WallPaper') }
    }
    $retour = Test-Path "$env:SystemDrive\Windows.old"
    Check 'Conserve' 'Retour possible a Windows 10' ($(if ($retour) { 'OK' } else { 'ATTENTION' })) 'Pendant 10 jours' ($(if ($retour) { 'Parametres > Systeme > Recuperation, pendant 10 jours' } else { 'Windows.old absent' }))
}

# ------------------------------------------------------------ Apparence
$logo = 'C:\Windows\Web\Wallpaper\MCIE\logo-mcie-07.jpg'
if ($a.FOND -ne 'CLIENT') {
Check-Eq 'Apparence' 'Fond d''ecran' $logo (Get-McieReg 'HKCU:\Control Panel\Desktop' 'WallPaper')
Check-Eq 'Apparence' 'Fond d''ecran centre' '0' (Get-McieReg 'HKCU:\Control Panel\Desktop' 'WallpaperStyle')
}
$pers = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
Check-Eq 'Apparence' 'Mode Windows sombre' 0 (Get-McieReg $pers 'SystemUsesLightTheme')
Check-Eq 'Apparence' 'Mode applications clair' 1 (Get-McieReg $pers 'AppsUseLightTheme')
if ($a.VERROU -ne 'CLIENT') {
$csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
Check-Eq 'Apparence' 'Ecran de verrouillage' 'C:\Windows\Web\Wallpaper\MCIE\verrouillage-mcie.jpg' (Get-McieReg $csp 'LockScreenImagePath')
Check-Eq 'Apparence' 'Ecran de verrouillage actif' 1 (Get-McieReg $csp 'LockScreenImageStatus')
}

# ------------------------------------------------------------ Effets visuels
Check-Eq 'Effets visuels' 'Mode Parametres personnalises' 3 (Get-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting')
if ('McieSpi' -as [type]) {
    foreach ($e in $McieSpiBool.GetEnumerator()) {
        Check-Eq 'Effets visuels' $e.Key $e.Value.Value (Get-McieSpiBool $e.Value.Set)
    }
}
$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
Check-Eq 'Effets visuels' 'Activer Peek' 1 (Get-McieReg 'HKCU:\Software\Microsoft\Windows\DWM' 'EnableAeroPeek')
Check-Eq 'Effets visuels' 'Miniatures au lieu d''icones' 0 (Get-McieReg $adv 'IconsOnly')
Check-Eq 'Effets visuels' 'Contenu des fenetres pendant deplacement (non)' '0' (Get-McieReg 'HKCU:\Control Panel\Desktop' 'DragFullWindows')
Check-Eq 'Effets visuels' 'Rectangle de selection translucide (non)' 0 (Get-McieReg $adv 'ListviewAlphaSelect')
Check-Eq 'Effets visuels' 'Animations barre des taches (non)' 0 (Get-McieReg $adv 'TaskbarAnimations')
Check-Eq 'Effets visuels' 'Animer reduction/agrandissement (non)' '0' (Get-McieReg 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate')
Check-Eq 'Effets visuels' 'Enregistrer miniatures barre des taches (non)' 0 (Get-McieReg 'HKCU:\Software\Microsoft\Windows\DWM' 'AlwaysHibernateThumbnails')
Check-Eq 'Effets visuels' 'Lisser les polices ecran' '2' (Get-McieReg 'HKCU:\Control Panel\Desktop' 'FontSmoothing')
Check-Eq 'Effets visuels' 'Ombres nom des icones du bureau' 1 (Get-McieReg $adv 'ListviewShadow')
Check-Eq 'Securite' 'Assistance a distance desactivee' 0 (Get-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance' 'fAllowToGetHelp')

Check-Eq 'Securite' 'Smart App Control desactive' 0 (Get-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' 'VerifiedAndReputablePolicyState')
Check-Eq 'Securite' 'Chiffrement automatique du disque desactive' 1 (Get-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker' 'PreventDeviceEncryption')
$volume = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter "DriveLetter='C:'" -OperationTimeoutSec 60 -ErrorAction SilentlyContinue
if ($volume -and -not $surPlace) { Check 'Securite' 'Disque C: non chiffre' ($(if ([int]$volume.ConversionStatus -eq 0) { 'OK' } else { 'ATTENTION' })) 'Non chiffre' ($(if ([int]$volume.ConversionStatus -eq 0) { 'Non chiffre' } else { 'Chiffre par BitLocker (a la main ou par Windows)' })) }
Check-Eq 'Securite' 'SmartScreen Windows desactive' 0 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'EnableSmartScreen')
$uac = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
Check-Eq 'Securite' 'Controle de compte (UAC) : ne jamais avertir' '0 / 0' "$(Get-McieReg $uac 'ConsentPromptBehaviorAdmin') / $(Get-McieReg $uac 'PromptOnSecureDesktop')"
Check-Eq 'Securite' 'SmartScreen Edge desactive' 0 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'SmartScreenEnabled')
if (-not $surPlace) {
Check-Eq 'Securite' 'Scripts PowerShell autorises' 'RemoteSigned' (Get-ExecutionPolicy -Scope LocalMachine)
$maxAge = (net.exe accounts | Select-String 'maxim' | Select-Object -First 1)
Check 'Securite' 'Mots de passe sans expiration' ($(if ("$maxAge" -match 'Illimit|Unlimited|Jamais|Never|Pas de limite') { 'OK' } else { 'ATTENTION' })) 'Illimite' ("$maxAge".Trim())
}
Check-Eq 'Windows' 'Edge : demarrage anticipe (non)' 0 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'StartupBoostEnabled')
Check-Eq 'Windows' 'Edge : arriere-plan (non)' 0 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'BackgroundModeEnabled')
Check-Eq 'Windows' 'Applis suggerees desactivees' 1 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures')
Check-Eq 'Windows' 'Demarrage rapide desactive' 0 (Get-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled')
Check-Eq 'Windows' 'Widgets desactives' 0 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests')
Check-Eq 'Windows' 'Applis liees au materiel bloquees' 1 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata' 'PreventDeviceMetadataFromNetwork')
Check-Eq 'Windows' 'Recherche en grand dans la barre des taches' 2 (Get-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode')
$np = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
$iconesBureau = @(try { Get-McieIconesBureau -SurPlace:$surPlace } catch { })
# Un raccourci du client vers Ce PC ou la Corbeille en tient lieu : mise a niveau (l'icone de Windows n'est alors pas ajoutee, voir PostInstall.ps1),
# bureau dans OneDrive (l'icone de Windows est masquee, voir Remove-McieDoublonsBureau)
foreach ($sys in @('Icone Ce PC', '{20D04FE0-3AEA-1069-A2D8-08002B30309D}'), @('Icone Corbeille', '{645FF040-5081-101B-9F08-00AA002F954E}')) {
    if (@($iconesBureau | Where-Object { ($surPlace -or $_.Client) -and -not $_.Systeme -and $_.Cle -eq "::$($sys[1])".ToLowerInvariant() }).Count) { Check 'Windows' $sys[0] 'OK' 0 'Raccourci du client' }
    else { Check-Eq 'Windows' $sys[0] 0 (Get-McieReg $np $sys[1]) }
}
Check-Eq 'Windows' 'Menu Demarrer ferme a l''arrivee sur le bureau' 1 (Get-McieReg $adv 'StartShownOnUpgrade')
$veille = Get-McieVeille
Check 'Windows' 'Mise en veille' ($(if ($veille) { 'ATTENTION' } else { 'OK' })) 'Jamais, secteur et batterie' ($(if ($veille) { $veille } else { 'Jamais, secteur et batterie' }))
$bureau = [Environment]::GetFolderPath('Desktop')
# Mise a niveau : un raccourci du client vers ce dossier, sous un autre nom, en tient lieu (le notre n'est alors pas ajoute)
foreach ($n in 'Documents', 'Téléchargements') {
    $cle = ConvertTo-McieCleBureau $(if ($n -eq 'Documents') { [Environment]::GetFolderPath('MyDocuments') } else { "$((New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path)" }) '' $true
    $ok = (Test-Path (Join-Path $bureau "$n.lnk")) -or ($surPlace -and @($iconesBureau | Where-Object Cle -eq $cle).Count)
    Check 'Windows' "Raccourci $n sur le bureau" ($(if ($ok) { 'OK' } else { 'ATTENTION' })) 'Present' ($(if ($ok) { 'Present' } else { 'Absent' }))
}
# Une seule icone par logiciel ou dossier (meme cible, ou meme nom). Mise a niveau : seulement les doublons ou entre une icone ajoutee par MCIE
$doubles = @(Get-McieDoublonsBureau $iconesBureau -SurPlace:$surPlace)
Check 'Windows' 'Icones du bureau sans doublon' ($(if ($doubles) { 'ATTENTION' } else { 'OK' })) 'Une par logiciel ou dossier' ($(if ($doubles) { $doubles -join ', ' } else { 'Aucun doublon' }))
if (-not $surPlace) {
Check-Eq 'Windows' 'Barre des taches : programmes par defaut retires (fichier OEM)' 'C:\Windows\OEM\TaskbarLayoutModification.xml' (Get-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' 'LayoutXMLPath')
$epingles = @(Get-ChildItem (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar') -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object BaseName)
$epEdge = @($epingles | Where-Object { $_ -match 'Edge' })
Check 'Windows' 'Edge epingle dans la barre des taches' ($(if ($epEdge) { 'ATTENTION' } else { 'OK' })) 'Non' ($(if ($epEdge) { 'Oui' } else { 'Non' }))
$epAide = $epingles -contains 'Aide MCIE'
if (Test-McieAide) { Check 'Windows' 'Aide MCIE epingle dans la barre des taches' ($(if ($epAide) { 'OK' } else { 'ATTENTION' })) 'Oui' ($(if ($epAide) { 'Oui' } else { 'Non' })) }
}
$heure = @(Get-McieIconesHeure); $vues = @(Show-McieIconesHeure $heure -Lire)
foreach ($i in $heure) { $ok = $vues -contains $i.Nom; Check 'Windows' "Icone $($i.Nom) a cote de l'heure" ($(if ($ok) { 'OK' } else { 'ATTENTION' })) 'Toujours visible' ($(if ($ok) { 'Toujours visible' } else { 'Derriere la fleche' })) }
if (-not $surPlace -or $edition -eq 'Famille') {
    $cc = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'
    Check-Eq 'Windows' 'Evenement dans le journal apres une panne' 1 (Get-McieReg $cc 'LogEvent')
    Check-Eq 'Windows' 'Redemarrage automatique apres un ecran bleu (non)' 0 (Get-McieReg $cc 'AutoReboot')
    Check-Eq 'Windows' 'Fichier de vidage (aucun)' 0 (Get-McieReg $cc 'CrashDumpEnabled')
    $delai = ([regex]::Match("$(& "$env:SystemRoot\System32\bcdedit.exe" /enum '{bootmgr}' | Out-String)", '(?m)^timeout\s+(\d+)')).Groups[1].Value
    if (-not $surPlace) { Check-Eq 'Windows' 'Liste des systemes au demarrage (non)' '0' $delai }
}
if (-not $surPlace) {
$edgeLnk = Test-Path 'C:\Users\Public\Desktop\Microsoft Edge.lnk'
Check 'Windows' 'Raccourci Edge sur le bureau' ($(if ($edgeLnk) { 'ATTENTION' } else { 'OK' })) 'Absent' ($(if ($edgeLnk) { 'Present' } else { 'Absent' }))
# Lu a part, 2 minutes au plus : le service des applications peut faire attendre pendant que le Microsoft Store installe ou met a jour
$lectureApps = Start-McieAPart -Secondes 120 -Valeurs @{ Noms = $McieAppsRetirees -join ',' } -Code { Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object { ($Noms -split ',') -contains $_.Name } | ForEach-Object { "APP|$($_.Name)" }; 'LU' }
$restantes = @([regex]::Matches("$($lectureApps.Sortie)", '(?m)^APP\|(.+?)\s*$') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
if ($lectureApps.Sortie -notmatch '(?m)^LU') { Check 'Windows' 'Applications Windows retirees' 'ATTENTION' 'Aucune restante' 'Non lu (Windows occupe)' }
else { Check 'Windows' 'Applications Windows retirees' ($(if ($restantes.Count -eq 0) { 'OK' } else { 'ATTENTION' })) 'Aucune restante' ($(if ($restantes.Count -eq 0) { 'Aucune restante' } else { $restantes -join ', ' })) }
}

# ------------------------------------------------------------ Sauvegarde
# Lu a part, avec une limite de temps : Windows peut faire attendre sans fin la lecture des points et des cliches instantanes (VSS occupe)
$lecture = Get-McieRestaurations 120
$points = @($lecture.Points)
$rp = $points | Where-Object Description -eq $cfg.POINT_RESTAURATION | Select-Object -Last 1
if (-not $lecture.Lu) { Check 'Sauvegarde' 'Protection du systeme sur C:' 'ATTENTION' 'Activee' 'Pas de reponse de Windows en 2 min (cliches instantanes occupes) : verifier dans Creer un point de restauration' }
else { Check 'Sauvegarde' 'Protection du systeme sur C:' ($(if ($points) { 'OK' } else { 'ERREUR' })) 'Activee' ($(if ($points) { 'Activee' } else { 'Aucun point / desactivee' })) }
# Points non lus a temps : les cliches instantanes ne repondent pas, leur taille non plus (une minute de gagnee)
$storage = if ($lecture.Lu) { (Start-McieAPart -Secondes 60 -Code { vssadmin.exe list shadowstorage /for=C: 2>$null | Select-String 'Maximum|maximal' }).Sortie -replace '\s+', ' ' } else { '' }
Check 'Sauvegarde' 'Espace max points de restauration' ($(if ($storage) { 'OK' } else { 'ATTENTION' })) $cfg.PROTECTION_MAX ($(if ($lecture.Lu) { $storage.Trim() } else { 'Non lu (Windows occupe)' }))
# Pas cree a temps pendant l'installation : la raison notee par PostInstall.ps1
$raisonRp = "$(@(if (Test-Path (Join-Path $McieLogs 'actions.csv')) { Import-Csv (Join-Path $McieLogs 'actions.csv') | Where-Object Etape -eq 'Point de restauration' })[-1].Detail)"
Check 'Sauvegarde' 'Point de restauration final' ($(if ($rp) { 'OK' } elseif (-not $lecture.Lu) { 'ATTENTION' } else { 'ERREUR' })) $cfg.POINT_RESTAURATION ($(if ($rp) { "Cree le $($rp.Date)" } elseif (-not $lecture.Lu) { 'Non lu (Windows occupe)' } elseif ($raisonRp -and $raisonRp -ne $cfg.POINT_RESTAURATION) { "Absent : $raisonRp" } else { 'Absent' }))

# ------------------------------------------------------------ Applications
$installed = @(Get-McieInstalles)
function Check-App($Nom, $Pattern) {
    $hit = $installed | Where-Object { $_ -match $Pattern } | Select-Object -First 1
    Check 'Applications' $Nom ($(if ($hit) { 'OK' } else { 'ERREUR' })) 'Installee' ($(if ($hit) { $hit } else { 'Non trouvee' }))
}
$wanted = @(("$($a.APPS)" -split '\s+') | Where-Object { $_ })
foreach ($app in Get-McieApps | Where-Object { $wanted -contains $_.Num }) { Check-App $app.Nom $app.Detection }
# Mise a niveau : la bureautique deja sur le PC du client est laissee telle quelle (PostInstall.ps1, etape 5). Elle n'est pas jugee ici : son
# Office 2016 donnait « Microsoft 365 : non trouvee » (ERREUR) quand Office 365 avait ete choisi
if ($surPlace -and @(Import-Csv (Join-Path $McieLogs 'actions.csv') -ErrorAction SilentlyContinue | Where-Object { $_.Etape -eq 'Bureautique' -and $_.Detail -like 'deja presente*' }).Count) { $a.OFFICE = 'AUCUNE' }
if ($a.OFFICE -eq '365')  { Check-App 'Microsoft 365' 'Microsoft 365|Microsoft Office.*365' }
if ($a.OFFICE -eq '2021') {
    Check-App 'Office 2021' 'Office.*2021'
    $actif = Test-McieOfficeActive
    Check 'Applications' 'Office 2021 active' ($(if ($actif) { 'OK' } else { 'ATTENTION' })) 'Active' ($(if ($actif) { 'Active' } else { 'Pas encore : avec Internet, Word > Fichier > Compte (entrer la cle si Word la demande)' }))
}
if ($a.OFFICE -eq 'LIBRE') { Check-App 'LibreOffice' 'LibreOffice \d' }
# Icones de la bureautique sur le bureau (Office n'en cree pas : copiees du menu Demarrer par PostInstall.ps1). Un nom change par Microsoft ou
# LibreOffice les ferait manquer sans rien dire
$bureautiqueLa = if ($a.OFFICE -eq 'LIBRE') { Test-McieInstalle 'LibreOffice \d' } else { $a.OFFICE -in '365', '2021' -and (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe') }
if (-not $surPlace -and $bureautiqueLa) {
    # Reconnues a leur nom ou au programme vise : quand le client a deja la sienne (autre nom, recopiee d'un ancien PC), c'est elle qui reste
    # (rangement des doublons, Common.ps1)
    $shell = try { New-Object -ComObject WScript.Shell } catch { $null }
    $icones = @(Get-ChildItem 'C:\Users\Public\Desktop', $bureau -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object {
        [pscustomobject]@{ Nom = $_.BaseName; Exe = $(try { [IO.Path]::GetFileName($shell.CreateShortcut($_.FullName).TargetPath) } catch { '' }) }
    })
    $voulues = if ($a.OFFICE -eq 'LIBRE') { [ordered]@{ 'LibreOffice Writer' = 'swriter.exe'; 'LibreOffice Calc' = 'scalc.exe'; 'LibreOffice Impress' = 'simpress.exe' } }
               else { [ordered]@{ Word = 'WINWORD.EXE'; Excel = 'EXCEL.EXE'; PowerPoint = 'POWERPNT.EXE'; Outlook = 'OUTLOOK.EXE' } }
    $absentes = @($voulues.Keys | Where-Object { $n = $_; $e = $voulues[$_]; -not @($icones | Where-Object { $_.Nom -like "*$n*" -or ($_.Exe -and $_.Exe -eq $e) }) })
    Check 'Applications' 'Bureautique : icones sur le bureau' ($(if ($absentes) { 'ATTENTION' } else { 'OK' })) (@($voulues.Keys) -join ', ') ($(if ($absentes) { "Absentes : $($absentes -join ', ')" } else { 'Presentes' }))
}
# Office 365 : compte connecte dans Word par le technicien ou le client lui-meme (PostInstall.ps1 ouvre Word et attend, bouton « Passer »).
# Pas connecte : a faire par le client, jamais une erreur
if ($a.OFFICE -eq '365' -and -not $surPlace -and ($installed | Where-Object { $_ -match 'Microsoft 365|Microsoft Office.*365' })) {
    $c365 = Get-McieCompte365; $s365 = Read-McieIni (Join-Path $McieLogs 'office365.ini')
    $adresse365 = if ($c365.Adresses) { $c365.Adresses -join ', ' } else { 'adresse non lue' }
    if ($c365.Licences) { Check 'Applications' 'Office 365 : compte' 'OK' 'Connecte' $(if ($c365.Comptes) { "Compte connecte ($adresse365)" } else { 'Office active (licence Microsoft 365), adresse du compte non lue' }) }
    # Rapport relance depuis un autre compte Windows (il lit alors ce compte-la) : ce qui a ete lu dans la session du client a la fin de l'installation
    elseif ($s365.STATUT -eq 'CONNECTE') { Check 'Applications' 'Office 365 : compte' 'OK' 'Connecte' "$($s365.DETAIL) (lu le $($s365.DATE))" }
    else {
        # Compte sans licence : sans abonnement, ou abonnement d'un autre type que l'Office installe (« mauvais ID de produit » pour Microsoft)
        Check 'Applications' 'Office 365 : compte' 'ATTENTION' 'Connecte' $(if ($c365.Comptes) { "Compte $adresse365 connecte, mais sans licence Microsoft 365 (pas d'abonnement, ou abonnement qui ne couvre pas Microsoft 365 Apps pour les entreprises)" }
            else { 'Non connecte, a faire par le client (Word > Se connecter)' + $(if ($s365.STATUT -and $s365.STATUT -ne 'CONNECTE') { " : $($s365.DETAIL)" }) })
    }
}
Check-App 'AnyDesk' '^AnyDesk'
$codeAnyDesk = Get-McieAnyDesk
$ligneAnyDesk = "$env:COMPUTERNAME : $(if ($codeAnyDesk) { $codeAnyDesk } else { 'code AnyDesk non attribue' })"
# Tests du son, du casque et de la camera faits par le technicien (TestsMateriel.ps1) : jamais une erreur, un probleme est une ATTENTION
$tm = @{}; Get-Content (Join-Path $McieLogs 'tests-materiel.ini') -Encoding UTF8 -ErrorAction SilentlyContinue | ForEach-Object { $k, $v = "$_".Split('=', 2); if ($v -ne $null) { $tm[$k.Trim()] = $v.Trim() } }
if ($tm.Count) {
    foreach ($t in @(@('HAUTPARLEURS', 'Haut-parleurs du PC'), @('CASQUE', 'Son dans le casque'), @('CAMERA', 'Camera'))) {
        $v = "$($tm[$t[0]])"
        $texte = switch ($v) { 'OK' { 'Valide par le technicien' } 'NON' { 'Probleme signale par le technicien' } 'SANS' { 'Pas de casque pour le test' } 'ABSENTE' { 'Pas de camera sur ce PC' } default { if ($tm.ERREUR) { "Page des tests en erreur : $($tm.ERREUR)" } else { 'Test passe' } } }
        Check 'Materiel' $t[1] ($(if ($v -in 'OK', 'ABSENTE', 'SANS') { 'OK' } else { 'ATTENTION' })) 'Valide par le technicien' "$texte (le $($tm.DATE))"
    }
}
Check 'Applications' 'Code AnyDesk' ($(if ($codeAnyDesk) { 'OK' } else { 'ERREUR' })) 'Nom NetBIOS : Code AnyDesk' $ligneAnyDesk
# Type de client choisi au debut (aussi dans l'en-tete du rapport Pro, meme sans l'outil d'aide)
$clientVoulu = if ($a.CLIENT -eq 'CONTRAT') { 'CONTRAT' } else { 'PRO' }
$nomClient = @{ CONTRAT = 'Contrat'; PRO = 'Pro' }
# Outil d'aide (cles Pro seulement, sauf mis de cote) : present, et relie a l'adresse du type de client choisi au debut
if (Test-McieAide) {
    $aide = Read-McieIni (Join-Path $env:ProgramFiles 'MCIE Aide\aide.ini')
    $aideLa = (Test-Path (Join-Path $env:ProgramFiles 'MCIE Aide\MCIE-Aide.exe')) -and (Test-Path 'C:\Users\Public\Desktop\Aide MCIE.lnk')
    $mailVoulu = if ($clientVoulu -eq 'CONTRAT') { $cfg.MAIL_CONTRAT } else { $cfg.MAIL_PRO }
    $mailAide = if ($aide.PROFIL -eq 'CONTRAT') { $aide.MAIL_CONTRAT } else { $aide.MAIL_PRO }
    Check 'Applications' 'Aide MCIE' ($(if ($aideLa -and $aide.PROFIL -eq $clientVoulu -and $mailAide -and $mailAide -eq $mailVoulu) { 'OK' } else { 'ERREUR' })) "$($nomClient[$clientVoulu]) : $mailVoulu" `
        ($(if ($aideLa) { "$($nomClient["$($aide.PROFIL)"]) : $mailAide" } else { 'Non installe' }))
    $lanceAide = Get-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' 'Aide MCIE'
    Check 'Applications' "Aide MCIE a cote de l'heure a chaque ouverture de session" ($(if ($lanceAide -match '/barre$') { 'OK' } else { 'ATTENTION' })) 'Oui' ($(if ($lanceAide) { 'Oui' } else { 'Non' }))
    $tacheAide = Get-ScheduledTask -TaskPath '\MCIE\' -TaskName 'Mise a jour Aide MCIE' -ErrorAction SilentlyContinue
    Check 'Applications' 'Mise a jour automatique de l''Aide MCIE' ($(if ($tacheAide -and $tacheAide.State -ne 'Disabled') { 'OK' } else { 'ATTENTION' })) 'Tache planifiee active' ($(if ($tacheAide) { "$($tacheAide.State)" } else { 'Absente' }))
}
# GLPI (entreprise choisie dans la liste). Sous contrat : agent installe, en marche, et relie a cette entreprise
$tagGlpi = Get-McieTagGlpi $a
if ($tagGlpi -and $a.CLIENT -eq 'CONTRAT') {
    Check-App 'Agent GLPI' '^GLPI Agent'
    $tagPose = Get-McieReg 'HKLM:\SOFTWARE\GLPI-Agent' 'tag'
    Check 'Applications' 'GLPI : TAG de l''entreprise' ($(if ($tagPose -eq $tagGlpi) { 'OK' } else { 'ERREUR' })) $tagGlpi ($(if ($tagPose) { $tagPose } else { 'Aucun' }))
    $serviceGlpi = Get-Service glpi-agent -ErrorAction SilentlyContinue
    Check 'Applications' 'GLPI : service de l''agent' ($(if ($serviceGlpi.Status -eq 'Running') { 'OK' } else { 'ERREUR' })) 'Running' ($(if ($serviceGlpi) { "$($serviceGlpi.Status)" } else { 'Absent' }))
} elseif ($tagGlpi) {
    # Sans contrat : pas d'agent. L'envoi lui-meme se fait apres ce rapport, puisqu'il le contient
    $pret = Test-Path $McieEnvoi; $fait = @(Import-Csv (Join-Path $McieLogs 'actions.csv') -ErrorAction SilentlyContinue | Where-Object { $_.Etape -eq 'Envoi a GLPI' -and $_.Ok -eq 'True' }).Count -gt 0
    Check 'Applications' 'GLPI : nom du PC, code AnyDesk et rapport' ($(if ($pret -or $fait) { 'OK' } else { 'ERREUR' })) "Envoi avec le TAG $tagGlpi" ($(if ($pret) { 'Part juste apres ce rapport' } elseif ($fait) { 'Envoi termine' } else { 'Envoi non prepare' }))
}
if ($a.CLIENT -eq 'PRO' -and ($installed | Where-Object { $_ -match '^GLPI Agent' })) { Check 'Applications' 'Agent GLPI (client sans contrat)' 'ATTENTION' 'Absent' 'Present avant la mise a niveau : garde, il envoie l''inventaire complet' }
# Client absent de la liste des entreprises au debut de l'installation : a creer dans GLPI
if ($a.ENTREPRISE -and $a.ENTREPRISE -ne 'LISTE') {
    Check 'Applications' 'Entreprise dans GLPI' 'ATTENTION' 'Oui' ($(if ($a.ENTREPRISE -eq 'ABSENTE') { 'Absente de la liste : a creer dans GLPI, avec un TAG' } else { 'Pas verifiee : pas d''Internet au debut de l''installation' }))
}
# Mise a niveau : seulement le Chrome installe par MCIE pendant la mise a niveau (celui du client n'est pas regle), et le navigateur par defaut du client reste
$chromeMcie = -not $surPlace -or @(Import-Csv (Join-Path $McieLogs 'actions.csv') -ErrorAction SilentlyContinue | Where-Object { $_.Etape -eq 'Google Chrome' -and $_.Detail -like 'installeur*' -and $_.Ok -eq 'True' }).Count -gt 0
if ($chromeMcie -and ($installed | Where-Object { $_ -match 'Google Chrome' })) {
    $nav = Get-McieReg 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' 'ProgId'
    if (-not $surPlace) { Check 'Applications' 'Chrome navigateur par defaut' ($(if ($nav -eq 'ChromeHTML') { 'OK' } else { 'ATTENTION' })) 'ChromeHTML' $nav }
    Check-Eq 'Applications' 'Chrome : barre de favoris toujours visible' 1 (Get-McieReg 'HKLM:\SOFTWARE\Policies\Google\Chrome' 'BookmarkBarEnabled')
    $adb = Test-McieChromeRegle
    Check 'Applications' 'AdBlock dans Chrome' ($(if ($adb) { 'OK' } else { 'ERREUR' })) 'Installe et visible en haut' ($(if ($adb) { 'Regle en place' } else { 'Regle absente' }))
}

if (-not $surPlace -and (Get-McieProgIdAdobe)) {
    $pdf = Get-McieProgId '.pdf'
    Check 'Applications' 'Adobe lecteur PDF par defaut' ($(if ($pdf -eq (Get-McieProgIdAdobe)) { 'OK' } else { 'ATTENTION' })) (Get-McieProgIdAdobe) $pdf
}

# ------------------------------------------------------------ Transfert de donnees d'un ancien disque (case cochee au debut de l'installation)
# Resultat ecrit par MCIE-Transfert.exe (Logs\transfert.ini) : il part avec ce rapport, donc aussi dans GLPI
if ($surPlace) { }   # mise a niveau : les donnees du client restent sur place, pas de transfert
elseif ($a.TRANSFERT -ne 'OUI') { Check 'Transfert' 'Transfert de donnees' 'OK' 'Non demande' 'Non demande au debut de l''installation' }
else {
    $tr = Read-McieIni (Join-Path $McieLogs 'transfert.ini')
    $detailTr = "$($tr.TAILLE) depuis $($tr.SOURCE) vers $($tr.DESTINATION) : $($tr.ELEMENTS). $($tr.FICHIERS)"
    switch ("$($tr.STATUT)") {
        'FAIT'    { Check 'Transfert' 'Transfert de donnees' 'OK' 'Fait' $detailTr }
        'IGNORE'  { Check 'Transfert' 'Transfert de donnees' 'OK' 'Fait ou ignore par le technicien' "Ignore : $($tr.DETAIL)" }
        'ANNULE'  { Check 'Transfert' 'Transfert de donnees' 'ATTENTION' 'Fait' "Arrete en cours de route. $detailTr" }
        'ERREURS' { Check 'Transfert' 'Transfert de donnees' 'ATTENTION' 'Fait sans erreur' "$($tr.ERREURS) erreur(s) : $($tr.DETAIL). $(if ($tr.PREMIERES_ERREURS) { "Premieres : $($tr.PREMIERES_ERREURS). " })$detailTr" }
        default   { Check 'Transfert' 'Transfert de donnees' 'ERREUR' 'Fait ou ignore par le technicien' 'Pas de resultat : l''utilitaire ne s''est pas ouvert ou s''est ferme sans rien dire' }
    }
    if ($tr.STATUT -in 'FAIT', 'ERREURS', 'ANNULE') {
        if ([int]"0$($tr.NUAGE)" -gt 0) { Check 'Transfert' 'Transfert : fichiers OneDrive' 'ATTENTION' 'Sur l''ancien disque' "$($tr.NUAGE) fichier(s) seulement en ligne : ils reviennent en connectant OneDrive" }
        if ($tr.PST) { Check 'Transfert' 'Transfert : fichiers Outlook (PST)' 'ATTENTION' 'Ouverts dans Outlook' "A ouvrir dans Outlook (Fichier > Ouvrir > Fichier de donnees Outlook) : $($tr.PST)" }
    }
}

# ------------------------------------------------------------ Mises a jour et ecran
$majEtat = Read-McieIni (Join-Path $McieLogs 'maj-etat.txt')
$majOk = $majEtat.VERIFIEES -eq 'oui'
Check 'Mises a jour' 'Windows et pilotes' ($(if (-not $majOk -or $majEtat.RESTANTES) { 'ERREUR' } elseif ($majEtat.REPOSEES) { 'ATTENTION' } else { 'OK' })) 'Plus rien a installer' `
    ($(if (-not $majOk) { 'Non verifie jusqu''au bout' } elseif ($majEtat.RESTANTES) { "Refusees par Windows : $($majEtat.RESTANTES)" } elseif ($majEtat.REPOSEES) { "Installees, mais Windows les propose encore : $($majEtat.REPOSEES)" } else { "Aucune restante (recherche du $($majEtat.DATE))" }))
$facultatifs = $majOk -and $majEtat.FACULTATIFS -eq 'oui'
Check 'Mises a jour' 'Pilotes facultatifs' ($(if ($facultatifs) { 'OK' } else { 'ATTENTION' })) 'Tous installes' ($(if ($facultatifs) { 'Verifies par la derniere recherche' } else { 'Non verifies : Parametres > Windows Update > Options avancees > Mises a jour facultatives' }))
$sansPilote = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode=28' -OperationTimeoutSec 60 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name) ($($_.DeviceID))" })
Check 'Mises a jour' 'Materiel sans pilote' ($(if ($sansPilote) { 'ATTENTION' } else { 'OK' })) 'Aucun' ($(if ($sansPilote) { $sansPilote -join ', ' } else { 'Aucun' }))
$cartes = @(Get-CimInstance Win32_VideoController -OperationTimeoutSec 60)
$base = @($cartes | Where-Object { $_.Name -match 'Microsoft Basic Display|Carte vid.o de base|Affichage de base' })
$res = $cartes | Where-Object CurrentHorizontalResolution | Select-Object -First 1
Check 'Mises a jour' 'Pilote graphique' ($(if ($base) { 'ERREUR' } else { 'OK' })) 'Pilote du constructeur' "$(@($cartes | ForEach-Object Name) -join ', ') - $($res.CurrentHorizontalResolution) x $($res.CurrentVerticalResolution)"

# ------------------------------------------------------------ Etapes de l'installation qui ont echoue
# Sans cette ligne, le rapport disait « conforme » alors qu'une etape sans verification propre n'avait pas abouti
$actionsCsv = Join-Path $McieLogs 'actions.csv'
$actions = @(if (Test-Path $actionsCsv) { Import-Csv $actionsCsv })
foreach ($g in $actions | Group-Object Etape) {
    $r = $g.Group[-1]
    # Mise a jour refusee a un tour puis installee au suivant : la derniere recherche (controle « Windows et pilotes ») a le dernier mot
    if ($majOk -and $r.Etape -like 'Mises a jour Windows et pilotes (*') { continue }
    if ($r.Etape -eq 'Transfert de donnees') { continue }   # deja dans son propre controle, ci-dessus
    if ($r.Etape -eq 'Compte Microsoft 365') { continue }   # controle « Office 365 : compte », jamais une erreur
    if ($r.Ok -ne 'True') { Check 'Installation' $r.Etape 'ATTENTION' 'Reussi' $r.Detail }
}

# ------------------------------------------------------------ Rapport HTML
$ok  = @($checks | Where-Object Etat -eq 'OK').Count
$warn = @($checks | Where-Object Etat -eq 'ATTENTION').Count
$err = @($checks | Where-Object Etat -eq 'ERREUR').Count
$verdict = if (-not $majOk) { 'RAPPORT PROVISOIRE : mises a jour Windows et pilotes non verifiees' } elseif ($err -eq 0) { if ($surPlace) { 'Mise a niveau conforme' } else { 'Installation conforme' } } else { "$err point(s) a corriger" }
$logoB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $McieRoot 'Assets\logo-mcie-07.jpg')))
$enc = { param($s) [System.Net.WebUtility]::HtmlEncode("$s") }
$libelles = @{ Systeme = 'Système'; Securite = 'Sécurité'; 'Mises a jour' = 'Mises à jour'; Conserve = 'Conservé'; Transfert = 'Données'; Materiel = 'Matériel' }
# Ce qu'il faut regarder en premier : les erreurs, puis les points d'attention
$rows = foreach ($c in @($checks | Where-Object Etat -eq 'ERREUR') + @($checks | Where-Object Etat -eq 'ATTENTION') + @($checks | Where-Object Etat -eq 'OK')) {
    "<tr class='$($c.Etat)'><td class='cat'>$(& $enc $(if ($libelles[$c.Categorie]) { $libelles[$c.Categorie] } else { $c.Categorie }))</td><td>$(& $enc $c.Nom)</td><td>$(& $enc $c.Attendu)</td><td>$(& $enc $c.Constate)</td><td class='etat'>$($c.Etat)</td></tr>"
}
$actionRows = foreach ($r in $actions) { "<li class='$(if ($r.Ok -eq 'True') {'OK'} else {'ERREUR'})'>$(& $enc $r.Etape) : $(& $enc $r.Detail)</li>" }
# Duree de chaque etape, de la preparation du disque a la fin de l'installation
$durees = @(Get-McieDurees)
$texteDuree = { param([TimeSpan]$t) if ($t.TotalHours -ge 1) { '{0} h {1:00} min' -f [Math]::Floor($t.TotalHours), $t.Minutes } elseif ($t.TotalMinutes -ge 1) { '{0} min {1:00} s' -f $t.Minutes, $t.Seconds } else { "$($t.Seconds) s" } }
$blocDurees = if ($durees) {
    $toutes = [TimeSpan]::Zero; $durees | ForEach-Object { $toutes += $_.Duree }
    "<h2>Durée des étapes</h2><table class='durees'>" + (@($durees | ForEach-Object { "<tr><td>$(& $enc $_.Nom)</td><td>$(& $texteDuree $_.Duree)</td></tr>" }) -join "`n") + "<tr><th>Total</th><th>$(& $texteDuree $toutes)</th></tr></table>"
}
$date = Get-Date
$html = @"
<!doctype html><html lang="fr"><head><meta charset="utf-8"><title>Rapport $env:COMPUTERNAME</title>
<style>
body{font-family:Segoe UI,Arial,sans-serif;background:#111;color:#eee;margin:0;padding:24px}
header{display:flex;align-items:center;gap:24px;border-bottom:1px solid #333;padding-bottom:16px}
header img{height:110px}
h1{margin:0;font-size:24px} .meta{color:#aaa;font-size:14px}
.verdict{font-size:20px;margin:20px 0;padding:12px 16px;border-radius:6px}
.v-ok{background:#12391f;color:#7ee2a0}.v-ko{background:#4a1515;color:#ff9b9b}
.anydesk{font-size:22px;font-weight:bold;margin:0 0 20px;padding:12px 16px;border-radius:6px;background:#1d1d1d}
table{border-collapse:collapse;width:100%;font-size:14px}
th,td{padding:6px 10px;border-bottom:1px solid #2a2a2a;text-align:left;vertical-align:top;overflow-wrap:anywhere}
th{background:#1d1d1d} th,.cat,.etat{white-space:nowrap} .etat{font-weight:bold}
table.durees{width:auto;min-width:420px}
tr.OK .etat{color:#5fd38a} tr.ATTENTION .etat{color:#f2c14e} tr.ERREUR .etat{color:#ff6b6b}
li.OK{color:#bbb} li.ERREUR{color:#ff6b6b}
</style></head><body>
<header><img src="data:image/jpeg;base64,$logoB64" alt="MCIE"><div>
<h1>$(if ($surPlace) { "Rapport de mise &agrave; niveau vers Windows 11 $editionWin" } else { "Rapport d'installation Windows 11 $edition" })</h1>
<div class="meta">PC : <b>$env:COMPUTERNAME</b> &middot; Utilisateur : <b>$(& $enc $a.UTILISATEUR)</b> $(if ($edition -eq 'Pro') { "&middot; Client : <b>$($nomClient[$clientVoulu])</b>" }) &middot; $($date.ToString('dd/MM/yyyy HH:mm'))<br>
$(& $enc $os.Caption) $($os.Version) $(if ($surPlace) { "&middot; Avant : $(& $enc $a.WINDOWS_AVANT)" }) &middot; N&deg; de serie : $((Get-CimInstance Win32_BIOS -OperationTimeoutSec 60).SerialNumber) &middot; UUID : $(& $enc $uuidPc) &middot; $((Get-CimInstance Win32_ComputerSystem -OperationTimeoutSec 60).Manufacturer) $((Get-CimInstance Win32_ComputerSystem -OperationTimeoutSec 60).Model)</div>
</div></header>
<div class="verdict $(if ($err -eq 0) {'v-ok'} else {'v-ko'})">$verdict &mdash; $ok OK, $warn attention, $err erreur(s)</div>
<div class="anydesk">$(& $enc $ligneAnyDesk)</div>
<table><tr><th>Catégorie</th><th>Contrôle</th><th>Attendu</th><th>Constaté</th><th>État</th></tr>
$($rows -join "`n")
</table>
$blocDurees
<h2>Journal des actions</h2><ul>$($actionRows -join "`n")</ul>
<p class="meta">Journaux complets : C:\MCIE\Logs</p>
</body></html>
"@

$name = 'Rapport-MCIE-{0}{2}-{1:yyyyMMdd-HHmm}.html' -f $env:COMPUTERNAME, $date, $(if ($majOk) { '' } else { '-PROVISOIRE' })
$file = Join-Path $McieLogs $name
[IO.File]::WriteAllText($file, $html, [Text.UTF8Encoding]::new($true))
Copy-Item $file "$env:SystemDrive\" -Force -ErrorAction SilentlyContinue   # directement dans C:\, pas sur le bureau
$usb = Get-McieUsbRoot
if ($usb) {
    New-Item -ItemType Directory -Force -Path (Join-Path $usb 'Rapports') | Out-Null
    Copy-Item $file (Join-Path $usb 'Rapports') -Force -ErrorAction SilentlyContinue
}
Write-McieLog "Rapport : $file ($verdict)" ($(if ($err -eq 0) { 'OK' } else { 'ERREUR' }))
# Le meme dans GLPI : par l'agent s'il est sur ce PC, sinon envoye d'ici (client sans contrat). Listes sans noms de colonnes, dans l'ordre lu par
# le plugin (src/Installations.php)
$pourGlpi = [ordered]@{
    v = 1; mode = $(if ($surPlace) { 'miseaniveau' } else { 'installation' }); date = $date.ToString('yyyy-MM-ddTHH:mm:sszzz'); provisoire = -not $majOk
    nom = "$env:COMPUTERNAME"; utilisateur = "$($a.UTILISATEUR)"; windows = "$($os.Caption) $($os.Version)"; avant = $(if ($surPlace) { "$($a.WINDOWS_AVANT)" } else { '' })
    controles = @($checks | ForEach-Object { , @("$($_.Categorie)", "$($_.Nom)", "$($_.Etat)", "$($_.Attendu)", "$($_.Constate)") })
    durees = @($durees | ForEach-Object { , @("$($_.Nom)", [int]$_.Duree.TotalSeconds) })
    actions = @($actions | ForEach-Object { , @("$($_.Etape)", [int]($_.Ok -eq 'True'), "$($_.Detail)") })
}
Send-McieRapportGlpi $pourGlpi
Send-McieEnvoiGlpi $pourGlpi $codeAnyDesk
if ($repris) {
    if ($cfg.EDITION -eq 'Famille') { Remove-McieWifi $cfg.WIFI_SSID }
    Unregister-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Confirm:$false -ErrorAction SilentlyContinue
    # Le PC a ete coupe avant le rangement des icones du bureau (fait en dernier par PostInstall.ps1). Mise a niveau : Icones.ps1 ne range que
    # les icones ajoutees, d'apres le releve fait sous Windows 10
    if (Test-Path "$PSScriptRoot\Icones.ps1") {
        $p = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\Icones.ps1`""
        [void]$p.WaitForExit(60000)
    }
}
if ($Open) { Start-Process $file }
