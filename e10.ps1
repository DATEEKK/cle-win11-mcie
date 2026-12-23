$ProgressPreference = 'SilentlyContinue'; curl.exe -sSL --fail -o C:\MCIE\Scripts\Common.ps1 https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/962a40c058b5673d285239248a85f7a8ae4daf75/Common.ps1; "code $LASTEXITCODE"
. C:\MCIE\Scripts\Common.ps1; Get-Process OpenWith -EA 0 | Stop-Process
$heure = @(Get-McieIconesHeure)
# Mise a niveau : l'Aide MCIE vient d'etre installee, son icone ne s'ouvrirait qu'a la prochaine ouverture de session
$exeAide = Join-Path $env:ProgramFiles 'MCIE Aide\MCIE-Aide.exe'
if (($heure | Where-Object Nom -eq 'Aide MCIE') -and (Test-Path $exeAide) -and -not (Get-Process MCIE-Aide -ErrorAction SilentlyContinue)) { Start-McieCommeClient $exeAide '/barre' }
$vues = @(Show-McieIconesHeure $heure)
$absentes = @($heure | Where-Object { $vues -notcontains $_.Nom } | ForEach-Object Nom)
$rapport = Get-ChildItem $McieLogs -Filter 'Rapport-MCIE-*.html' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if ($rapport) {
    # Ouvert dans Chrome, sinon dans Edge : apres une mise a niveau, Windows demanderait d'abord avec quel programme ouvrir le fichier
    $nav = 'chrome.exe', 'msedge.exe' | ForEach-Object { "$((Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$_" -ErrorAction SilentlyContinue).'(default)')".Trim('"') } |
        Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if ($nav) { Start-McieCommeClient $nav "`"$($rapport.FullName)`"" } else { Start-Process $rapport.FullName }
}
"vues : $($vues -join ', ') ; absentes : $($absentes -join ', ')"; Get-CimInstance Win32_Process -Filter "Name='MCIE-Aide.exe'" | ForEach-Object CommandLine
