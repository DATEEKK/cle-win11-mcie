$ProgressPreference = 'SilentlyContinue'
curl.exe -sSL --fail -o C:\MCIE\Scripts\Interface.ps1 https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/2061f23703cfbae8c4f279b133460fb58f7d6197/Interface.ps1; "code $LASTEXITCODE"
Get-Process chrome -ErrorAction SilentlyContinue | Where-Object MainWindowHandle | ForEach-Object { [void]$_.CloseMainWindow() }; Start-Sleep 2
(New-Object -ComObject Shell.Application).Windows() | ForEach-Object { $_.Quit() }
foreach ($a in 'Messages', 'Messages', 'Chrome') { $d = Get-Date; & powershell.exe -NoProfile -ExecutionPolicy Bypass -MTA -File C:\MCIE\Scripts\Interface.ps1 -Action $a; "$a : $([int]((Get-Date) - $d).TotalSeconds) s"; Get-Content C:\MCIE\Logs\interface-$a.log -Encoding UTF8 }
