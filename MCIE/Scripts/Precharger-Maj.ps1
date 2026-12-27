# Telecharge les mises a jour Windows et les pilotes en arriere-plan pendant que PostInstall.ps1 installe les applications
# et Office depuis la cle, puis les installe si PostInstall.ps1 donne son feu vert (feu-vert.txt : "oui", ou "non" : il s'en charge lui-meme).
param([int]$Parent)
. "$PSScriptRoot\Common.ps1"
$surPlace = (Get-McieAnswers).MODE -eq 'MISEANIVEAU'   # lu par Start-McieGarde : facon de redemarrer le PC d'un client
$suivi = Join-Path $McieLogs 'precharge.txt'   # "numero;total;titre", puis ";installation" : lu par PostInstall.ps1 pour la barre
$limite = (Get-Date).AddMinutes(15)
while (-not (Test-McieInternet)) {
    if ((Get-Date) -gt $limite) { exit }
    Start-Sleep 5
}
try {
    $session = New-Object -ComObject Microsoft.Update.Session; $session.ClientApplicationID = 'MCIE'
    $liste = @(Get-McieMisesAJour $session | Where-Object { -not $_.Bloquee })
    for ($i = 0; $i -lt $liste.Count; $i++) {
        try { [IO.File]::WriteAllText($suivi, "$($i + 1);$($liste.Count);$($liste[$i].Titre -replace ';', ',')", [Text.Encoding]::UTF8) } catch { }
        try { [void](Save-McieMaj $liste[$i]) } catch { Write-McieLog "Telechargement d'avance $($liste[$i].Titre) : $_" }
    }
    Write-McieLog "Telechargement d'avance : $($liste.Count) mise(s) a jour" OK
} catch { Write-McieLog "Telechargement d'avance : $_"; exit }

# Attente du feu vert. PostInstall.ps1 n'est plus la : rien n'est installe
$feu = Join-Path $McieLogs 'feu-vert.txt'
while (-not (Test-Path $feu)) { if ($Parent -and -not (Get-Process -Id $Parent -ErrorAction SilentlyContinue)) { exit }; Start-Sleep 2 }
if ("$(Get-Content $feu)".Trim() -ne 'oui') { exit }
$liste = @($liste | Where-Object { $_.Maj.IsDownloaded })
if (-not $liste) { exit }
$n = 0; $ok = 0; $echecs = @(); $redemarrage = 0
foreach ($m in $liste) {
    $n++
    try { [IO.File]::WriteAllText($suivi, "$n;$($liste.Count);$($m.Titre -replace ';', ',');installation", [Text.Encoding]::UTF8) } catch { }
    $r = Install-McieMaj $session $m
    if ($r.Ok) { $ok++ } else { $echecs += $m.Titre }
    if ($r.Redemarrage) { $redemarrage = 1 }
}
@("INSTALLEES=$ok", "TOTAL=$($liste.Count)", "ECHECS=$($echecs -join ' / ')", "REDEMARRAGE=$redemarrage") | Set-Content (Join-Path $McieLogs 'precharge-fait.txt') -Encoding UTF8
Write-McieLog "Installation d'avance : $ok mise(s) a jour sur $($liste.Count)" OK
