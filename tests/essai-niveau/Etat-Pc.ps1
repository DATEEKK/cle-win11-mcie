# Lu dans la machine virtuelle a la fin d'une installation : tout ce qui est installe et regle, trie, pour comparer deux versions ligne a ligne.
$ErrorActionPreference = 'SilentlyContinue'
$sid = (Get-LocalUser | Where-Object { $_.Enabled -and $_.Name -notin 'MCIE07', 'Administrateur' } | Select-Object -First 1).SID.Value
function Registre([string]$Cle, [int]$Niveaux = 0) {
    $k = Get-Item -LiteralPath "Registry::$Cle"; if (-not $k) { return }
    foreach ($n in $k.GetValueNames()) { $v = $k.GetValue($n, $null, 'DoNotExpandEnvironmentNames'); if ($v -is [byte[]]) { $v = "octets($($v.Length))" }; "REG $($Cle -replace [regex]::Escape($sid), 'SID')\$n = $($v -join ',')" }
    if ($Niveaux -gt 0) { foreach ($s in $k.GetSubKeyNames()) { Registre "$Cle\$s" ($Niveaux - 1) } }
}
$l = @(
    foreach ($c in 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies', 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies', "HKEY_USERS\$sid\Software\Policies", "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Policies",
        "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons", "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects") { Registre $c 9 }
    foreach ($c in 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer', 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE', 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata',
        'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP', 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce',
        'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore', 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon', 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell',
        'HKEY_LOCAL_MACHINE\SYSTEM\Setup\MoSetup', 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\BitLocker', 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\CI\Policy', 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\CrashControl',
        'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Remote Assistance', 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Power',
        "HKEY_USERS\$sid\Control Panel\Desktop", "HKEY_USERS\$sid\Control Panel\Desktop\WindowMetrics", "HKEY_USERS\$sid\Control Panel\Colors", "HKEY_USERS\$sid\Software\Microsoft\Windows\DWM",
        "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced", "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers", "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Search",
        "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager", "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement",
        "HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.SecurityAndMaintenance") { Registre $c }
    foreach ($e in '.htm', '.html', '.pdf') { "DEFAUT $e = $((Get-ItemProperty "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$e\UserChoice").ProgId)" }
    foreach ($e in 'http', 'https') { "DEFAUT $e = $((Get-ItemProperty "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\$e\UserChoice").ProgId)" }
    foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Uninstall\*") { Get-ItemProperty $k | Where-Object DisplayName | ForEach-Object { "LOGICIEL $($_.DisplayName) $($_.DisplayVersion)" } }
    Get-AppxProvisionedPackage -Online | ForEach-Object { "APPLI FOURNIE $($_.DisplayName) $($_.Version)" }
    Get-AppxPackage -AllUsers | ForEach-Object { "APPLI $($_.Name) $($_.Version)" }
    Get-WindowsCapability -Online | Where-Object State -eq 'Installed' | ForEach-Object { "CAPACITE $($_.Name)" }
    Get-WindowsOptionalFeature -Online | ForEach-Object { "FONCTION $($_.FeatureName) $($_.State)" }
    Get-HotFix | ForEach-Object { "MAJ $($_.HotFixID)" }
    Get-WindowsDriver -Online | ForEach-Object { "PILOTE $(Split-Path $_.OriginalFileName -Leaf) $($_.Version)" }
    Get-CimInstance Win32_Service | ForEach-Object { "SERVICE $($_.Name -replace '_[0-9a-f]{4,}$') $($_.StartMode)" }
    Get-ScheduledTask | ForEach-Object { "TACHE $($_.TaskPath -replace 'S-1-5-21[-\d]+', 'SID')$($_.TaskName -replace 'S-1-5-21[-\d]+', 'SID' -replace '\{[^}]+\}') $(if ($_.State -eq 'Disabled') { 'desactivee' })" }
    Get-LocalUser | ForEach-Object { "COMPTE $($_.Name) actif=$($_.Enabled) expire=$([bool]$_.PasswordExpires)" }
    Get-LocalGroupMember -SID 'S-1-5-32-544' | ForEach-Object { "ADMIN $($_.Name)" }
    Get-ComputerRestorePoint | ForEach-Object { "POINT $($_.Description)" }
    Get-NetFirewallProfile | ForEach-Object { "PARE-FEU $($_.Name) $($_.Enabled) $($_.DefaultOutboundAction)" }
    Get-NetAdapter | ForEach-Object { "CARTE $($_.Name) $($_.Status)" }
    powercfg.exe /query SCHEME_CURRENT | Where-Object { $_ -match 'GUID|0x' } | ForEach-Object { "ALIM $($_.Trim())" }
    bcdedit.exe /enum '{bootmgr}' | Where-Object { $_ -match '^(timeout|displaybootmenu)' } | ForEach-Object { "BCD $_" }
    foreach ($d in 'C:\MCIE', 'C:\Users\Public\Desktop', 'C:\ProgramData\Microsoft\Windows\Start Menu', 'C:\Windows\OEM', 'C:\Windows\Web\Wallpaper\MCIE', 'C:\Program Files\MCIE') { Get-ChildItem $d -Recurse -Force -File | ForEach-Object { "FICHIER $($_.FullName)" } }
    foreach ($u in Get-ChildItem C:\Users -Directory) { foreach ($s in 'Desktop') { Get-ChildItem (Join-Path $u.FullName $s) -Force -File | ForEach-Object { "FICHIER $($_.FullName)" } } }
    Get-ChildItem C:\ -Force -File | ForEach-Object { "FICHIER $($_.FullName -replace '\d{8}-\d{4,6}|\d{4}-\d\d-\d\d[^.]*', 'DATE')" }
    foreach ($r in 'C:\Program Files', 'C:\Program Files (x86)') { foreach ($d in Get-ChildItem $r -Directory -Force) { $f = @(Get-ChildItem $d.FullName -Recurse -Force -File); "DOSSIER $($d.FullName) : $($f.Count) fichiers, $([int](($f | Measure-Object Length -Sum).Sum / 1MB)) Mo" } }
)
$l | Sort-Object -Unique
