. C:\MCIE\Scripts\Interface.ps1
$journalEcran = 'C:\MCIE\Logs\page-maj.log'; Remove-Item $journalEcran -Force -ErrorAction SilentlyContinue
Initialize-Ecran
Start-Process 'ms-settings:windowsupdate'
Start-Sleep 12
Write-Geste '--- page ouverte'
Write-Ecran (Get-Fenetres $fenetresParametres)
$b = foreach ($f in Get-Fenetres $fenetresParametres) { Get-Elements $f 'Button' | Where-Object { $_.Actif -and $_.Nom -match 'Rechercher|Check for' } | Select-Object -First 1 }
if ($b) { Write-Geste "clic : $($b.Nom)"; Invoke-Commande $b }
foreach ($i in 1..8) { Start-Sleep 8; Write-Geste "--- lecture $i"; foreach ($f in Get-Fenetres $fenetresParametres) { Write-Geste ((@(Get-Elements $f 'Button', 'Text', 'ListItem', 'Group', 'ProgressBar') | ForEach-Object { "$($_.Genre)$(if (-not $_.Actif) { '-gris' }):$($_.Nom)" }) -join ' | ') } }
Write-Geste '--- fin'
