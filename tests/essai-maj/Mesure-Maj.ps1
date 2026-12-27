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

# Le vrai Precharger-Maj.ps1, comme PostInstall.ps1 le lance, avec un feu vert donne pendant le telechargement
. "$env:GITHUB_WORKSPACE\MCIE\Scripts\Common.ps1"
New-Item -ItemType Directory -Force $McieLogs | Out-Null; Copy-Item "$env:GITHUB_WORKSPACE\MCIE\config.ini" $McieRoot -Force -ErrorAction SilentlyContinue
Set-Content (Join-Path $McieRoot 'answers.ini') 'MODE=INSTALLATION'
Dire "dossier $McieRoot, journaux $McieLogs"
$suivi = Join-Path $McieLogs 'precharge.txt'; $c = [Diagnostics.Stopwatch]::StartNew(); $avant = ''; $feu = $false
$p = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-MTA -NoProfile -ExecutionPolicy Bypass -File `"$env:GITHUB_WORKSPACE\MCIE\Scripts\Precharger-Maj.ps1`" -Parent $PID" -RedirectStandardError D:\err.txt -RedirectStandardOutput D:\out.txt
while (-not $p.HasExited -and $c.Elapsed.TotalMinutes -lt 8) {
    $l = "$(Get-Content $suivi -Encoding UTF8 -ErrorAction SilentlyContinue)"
    if ($l -ne $avant) { $avant = $l; Dire ("{0,5:N1} s  {1}" -f $c.Elapsed.TotalSeconds, $l) }
    if ($l -and -not $feu) { $feu = $true; [IO.File]::WriteAllText((Join-Path $McieLogs 'feu-vert.txt'), 'oui'); Dire 'feu vert' }
    Start-Sleep -Milliseconds 200
}
Dire ("fini en {0:N1} s, sorti : {1}" -f $c.Elapsed.TotalSeconds, $p.HasExited)
Dire "resultat : $((Get-Content (Join-Path $McieLogs 'precharge-fait.txt') -Encoding UTF8) -join ' ; ')"
Get-Content (Join-Path $McieLogs 'mcie.log') -Encoding UTF8 | ForEach-Object { Dire "   journal $_" }; Get-Content D:\err.txt, D:\out.txt | ForEach-Object { Dire "   sortie $_" }
$session = New-Object -ComObject Microsoft.Update.Session; Dire "encore a installer : $(@(Get-McieMisesAJour $session | ForEach-Object Titre) -join ' / ')"
