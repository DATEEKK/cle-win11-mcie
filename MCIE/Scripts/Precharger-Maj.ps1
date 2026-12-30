# Telecharge les mises a jour Windows et les pilotes en arriere-plan pendant que PostInstall.ps1 installe les applications
# et Office depuis la cle, puis les installe si PostInstall.ps1 donne son feu vert (feu-vert.txt : "oui", ou "non" : il s'en charge lui-meme).
# Le telechargement a son propre fil : une mise a jour deja la s'installe pendant que les suivantes arrivent. Lance avec -MTA, pour que les deux
# fils se servent en meme temps des objets de Windows Update.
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
    $liste = @(Get-McieMisesAJour $session | Where-Object { -not $_.Bloquee -and -not $_.Defender })   # Defender : a part, a la fin (PostInstall.ps1)
} catch { Write-McieLog "Telechargement d'avance : $_"; exit }
$total = $liste.Count
$partage = [hashtable]::Synchronized(@{ Installe = $false; Notes = '' })   # Installe : l'autre fil n'ecrit plus l'avancement
$fil = [powershell]::Create()
[void]$fil.AddScript({
    param($liste, $suivi, $partage, $code)
    ${function:Save-McieMaj} = $code
    for ($i = 0; $i -lt $liste.Count; $i++) {
        if (-not $partage.Installe) { try { [IO.File]::WriteAllText($suivi, "$($i + 1);$($liste.Count);$($liste[$i].Titre -replace ';', ',')", [Text.Encoding]::UTF8) } catch { } }
        try { [void](Save-McieMaj $liste[$i]) } catch { $partage.Notes += "Telechargement d'avance $($liste[$i].Titre) : $_`n" }
    }
}).AddArgument($liste).AddArgument($suivi).AddArgument($partage).AddArgument("${function:Save-McieMaj}")
$telecharge = $fil.BeginInvoke(); $dit = $false
# Fin du telechargement : dite une seule fois dans le journal
function Write-FinTelechargement {
    if ($script:dit -or -not $telecharge.IsCompleted) { return }
    $script:dit = $true
    "$($partage.Notes)" -split "`n" | Where-Object { $_ } | ForEach-Object { Write-McieLog $_ }
    Write-McieLog "Telechargement d'avance : $(@($liste | Where-Object { $_.Maj.IsDownloaded }).Count) mise(s) a jour sur $total" OK
}

# Attente du feu vert. PostInstall.ps1 n'est plus la : rien n'est installe
$feu = Join-Path $McieLogs 'feu-vert.txt'
while (-not (Test-Path $feu)) { Write-FinTelechargement; if ($Parent -and -not (Get-Process -Id $Parent -ErrorAction SilentlyContinue)) { exit }; Start-Sleep 2 }
function Test-FeuVert { "$(Get-Content $feu -ErrorAction SilentlyContinue)".Trim() -eq 'oui' }
$reste = [Collections.Generic.List[object]]::new(); $liste | ForEach-Object { $reste.Add($_) }
$n = 0; $ok = 0; $echecs = @(); $redemarrage = 0; $limite = (Get-Date).AddMinutes(60)   # sans rien de nouveau pendant une heure : PostInstall.ps1 prend la suite
while ($reste.Count -and (Test-FeuVert)) {
    $fini = $telecharge.IsCompleted; Write-FinTelechargement
    $m = $reste | Where-Object { $_.Maj.IsDownloaded } | Select-Object -First 1
    if (-not $m) { if ($fini -or (Get-Date) -gt $limite) { break }; $partage.Installe = $false; Start-Sleep 1; continue }
    [void]$reste.Remove($m); $n++; $partage.Installe = $true
    try { [IO.File]::WriteAllText($suivi, "$n;$total;$($m.Titre -replace ';', ',');installation", [Text.Encoding]::UTF8) } catch { }
    $r = Install-McieMaj $session $m
    if ($r.Ok) { $ok++ } else { $echecs += $m.Titre }
    if ($r.Redemarrage) { $redemarrage = 1 }
    $limite = (Get-Date).AddMinutes(60)
}
Write-FinTelechargement
if (-not $n) { exit }
@("INSTALLEES=$ok", "TOTAL=$n", "ECHECS=$($echecs -join ' / ')", "REDEMARRAGE=$redemarrage") | Set-Content (Join-Path $McieLogs 'precharge-fait.txt') -Encoding UTF8
Write-McieLog "Installation d'avance : $ok mise(s) a jour sur $n" OK
