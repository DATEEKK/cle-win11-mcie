# Envoie l'etat de l'essai (textes et captures de la machine virtuelle) sur la branche $($env:MARQUE)-ecrans, et recoit les commandes de $($env:MARQUE)-commandes
param([string]$Etat = 'D:\etat', [string]$Depot)
$ErrorActionPreference = 'Continue'
$d = 'D:\ecrans'; New-Item -ItemType Directory -Force $d | Out-Null; Set-Location $d
git init -q . 2>&1 | Out-Null; git config user.name 'essai'; git config user.email 'essai@users.noreply.github.com'; git config core.autocrlf false
git remote add origin "https://x-access-token:$($env:JETON)@github.com/$Depot.git" 2>&1 | Out-Null
$dernier = ''; $secours = 0; $c = ''
while ($true) {
    try {
        git fetch -q origin "$($env:MARQUE)-commandes" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $c = (git show FETCH_HEAD:commandes.txt) -join "`n"; if ($c -and $c -ne $dernier) { [IO.File]::WriteAllText("$Etat\commandes.tmp", $c); Move-Item "$Etat\commandes.tmp" "$Etat\commandes.txt" -Force; $dernier = $c } }
        if ($c) { foreach ($l in $c -split "`n") { $num, $code = $l.Split('|', 2); if ($num -match '^S(\d+)$' -and [int]$Matches[1] -gt $secours) { $secours = [int]$Matches[1]; $f = "$Etat\secours-$secours"; [IO.File]::WriteAllText("$f.ps1.tmp", $code); Move-Item "$f.ps1.tmp" "D:\secours-$secours.ps1" -Force; Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File D:\secours-$secours.ps1" -RedirectStandardOutput "$f.txt" -RedirectStandardError "$f-err.txt" } } }
        Get-ChildItem $Etat -File | Where-Object { $_.Length -lt 3MB -and $_.Extension -ne '.tmp' } | Copy-Item -Destination $d -Force -ErrorAction SilentlyContinue
        foreach ($x in 'suivi.txt', 'avertissements.txt') { if (Test-Path "D:\suivi\$x") { Copy-Item "D:\suivi\$x" "$d\$x" -Force } }
        $j = Get-ChildItem "$env:GITHUB_WORKSPACE\cache\journaux\*.txt" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
        if ($j) { Copy-Item $j.FullName "$d\journal.txt" -Force }
        "$(Get-Date -Format 'HH:mm:ss') D: $([int]((Get-PSDrive D).Free / 1GB)) Go libres, C: $([int]((Get-PSDrive C).Free / 1GB)) Go" | Set-Content "$d\heure.txt"
        git checkout -q --orphan nouveau 2>&1 | Out-Null; git add -A 2>&1 | Out-Null; git commit -q -m 'etat de l''essai' 2>&1 | Out-Null
        git branch -M nouveau courant 2>&1 | Out-Null
        git push -q -f origin "courant:$($env:MARQUE)-ecrans" 2>&1 | Out-Null
    } catch { "$_" | Add-Content "$Etat\rapporteur-erreurs.txt" }
    Start-Sleep 12
}
