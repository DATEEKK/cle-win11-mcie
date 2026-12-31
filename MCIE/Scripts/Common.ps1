# Fonctions partagees par les scripts MCIE.
$ErrorActionPreference = 'Continue'
$Global:McieRoot = 'C:\MCIE'
$Global:McieLogs = Join-Path $McieRoot 'Logs'
New-Item -ItemType Directory -Force -Path $McieLogs | Out-Null

function Read-McieIni([string]$Path) {
    $h = [ordered]@{}
    if (Test-Path $Path) {
        foreach ($line in Get-Content -LiteralPath $Path) {
            if ($line -match '^\s*#' -or $line -notmatch '=') { continue }
            $i = $line.IndexOf('=')
            $h[$line.Substring(0, $i).Trim()] = $line.Substring($i + 1).Trim()
        }
    }
    return $h
}

function Get-McieApps {
    Get-Content -LiteralPath (Join-Path $McieRoot 'apps.txt') |
        Where-Object { $_ -and $_ -notmatch '^\s*#' } |
        ForEach-Object {
            $f = $_.Split(';')
            [pscustomobject]@{ Num = $f[0].Trim(); Nom = $f[1]; Type = $f[2]; Valeur = $f[3]; Args = $f[4]; Detection = $f[5]; Source = $f[6]; Winget = $f[7] }
        }
}

# Reponses donnees au debut de l'installation. answers.ini est supprime a la fin
# (sa presence veut dire "installation en cours" pour Ask.cmd) ; attendu.ini garde les memes valeurs pour le rapport.
function Get-McieAnswers {
    $a = Read-McieIni (Join-Path $McieRoot 'answers.ini')
    if ($a.Count -eq 0) { $a = Read-McieIni (Join-Path $McieLogs 'attendu.ini') }
    return $a
}

function Get-McieConfig { Read-McieIni (Join-Path $McieRoot 'config.ini') }

function Write-McieLog([string]$Message, [string]$Level = 'INFO') {
    $line = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Level, $Message
    $color = @{ INFO = 'Gray'; OK = 'Green'; ERREUR = 'Red'; ETAPE = 'Cyan' }[$Level]
    if (-not $color) { $color = 'Yellow' }
    Write-Host $line -ForegroundColor $color
    Add-Content -LiteralPath (Join-Path $McieLogs 'mcie.log') -Value $line -Encoding UTF8
}

