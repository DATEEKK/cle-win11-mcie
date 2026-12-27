$ErrorActionPreference = 'Continue'
"$((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version)"
function T($nom, [scriptblock]$b) { $c = [Diagnostics.Stopwatch]::StartNew(); $r = try { & $b } catch { "ERREUR $_" }; "== {0,-34} {1,6:N1} s : {2}" -f $nom, $c.Elapsed.TotalSeconds, (@($r | ForEach-Object { if ($_ -is [string]) { $_ } else { "$($_.Name)/$($_.LicenseStatus)/$($_.PartialProductKey)" } }) -join ' ; ') }
$app = '55c92734-d682-4d71-983e-d6ec3f16059f'
$essais = [ordered]@{
    'actuelle' = { Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'" }
    'actuelle, 3 proprietes' = { Get-CimInstance -Query "SELECT ID, Name, LicenseStatus FROM SoftwareLicensingProduct WHERE PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'" }
    'application + cle' = { Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='$app' AND PartialProductKey IS NOT NULL" }
    'application + cle, 3 proprietes' = { Get-CimInstance -Query "SELECT ID, Name, LicenseStatus FROM SoftwareLicensingProduct WHERE ApplicationID='$app' AND PartialProductKey IS NOT NULL" }
    'application + cle, 4 proprietes' = { Get-CimInstance -Query "SELECT ID, Name, LicenseStatus, PartialProductKey FROM SoftwareLicensingProduct WHERE ApplicationID='$app' AND PartialProductKey <> NULL" }
}
Stop-Service sppsvc -Force -ErrorAction SilentlyContinue; Start-Sleep 3
foreach ($tour in 1..2) { "tour $tour, service $((Get-Service sppsvc).Status)"; foreach ($k in $essais.Keys) { T $k $essais[$k] } }
Stop-Service sppsvc -Force -ErrorAction SilentlyContinue; Start-Sleep 5; "service $((Get-Service sppsvc).Status)"; T 'service arrete, 3 proprietes' $essais['application + cle, 3 proprietes']
Stop-Service sppsvc -Force -ErrorAction SilentlyContinue; Start-Sleep 5; "service $((Get-Service sppsvc).Status)"; T 'service arrete, actuelle' $essais['actuelle']
"produits : $(@(Get-CimInstance -Query 'SELECT ID FROM SoftwareLicensingProduct').Count)"
