# Mesure sur la machine de GitHub : temps des recherches et des telechargements de Windows Update, un par un ou ensemble. Appareils inventes.
$ErrorActionPreference = 'Continue'
function Dire([string]$t) { Write-Host "$(Get-Date -Format 'HH:mm:ss') $t" }
Dire "$((Get-CimInstance Win32_OperatingSystem).Caption)"
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -ErrorAction SilentlyContinue | Out-String | Write-Host
foreach ($s in 'wuauserv', 'bits', 'DoSvc', 'UsoSvc') { Set-Service $s -StartupType Manual -ErrorAction SilentlyContinue; Start-Service $s -ErrorAction SilentlyContinue; Dire "$s : $((Get-Service $s).Status)" }
Remove-Item 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -Recurse -Force -ErrorAction SilentlyContinue
Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching' SearchOrderConfig 1 -ErrorAction SilentlyContinue
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class Faux {
    [StructLayout(LayoutKind.Sequential)] struct D { public int t; public Guid g; public int i; public IntPtr r; }
    [DllImport("setupapi.dll", SetLastError=true)] static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid g, IntPtr h);
    [DllImport("setupapi.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern bool SetupDiCreateDeviceInfoW(IntPtr s, string n, ref Guid g, string d, IntPtr h, int f, ref D x);
    [DllImport("setupapi.dll", SetLastError=true)] static extern bool SetupDiSetDeviceRegistryPropertyW(IntPtr s, ref D x, int p, byte[] b, int l);
    [DllImport("setupapi.dll", SetLastError=true)] static extern bool SetupDiCallClassInstaller(int f, IntPtr s, ref D x);
    public static string Creer(string id) {
        Guid g = new Guid("4d36e97d-e325-11ce-bfc1-08002be10318"); IntPtr s = SetupDiCreateDeviceInfoList(ref g, IntPtr.Zero); D x = new D(); x.t = Marshal.SizeOf(typeof(D));
        if (!SetupDiCreateDeviceInfoW(s, "MCIEESSAI", ref g, "Appareil d essai", IntPtr.Zero, 1, ref x)) return "creation " + Marshal.GetLastWin32Error();
        byte[] b = Encoding.Unicode.GetBytes(id + "\0\0");
        if (!SetupDiSetDeviceRegistryPropertyW(s, ref x, 1, b, b.Length)) return "identifiant " + Marshal.GetLastWin32Error();
        if (!SetupDiCallClassInstaller(0x19, s, ref x)) return "enregistrement " + Marshal.GetLastWin32Error();
        return "ok";
    }
}
'@
$ids = Get-Content "$PSScriptRoot\..\..\MCIE\pilotes.txt" | Where-Object { $_ -match '^(Divers|Wifi|Reseau);' } | ForEach-Object { $_.Split(';')[2] }
$ids = @($ids | Where-Object { $_ -match 'VEN_|ACPI' }) | Select-Object -First 80
Dire "$($ids.Count) appareils : $((@($ids | ForEach-Object { [Faux]::Creer($_) }) | Group-Object | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', ')"
$session = New-Object -ComObject Microsoft.Update.Session; $session.ClientApplicationID = 'MCIE'
$ch = $session.CreateUpdateSearcher()
function Chercher([string]$Quoi, [string]$Critere) {
    $c = [Diagnostics.Stopwatch]::StartNew()
    try { $r = $ch.Search($Critere); Dire ("{0} : {1:N1} s, code {2}, {3} trouvee(s), dont {4} pilote(s)" -f $Quoi, $c.Elapsed.TotalSeconds, $r.ResultCode, $r.Updates.Count, @($r.Updates | Where-Object Type -eq 2).Count); return $r }
    catch { Dire ("{0} : ECHEC en {1:N1} s : {2}" -f $Quoi, $c.Elapsed.TotalSeconds, $_) }
}

$n = 'IsInstalled=0 and IsHidden=0'; $o = "IsInstalled=0 and IsHidden=0 and DeploymentAction='OptionalInstallation'"
$r3 = Chercher 'tout' "$n or $o"
foreach ($u in $r3.Updates) { Dire ("   genre {0} {1:N1} Mo telechargee {2} {3}" -f $u.Type, ($u.MaxDownloadSize / 1MB), $u.IsDownloaded, $u.Title) }
$liste = @($r3.Updates | Where-Object { -not $_.IsDownloaded -and ($_.Type -eq 2 -or $_.Title -match 'KB890830|Defender|\.NET') } | Sort-Object MaxDownloadSize | Select-Object -First 16)
function Installer($u) {
    $lot = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$lot.Add($u); $inst = $session.CreateUpdateInstaller(); $inst.Updates = $lot; try { $inst.ForceQuiet = $true } catch { }
    $x = [Diagnostics.Stopwatch]::StartNew(); try { $r = $inst.Install(); "code $($r.ResultCode) en $([int]$x.Elapsed.TotalSeconds) s" } catch { "$_ en $([int]$x.Elapsed.TotalSeconds) s" }
}
$liste | ForEach-Object { if (-not $_.EulaAccepted) { $_.AcceptEula() } }
$ids = @($liste | ForEach-Object { $_.Identity.UpdateID })
$c = [Diagnostics.Stopwatch]::StartNew()
# Un autre programme telecharge tout, dans l'ordre ; celui-ci installe chaque mise a jour des qu'elle est la
$job = Start-Job {
    param($ids, $critere)
    $c = [Diagnostics.Stopwatch]::StartNew(); $s = New-Object -ComObject Microsoft.Update.Session; $s.ClientApplicationID = 'MCIE'
    $r = $s.CreateUpdateSearcher().Search($critere); "recherche {0:N1} s" -f $c.Elapsed.TotalSeconds
    foreach ($id in $ids) { $u = @($r.Updates | Where-Object { $_.Identity.UpdateID -eq $id })[0]; $lot = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$lot.Add($u); $dl = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateDownloader(); $dl.Updates = $lot; $d = $c.Elapsed.TotalSeconds
        try { $q = $dl.Download(); "{0:N1} a {1:N1} s : code {2} {3}" -f $d, $c.Elapsed.TotalSeconds, $q.ResultCode, $u.Title } catch { "$_ $($u.Title)" } }
} -ArgumentList $ids, "$n or $o"
foreach ($u in $liste) {
    $x = [Diagnostics.Stopwatch]::StartNew(); while (-not $u.IsDownloaded -and $x.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 500 }
    Dire ("{0:N1} s : vue telechargee {1} apres {2:N1} s ; {3} ; {4}" -f $c.Elapsed.TotalSeconds, $u.IsDownloaded, $x.Elapsed.TotalSeconds, $(if ($u.IsDownloaded) { Installer $u } else { 'pas installee' }), $u.Title)
    if (-not $u.IsDownloaded) { break }
}
Wait-Job $job -Timeout 200 | Out-Null; Receive-Job $job | ForEach-Object { Dire "   autre programme : $_" }
Dire "$(@($liste | Where-Object IsDownloaded).Count) vues telechargees sur $($liste.Count)"
$r = Chercher 'a la fin' "$n or $o"; Dire "encore a installer dans la liste : $(@($r.Updates | Where-Object { $ids -contains $_.Identity.UpdateID }).Count)"
