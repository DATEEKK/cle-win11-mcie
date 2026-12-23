# Resultats des controles automatiques, sur la branche "veille" du depot (jamais sur main : le logiciel MCIE-CLE y verrait une nouveaute).
# Charge par veille.yml et essai-complet.yml. JETON : celui que GitHub donne au controle, limite a ce depot et a sa duree.
$script:depotEtat = "https://x-access-token:$($env:JETON)@github.com/$($env:GITHUB_REPOSITORY).git"
# git ecrit ses messages sur la sortie d'erreur : ce n'est pas une panne, seul le code de fin compte
function Invoke-Git([string]$Dossier, [string[]]$Arguments) {
    $avant = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $r = & git -C $Dossier @Arguments 2>&1 | Out-String; return @{ Ok = $LASTEXITCODE -eq 0; Texte = $r.Replace("$($env:JETON)", '***') } } finally { $ErrorActionPreference = $avant }
}
# Copie de la branche dans un dossier neuf (vide si la branche n'existe pas encore)
function Get-Etat([string]$Dossier, [string]$Branche = 'veille') {
    Remove-Item $Dossier -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $Dossier | Out-Null
    [void](Invoke-Git $Dossier @('init', '-q', '.'))
    foreach ($r in @('user.name', 'github-actions[bot]'), @('user.email', '41898282+github-actions[bot]@users.noreply.github.com'), @('core.autocrlf', 'false')) { [void](Invoke-Git $Dossier (@('config') + $r)) }
    [void](Invoke-Git $Dossier @('remote', 'add', 'origin', $depotEtat))
    if ((Invoke-Git $Dossier @('fetch', '-q', '--depth', '1', 'origin', $Branche)).Ok) { [void](Invoke-Git $Dossier @('checkout', '-q', '-B', $Branche, 'FETCH_HEAD')) }
    else { [void](Invoke-Git $Dossier @('checkout', '-q', '--orphan', $Branche)) }
}
# Change des fichiers de la branche et l'envoie. Un autre controle a pu envoyer entre-temps : on repart alors de sa version.
function Publish-Etat([scriptblock]$Changer, [string]$Message, [string]$Branche = 'veille') {
    $d = Join-Path ([IO.Path]::GetTempPath()) "mcie-etat-$PID"
    for ($i = 1; $i -le 6; $i++) {
        Get-Etat $d $Branche
        & $Changer $d
        [void](Invoke-Git $d @('add', '-A'))
        [void](Invoke-Git $d @('commit', '-q', '-m', $Message))
        $r = Invoke-Git $d @('push', '-q', 'origin', "HEAD:refs/heads/$Branche")
        if ($r.Ok) { Write-Host "Resultat envoye sur la branche $Branche"; return }
        Write-Host "Envoi $i : $($r.Texte)"; Start-Sleep (5 * $i)
    }
    throw "resultat non envoye sur la branche $Branche"
}
# Une seule fiche "Issues" sur GitHub, qui previent par mail le proprietaire du depot : ouverte quand il y a quelque chose a voir, refermee toute seule.
function Update-Alerte([string]$Titre, [string[]]$Lignes) {
    $entetes = @{ Authorization = "Bearer $($env:JETON)"; Accept = 'application/vnd.github+json' }
    $base = "https://api.github.com/repos/$($env:GITHUB_REPOSITORY)/issues"
    $envoi = { param($methode, $adresse, $corps) Invoke-RestMethod $adresse -Method $methode -Headers $entetes -UserAgent 'MCIE' -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(($corps | ConvertTo-Json))) -TimeoutSec 60 }
    $ouverte = @(Invoke-RestMethod "$($base)?state=open&per_page=100" -Headers $entetes -UserAgent 'MCIE' -TimeoutSec 60 | ForEach-Object { $_ } | Where-Object { $_.title -eq $Titre -and -not $_.pull_request }) | Select-Object -First 1
    if (-not $Lignes) {
        if ($ouverte) { [void](& $envoi Post "$base/$($ouverte.number)/comments" @{ body = 'Tout est rentré dans l''ordre au dernier contrôle.' }); [void](& $envoi Patch "$base/$($ouverte.number)" @{ state = 'closed' }) }
        return
    }
    $texte = (@($Lignes | ForEach-Object { "- $_" }) -join "`n") + "`n`nLes clés déjà faites marchent toujours. Demandez à Claude de regarder, en lui donnant ce message."
    if (-not $ouverte) { [void](& $envoi Post $base @{ title = $Titre; body = $texte }) }
    elseif ("$($ouverte.body)".Replace("`r", '').Trim() -ne $texte.Trim()) {
        [void](& $envoi Patch "$base/$($ouverte.number)" @{ body = $texte })
        [void](& $envoi Post "$base/$($ouverte.number)/comments" @{ body = "Nouveau contrôle :`n$texte" })
    }
}
