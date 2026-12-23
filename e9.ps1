$ProgressPreference = 'SilentlyContinue'
Copy-Item C:\MCIE\Scripts C:\exp\S -Recurse -Force
foreach ($x in 'Common.ps1', 'Verify.ps1', 'Progression.cs') { curl.exe -sSL --fail -o C:\MCIE\Scripts\$x https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/b5c7252660819b1740d8bac5888eb930caf41e70/$x; "code $LASTEXITCODE" }
. C:\MCIE\Scripts\Common.ps1; $surPlace = $false
# Applications Windows revenues pendant l'installation : Office 365 ramene le nouvel Outlook
if (-not $surPlace) {
    foreach ($p in @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object { $McieAppsRetirees -contains $_.Name })) {
        try {
            Get-AppxProvisionedPackage -Online | Where-Object DisplayName -eq $p.Name | Remove-AppxProvisionedPackage -Online -AllUsers -ErrorAction Stop | Out-Null
            Remove-AppxPackage -AllUsers -Package $p.PackageFullName -ErrorAction Stop; Write-McieLog "Retire de nouveau : $($p.Name)"
        } catch { Write-McieLog "Retrait $($p.Name) : $_" ERREUR }
    }
}
Get-Content C:\MCIE\Logs\mcie.log -Tail 3 -Encoding UTF8
"reste : $(@(Get-AppxPackage -AllUsers | Where-Object { $McieAppsRetirees -contains $_.Name } | ForEach-Object Name) -join ', ')"
'"Etape","Ok","Detail"', '"Essai echec","False","detail de l''echec <b>"' | Set-Content C:\exp\a.csv; Copy-Item C:\MCIE\Logs\actions.csv C:\exp\actions.csv -Force
Get-Content C:\exp\a.csv | Select-Object -Skip 1 | Add-Content C:\MCIE\Logs\actions.csv
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\MCIE\Scripts\Verify.ps1
Copy-Item C:\exp\actions.csv C:\MCIE\Logs\actions.csv -Force
$h = Get-Content (Get-ChildItem C:\MCIE\Logs\Rapport*.html | Sort-Object LastWriteTime | Select-Object -Last 1).FullName -Encoding UTF8 -Raw
$h -split "`n" | Where-Object { $_ -match "class=.verdict|<tr class='(ATTENTION|ERREUR)|Mots de passe|Point de restauration final|Essai echec" } | ForEach-Object { $_ -replace '<[^>]+>', ' | ' }
