# Vraie mise a jour automatique de l'Aide : installer la version precedente, lancer la tache planifiee, attendre la nouvelle
$c = [Diagnostics.Stopwatch]::StartNew(); $t = "$env:RUNNER_TEMP\avant.exe"
Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/f9a67af3cd601495a9b297168630f09261bf22c2/MCIE/Aide/MCIE-Aide-Setup.exe' -OutFile $t
$p = Start-Process $t '/S /CLIENT=PRO' -PassThru; $p.WaitForExit(60000) | Out-Null; "installation : code $($p.ExitCode)"
function V { (Get-ChildItem "$env:ProgramFiles\MCIE*\MCIE-Aide.exe" -ErrorAction SilentlyContinue | Select-Object -First 1).VersionInfo.FileVersion }
"avant : $(V)"
schtasks /run /tn '\MCIE\Mise a jour Aide MCIE' | Out-String
for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ((V) -like '1.7.1*') { break } }
Start-Sleep 8
"apres : $(V) en $([int]$c.Elapsed.TotalSeconds) s"
schtasks /query /tn '\MCIE\Mise a jour Aide MCIE' /v /fo LIST | Out-String
Get-ChildItem "$env:ProgramData\MCIE*", "$env:ProgramFiles\MCIE*" -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Length) $($_.FullName)" }
Get-ChildItem "$env:ProgramData\MCIE*", "$env:ProgramFiles\MCIE*" -Recurse -Filter *.log -ErrorAction SilentlyContinue | ForEach-Object { "--- $($_.Name)"; Get-Content $_.FullName -Tail 20 }
if ((V) -notlike '1.7.1*') { exit 1 }
