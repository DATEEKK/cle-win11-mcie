# Telecharge les mises a jour Windows et les pilotes en arriere-plan pendant que PostInstall.ps1 installe les applications
# et Office depuis la cle. PostInstall.ps1 n'a plus ensuite qu'a les installer : c'est l'attente la plus longue de l'installation.
. "$PSScriptRoot\Common.ps1"
$suivi = Join-Path $McieLogs 'precharge.txt'   # "numero;total;titre", lu par PostInstall.ps1 pour la barre
$limite = (Get-Date).AddMinutes(15)
while (-not (Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object IPv4Connectivity -eq 'Internet')) {
    if ((Get-Date) -gt $limite) { exit }
    Start-Sleep 5
}
try {
    $liste = @(Get-McieMisesAJour (New-Object -ComObject Microsoft.Update.Session) | Where-Object { -not $_.Bloquee })
    for ($i = 0; $i -lt $liste.Count; $i++) {
        try { [IO.File]::WriteAllText($suivi, "$($i + 1);$($liste.Count);$($liste[$i].Titre -replace ';', ',')", [Text.Encoding]::UTF8) } catch { }
        try { [void](Save-McieMaj $liste[$i]) } catch { Write-McieLog "Telechargement d'avance $($liste[$i].Titre) : $_" }
    }
    Write-McieLog "Telechargement d'avance : $($liste.Count) mise(s) a jour" OK
} catch { Write-McieLog "Telechargement d'avance : $_" }
