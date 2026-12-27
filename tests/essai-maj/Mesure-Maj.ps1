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
foreach ($tour in 1..3) {
    $r1 = Chercher "tour $tour normale" $n; $r2 = Chercher "tour $tour facultative" $o
    $r3 = Chercher "tour $tour ensemble" "$n or $o"
}
$v = @{}; foreach ($u in @($r1.Updates) + @($r2.Updates)) { $v["$($u.Identity.UpdateID)"] = 1 }; $w = @{}; foreach ($u in $r3.Updates) { $w["$($u.Identity.UpdateID)"] = 1 }
Dire "Separees : $($v.Count) differentes, ensemble : $($w.Count), manquent : $(@($v.Keys | Where-Object { -not $w[$_] }).Count)"
foreach ($u in $r3.Updates) { Dire ("   action {0} genre {1} masquee {2} {3:N1} Mo {4}" -f $u.DeploymentAction, $u.Type, $u.BrowseOnly, ($u.MaxDownloadSize / 1MB), $u.Title) }
$tous = @($r3.Updates | Where-Object { $_.Type -eq 2 -and -not $_.IsDownloaded -and $_.MaxDownloadSize -lt 60MB } | Sort-Object MaxDownloadSize)
$a = @(); $b = @(); for ($i = 0; $i -lt $tous.Count; $i++) { if ($i % 2) { $b += $tous[$i] } else { $a += $tous[$i] } }
Dire ("Un par un : {0} pilotes, {1:N0} Mo ; ensemble : {2} pilotes, {3:N0} Mo" -f $a.Count, (($a | Measure-Object MaxDownloadSize -Sum).Sum / 1MB), $b.Count, (($b | Measure-Object MaxDownloadSize -Sum).Sum / 1MB))
$c = [Diagnostics.Stopwatch]::StartNew()
foreach ($u in $a) { if (-not $u.EulaAccepted) { $u.AcceptEula() }; $lot = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$lot.Add($u); $dl = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateDownloader(); $dl.Updates = $lot; try { $dl.Priority = 3 } catch { }; $x = [Diagnostics.Stopwatch]::StartNew(); try { $r = $dl.Download(); Dire ("   {0:N1} s code {1} {2:N1} Mo" -f $x.Elapsed.TotalSeconds, $r.ResultCode, ($u.MaxDownloadSize / 1MB)) } catch { Dire "   $_" } }
Dire ("Un par un : {0:N1} s, {1} prets" -f $c.Elapsed.TotalSeconds, @($a | Where-Object IsDownloaded).Count)
$c.Restart(); $lot = New-Object -ComObject Microsoft.Update.UpdateColl; foreach ($u in $b) { if (-not $u.EulaAccepted) { $u.AcceptEula() }; [void]$lot.Add($u) }
$dl = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateDownloader(); $dl.Updates = $lot; try { $dl.Priority = 3 } catch { }
try { $r = $dl.Download(); Dire "   code $($r.ResultCode)" } catch { Dire "   $_" }
Dire ("Ensemble : {0:N1} s, {1} prets" -f $c.Elapsed.TotalSeconds, @($b | Where-Object IsDownloaded).Count)
# Installation : un par un (deux fois moins de pilotes) ou en un seul lot
foreach ($q in @(@{ N = 'un par un'; L = $a; Lot = $false }, @{ N = 'en un lot'; L = $b; Lot = $true })) {
    $c.Restart(); $l = @($q.L | Where-Object IsDownloaded)
    $lots = if ($q.Lot) { , $l } else { foreach ($u in $l) { , @($u) } }
    foreach ($g in $lots) { $lot = New-Object -ComObject Microsoft.Update.UpdateColl; foreach ($u in $g) { [void]$lot.Add($u) }; $inst = $session.CreateUpdateInstaller(); $inst.Updates = $lot; try { $inst.ForceQuiet = $true } catch { }; $x = [Diagnostics.Stopwatch]::StartNew(); try { $r = $inst.Install(); Dire ("   {0:N1} s code {1} redemarrage {2}" -f $x.Elapsed.TotalSeconds, $r.ResultCode, $r.RebootRequired) } catch { Dire "   $_" } }
    Dire ("Installation {0} : {1:N1} s pour {2}" -f $q.N, $c.Elapsed.TotalSeconds, $l.Count)
}