function Set-McieReg([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord') {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}

function Get-McieReg([string]$Path, [string]$Name) {
    try { (Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop).$Name } catch { $null }
}

# Reglages de Windows pour toute la machine : installation neuve (Specialize.ps1) et mise a niveau d'un PC client (-SurPlace, MiseANiveau.ps1)
function Set-McieReglagesMachine([switch]$SurPlace) {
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
    # Controle de compte d'utilisateur : « Ne jamais avertir », comme le curseur de Windows tout en bas (choix de Val, 2026-12-22).
    # EnableLUA reste a 1 : a 0, les applications du Microsoft Store ne s'ouvrent plus.
    $uac = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
    Set-McieReg $uac 'EnableLUA' 1
    Set-McieReg $uac 'ConsentPromptBehaviorAdmin' 0
    Set-McieReg $uac 'PromptOnSecureDesktop' 0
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
    # Mise a niveau d'un PC client : un reglage deja choisi reste, et l'expiration des mots de passe n'est pas touchee
    $ps = 'HKLM:\SOFTWARE\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell'
    if (-not $SurPlace -or -not (Get-McieReg $ps 'ExecutionPolicy')) { Set-McieReg $ps 'ExecutionPolicy' 'RemoteSigned' String }
    # Mots de passe sans expiration
    if (-not $SurPlace) { net.exe accounts /maxpwage:UNLIMITED | Out-Null }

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
}

# Reglages de Chrome quand c'est MCIE qui l'installe
function Set-McieChrome {
    Set-McieReg 'HKLM:\SOFTWARE\Policies\Google\Chrome' 'BookmarkBarEnabled' 1   # barre de favoris toujours visible
    # AdBlock (Chrome Web Store) : installe au premier lancement de Chrome (fait par PostInstall.ps1) et epingle a droite de la barre d'adresse.
    # force_installed : avec normal_installed, Chrome attendait l'accord de l'utilisateur et AdBlock restait invisible (premier test sur
    # un vrai PC). L'utilisateur peut le mettre en pause sur un site, pas le retirer.
    Set-McieReg 'HKLM:\SOFTWARE\Policies\Google\Chrome' 'ExtensionSettings' '{"gighmmpiobklfepjocnamgkkbiglidom":{"installation_mode":"force_installed","update_url":"https://clients2.google.com/service/update2/crx","toolbar_pin":"force_pinned"}}' String
}

# Chrome a ete installe et regle par MCIE (pas celui qu'un client avait deja)
function Test-McieChromeRegle { (Get-McieReg 'HKLM:\SOFTWARE\Policies\Google\Chrome' 'ExtensionSettings') -match 'gighmmpiobklfepjocnamgkkbiglidom.*force_installed' }

# Mise a niveau d'un PC client (reponse MODE=MISEANIVEAU) : ce qui existait avant, releve avant la migration (MiseANiveau.ps1) puis
# compare a la fin (Verify.ps1). Rien n'est modifie : lecture seule.
$Global:McieEtatAvant = Join-Path $McieLogs 'avant.json'
function Get-McieEtatClient {
    $reseau = @(foreach ($c in @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object HardwareInterface)) {
        $r = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($c.InterfaceGuid)" -ErrorAction SilentlyContinue
        $dns = "$($r.NameServer)" -replace '[,\s]+', ', '
        [pscustomobject]@{
            Mac = "$($c.MacAddress)"; Nom = "$($c.Name)"
            Adresse = $(if ($r -and $r.EnableDHCP -eq 0) { "fixe $(@($r.IPAddress) -join ', ') / $(@($r.SubnetMask) -join ', '), passerelle $(@($r.DefaultGateway) -join ', ')" } else { 'automatique' })
            Dns = $(if ($dns) { $dns } else { 'automatique' })
        }
    })
    $lecteurs = @(Get-ChildItem 'HKCU:\Network' -ErrorAction SilentlyContinue | ForEach-Object { "$($_.PSChildName.ToUpper()): $((Get-ItemProperty $_.PSPath).RemotePath)" })
    # Sans les elements que Windows remplace ou retire lui-meme pendant une mise a niveau
    $logiciels = @(foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                                 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*') {
        Get-ItemProperty $k -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -and $_.SystemComponent -ne 1 -and -not $_.ParentKeyName } | ForEach-Object { "$($_.DisplayName)" }
    }) | Where-Object { $_ -notmatch '^Microsoft (Edge|Update Health)|OneDrive|\bKB\d{6}|Assistant .*Windows 1|Windows 1\d .*Assistant|PC Health Check|int.grit. du PC' } | Sort-Object -Unique
    [pscustomobject]@{ Reseau = $reseau; Lecteurs = $lecteurs; Logiciels = @($logiciels); Fond = "$(Get-McieReg 'HKCU:\Control Panel\Desktop' 'WallPaper')" }
}
# Tache planifiee qui lance la suite de l'installation a l'ouverture de session, avec les droits administrateur. $Compte : nom ou SID.
function Register-McieSuite([string]$Script, [string]$Options, [string]$Compte) {
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Script`" $Options"
    $declencheur = New-ScheduledTaskTrigger -AtLogOn -User $Compte
    $principal = New-ScheduledTaskPrincipal -UserId $Compte -LogonType Interactive -RunLevel Highest
    $reglages = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 8)
    Register-ScheduledTask -TaskName 'MCIE-Suite-Installation' -Action $action -Trigger $declencheur -Principal $principal -Settings $reglages -Force -ErrorAction Stop | Out-Null
}
# Fin de l'installation : plus d'ouverture de session automatique, ni de mot de passe en clair sur le PC. Mise a niveau : une ouverture de
# session automatique reglee par le client reste.
function Clear-McieSecrets([bool]$MiseANiveau) {
    if (-not $MiseANiveau) {
        $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
        Set-McieReg $wl 'AutoAdminLogon' '0' String
        Remove-ItemProperty -Path $wl -Name 'DefaultPassword', 'AutoLogonCount' -ErrorAction SilentlyContinue
    }
    Remove-Item (Join-Path $McieRoot 'answers.ini') -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $PSScriptRoot 'mcie-apart-*.ps1'), (Join-Path ([IO.Path]::GetTempPath()) 'mcie-apart-*.ps1') -Force -ErrorAction SilentlyContinue   # commandes lancees a part (Start-McieAPart) : une cle de licence peut y etre
    $cfgPc = Join-Path $McieRoot 'config.ini'
    if (Test-Path $cfgPc) { (Get-Content $cfgPc) -replace '^MDP_ADMIN2=.*', 'MDP_ADMIN2=' -replace '^LIEN_BITDEFENDER=.+', 'LIEN_BITDEFENDER=retire' -replace '^(WIFI_MDP|GLPI_SERVEUR|CLE_WINDOWS|CLE_OFFICE2021)=.*', '$1=' | Set-Content $cfgPc -Encoding UTF8 }
}
# Autre antivirus que celui de Windows et que Bitdefender, d'apres le Centre de securite ('' s'il n'y en a pas) : deux antivirus se genent
function Get-McieAutreAntivirus {
    @(Get-CimInstance -Namespace 'root\SecurityCenter2' -ClassName AntiVirusProduct -OperationTimeoutSec 60 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.displayName)" } |
        Where-Object { $_ -and $_ -notmatch 'Windows Defender|Microsoft Defender|Bitdefender Endpoint Security' } | Select-Object -Unique) -join ', '   # un Bitdefender grand public compte comme un autre antivirus
}

# Acces a SystemParametersInfo (effets visuels).
if (-not ('McieSpi' -as [type])) {
    try { Add-Type -ErrorAction Stop @'
using System;
using System.Runtime.InteropServices;
public static class McieSpi {
    [StructLayout(LayoutKind.Sequential)]
    public struct ANIMATIONINFO { public uint cbSize; public int iMinAnimate; }
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, IntPtr pvParam, uint flags);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, ref int pvParam, uint flags);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, ref ANIMATIONINFO pvParam, uint flags);
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, string pvParam, uint flags);
    [DllImport("kernel32.dll")]
    public static extern uint SetThreadExecutionState(uint etat);
}
'@ } catch { Write-Warning "Add-Type McieSpi : $_" }
}

# Acces a IDesktopWallpaper (fond d'ecran et sa position, comme Parametres > Personnalisation).
if (-not ('McieWallpaper' -as [type])) {
    try { Add-Type -ErrorAction Stop @'
using System;
using System.Runtime.InteropServices;
[ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMcieDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID, [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint monitorIndex);
    uint GetMonitorDevicePathCount();
    void GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID, IntPtr displayRect);
    void SetBackgroundColor(uint color);
    uint GetBackgroundColor();
    void SetPosition(int position);
    int GetPosition();
}
// PowerShell ne voit pas l'interface d'un objet COM : on passe par ces methodes statiques.
public static class McieWallpaper {
    static IMcieDesktopWallpaper Create() {
        return (IMcieDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")));
    }
    // position : 0 = centrer, 1 = mosaique, 2 = etirer, 3 = ajuster, 4 = remplir, 5 = etendre
    public static void Set(string path, int position, uint color) {
        IMcieDesktopWallpaper w = Create();
        w.SetBackgroundColor(color);
        w.SetWallpaper(null, path);
        w.SetPosition(position);
    }
    public static int GetPosition() { return Create().GetPosition(); }
}
'@ } catch { Write-Warning "Add-Type McieWallpaper : $_" }
}

# Pour ces reglages, l'action GET = action SET - 1.
$Global:McieSpiBool = [ordered]@{
    'Animations generales (UIEffects)'                       = @{ Set = 0x103F; Value = $true  }
    'Faire disparaitre ou apparaitre les menus'              = @{ Set = 0x1003; Value = $true  }
    'Fondu des menus'                                        = @{ Set = 0x1013; Value = $true  }
    'Afficher les listes modifiables (animation)'            = @{ Set = 0x1005; Value = $false }
    'Faire defiler regulierement la zone de liste'           = @{ Set = 0x1007; Value = $false }
    'Faire disparaitre les elements du menu apres un clic'   = @{ Set = 0x1015; Value = $false }
    'Faire disparaitre ou apparaitre les infobulles'         = @{ Set = 0x1017; Value = $true  }
    'Fondu des infobulles'                                   = @{ Set = 0x1019; Value = $true  }
    'Ombres sous le pointeur de la souris'                   = @{ Set = 0x101B; Value = $true  }
    'Ombre sous les fenetres'                                = @{ Set = 0x1025; Value = $false }
    'Animer les controles a l''interieur des fenetres'       = @{ Set = 0x1043; Value = $false }
}

# Options de performances de Windows : "Parametres personnalises", les memes cases que sur la capture de MCIE
function Set-McieEffets {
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
}

# Demarrage et recuperation : pas de liste de systemes au demarrage, evenement note dans le journal,
# pas de redemarrage automatique apres un ecran bleu (le message reste lisible), pas de fichier de vidage.
function Set-McieDemarrage {
    $cc = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'
    Set-McieReg $cc 'LogEvent' 1
    Set-McieReg $cc 'AutoReboot' 0
    Set-McieReg $cc 'CrashDumpEnabled' 0
    Set-McieReg $cc 'Overwrite' 1
    # Plusieurs Windows sur le PC (mise a niveau d'un PC client) : la liste reste, sinon l'autre ne serait plus accessible
    if (@(& "$env:SystemRoot\System32\bcdedit.exe" /enum | Select-String 'winload').Count -gt 1) { return }
    & "$env:SystemRoot\System32\bcdedit.exe" /timeout 0 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "bcdedit : code $LASTEXITCODE" }
}

# Mise en veille : jamais, sur secteur comme sur batterie, dans tous les modes d'alimentation du PC : ecran, veille, veille prolongee et
# veille automatique apres un reveil. Fermer le capot ou appuyer sur le bouton garde le reglage de Windows.
$Global:McieVeilles = @(
    @('Ecran', '7516b95f-f776-4464-8c53-06167f40cc99', '3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e'),
    @('Mise en veille', '238c9fa8-0aad-41ed-83f4-97be242c8f20', '29f6c1db-86da-48c5-9fdb-f2b67b1f44da'),
    @('Veille prolongee', '238c9fa8-0aad-41ed-83f4-97be242c8f20', '9d7815a6-7ee4-497e-8888-515a05f02364'),
    @('Veille apres un reveil', '238c9fa8-0aad-41ed-83f4-97be242c8f20', '7bc4a2f9-d8fc-4469-b07b-33eb785aaca0')
)
function Set-McieVeille {
    $modes = @(powercfg.exe /list | ForEach-Object { if ($_ -match '([0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})') { $Matches[1] } })
    foreach ($m in $modes) { foreach ($v in $McieVeilles) {
        powercfg.exe /setacvalueindex $m $v[1] $v[2] 0 2>&1 | Out-Null
        powercfg.exe /setdcvalueindex $m $v[1] $v[2] 0 2>&1 | Out-Null
    } }
    powercfg.exe /setactive SCHEME_CURRENT 2>&1 | Out-Null
}
# Delais encore actifs dans le mode utilise ('' : aucun). powercfg donne les valeurs en hexadecimal, secteur puis batterie, a la fin.
function Get-McieVeille {
    $reste = foreach ($v in $McieVeilles) {
        $x = @(powercfg.exe /query SCHEME_CURRENT $v[1] $v[2] 2>$null | ForEach-Object { if ($_ -match ':\s*0x([0-9a-f]{8})\s*$') { [Convert]::ToInt64($Matches[1], 16) } })
        if ($x.Count -ge 2 -and ($x[-1] -or $x[-2])) { "$($v[0]) ($($x[-2] / 60) min sur secteur, $($x[-1] / 60) min sur batterie)" }
    }
    return ($reste -join ', ')
}

# Taille d'un dossier pendant qu'un installeur y travaille : un fichier efface pendant la lecture arrete Get-ChildItem, meme avec
# SilentlyContinue. Une simple mesure ne doit jamais arreter l'installation : au pire, elle rend la taille deja comptee.
function Get-McieTaille([string]$Dossier) {
    $s = 0.0
    try { Get-ChildItem -LiteralPath $Dossier -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object { $s += $_.Length } } catch { }
    return $s
}

# Cle Office 2021 saisie au debut : entree puis activee avec l'outil d'Office (ospp.vbs). Renvoie '' si Office est active, sinon la raison.
function Get-McieOspp { "$env:ProgramFiles\Microsoft Office\Office16\OSPP.VBS", "$env:ProgramFiles\Microsoft Office\root\Office16\OSPP.VBS" | Where-Object { Test-Path $_ } | Select-Object -First 1 }
# Une option d'ospp.vbs, arretee au bout de 2 minutes si elle ne repond pas : l'installation n'attend jamais Office
function Invoke-McieOspp([string]$Option) {
    $ospp = Get-McieOspp; if (-not $ospp) { return '' }
    $sortie = Join-Path $env:TEMP "mcie-ospp-$PID.txt"
    try {
        $p = Start-Process cscript.exe -ArgumentList "//nologo `"$ospp`" $Option" -WindowStyle Hidden -RedirectStandardOutput $sortie -PassThru -ErrorAction Stop
        if (-not $p.WaitForExit(120000)) { $p.Kill(); return 'pas de reponse' }
        return "$(Get-Content -LiteralPath $sortie -Raw -ErrorAction SilentlyContinue)"
    } catch { return "$_" } finally { Remove-Item -LiteralPath $sortie -Force -ErrorAction SilentlyContinue }
}
# Microsoft retire peu a peu VBScript de Windows, dont ospp.vbs (Office) et slmgr.vbs (Windows) ont besoin. Sans lui, les memes demandes sont faites
# directement au service de licences de Windows, avec la cle du client ou de l'entreprise.
$Global:McieLicenceWindows = '55c92734-d682-4d71-983e-d6ec3f16059f'
$Global:McieLicenceOffice = '0ff1ce15-a989-479d-af46-f275c6370663'
function Test-McieVbs { (Test-Path "$env:SystemRoot\System32\cscript.exe") -and (Test-Path "$env:SystemRoot\System32\vbscript.dll") }
function Get-McieLicences([string]$Application) { @(Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='$Application' AND PartialProductKey IS NOT NULL" -OperationTimeoutSec 120 -ErrorAction SilentlyContinue) }
# Rend '' si c'est fait, sinon la raison. -Cle vide : activation seulement.
function Set-McieLicence([string]$Application, [string]$Cle, [switch]$SansActiver) {
    $code = { param($e) $n = try { $e.Exception.ErrorData.CimInstanceProperties['error_Code'].Value } catch { }; if (-not $n) { $n = $e.Exception.StatusCode }; if ($n) { ' (0x{0:X8})' -f [uint32]$n } }
    if ($Cle) {
        try {
            $service = Get-CimInstance SoftwareLicensingService -OperationTimeoutSec 120 -ErrorAction Stop
            [void](Invoke-CimMethod -InputObject $service -MethodName InstallProductKey -Arguments @{ ProductKey = $Cle } -OperationTimeoutSec 120 -ErrorAction Stop)
            [void](Invoke-CimMethod -InputObject $service -MethodName RefreshLicenseStatus -OperationTimeoutSec 120 -ErrorAction SilentlyContinue)
        } catch { return "cle refusee$(& $code $_)" }
    }
    if ($SansActiver) { return '' }
    $detail = ''
    foreach ($p in Get-McieLicences $Application) { if ($p.LicenseStatus -ne 1) { try { [void](Invoke-CimMethod -InputObject $p -MethodName Activate -OperationTimeoutSec 180 -ErrorAction Stop) } catch { $detail = & $code $_ } } }
    if (Get-McieLicences $Application | Where-Object LicenseStatus -eq 1) { return '' }
    return "activation a terminer$detail"
}
function Test-McieOfficeActive {
    if ((Test-McieVbs) -and (Get-McieOspp)) { return (Invoke-McieOspp '/dstatus') -match 'LICENSE STATUS:\s*---LICENSED---' }
    return [bool](Get-McieLicences $McieLicenceOffice | Where-Object LicenseStatus -eq 1)
}
# Cle Office 2021 refusee : cause la plus probable, d'apres le code du service de licences (0xC004F050 : cle invalide ; 0xC004F069 : produit de
# la cle absent du PC, donc cle d'une autre edition que celle installee par office-2021.xml)
function Add-McieAideCle([string]$Raison) {
    if ($Raison -match '0xC004F050') { return "$Raison : cle invalide (faute de frappe ?)" }
    if ($Raison -match '0xC004F069') { return "$Raison : cle d'une autre edition d'Office que Professionnel Plus 2021 (Famille et Etudiant, Famille et Petite Entreprise ?)" }
    return $Raison
}
# -SansActiver : cle seulement posee, Word s'activera une fois le PC connecte (PostInstall.ps1, fin de l'etape 10 b : pas d'Internet, et answers.ini,
# seul endroit ou la cle tapee au debut est gardee, est efface a la fin)
function Set-McieCleOffice([string]$Cle, [switch]$SansActiver) {
    if (-not (Test-McieVbs) -or -not (Get-McieOspp)) { return Add-McieAideCle (Set-McieLicence $McieLicenceOffice $Cle -SansActiver:$SansActiver) }
    $r = Invoke-McieOspp "/inpkey:$Cle"
    if ($r -notmatch 'successful') { return Add-McieAideCle "cle refusee par Office$(if ($r -match '0x[0-9A-Fa-f]{8}') { " ($($Matches[0]))" })" }
    if ($SansActiver) { return '' }
    $r = Invoke-McieOspp '/act'
    if (Test-McieOfficeActive) { return '' }
    return "cle acceptee, activation a terminer dans Word$(if ($r -match '0x[0-9A-Fa-f]{8}') { " ($($Matches[0]))" })"
}
# Cle et activation de Windows ou d'Office 2021, faites a part : le service de licences de Windows peut ne plus repondre (slmgr.vbs, ospp.vbs et
# ses fonctions attendent alors sans fin). Rend '' si c'est fait, sinon la raison.
function Invoke-McieLicence([ValidateSet('WindowsCle', 'WindowsActiver', 'OfficeCle')][string]$Quoi, [string]$Cle, [int]$Secondes = 180) {
    $r = Start-McieAPart -Common -Secondes $Secondes -Valeurs @{ Quoi = $Quoi; Cle = $Cle } -Code {
        $slmgr = "$env:SystemRoot\System32\slmgr.vbs"
        $raison = switch ($Quoi) {
            'WindowsCle' { if (Test-McieVbs) { cscript.exe //nologo $slmgr /ipk $Cle | Out-Null; '' } else { Set-McieLicence $McieLicenceWindows $Cle -SansActiver } }
            'WindowsActiver' { if (Test-McieVbs) { cscript.exe //nologo $slmgr /ato | Out-Null; '' } else { Set-McieLicence $McieLicenceWindows '' } }
            'OfficeCle' { Set-McieCleOffice $Cle }
        }
        "RAISON|$raison"
    }
    if ($r.Sortie -match '(?m)^RAISON\|(.*)$') { return $Matches[1].Trim() }
    if (-not $r.Fini) { return "pas de reponse du service de licences de Windows en $([Math]::Ceiling($Secondes / 60)) min" }
    return "$($r.Sortie -replace '(?s)^.*ERREUR\|')"
}

# Lance Interface.ps1 a part et rend sa reponse : @{ Ok; Detail }. Arrete au bout de $Secondes, quoi qu'il arrive.
# Son journal (interface-<action>.log, dans Logs) dit ou il s'est arrete.
function Invoke-McieInterface([string]$Action, [int]$Secondes) {
    $sortie = Join-Path $McieLogs "interface-$Action.txt"
    Remove-Item $sortie -Force -ErrorAction SilentlyContinue
    try {
        $p = Start-Process powershell.exe -WindowStyle Hidden -PassThru -RedirectStandardOutput $sortie -ArgumentList "-NoProfile -ExecutionPolicy Bypass -MTA -File `"$PSScriptRoot\Interface.ps1`" -Action $Action" -ErrorAction Stop
        if (-not $p.WaitForExit(1000 * $Secondes)) { $p.Kill(); return @{ Ok = $false; Detail = "arrete au bout de $Secondes s : $(Get-Content (Join-Path $McieLogs "interface-$Action.log") -ErrorAction SilentlyContinue | Select-Object -Last 1)" } }
        $p.WaitForExit()
        $reponse = "$(Get-Content $sortie -ErrorAction SilentlyContinue | Where-Object { $_ -match '^(OK|NON)\|' } | Select-Object -Last 1)"
        if (-not $reponse) { return @{ Ok = $false; Detail = 'pas de reponse' } }
        return @{ Ok = $reponse -like 'OK|*'; Detail = $reponse -replace '^(OK|NON)\|' }
    } catch { return @{ Ok = $false; Detail = "$_" } }
    finally { Remove-Item $sortie -Force -ErrorAction SilentlyContinue }
}

# Lance un programme par l'explorateur, donc avec les droits normaux du client : ce script, lui, est administrateur
function Start-McieCommeClient([string]$Exe, [string]$Options = '') {
    $lien = Join-Path $McieRoot "lancer-$([IO.Path]::GetFileNameWithoutExtension($Exe)).lnk"
    $l = (New-Object -ComObject WScript.Shell).CreateShortcut($lien); $l.TargetPath = $Exe; $l.Arguments = $Options; $l.Save()
    Start-Process explorer.exe -ArgumentList "`"$lien`""
    Start-Sleep 4; Remove-Item $lien -Force -ErrorAction SilentlyContinue
}

# Office 365 : compte Microsoft 365 connecte dans Office par le technicien ou le client lui-meme (le script n'entre jamais d'adresse ni de mot de
# passe). Lu dans la session de l'utilisateur, aux endroits que Microsoft donne pour remettre a zero l'activation de Microsoft 365 Apps
# (learn.microsoft.com, « Reset Microsoft 365 Apps for enterprise activation state » et « vnextdiag ») : licence de l'abonnement, un fichier par
# licence dans %LOCALAPPDATA%\Microsoft\Office\Licenses, et comptes connectes dans HKCU\...\Office\16.0\Common\Identity\Identities.
# Connecte : les deux (l'attente de PostInstall.ps1 ne s'arrete que la-dessus). La licence seule suffit a dire qu'Office est active.
function Get-McieCompte365 {
    $licences = @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Microsoft\Office\Licenses') -Recurse -File -Force -ErrorAction SilentlyContinue).Count
    $comptes = @(Get-ChildItem 'HKCU:\Software\Microsoft\Office\16.0\Common\Identity\Identities' -ErrorAction SilentlyContinue)
    $adresses = @(foreach ($c in $comptes) {
        $p = Get-ItemProperty -LiteralPath $c.PSPath -ErrorAction SilentlyContinue
        @("$($p.EmailAddress)", "$($p.SignInName)") -match '^[^@\s]+@[^@\s]+\.[^@\s]+$' | Select-Object -First 1
    }) | Select-Object -Unique
    [pscustomobject]@{ Licences = $licences; Comptes = $comptes.Count; Adresses = @($adresses); Connecte = $licences -gt 0 -and $comptes.Count -gt 0 }
}

# Applications Windows retirees : par Specialize.ps1, puis une seconde fois a la fin (Office ou une mise a jour peut en ramener une)
$Global:McieAppsRetirees = 'MicrosoftCorporationII.MicrosoftFamily', 'Microsoft.WindowsFeedbackHub', 'Microsoft.GetHelp',
    'Microsoft.BingNews', 'Microsoft.OutlookForWindows', 'MicrosoftCorporationII.QuickAssist',
    'Microsoft.SkypeApp', 'Microsoft.MicrosoftSolitaireCollection', 'Microsoft.Wallet'

# Icones a garder visibles a cote de l'heure (les autres restent derriere la fleche)
function Get-McieIconesHeure {
    if ((Get-McieConfig).EDITION -eq 'Famille') {
        [pscustomobject]@{ Nom = 'AnyDesk'; Exe = 'AnyDesk[^\\]*\.exe$' }
        [pscustomobject]@{ Nom = 'Securite Windows'; Exe = '\\SecurityHealthSystray\.exe$' }
    } elseif (Test-McieAide) { [pscustomobject]@{ Nom = 'Aide MCIE'; Exe = '\\MCIE-Aide\.exe$' } }
}
# Windows 11 cree une fiche par programme a sa premiere icone : IsPromoted = 1 la sort de derriere la fleche.
# Attend les fiches manquantes au plus $Secondes. Renvoie les noms trouves.
$Global:McieFichesHeure = 'HKCU:\Control Panel\NotifyIconSettings'
function Show-McieIconesHeure($Icones, [int]$Secondes = 20, [switch]$Lire) {
    $limite = (Get-Date).AddSeconds($Secondes)
    while ($true) {
        $fiches = @(Get-ChildItem $McieFichesHeure -ErrorAction SilentlyContinue | ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue })
        $trouvees = @(foreach ($i in $Icones) {
            $f = @($fiches | Where-Object { "$($_.ExecutablePath)" -match $i.Exe })
            if (-not $Lire) { foreach ($x in $f) { New-ItemProperty -LiteralPath $x.PSPath -Name 'IsPromoted' -Value 1 -PropertyType DWord -Force | Out-Null } }
            elseif (-not ($f | Where-Object { $_.IsPromoted -eq 1 })) { continue }
            if ($f) { $i.Nom }
        })
        if ($Lire -or $trouvees.Count -ge @($Icones).Count -or (Get-Date) -ge $limite) { return $trouvees }
        Start-Sleep 2
    }
}

# ---- Icones du bureau en double ----
# Un logiciel ou un dossier ne doit etre qu'une fois au bureau. Doublons possibles : meme raccourci au bureau de l'utilisateur et au bureau
# Public, deux noms pour la meme cible (« Excel » et « Microsoft Excel »), raccourci « Ce PC » a cote de l'icone systeme, raccourcis
# recopies d'un ancien PC (transfert de donnees, OneDrive) ou deja la chez le client (mise a niveau). On compare la cible, pas seulement le nom.
# Icones systeme (HideDesktopIcons\NewStartPanel, 0 = affichee) : Ce PC et Corbeille par leur identifiant, les dossiers par leur chemin
$Global:McieIconesSysteme = [ordered]@{
    '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = 'Ce PC'
    '{645FF040-5081-101B-9F08-00AA002F954E}' = 'Corbeille'
    '{d3162b92-9365-467a-956b-92703aca08af}' = 'Documents'
    '{088e3905-0323-4b02-9826-5d99428e115f}' = 'Téléchargements'
    '{59031a47-3f72-44a7-89c5-5595fe6b30ee}' = 'Dossier de l''utilisateur'
}
# Cle de comparaison d'une cible : « ::{...} » (Ce PC, Corbeille), « dossier|chemin », « programme|arguments », « url|adresse » ; vide si inconnue
function ConvertTo-McieCleBureau([string]$Cible, [string]$Arguments, [bool]$Dossier) {
    $c = "$Cible".Trim().Trim('"').TrimEnd('\').ToLowerInvariant(); $p = "$Arguments".Trim().ToLowerInvariant()
    if (-not $c) { return '' }
    if ($c -match '^(url|msi)\|') { return $c }
    if ($c -match '^(shell:)?::(\{[0-9a-f-]{36}\})$') { return "::$($Matches[2])" }
    if ($c -match '(^|\\)explorer\.exe$') {
        # Explorateur ouvert sur Ce PC, la Corbeille ou un dossier : meme cible que l'icone ou que le raccourci du dossier
        $p = ($p -replace '^((/e|/n|/root|/separate)\s*,?\s*)+', '').Trim().Trim('"').TrimEnd('\')
        if ($p -match '::(\{[0-9a-f-]{36}\})$') { return "::$($Matches[1])" }
        if ($p -eq 'shell:mycomputerfolder') { return '::{20d04fe0-3aea-1069-a2d8-08002b30309d}' }
        if ($p -eq 'shell:recyclebinfolder') { return '::{645ff040-5081-101b-9f08-00aa002f954e}' }
        if ($p -match '^([a-z]:\\|\\\\)') { return "dossier|$p" }
        return "explorer.exe|$p"
    }
    if ($Dossier) { return "dossier|$c" }
    return "$c|$p"
}
# Raccourci pose par un installeur Windows (MSI) : sa cible est cachee. $null : raccourci ordinaire ; sinon « produit|fonction|composant », le
# programme vise (vide s'il n'est pas lisible) et l'etat donne par Windows (-1 : ce logiciel n'est pas installe sur ce PC)
function Get-McieCibleMsi([string]$Chemin) {
    if ($Global:McieMsiKo) { return $null }   # deja essaye : pas une compilation par raccourci
    if (-not ('McieMsi' -as [type])) {
        $Global:McieMsiKo = $true
        Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
using System.Text;
public static class McieMsi {
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiGetShortcutTarget(string raccourci, StringBuilder produit, StringBuilder fonction, StringBuilder composant);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern int MsiGetComponentPath(string produit, string composant, StringBuilder chemin, ref uint taille);
    public static string[] Cible(string raccourci) {
        var p = new StringBuilder(40); var f = new StringBuilder(40); var c = new StringBuilder(40);
        if (MsiGetShortcutTarget(raccourci, p, f, c) != 0 || p.Length == 0) return null;
        string chemin = ""; int etat = 0;
        if (c.Length > 0) { uint n = 1024; var s = new StringBuilder(1024); etat = MsiGetComponentPath(p.ToString(), c.ToString(), s, ref n); if (etat == 3 || etat == 4) chemin = s.ToString(); }
        return new[] { p + "|" + f + "|" + c, chemin, etat.ToString() };
    }
}
'@
        $Global:McieMsiKo = $false
    }
    return [McieMsi]::Cible($Chemin)
}
# Cible d'un raccourci (.lnk ou .url) : Cle (voir ConvertTo-McieCleBureau), Vivant (faux seulement si sa cible manque sur le disque systeme :
# raccourci d'un ancien PC), Exe (« programme.exe|arguments », pour reconnaitre un vieux raccourci du meme logiciel). Illisible : Cle vide.
# Rien n'est lu sur le reseau ni sur une cle USB : un lecteur reseau absent ferait attendre longtemps.
function Get-McieCibleRaccourci([string]$Chemin) {
    $r = [pscustomobject]@{ Cle = ''; Vivant = $true; Exe = '' }
    try {
        if ($Chemin -like '*.url') {
            $u = @(Get-Content -LiteralPath $Chemin -ErrorAction Stop | Where-Object { $_ -match '^\s*URL\s*=' } | Select-Object -First 1)
            if ($u) { $r.Cle = 'url|' + ($u[0] -replace '^\s*URL\s*=\s*').Trim().TrimEnd('/').ToLowerInvariant() }
            return $r
        }
        $l = (New-Object -ComObject WScript.Shell).CreateShortcut($Chemin)
        $cible = [Environment]::ExpandEnvironmentVariables("$($l.TargetPath)").Trim()
        $msi = $null; try { $msi = Get-McieCibleMsi $Chemin } catch { }
        if ($msi) {
            # meme logiciel, meme fonction et memes arguments : meme raccourci, quel que soit son nom
            $r.Cle = ConvertTo-McieCleBureau "msi|$($msi[0])|$($l.Arguments)".ToLowerInvariant() '' $false
            if ($msi[2] -eq '-1') { $r.Vivant = $false }
            if (-not $msi[1]) { return $r }
            $cible = $msi[1]; $r.Cle = ''   # programme lisible : meme cle qu'un raccourci ordinaire vers lui (copie a la main d'un ancien PC)
        } elseif ($cible -like "$env:SystemRoot\Installer\*") { return $r }   # raccourci d'installeur illisible : jamais pris pour un doublon
        if (-not $cible) {
            # raccourci vers Ce PC, la Corbeille... (pas de chemin) : son nom d'analyse « ::{...} » (Split-Path n'accepte pas -LiteralPath avec -Leaf)
            $cible = "$((New-Object -ComObject Shell.Application).NameSpace([IO.Path]::GetDirectoryName($Chemin)).ParseName([IO.Path]::GetFileName($Chemin)).GetLink.Target.Path)"
        }
        $local = $cible -match '^[a-zA-Z]:\\' -and $cible.Substring(0, 2) -eq $env:SystemDrive
        if ($local) { $r.Vivant = Test-Path -LiteralPath $cible }
        # Adobe Reader 32 bits d'un ancien PC (AcroRd32.exe) : meme logiciel que le Reader 64 bits installe par la cle (Acrobat.exe)
        if ($cible -match '\.exe$') { $r.Exe = "$([IO.Path]::GetFileName($cible))|$("$($l.Arguments)".Trim())".ToLowerInvariant() -replace '^acrord32\.exe\|', 'acrobat.exe|' }
        if (-not $r.Cle) { $r.Cle = ConvertTo-McieCleBureau $cible $l.Arguments ($local -and (Test-Path -LiteralPath $cible -PathType Container)) }
    } catch { }
    return $r
}
# Nom sans « (ancien PC) », « - Raccourci »... : celui que l'on voit
function Get-McieNomSimple([string]$Nom) {
    ("$Nom" -replace '\s+\((ancien PC|copie|copy)(\s+\d+)?\)$', '' -replace '\s+-\s+(raccourci|shortcut|copie|copy)(\s+\(\d+\))?$', '' -replace '\s+\(\d+\)$', '').Trim().ToLowerInvariant()
}
# Icones du bureau : raccourcis (.lnk, .url) visibles du bureau de l'utilisateur et du bureau Public, et icones systeme affichees.
# Client = icone du client, jamais retiree : mise a niveau (-SurPlace), d'apres le releve fait sous Windows 10 (Icones.ps1 -Releve,
# « nom<tabulation>chemin » ; sans releve, toutes) ; et partout, un bureau deplace dans OneDrive ou sur un serveur (l'effacer la l'effacerait
# aussi sur ses autres PC).
function Get-McieIconesBureau([switch]$SurPlace, [string]$Bureau = [Environment]::GetFolderPath('Desktop'), [string]$Public = [Environment]::GetFolderPath('CommonDesktopDirectory')) {
    $np = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
    $dossiers = @{ '{d3162b92-9365-467a-956b-92703aca08af}' = [Environment]::GetFolderPath('MyDocuments'); '{59031a47-3f72-44a7-89c5-5595fe6b30ee}' = $env:USERPROFILE }
    try { $dossiers['{088e3905-0323-4b02-9826-5d99428e115f}'] = "$((New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path)" } catch { }
    $icones = @(foreach ($g in $McieIconesSysteme.Keys) {
        $v = "$(Get-McieReg $np $g)"
        if ($(if ($g -like '{645FF040*') { $v -ne '1' } else { $v -eq '0' })) {
            [pscustomobject]@{ Chemin = "::$g"; Nom = $McieIconesSysteme[$g]; Public = $false; Systeme = $true; Vivant = $true; Exe = ''; Client = $false
                Cle = $(if ($dossiers.Contains($g)) { ConvertTo-McieCleBureau $dossiers[$g] '' $true } else { "::$g".ToLowerInvariant() }) }
        }
    })
    $ailleurs = $Bureau -and $Bureau.TrimEnd('\') -ne (Join-Path $env:USERPROFILE 'Desktop')
    foreach ($d in @($Bureau, $Public) | Where-Object { $_ } | Select-Object -Unique) {
        foreach ($f in @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.lnk', '.url' })) {
            $c = Get-McieCibleRaccourci $f.FullName
            $icones += [pscustomobject]@{ Chemin = $f.FullName; Nom = $f.BaseName; Public = ($d -eq $Public); Systeme = $false; Vivant = $c.Vivant; Exe = $c.Exe; Cle = $c.Cle
                Client = ($ailleurs -and $d -eq $Bureau) }
        }
    }
    if ($SurPlace) {
        $releve = Join-Path $McieLogs 'bureau-avant.txt'
        $existe = Test-Path -LiteralPath $releve
        $lignes = @(if ($existe) { [IO.File]::ReadAllLines($releve, [Text.Encoding]::UTF8) | Where-Object { $_.Trim() } })
        # Par son chemin ; par son nom si ce chemin n'est plus au bureau (ou ancien releve, sans chemin). Meme regle que Icones.ps1
        $ici = @{}; foreach ($i in $icones) { $ici[$i.Chemin] = 1 }
        $chemins = @{}; $noms = @{}
        foreach ($l in $lignes) { $t = $l.IndexOf("`t"); $c = if ($t -ge 0) { $l.Substring($t + 1).Trim() } else { '' }; if ($c -and $ici.Contains($c)) { $chemins[$c] = 1 } else { $noms[$(if ($t -ge 0) { $l.Substring(0, $t) } else { $l }).Trim()] = 1 } }
        foreach ($i in $icones) { if (-not $existe -or $chemins.Contains($i.Chemin) -or $noms.Contains($i.Nom)) { $i.Client = $true } }
    }
    return $icones
}
# Icones a retirer pour qu'il n'en reste qu'une par cible. Une icone du client (Client) n'est jamais retiree : c'est celle ajoutee en double qui part.
# On garde l'icone systeme, puis celle du client, puis celle du bureau Public (posee par l'installeur ou par MCIE), puis le nom le plus court.
# Seuls les doublons d'une de ces icones de reference, ou du meme nom, partent : deux raccourcis recopies d'un ancien PC vers le meme programme
# (« Compta societe A » et « Compta societe B ») restent tous les deux. Installation neuve : un raccourci casse (cible absente du disque, recopie d'un ancien PC) qui
# porte le nom ou le programme d'une icone de reference qui marche part aussi.
function Select-McieDoublonsBureau($Icones, [switch]$SurPlace) {
    $liste = @($Icones | Where-Object { $_ })
    $reference = { param($i) $i.Systeme -or $i.Client -or $i.Public -or ($SurPlace -and -not $i.Client) -or $i.Nom -in 'Documents', 'Téléchargements' }
    $retirees = [Collections.Generic.List[object]]::new()
    foreach ($g in @($liste | Where-Object { $_.Cle } | Group-Object Cle | Where-Object Count -gt 1)) {
        $tri = @($g.Group | Sort-Object @{ Expression = { if ($_.Systeme) { 0 } elseif ($_.Client) { 1 } elseif ($_.Public) { 2 } else { 3 } } }, @{ Expression = { $_.Nom.Length } }, Chemin)
        # Pas d'icone de reference : seuls partent ceux qui portent aussi le meme nom (« AnyDesk (ancien PC) » a cote d'« AnyDesk »)
        $ref = & $reference $tri[0]; $nom0 = Get-McieNomSimple $tri[0].Nom
        foreach ($x in $tri) { if ($x -ne $tri[0] -and -not $x.Systeme -and -not $x.Client -and ($ref -or (Get-McieNomSimple $x.Nom) -eq $nom0)) { $retirees.Add([pscustomobject]@{ Chemin = $x.Chemin; Nom = $x.Nom; Garde = $tri[0].Nom; Raison = 'meme cible' }) } }
    }
    if (-not $SurPlace) {
        $partis = @($retirees | ForEach-Object Chemin)
        $vivantes = @($liste | Where-Object { $_.Vivant -and $partis -notcontains $_.Chemin -and (& $reference $_) })
        foreach ($x in @($liste | Where-Object { -not $_.Vivant -and -not $_.Systeme -and -not $_.Client -and $partis -notcontains $_.Chemin })) {
            $nom = Get-McieNomSimple $x.Nom
            $pareille = @($vivantes | Where-Object { $_ -ne $x -and ((Get-McieNomSimple $_.Nom) -eq $nom -or ($x.Exe -and $_.Exe -eq $x.Exe)) } | Select-Object -First 1)
            if ($pareille) { $retirees.Add([pscustomobject]@{ Chemin = $x.Chemin; Nom = $x.Nom; Garde = $pareille[0].Nom; Raison = 'raccourci casse, meme logiciel' }) }
        }
    }
    return $retirees
}
# Doublons qui restent (meme cible, ou meme nom affiche), pour le rapport : seulement ceux ou entre une icone de MCIE (icone systeme, bureau Public,
# Documents, Telechargements ; mise a niveau : une icone ajoutee). Ceux du client entre eux ne sont pas juges.
function Get-McieDoublonsBureau($Icones, [switch]$SurPlace) {
    $l = @($Icones | Where-Object { $_ })
    $vus = @{}
    foreach ($g in @(@($l | Where-Object { $_.Cle } | Group-Object Cle) + @($l | Group-Object { Get-McieNomSimple $_.Nom }))) {
        $notres = @($g.Group | Where-Object { if ($SurPlace) { -not $_.Client } else { $_.Systeme -or $_.Public -or $_.Nom -in 'Documents', 'Téléchargements' } })
        if ($g.Count -lt 2 -or -not $notres.Count) { continue }
        $texte = @($g.Group | Group-Object Nom | Sort-Object Name | ForEach-Object { if ($_.Count -gt 1) { "$($_.Name) (x$($_.Count))" } else { $_.Name } }) -join ' = '
        if (-not $vus.Contains($texte)) { $vus[$texte] = 1; $texte }
    }
}
# Retire les doublons (voir Select-McieDoublonsBureau) : avant le rapport et a chaque rangement des icones (Icones.ps1). Renvoie leur nombre.
# Icone de Windows (Ce PC, Corbeille) ajoutee par MCIE alors que le client en a un raccourci qui ne peut pas partir (bureau dans OneDrive, arrive
# apres la premiere ouverture de session) : c'est l'icone de Windows qui est masquee (Icones.ps1 la laisse alors de cote, son raccourci prend sa place).
function Remove-McieDoublonsBureau([string]$Bureau = [Environment]::GetFolderPath('Desktop'), [string]$Public = [Environment]::GetFolderPath('CommonDesktopDirectory')) {
    # releve du bureau du client present : mise a niveau, meme si les reponses manquent (jamais un raccourci du client pris pour un des notres)
    $surPlace = (Get-McieAnswers).MODE -eq 'MISEANIVEAU' -or (Test-Path -LiteralPath (Join-Path $McieLogs 'bureau-avant.txt'))
    $n = 0; $icones = @(Get-McieIconesBureau -SurPlace:$surPlace -Bureau $Bureau -Public $Public)
    foreach ($s in @($icones | Where-Object { $_.Systeme -and -not $_.Client })) {
        $sien = @($icones | Where-Object { $_.Client -and -not $_.Systeme -and $_.Cle -eq $s.Cle } | Select-Object -First 1)
        if ($sien) {
            try { Set-McieReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel' $s.Chemin.Substring(2) 1; $n++; Write-McieLog "Icone $($s.Nom) de Windows masquee : le raccourci du client $($sien[0].Nom) en tient lieu" }
            catch { Write-McieLog "Icone $($s.Nom) en double : $_" ERREUR }
        }
    }
    foreach ($x in @(Select-McieDoublonsBureau $icones -SurPlace:$surPlace)) {
        try { Remove-Item -LiteralPath $x.Chemin -Force -ErrorAction Stop; $n++; Write-McieLog "Icone en double retiree du bureau : $($x.Nom) ($($x.Raison) que $($x.Garde), gardee)" }
        catch { Write-McieLog "Icone en double $($x.Nom) : $_" ERREUR }
    }
    return $n
}

function Get-McieSpiBool([uint32]$SetAction) {
    $v = 0
    [void][McieSpi]::SystemParametersInfo($SetAction - 1, 0, [ref]$v, 0)
    return [bool]$v
}

# Lecteur de la cle USB (s'il est encore branche).
function Get-McieUsbRoot {
    foreach ($d in Get-PSDrive -PSProvider FileSystem) {
        if ($d.Root -ne 'C:\' -and (Test-Path (Join-Path $d.Root 'MCIE\WinPE\Ask.cmd'))) { return $d.Root }
    }
    return $null
}

# Programmes installes ("Nom version"), pour ne pas reinstaller et pour le rapport.
function Get-McieInstalles {
    foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                   'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                   'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*') {
        Get-ItemProperty $k -ErrorAction SilentlyContinue | Where-Object DisplayName | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }
    }
}
function Test-McieInstalle([string]$Motif) { [bool](Get-McieInstalles | Where-Object { $_ -match $Motif } | Select-Object -First 1) }

# Internet joignable ? L'avis de Windows d'abord, puis un essai direct : sur certains reseaux (pare-feu d'entreprise, proxy, IPv6 seul), Windows
# annonce "pas d'Internet" alors que les mises a jour passent.
function Test-McieInternet {
    if (Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $_.IPv4Connectivity -eq 'Internet' -or $_.IPv6Connectivity -eq 'Internet' }) { return $true }
    foreach ($site in 'www.microsoft.com', 'catalog.update.microsoft.com') {
        $c = New-Object Net.Sockets.TcpClient
        try { if ($c.ConnectAsync($site, 443).Wait(3000) -and $c.Connected) { return $true } } catch { } finally { $c.Close() }
    }
    return $false
}

# Compte membre des Administrateurs ? Get-LocalGroupMember refuse tout le groupe des qu'un de ses membres n'existe plus ou vient d'un domaine
# ou d'Azure AD (PC client mis a niveau) : la liste de "net localgroup" est lue alors.
function Test-McieAdmin([string]$Nom) {
    try { return [bool](Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | Where-Object { $_.Name -match "\\$([regex]::Escape($Nom))$" }) } catch { }
    $groupe = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544').Translate([Security.Principal.NTAccount]).Value -replace '^.*\\'
    return @(net.exe localgroup $groupe | ForEach-Object { "$_".Trim() }) -contains $Nom
}

# GLPI : TAG de l'entreprise choisie dans la liste au debut de l'installation, ou ''. Sous contrat : l'agent GLPI est installe avec ce TAG.
# Sans contrat : pas d'agent, la cle envoie une seule fois le nom du PC, le code AnyDesk et le rapport de fin (Envoi-GLPI.ps1).
function Get-McieTagGlpi($Reponses) { if ($Reponses.GLPI -eq 'OUI' -and $Reponses.CLIENT -in 'CONTRAT', 'PRO') { "$($Reponses.GLPI_TAG)" } else { '' } }

# Rapport de fin sur la fiche du PC dans GLPI (plugin MCIE). L'agent GLPI l'envoie avec son inventaire (son reglage « additional-content »), dans
# une variable d'environnement : tous les GLPI l'acceptent, meme sans le plugin. Compresse : quelques Ko. Rend la valeur de cette variable.
function ConvertTo-McieRapportGlpi($Rapport) {
    $coder = {
        $octets = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $Rapport -Depth 5 -Compress))
        $memoire = New-Object IO.MemoryStream
        $gz = New-Object IO.Compression.GZipStream $memoire, ([IO.Compression.CompressionMode]::Compress)
        $gz.Write($octets, 0, $octets.Length); $gz.Dispose()
        [Convert]::ToBase64String($memoire.ToArray())
    }
    $val = & $coder
    if ($val.Length -gt 50000) { $Rapport.actions = @(); $val = & $coder }   # GLPI garde 64 Ko au plus par variable
    $val
}
# Client sans contrat : ce qu'il faudra a Envoi-GLPI.ps1, garde a part car l'adresse de GLPI est effacee de C:\MCIE avant le rapport. Dossier
# reserve aux administrateurs. L'identifiant de l'envoi et celui du PC sont choisis ici : un second essai ne cree pas un second PC dans GLPI.
$McieEnvoi = Join-Path $env:ProgramFiles 'MCIE\envoi.txt'
function Save-McieEnvoiGlpi([string]$Adresse, [string]$Tag) {
    $dossier = Split-Path $McieEnvoi; $date = Get-Date
    New-Item -ItemType Directory -Force -Path $dossier -ErrorAction Stop | Out-Null
    icacls.exe $dossier /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' /Q | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "dossier de l'envoi non protege, code $LASTEXITCODE" }
    Copy-Item (Join-Path $PSScriptRoot 'Envoi-GLPI.ps1') $dossier -Force -ErrorAction Stop
    [IO.File]::WriteAllLines($McieEnvoi, [string[]]@("ADRESSE=$Adresse", "TAG=$Tag", "AGENT=$([Guid]::NewGuid())", "NOM=$env:COMPUTERNAME", "APPAREIL=$env:COMPUTERNAME-$($date.ToString('yyyy-MM-dd-HH-mm-ss'))", "DATE=$($date.ToString('yyyy-MM-dd HH:mm:ss'))"))
}
# Envoi tout de suite ; si GLPI ne repond pas (pas d'Internet...), une tache reessaie toutes les 30 minutes et s'efface apres la reussite
function Send-McieEnvoiGlpi($Rapport, [string]$AnyDesk) {
    if (-not (Test-Path $McieEnvoi)) { return }   # rien a envoyer, ou deja envoye
    try {
        $script = Join-Path (Split-Path $McieEnvoi) 'Envoi-GLPI.ps1'
        $lignes = @([IO.File]::ReadAllLines($McieEnvoi) | Where-Object { $_ -notmatch '^(ANYDESK|RAPPORT)=' }) + "ANYDESK=$AnyDesk" + "RAPPORT=$(ConvertTo-McieRapportGlpi $Rapport)"
        [IO.File]::WriteAllLines($McieEnvoi, [string[]]$lignes)
        if (& $script) { Write-McieLog 'Nom du PC, code AnyDesk et rapport recus par GLPI' OK; return }
        $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
        $declencheur = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(10) -RepetitionInterval (New-TimeSpan -Minutes 30)
        $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
        $reglages = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
        Register-ScheduledTask -TaskName 'MCIE-Envoi-GLPI' -Action $action -Trigger $declencheur -Principal $principal -Settings $reglages -Force -ErrorAction Stop | Out-Null
        Write-McieLog 'GLPI n''a pas encore repondu : nouvel essai tout seul toutes les 30 minutes'
    } catch { Write-McieLog "Envoi a GLPI : $_" ERREUR }
}
# Client sous contrat. L'adresse de GLPI n'est plus sur le PC a ce moment : seul l'agent la connait. Un inventaire part tout de suite, sans etre
# attendu. Le reglage reste : sans Internet, ou si GLPI ne repond pas, le rapport part avec un inventaire suivant, une fois le PC redemarre.
# Fichier dans Program Files : un compte sans droits administrateur ne peut pas le changer.
function Send-McieRapportGlpi($Rapport) {
    $agent = 'HKLM:\SOFTWARE\GLPI-Agent'
    $lanceur = if ("$(Get-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Services\glpi-agent' 'ImagePath')" -match '^"?(.+?)\\perl\\') { Join-Path $Matches[1] 'glpi-agent.bat' }
    if (-not $lanceur -or -not (Test-Path $lanceur) -or -not (Test-Path $agent)) { return }   # pas d'agent sur ce PC
    try {
        $dossier = Join-Path $env:ProgramFiles 'MCIE'
        New-Item -ItemType Directory -Force -Path $dossier -ErrorAction Stop | Out-Null
        $fichier = Join-Path $dossier 'rapport-glpi.json'
        [IO.File]::WriteAllText($fichier, ('{"action":"inventory","content":{"envs":[{"key":"MCIE_RAPPORT","val":"' + (ConvertTo-McieRapportGlpi $Rapport) + '"}]}}'), [Text.Encoding]::ASCII)
        Set-McieReg $agent 'additional-content' $fichier String
        Start-Process $lanceur -ArgumentList '--force --tasks=inventory' -WindowStyle Hidden -ErrorAction Stop
        Write-McieLog 'Rapport confie a l''agent GLPI' OK
    } catch { Write-McieLog "Rapport pour GLPI : $_" ERREUR }
}

# Durees pour le rapport final : chaque etape note son heure de debut et dure jusqu'au debut de la suivante. Le nom '#FIN' arrete le
# compte, '#HORLOGE' donne le decalage quand l'horloge du PC a ete corrigee.
# Chaque ligne note aussi le compteur du processeur (QueryPerformanceCounter) et le numero de demarrage de Windows : l'horloge peut sauter
# toute seule des que le reseau revient (Windows se remet a l'heure, souvent 1 h pile quand le BIOS est a l'heure UTC), ce qui donnait
# « Applications 1 h 00 min » sur un vrai PC. Dans un meme demarrage, la duree vient du compteur, que l'heure ne change pas.
$Global:McieDurees = Join-Path $McieLogs 'durees.txt'
function Get-McieDemarrageId {
    if ($null -eq $Global:McieDemarrageId) {
        $Global:McieDemarrageId = "$((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters' -ErrorAction SilentlyContinue).BootId)"
    }
    return $Global:McieDemarrageId
}
function Start-McieEtape([string]$Nom, [long]$Valeur = [DateTime]::UtcNow.Ticks) {
    try {
        $compteur = ''
        if (-not $PSBoundParameters.ContainsKey('Valeur')) {
            $boot = Get-McieDemarrageId
            if ($boot) { $compteur = "$([long]([decimal][Diagnostics.Stopwatch]::GetTimestamp() * 10000000 / [Diagnostics.Stopwatch]::Frequency))|$boot|" }
        }
        [IO.File]::AppendAllText($McieDurees, "$Valeur|$compteur$Nom`r`n", [Text.Encoding]::UTF8)
    } catch { }
}
# Liste { Nom ; Duree } dans l'ordre : etapes de la cle (durees-cle.txt, ecrit par Ask.cmd), puis celles de Windows. Les tours de
# mises a jour sont additionnes.
function Get-McieDurees {
    $total = [ordered]@{}
    $ajoute = { param($nom, $duree) if ($duree -gt [TimeSpan]::Zero) { if ($total.Contains($nom)) { $total[$nom] += $duree } else { $total[$nom] = $duree } } }
    $noms = @{ DISQUE = 'Préparation du disque'; WINDOWS = 'Copie de Windows'; PILOTES = 'Pilotes du PC'; DEMARRAGE = 'Démarrage du disque'; LOGICIELS = 'Copie des logiciels sur le PC' }
    $avant = $null
    foreach ($l in @(Get-Content (Join-Path $McieLogs 'durees-cle.txt') -ErrorAction SilentlyContinue)) {
        if ($l -notmatch '^(\w+);\s*(\d{1,2}):(\d{2}):(\d{2})') { continue }
        $ici = @{ Nom = $Matches[1]; Heure = New-Object TimeSpan ([int]$Matches[2]), ([int]$Matches[3]), ([int]$Matches[4]) }
        if ($avant -and $noms[$avant.Nom]) {
            $d = $ici.Heure - $avant.Heure; if ($d -lt [TimeSpan]::Zero) { $d += [TimeSpan]::FromDays(1) }   # passage de minuit
            & $ajoute $noms[$avant.Nom] $d
        }
        $avant = $ici
    }
    $avant = $null; $decalage = [long]0
    foreach ($l in @(Get-Content $McieDurees -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        # « heure|nom » (ancien format, et #HORLOGE) ou « heure|compteur|demarrage|nom »
        if ($l -notmatch '^(-?\d+)\|(?:(\d+)\|(\d+)\|)?(.+)$') { continue }
        $valeur = [long]$Matches[1]; $nom = $Matches[4]; $compteur = $Matches[2]; $boot = $Matches[3]
        if ($nom -eq '#HORLOGE') { $decalage += $valeur; continue }
        if ($avant) {
            # Meme demarrage de Windows : le compteur, insensible aux changements d'heure. Sinon (redemarrage entre les deux) : l'heure, corrigee
            $d = if ($compteur -and $avant.Compteur -and $boot -eq $avant.Boot -and [long]$compteur -ge [long]$avant.Compteur) { [long]$compteur - [long]$avant.Compteur }
                 else { $valeur - $avant.Debut - $decalage }
            & $ajoute $avant.Nom ([TimeSpan]::FromTicks($d))
        }
        $decalage = [long]0; $avant = @{ Nom = $nom; Debut = $valeur; Compteur = $compteur; Boot = $boot }
        if ($nom -eq '#FIN') { break }
    }
    foreach ($n in $total.Keys) { [pscustomobject]@{ Nom = $n; Duree = $total[$n] } }
}

# Wi-Fi de l'atelier (cles Famille, WIFI_SSID et WIFI_MDP du depot prive) : sert aux mises a jour sans cable, puis Remove-McieWifi
# l'efface du PC avant qu'il parte chez le client. Jamais utilise si un cable est branche.
function Get-McieWifi { @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object NdisPhysicalMedium -eq 9) }   # 9 = 802.11
# Enregistre le reseau (Windows s'y connecte ensuite tout seul, aussi apres un redemarrage). $false si le PC n'a pas de Wi-Fi utilisable.
function Add-McieWifi($Cfg) {
    if ($Cfg.EDITION -ne 'Famille' -or -not $Cfg.WIFI_SSID) { return $false }
    if (-not (Get-McieWifi)) { return $false }
    $nom = [Security.SecurityElement]::Escape($Cfg.WIFI_SSID)
    $hexa = -join ([Text.Encoding]::UTF8.GetBytes($Cfg.WIFI_SSID) | ForEach-Object { $_.ToString('X2') })
    $securite = if ($Cfg.WIFI_MDP) {
        '<authEncryption><authentication>WPA2PSK</authentication><encryption>AES</encryption><useOneX>false</useOneX></authEncryption>' +
        "<sharedKey><keyType>passPhrase</keyType><protected>false</protected><keyMaterial>$([Security.SecurityElement]::Escape($Cfg.WIFI_MDP))</keyMaterial></sharedKey>"
    } else { '<authEncryption><authentication>open</authentication><encryption>none</encryption><useOneX>false</useOneX></authEncryption>' }
    $f = Join-Path $env:TEMP "mcie-$([guid]::NewGuid().ToString('N')).xml"
    try {
        [void](Start-McieService WlanSvc)
        [IO.File]::WriteAllText($f, "<?xml version=`"1.0`"?><WLANProfile xmlns=`"http://www.microsoft.com/networking/WLAN/profile/v1`"><name>$nom</name>" +
            "<SSIDConfig><SSID><hex>$hexa</hex><name>$nom</name></SSID></SSIDConfig><connectionType>ESS</connectionType><connectionMode>auto</connectionMode>" +
            "<MSM><security>$securite</security></MSM></WLANProfile>")
        netsh.exe wlan add profile "filename=$f" user=all | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch { Write-McieLog "Wi-Fi de l'atelier : $_"; return $false }
    finally { Remove-Item $f -Force -ErrorAction SilentlyContinue }   # contient le mot de passe
}
# Demande la connexion tout de suite, sans attendre que Windows la fasse de lui-meme
function Connect-McieWifi($Cfg) {
    foreach ($c in Get-McieWifi) { if ($c.Status -ne 'Up') { netsh.exe wlan connect "name=$($Cfg.WIFI_SSID)" "interface=$($c.Name)" | Out-Null } }
}
function Remove-McieWifi([string]$Ssid) {
    if (-not $Ssid) { return }   # meme si la carte Wi-Fi n'est plus visible : le mot de passe ne doit pas rester sur le PC
    netsh.exe wlan delete profile "name=$Ssid" 2>&1 | Out-Null
    # Code different de 0 : le reseau n'etait pas enregistre (cable utilise)
    if ($LASTEXITCODE -eq 0) { Write-McieLog "Wi-Fi de l'atelier efface du PC" OK }
}

# Horloge du PC tres fausse (pile du BIOS vide, PC reste longtemps sans courant) : les connexions securisees sont refusees, donc
# Windows Update, AnyDesk, Bitdefender et GLPI aussi. Remise a l'heure avec un site de Microsoft sans connexion securisee.
function Set-McieHeure {
    try {
        $r = [Net.WebRequest]::Create('http://www.msftconnecttest.com/connecttest.txt'); $r.Timeout = 10000
        $rep = $r.GetResponse(); $texte = $rep.Headers['Date']; $rep.Close()
        $ecart = [DateTimeOffset]::Parse($texte, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime - [DateTime]::UtcNow
        if ([Math]::Abs($ecart.TotalMinutes) -gt 5) {
            $avant = Get-Date
            Set-Date ($avant + $ecart) -ErrorAction Stop | Out-Null
            Start-McieEtape '#HORLOGE' $ecart.Ticks
            Write-McieLog "Horloge du PC corrigee : elle indiquait $($avant.ToString('dd/MM/yyyy HH:mm'))" OK
        }
    } catch { Write-McieLog "Verification de l'heure du PC : $_" }
}
# Lance un installeur et attend sa fin, programmes qu'il ouvre compris (comme Start-Process -Wait), mais jamais plus de $Minutes :
# un installeur bloque ne doit pas arreter toute l'installation. ExitCode contient alors un texte.
# -SansAttendre : rend la main tout de suite, Wait-McieInstalleur attend la fin plus tard.
function Start-McieInstalleur([string]$Fichier, [string]$Options, [int]$Minutes = 20, [switch]$Visible, [switch]$SansAttendre) {
    $h = @{ FilePath = $Fichier; PassThru = $true }
    if ($Options) { $h.ArgumentList = $Options }
    if (-not $Visible) { $h.WindowStyle = 'Hidden' }
    $p = Start-Process @h
    $null = $p.Handle   # sans cela, PowerShell 5.1 ne donne pas le code de fin
    $lance = @{ P = $p; Debut = (Get-Date).AddSeconds(-5); Chrono = [Diagnostics.Stopwatch]::StartNew(); Minutes = $Minutes }
    if ($SansAttendre) { return $lance }
    return Wait-McieInstalleur $lance
}
function Wait-McieInstalleur($Lance) {
    $p = $Lance.P; $debut = $Lance.Debut; $chrono = $Lance.Chrono; $Minutes = $Lance.Minutes
    # Famille : numero du programme -> heure de creation. Windows redonne vite les numeros des programmes finis (surtout quand les mises a jour
    # tournent a cote) : un programme sans lien qui reprend un de ces numeros, et ses enfants, ne doivent pas faire attendre jusqu'a la limite.
    $famille = @{ [int]$p.Id = $debut }; $finPrincipal = $null; $restants = ''
    while ($chrono.Elapsed.TotalMinutes -lt $Minutes) {
        $enfants = 0; $noms = @()
        $tous = @(Get-CimInstance Win32_Process -OperationTimeoutSec 30 -ErrorAction SilentlyContinue | Sort-Object CreationDate)
        $vivants = @{}; foreach ($x in $tous) { $vivants[[int]$x.ProcessId] = $x.CreationDate }
        foreach ($x in $tous) {
            if ($x.ProcessId -eq $p.Id -or $x.CreationDate -lt $debut) { continue }
            $pere = [int]$x.ParentProcessId; $nePere = $famille[$pere]
            if ($null -eq $nePere -or $x.CreationDate -lt $nePere) { continue }
            # Le numero du pere est porte maintenant par un autre programme, cree apres lui : ce n'est plus notre installeur
            if ($vivants.ContainsKey($pere) -and (($pere -eq $p.Id -and $p.HasExited) -or ($pere -ne $p.Id -and $vivants[$pere] -gt $nePere.AddSeconds(1)))) { continue }
            $famille[[int]$x.ProcessId] = $x.CreationDate; $enfants++; $noms += $x.Name
        }
        if ($p.HasExited -and $enfants -eq 0) { break }
        # L'installeur est fini mais un programme qu'il a ouvert reste (mise a jour automatique, logiciel lance a la fin) : 10 min au plus, sauf si c'est
        # encore un installeur (programme d'installation decompresse puis lance par l'installeur, comme celui d'Adobe)
        if ($p.HasExited) {
            if (-not $finPrincipal) { $finPrincipal = [Diagnostics.Stopwatch]::StartNew() }
            elseif ($finPrincipal.Elapsed.TotalMinutes -ge 10 -and -not ($noms -match '(?i)^(msiexec|setup|.*instal|.*\.tmp$)')) { $restants = ($noms | Select-Object -Unique) -join ', '; break }
        }
        [void]$p.WaitForExit(1000); if ($p.HasExited) { Start-Sleep 1 }
    }
    if ($restants) { try { Write-McieLog "$(Split-Path $p.Path -Leaf) fini, mais encore ouvert apres 10 min : $restants (laisse en route)" } catch { } }
    if ($chrono.Elapsed.TotalMinutes -ge 3) { try { Write-McieLog "Installeur $(Split-Path "$($p.Path)" -Leaf) : $([int]$chrono.Elapsed.TotalMinutes) min" } catch { } }
    return [pscustomobject]@{ ExitCode = $(if ($p.HasExited) { $p.ExitCode } else { "absent, encore en cours apres $Minutes min" }) }
}

# Commande de Windows qui peut attendre sans fin (point de restauration et cliches instantanes, disques derriere certains pilotes RAID, Defender,
# applications Windows, service qui ne demarre pas...) : lancee dans un PowerShell a part, sans fenetre, et arretee avec ce qu'elle a lance au bout
# de $Secondes. L'installation continue toujours. $Valeurs : variables donnees a la commande (texte). -Common : fonctions de Common.ps1 chargees.
# Rend @{ Fini ; Code ; Sortie } : Fini = $false si elle a ete arretee ; Sortie = ce qu'elle a affiche (ce qui a eu le temps de s'afficher).
# -SansAttendre : rend la main tout de suite, Wait-McieAPart attend (ou regarde) plus tard.
function Start-McieAPart([string]$Code, [int]$Secondes = 300, [hashtable]$Valeurs = @{}, [switch]$Common, [switch]$SansAttendre) {
    # A cote des scripts de la cle (comme Interface.ps1) : un script cache lance depuis le dossier temporaire peut inquieter un antivirus (Bitdefender)
    $dossier = if ($PSScriptRoot -and (Test-Path -LiteralPath $PSScriptRoot)) { $PSScriptRoot } else { [IO.Path]::GetTempPath() }
    $base = Join-Path $dossier "mcie-apart-$([guid]::NewGuid().ToString('N'))"; $sortie = "$base.txt"
    $texte = @('$ErrorActionPreference = ''Continue''; $ProgressPreference = ''SilentlyContinue''')
    if ($Common) { $texte += ". '$("$PSScriptRoot\Common.ps1" -replace "['\u2018\u2019\u201A\u201B]", '$0$0')' *>`$null" }
    foreach ($k in $Valeurs.Keys) { $texte += "`$$k = '$("$($Valeurs[$k])" -replace "['\u2018\u2019\u201A\u201B]", '$0$0')'" }
    $texte += "`$McieSortieAPart = '$($sortie -replace "['\u2018\u2019\u201A\u201B]", '$0$0')'", '$McieCodeAPart = 0',
        'try { & {', $Code, '} *>&1 | ForEach-Object { [IO.File]::AppendAllText($McieSortieAPart, "$_`r`n", [Text.Encoding]::UTF8) } }',
        'catch { $McieCodeAPart = 1; [IO.File]::AppendAllText($McieSortieAPart, "ERREUR|$_`r`n", [Text.Encoding]::UTF8) }', 'exit $McieCodeAPart'
    $exe = Join-Path $PSHOME 'powershell.exe'; if (-not (Test-Path $exe)) { $exe = (Get-Process -Id $PID).Path }   # (essais hors Windows : pwsh)
    # Script dans un fichier (avec marque UTF-8 pour les accents) : une longue ligne de commande peut etre coupee par Windows
    $h = @{ FilePath = $exe; PassThru = $true; ErrorAction = 'Stop'; ArgumentList = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$base.ps1`"" }
    if ($env:OS -eq 'Windows_NT') { $h.WindowStyle = 'Hidden' }
    $lance = @{ Sortie = $sortie; Script = "$base.ps1"; Limite = (Get-Date).AddSeconds($Secondes); Secondes = $Secondes; P = $null; Erreur = '' }
    try {
        [IO.File]::WriteAllText("$base.ps1", ($texte -join "`r`n"), (New-Object Text.UTF8Encoding $true))
        $lance.P = Start-Process @h; $null = $lance.P.Handle   # sans cela, PowerShell 5.1 ne donne pas le code de fin
    } catch { $lance.Erreur = "$_" }
    if ($SansAttendre) { return $lance }
    return Wait-McieAPart $lance
}
# Attend la fin, au plus jusqu'a la limite donnee au lancement ($Secondes : moins longtemps ; 0 = tout de suite). Pas finie : arretee, sauf avec
# -Laisser (elle continue, Fini = $false, et pourra etre attendue de nouveau).
function Wait-McieAPart($Lance, [int]$Secondes = -1, [switch]$Laisser) {
    $p = $Lance.P; $fini = $false; $arrete = -not $p
    if ($p) {
        $reste = [int][Math]::Max(0, ($Lance.Limite - (Get-Date)).TotalMilliseconds)
        if ($Secondes -ge 0) { $reste = [Math]::Min($reste, 1000 * $Secondes) }
        try { $fini = $p.WaitForExit($reste) } catch { $fini = $true }
        if (-not $fini -and -not $Laisser) {
            $arrete = $true
            if ($env:OS -eq 'Windows_NT') { try { & "$env:SystemRoot\System32\taskkill.exe" /PID $p.Id /T /F 2>&1 | Out-Null } catch { } }
            try { $p.Kill(); [void]$p.WaitForExit(5000) } catch { }
            Write-McieLog "Arrete au bout de $([int]((Get-Date) - $Lance.Limite).TotalSeconds + $Lance.Secondes) s (Windows ne repondait pas) : $(@(Get-Content -LiteralPath $Lance.Sortie -Encoding UTF8 -ErrorAction SilentlyContinue)[-1])"
        }
    }
    $texte = "$(Get-Content -LiteralPath $Lance.Sortie -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)".Trim()
    if ($fini -or $arrete) { Remove-Item -LiteralPath $Lance.Sortie, $Lance.Script -Force -ErrorAction SilentlyContinue }
    # Pas lancee du tout : une erreur (finie, code 1), pas un delai depasse
    if ($Lance.Erreur) { Write-McieLog "Commande a part non lancee : $($Lance.Erreur)" ERREUR; return [pscustomobject]@{ Fini = $true; Code = 1; Sortie = "ERREUR|$($Lance.Erreur)" } }
    return [pscustomobject]@{ Fini = $fini; Code = $(if ($fini) { try { $p.ExitCode } catch { $null } } else { $null }); Sortie = $texte }
}
# Demarre un service et l'attend $Secondes au plus. Start-Service attend sans fin un service qui reste « en cours de demarrage ». Rend $true s'il tourne.
function Start-McieService([string]$Nom, [int]$Secondes = 30) {
    try {
        $s = Get-Service -Name $Nom -ErrorAction Stop
        if ($s.Status -eq 'Stopped') { $s.Start() }
        $s.WaitForStatus('Running', [TimeSpan]::FromSeconds($Secondes))
        return $true
    } catch { return $false }
}
# Points de restauration de Windows : @{ Lu ; Points (Description, Date) }. A part : la lecture attend tant qu'un point est en cours de creation.
function Get-McieRestaurations([int]$Secondes = 120) {
    $r = Start-McieAPart -Secondes $Secondes -Code {
        foreach ($p in @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue)) { "POINT|$($p.ConvertToDateTime($p.CreationTime).ToString('dd/MM/yyyy HH:mm'))|$($p.Description)" }
        'LU'
    }
    [pscustomobject]@{ Lu = $r.Fini -and $r.Sortie -match '(?m)^LU\s*$'
        Points = @(foreach ($l in $r.Sortie -split "`r?`n") { if ($l -match '^POINT\|([^|]*)\|(.*)$') { [pscustomobject]@{ Date = $Matches[1]; Description = $Matches[2].Trim() } } }) }
}

# Outil "Aide MCIE" : formulaire de demande d'aide, sur les PC des cles Pro (pas Famille), avec ses raccourcis (bureau et menu Demarrer).
# L'adresse qui recoit les demandes depend du type de client choisi au debut (Ask.cmd). Renvoie le texte du journal.
# Mis de cote avec AIDE_MCIE=NON dans config.ini : rien n'est alors installe, epingle ni verifie.
function Test-McieAide { $c = Get-McieConfig; $c.EDITION -ne 'Famille' -and $c.AIDE_MCIE -eq 'OUI' }
function Install-McieAide {
    $rep = Get-McieAnswers; $conf = Get-McieConfig
    $source = Join-Path $McieRoot 'Aide\MCIE-Aide.exe'
    if (-not (Test-Path $source)) { throw 'MCIE-Aide.exe absent de la cle (refaire la cle)' }
    $dossier = Join-Path $env:ProgramFiles 'MCIE Aide'
    $profilClient = if ($rep.CLIENT -eq 'CONTRAT') { 'CONTRAT' } else { 'PRO' }
    $texteClient = if ($profilClient -eq 'CONTRAT') { 'contrat' } else { 'pro' }
    # Installateur du logiciel : il apparait dans "Applications installees" et peut etre desinstalle comme les autres
    $setup = Join-Path $McieRoot 'Aide\MCIE-Aide-Setup.exe'
    if (Test-Path $setup) {
        try {
            $p = Start-Process $setup -ArgumentList "/S /CLIENT=$profilClient /MAILCONTRAT=$($conf.MAIL_CONTRAT) /MAILPRO=$($conf.MAIL_PRO)" -PassThru
            $null = $p.Handle   # sans cela, PowerShell 5.1 peut laisser ExitCode vide
            if ($p.WaitForExit(120000) -and $p.ExitCode -eq 0 -and (Test-Path (Join-Path $dossier 'Desinstaller.exe')) -and
                (Test-Path (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Aide MCIE.lnk'))) { return "installe, client $texteClient" }
            Write-McieLog "Installateur de l'Aide MCIE : code $($p.ExitCode), copie directe a la place" ATTENTION
        } catch { Write-McieLog "Installateur de l'Aide MCIE : $_, copie directe a la place" ATTENTION }
    }
    # Secours : simple copie avec les memes raccourcis
    New-Item -ItemType Directory -Force -Path $dossier | Out-Null
    Copy-Item $source $dossier -Force -ErrorAction Stop
    [IO.File]::WriteAllLines((Join-Path $dossier 'aide.ini'), [string[]]@("PROFIL=$profilClient", "MAIL_CONTRAT=$($conf.MAIL_CONTRAT)", "MAIL_PRO=$($conf.MAIL_PRO)"))
    $wsh = New-Object -ComObject WScript.Shell
    foreach ($d in 'C:\Users\Public\Desktop', (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs')) {
        $l = $wsh.CreateShortcut((Join-Path $d 'Aide MCIE.lnk'))
        $l.TargetPath = Join-Path $dossier 'MCIE-Aide.exe'; $l.WorkingDirectory = $dossier; $l.Description = "Demander de l'aide a MCIE"; $l.Save()
    }
    Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' 'Aide MCIE' "`"$dossier\MCIE-Aide.exe`" /barre" String   # icone a cote de l'heure
    return "installe sans son installateur, client $texteClient"
}

# Identifiant AnyDesk du PC ('' s'il n'est pas encore attribue : il faut Internet la premiere fois).
function Get-McieAnyDesk([int]$Secondes = 0) {
    $limite = (Get-Date).AddSeconds($Secondes)
    while ($true) {
        $exe = Get-ChildItem "${env:ProgramFiles(x86)}\AnyDesk*\AnyDesk*.exe", "$env:ProgramFiles\AnyDesk*\AnyDesk*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($exe) {
            # Arrete au bout de 15 secondes : AnyDesk ne doit jamais bloquer la fin de l'installation ni le rapport
            $sortie = Join-Path $env:TEMP "mcie-anydesk-$PID.txt"
            try {
                $p = Start-Process $exe.FullName -ArgumentList '--get-id' -WindowStyle Hidden -RedirectStandardOutput $sortie -PassThru -ErrorAction Stop
                if (-not $p.WaitForExit(15000)) { try { $p.Kill() } catch { } }
                $id = "$(Get-Content -LiteralPath $sortie -Raw -ErrorAction SilentlyContinue)" -replace '\s', ''
                if ($id -match '^\d{8,12}$') { return $id }
            } catch { } finally { Remove-Item -LiteralPath $sortie -Force -ErrorAction SilentlyContinue }
        }
        foreach ($f in Get-ChildItem "$env:ProgramData\AnyDesk*\system.conf", "$env:ProgramData\AnyDesk*\*\system.conf" -ErrorAction SilentlyContinue) {
            $m = [regex]::Match((Get-Content -LiteralPath $f.FullName -Raw), '(?m)^ad\.anynet\.id=(\d{8,12})')
            if ($m.Success) { return $m.Groups[1].Value }
        }
        if ((Get-Date) -ge $limite) { return '' }
        Start-Sleep 5
    }
}

# Lecteur PDF. Type de document d'Adobe Reader ('' s'il n'est pas installe) : version 64 bits, puis 32 bits.
function Get-McieProgIdAdobe { foreach ($p in 'Acrobat.Document.DC', 'AcroExch.Document.DC') { if (Test-Path "HKLM:\SOFTWARE\Classes\$p") { return $p } }; return '' }
# Nom sous lequel Adobe est inscrit dans les applications par defaut de Windows
function Get-McieNomAdobe { @((Get-Item 'HKLM:\SOFTWARE\RegisteredApplications' -ErrorAction SilentlyContinue).Property | Where-Object { $_ -match 'Acrobat|Adobe.*Reader' }) + 'Adobe Acrobat' | Select-Object -First 1 }
# Type de document que Windows ouvre vraiment pour une extension dans la session en cours
function Get-McieProgId([string]$Extension) {
    if (-not ('McieAssoc' -as [type])) {
        Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
using System.Text;
public static class McieAssoc {
    [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)] static extern int AssocQueryString(int options, int quoi, string ext, string verbe, StringBuilder sortie, ref uint taille);
    public static string ProgId(string ext) { uint n = 260; var s = new StringBuilder(260); return AssocQueryString(0, 20, ext, null, s, ref n) == 0 ? s.ToString() : ""; }
}
'@
    }
    return [McieAssoc]::ProgId($Extension)
}

# Mises a jour a faire : logiciels Windows (cumulatives, securite, .NET, nouvelle version de Windows) et tous les pilotes,
# meme "facultatifs" (page Mises a jour facultatives de Windows Update). Pas les preversions (BrowseOnly). Les pilotes graphiques passent en premier (resolution de l'ecran).
# Importante = compte pour le feu vert du rapport. La plateforme de Securite Windows (5007651) en fait partie : elle arrive souvent a la deuxieme recherche.
# Defender = definitions (2267602) et plateforme (4052623) de Microsoft Defender : jamais installees dans la boucle des mises a jour (l'une d'elles
# a bloque 15 minutes une installation Famille), mais a part, en arriere-plan et avec une limite de temps (Start-McieDefender, PostInstall.ps1).
# L'outil de suppression de logiciels malveillants (890830) aussi : Windows Update lui fait analyser le PC pendant son installation, ce qui
# a laisse un portable Acer plus de 30 minutes sur « Installation des mises a jour (11/14) » (31/12/2026). Defender protege deja le PC neuf.
# Bloquee = deja essayee 3 fois sans disparaitre de la liste (DejaInstallee : Windows dit pourtant l'avoir installee) : signalee dans le
# rapport au lieu de tourner en boucle. Un logiciel qui poserait une question a l'ecran n'est pas essaye non plus ; pour un pilote, Windows
# met cette mention sur presque tous ceux d'Intel et d'AMD pour le chipset alors qu'ils s'installent sans rien demander.
# Une version de Windows plus recente que celle validee par MCIE (WINDOWS_NOM de config.ini) n'est pas installee non plus : le PC sort avec la version
# essayee, et Windows Update proposera l'autre au client plus tard.
$Global:McieEssaisMaj = Join-Path $McieLogs 'maj-essais.txt'
$Global:McieMotifDefender = '\b(KB)?(2267602|4052623|890830)\b|Defender Antivirus'
$Global:McieMotifOutilMrt = '\b(KB)?890830\b'   # outil de suppression de logiciels malveillants, compris dans le motif ci-dessus
function Get-McieMisesAJour($Session) {
    $nomMax = "$((Get-McieConfig).WINDOWS_NOM)"
    $nomPc = "$(Get-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'DisplayVersion')"
    if ($nomMax -and $nomPc -match '^\d\dH\d$' -and $nomPc -gt $nomMax) { $nomMax = $nomPc }
    $essais = Read-McieIni $McieEssaisMaj
    $chercheur = $Session.CreateUpdateSearcher()
    $resultat = $chercheur.Search('IsInstalled=0 and IsHidden=0')
    if ($resultat.ResultCode -notin 2, 3) { throw "recherche Windows Update incomplete (code $($resultat.ResultCode))" }
    $trouvees = @(foreach ($u in $resultat.Updates) { if ($u.Type -eq 2 -or -not $u.BrowseOnly) { $u } })
    # Sans precision, Windows Update ne rend que ce qui est "a installer" : les pilotes proposes en option se demandent a part
    # Un echec ici n'arrete pas les autres mises a jour : il est signale dans le rapport.
    $Global:McieFacultatifs = 'non'
    for ($i = 1; $i -le 3 -and $McieFacultatifs -eq 'non'; $i++) {
        try {
            $option = $chercheur.Search("IsInstalled=0 and IsHidden=0 and DeploymentAction='OptionalInstallation'")
            if ($option.ResultCode -notin 2, 3) { throw "code $($option.ResultCode)" }
            $trouvees += @(foreach ($u in $option.Updates) { if ($u.Type -eq 2) { $u } })
            $Global:McieFacultatifs = 'oui'
        } catch { Write-McieLog "Recherche des pilotes facultatifs (essai $i) : $_" ERREUR; if ($i -lt 3) { Start-Sleep 20 } }
    }
    $vues = @{}
    $liste = @(foreach ($u in $trouvees) {
        if ($vues["$($u.Identity.UpdateID)"]) { continue }
        $vues["$($u.Identity.UpdateID)"] = $true
        $pilote = $u.Type -eq 2
        $versions = @(if (-not $pilote -and $nomMax) { [regex]::Matches("$($u.Title)", '(?i)Windows 1\d,? version (\d\dH\d)') | ForEach-Object { $_.Groups[1].Value.ToUpper() } })
        if ($versions -and -not ($versions | Where-Object { $_ -le $nomMax })) { Write-McieLog "Laissee a Windows Update (version pas encore validee par MCIE, $nomMax au plus) : $($u.Title)"; continue }
        $defender = -not $pilote -and "$(@($u.KBArticleIDs) -join ' ') $($u.Title)" -match $McieMotifDefender
        $classe = if ($pilote) { "$($u.DriverClass)" } else { '' }
        [pscustomobject]@{
            Maj = $u; Id = "$($u.Identity.UpdateID)"; Titre = "$($u.Title)"; Pilote = $pilote; Importante = -not $defender; Defender = $defender
            Bloquee = ([int]$essais["$($u.Identity.UpdateID)"] -ge 3) -or (-not $pilote -and $u.InstallationBehavior.CanRequestUserInput)
            DejaInstallee = [int]$essais["$($u.Identity.UpdateID)-ok"] -ge 1; Essais = [int]$essais["$($u.Identity.UpdateID)"]
            Taille = [Math]::Max(1.0, [double]$u.MaxDownloadSize)
            Ordre = $(if ($classe -match 'Display') { 0 } elseif ($pilote) { 1 } else { 2 })
        }
    })
    return @($liste | Sort-Object Ordre)
}
# Essais d'une mise a jour, gardes d'un redemarrage a l'autre : ecartee au bout de 3
function Add-McieEssai([string]$Id, [int]$Nombre) {
    $essais = Read-McieIni $McieEssaisMaj
    $essais[$Id] = [Math]::Max(0, [int]$essais[$Id] + $Nombre)
    @($essais.Keys | ForEach-Object { "$_=$($essais[$_])" }) | Set-Content $McieEssaisMaj -Encoding ASCII
}
# Garde-temps : un pilote ou une mise a jour peut bloquer Windows Update sans fin, et le script attendrait alors pour toujours. Passe le delai, le PC
# redemarre et l'installation reprend. Quatre redemarrages de ce genre au plus, notes dans garde.txt.
function Start-McieGarde([int]$Minutes, [string]$Quoi) {
    if (-not ('McieGarde' -as [type])) {
        try { Add-Type -ErrorAction Stop @'
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
public static class McieGarde {
    static Timer minuterie;
    public static void Armer(int minutes, string dossier, string quoi, string arret) {
        Desarmer();
        minuterie = new Timer(delegate {
            string ligne = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " [ERREUR] Rien depuis " + minutes + " min, redemarrage du PC : " + quoi + "\r\n";
            foreach (string f in new[] { "garde.txt", "mcie.log" }) try { File.AppendAllText(Path.Combine(dossier, f), ligne, Encoding.UTF8); } catch { }
            try { Process.Start(new ProcessStartInfo("shutdown.exe", arret) { UseShellExecute = false, CreateNoWindow = true }); } catch { }
        }, null, minutes * 60000L, Timeout.Infinite);
    }
    public static void Desarmer() { Timer t = minuterie; minuterie = null; if (t != null) t.Dispose(); }
}
'@ } catch { Write-McieLog "Garde-temps indisponible : $_" ERREUR; return }
    }
    # Apres quatre blocages, plus rien n'est lance sans garde-temps : les mises a jour s'arretent la, le rapport le dit (au pire PROVISOIRE)
    if (Test-McieGardeEpuisee) { throw 'Windows Update a deja bloque 4 fois (PC redemarre a chaque fois) : mises a jour arretees, a terminer dans Parametres > Windows Update' }
    [McieGarde]::Armer($Minutes, $McieLogs, $Quoi, $(if ($surPlace) { '/g /f /t 0' } else { '/r /f /t 0' }))
}
function Stop-McieGarde { if ('McieGarde' -as [type]) { [McieGarde]::Desarmer() } }
function Test-McieGardeEpuisee { @(Get-Content -LiteralPath (Join-Path $McieLogs 'garde.txt') -ErrorAction SilentlyContinue).Count -ge 4 }
# Installe une mise a jour deja telechargee. Trois essais : Windows Update peut etre occupe. Rend @{ Ok; Redemarrage }
function Install-McieMaj($Session, [object]$Maj) {
    if (Test-McieGardeEpuisee) { return @{ Ok = $false; Redemarrage = $false } }   # plus de garde-temps : une installation bloquee attendrait sans fin
    # Essai note avant l'installation : une mise a jour qui revient sans cesse est ecartee au bout de 3 fois
    Add-McieEssai $Maj.Id 1
    $code = $null; $redemarrage = $false; $attentes = 0
    if ($Maj.Maj.IsDownloaded) {
        for ($i = 1; $i -le 3 -and $null -eq $code; $i++) {
            try {
                $lot = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$lot.Add($Maj.Maj)
                $inst = $Session.CreateUpdateInstaller(); $inst.Updates = $lot
                try { $inst.ForceQuiet = $true } catch { }
                Start-McieGarde $(if ($Maj.Pilote) { 45 } else { 180 }) "installation de $($Maj.Titre)"
                try { $r = $inst.Install() } finally { Stop-McieGarde }
                $code = $r.ResultCode
                if ($r.RebootRequired) { $redemarrage = $true }
                if ($code -notin 2, 3) {
                    $motif = try { $r.GetUpdateResult(0).HResult } catch { 0 }
                    # 0x80240016 : Windows attend un redemarrage, ou installe deja autre chose de lui-meme. Chacun son tour, 3 minutes au plus.
                    if ($motif -eq -2145124330) {
                        if ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired) { $redemarrage = $true }
                        elseif ($attentes -lt 18) { $attentes++; $code = $null; $i--; Start-Sleep 10; continue }
                    }
                    Write-McieLog ('Installation {0} : refusee pour le moment (0x{1:X8})' -f $Maj.Titre, $motif)
                }
            } catch { Write-McieLog "Installation $($Maj.Titre) (essai $i) : $_" ERREUR; Start-Sleep 30 }
        }
    }
    if ($code -in 2, 3) { Add-McieEssai "$($Maj.Id)-ok" 1 }
    if ($attentes) { Write-McieLog "Installation $($Maj.Titre) : a attendu $($attentes * 10) s la fin d'une autre installation de Windows" }
    return @{ Ok = $code -in 2, 3; Redemarrage = $redemarrage }
}
function Save-McieMaj([object]$Maj) {
    # Accepte la licence si besoin, telecharge, et rend $true si la mise a jour est prete a installer
    if ($Maj.Maj.IsDownloaded) { return $true }
    if (-not $Maj.Maj.EulaAccepted) { $Maj.Maj.AcceptEula() }
    $lot = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$lot.Add($Maj.Maj)
    $dl = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateDownloader(); $dl.Updates = $lot
    try { $dl.Priority = 3 } catch { }   # priorite haute : personne n'utilise le PC pendant ce temps
    [void]$dl.Download()
    return [bool]$Maj.Maj.IsDownloaded
}
