# Client sans contrat, son PC dans GLPI sans agent GLPI : envoi unique du nom du PC, du code AnyDesk et du rapport de fin, rien d'autre.
# Copie par Save-McieEnvoiGlpi (Common.ps1) dans C:\Program Files\MCIE, a cote de ce qu'il faut envoyer (envoi.txt). Lance a la fin de
# l'installation, puis par la tache MCIE-Envoi-GLPI tant que GLPI n'a pas repondu. Une fois recu, ou un mois plus tard, tout est efface :
# l'adresse de GLPI, le rapport, la tache et ce script. Rend $true si GLPI a tout recu.
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$tache = { Unregister-ScheduledTask -TaskName 'MCIE-Envoi-GLPI' -Confirm:$false -ErrorAction SilentlyContinue }
$fichier = Join-Path $PSScriptRoot 'envoi.txt'
if (-not (Test-Path $fichier)) { & $tache; return $false }
$e = @{}; foreach ($l in [IO.File]::ReadAllLines($fichier)) { $nom, $valeur = $l -split '=', 2; $e[$nom] = $valeur }
$jours = ((Get-Date) - [datetime]$e.DATE).TotalDays
$recu = $false

# Sans Internet a la fin de l'installation, AnyDesk n'avait pas encore son code : il le recoit a la premiere connexion. Attendu un jour au plus
$code = $e.ANYDESK
if (-not $code) {
    foreach ($f in Get-ChildItem "$env:ProgramData\AnyDesk*\system.conf", "$env:ProgramData\AnyDesk*\*\system.conf" -ErrorAction SilentlyContinue) {
        $m = [regex]::Match([IO.File]::ReadAllText($f.FullName), '(?m)^ad\.anynet\.id=(\d{8,12})')
        if ($m.Success) { $code = $m.Groups[1].Value; break }
    }
}
$attendre = -not $code -and $jours -lt 1 -and (Test-Path "${env:ProgramFiles(x86)}\AnyDesk*", "$env:ProgramFiles\AnyDesk*") -contains $true
if (-not $attendre) {
    # « MCIE-cle » : a ce nom, le plugin MCIE de GLPI reconnait un PC sans agent. Le numero, tire au hasard une fois par PC, evite que GLPI
    # confonde deux PC du meme nom ; ce n'est ni celui de la carte mere, ni le vrai numero de serie
    $contenu = [ordered]@{ versionclient = 'MCIE-cle'; hardware = [ordered]@{ name = $e.NOM; uuid = $e.AGENT }; bios = @{ ssn = "MCIE-$($e.AGENT)" } }
    if ($code) { $contenu.remote_mgmt = @(@{ id = $code; type = 'anydesk' }) }
    $contenu.envs = @(@{ key = 'MCIE_RAPPORT'; val = $e.RAPPORT })
    $corps = ConvertTo-Json ([ordered]@{ action = 'inventory'; deviceid = $e.APPAREIL; itemtype = 'Computer'; tag = $e.TAG; content = $contenu }) -Depth 5 -Compress
    try {
        $r = Invoke-WebRequest $e.ADRESSE -Method Post -UseBasicParsing -TimeoutSec 60 -ContentType 'application/json' -Headers @{ 'GLPI-Agent-ID' = $e.AGENT } -Body ([Text.Encoding]::UTF8.GetBytes($corps))
        $recu = $r.StatusCode -eq 200 -and [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) -match '"status"\s*:\s*"ok"'
    } catch { }   # pas d'Internet, ou GLPI en panne : au prochain essai
}
if ($recu -or $jours -gt 30) {
    Remove-Item $fichier, $PSCommandPath -Force
    if (-not (Get-ChildItem $PSScriptRoot -Force)) { Remove-Item $PSScriptRoot -Force }
    & $tache
}
return $recu
