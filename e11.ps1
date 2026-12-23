$ProgressPreference = 'SilentlyContinue'; curl.exe -sSL --fail -o C:\MCIE\Scripts\Verify.ps1 https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/aa1d9385133c2a949e3296386bc6ca33520ed128/Verify.ps1; "code $LASTEXITCODE"
Get-Process chrome -EA 0 | Where-Object MainWindowHandle | ForEach-Object { [void]$_.CloseMainWindow() }
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\MCIE\Scripts\Verify.ps1
. C:\MCIE\Scripts\Common.ps1; $r = Get-ChildItem $McieLogs -Filter 'Rapport-MCIE-*.html' | Sort-Object LastWriteTime | Select-Object -Last 1
Start-McieCommeClient 'C:\Program Files\Google\Chrome\Application\chrome.exe' "`"$($r.FullName)`""; $r.Name
