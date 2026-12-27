param([string]$Sorte = 'a')
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$q = 'lang=fr&site=enterprise&os=Windows%2011&country=FR&nativeOs=Windows%2010&api_key=dc-get-adobereader-cdn'
$r = Invoke-RestMethod "https://rdc.adobe.io/reader/products?$q" -Headers @{ 'x-api-key' = 'dc-get-adobereader-cdn' } -TimeoutSec 60
$n = "$($r.products.reader[0].version)" -replace '\D'
$exe = 'D:\AdobeReader.exe'; (New-Object Net.WebClient).DownloadFile("https://ardownload2.adobe.com/pub/adobe/acrobat/win/AcrobatDC/$n/AcroRdrDCx64${n}_fr_FR.exe", $exe)
"version $n, $([int]((Get-Item $exe).Length / 1MB)) Mo, $((Get-AuthenticodeSignature $exe).Status), $env:NUMBER_OF_PROCESSORS processeurs"
function Etat { "installe : $((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -EA 0 | Where-Object DisplayName -match 'Adobe' | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }) -join ' ; '), pdf $(Test-Path 'HKLM:\SOFTWARE\Classes\Acrobat.Document.DC')" }
$c = [Diagnostics.Stopwatch]::StartNew()
if ($Sorte -eq 'entier') {
    $p = Start-Process $exe '-sfx_nu /sAll /rs /msi EULA_ACCEPT=YES' -PassThru; $null = $p.Handle; $d = 'D:\rien'
    $vu = $false; while (-not $p.HasExited) { Start-Sleep -Milliseconds 300; if (-not $vu -and (Get-Process msiexec -EA 0 | Where-Object { $_.StartTime -gt (Get-Date).AddSeconds(-2) })) { $vu = $true; "== premier msiexec a $($c.Elapsed.TotalSeconds) s" } }
    "== entier : code $($p.ExitCode), $($c.Elapsed.TotalSeconds) s"; Etat
} else {
    $p = Start-Process $exe '-sfx_nu -sfx_ne -sfx_o"D:\adobe"' -PassThru -Wait; "== extraction : code $($p.ExitCode), $($c.Elapsed.TotalSeconds) s"
    Get-ChildItem D:\adobe -Recurse -File -EA 0 | ForEach-Object { "   $($_.FullName) $([int]($_.Length / 1KB)) Ko" }
    if (Test-Path D:\adobe\setup.ini) { Get-Content D:\adobe\setup.ini }
    $c.Restart(); $p = Start-Process D:\adobe\setup.exe '/sAll /rs /msi EULA_ACCEPT=YES' -PassThru -Wait; "== installation : code $($p.ExitCode), $($c.Elapsed.TotalSeconds) s"; Etat
}
