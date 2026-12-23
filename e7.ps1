$ProgressPreference = 'SilentlyContinue'
foreach ($x in 'Interface', 'Verify') { curl.exe -sSL --fail -o C:\MCIE\Scripts\$x.ps1 https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/92a468f3bec1533f8a834b7241da0137dcdd8cab/$x.ps1; "code $LASTEXITCODE" }
Get-Process OpenWith, chrome -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 2
foreach ($a in 'Chrome', 'Chrome') { $d = Get-Date; & powershell.exe -NoProfile -ExecutionPolicy Bypass -MTA -File C:\MCIE\Scripts\Interface.ps1 -Action $a; "$a : $([int]((Get-Date) - $d).TotalSeconds) s"; Get-Content C:\MCIE\Logs\interface-$a.log -Encoding UTF8 }
