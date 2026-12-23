# Essai de la liste des pilotes avec les fonctions de la creation de la cle : choix dans le catalogue, telechargement, puces lues, temps
$ProgressPreference = 'SilentlyContinue'; $ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
git fetch -q --depth 1 origin essai-b-scripts; git checkout -q FETCH_HEAD -- tools/Creer-Cle.ps1 MCIE/pilotes.txt
$ast = [Management.Automation.Language.Parser]::ParseFile("$PWD\tools\Creer-Cle.ps1", [ref]$null, [ref]$null)
foreach ($f in 'Test-BonWindows', 'Test-InfWindows', 'Get-Candidats', 'Get-PucesPilote', 'Get-IdsPilote') { Invoke-Expression ($ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $f }, $true).Extent.Text) }
$buildMax = 26300; $base = 'https://www.catalog.update.microsoft.com'
$d = 'D:\cat'; New-Item -ItemType Directory -Force "$d\Divers" | Out-Null; $n = 0
$lignes = @(Get-Content MCIE\pilotes.txt | Where-Object { $_ -like 'Divers;*' } | ForEach-Object { $c = $_.Split(';'); $n++; [pscustomobject]@{ Nom = $c[1]; Id = $c[2]; Mot = $c[3]; F = "$d\$n.html" } })
$t = Get-Date
function Lire($liste, $quoi) { for ($i = 0; $i -lt $liste.Count; $i += 8) { $p = foreach ($x in $liste[$i..([Math]::Min($i + 7, $liste.Count - 1))]) { & $quoi $x }; $p | ForEach-Object { $_.WaitForExit(90000) | Out-Null } } }
Lire $lignes { param($x) Start-Process curl.exe -PassThru -NoNewWindow -ArgumentList "-sfL --retry 2 --max-time 60 -A Mozilla/5.0 -o `"$($x.F)`" `"$base/Search.aspx?q=$([uri]::EscapeDataString($x.Id))`"" }
"$($lignes.Count) recherches en $([int]((Get-Date) - $t).TotalSeconds) s"
$total = 0; $vus = @{}; $index = @{}
foreach ($x in $lignes) {
    $c = @(if (Test-Path $x.F) { Get-Candidats ([IO.File]::ReadAllText($x.F)) $x.Mot }); if (-not $c) { "RIEN  $($x.Nom) ($($x.Id), mot $($x.Mot))"; continue }
    $z = $c[0]; if ($vus[$z.Guid]) { "DOUBLE $($x.Nom) : meme pilote que $($vus[$z.Guid])"; continue }; $vus[$z.Guid] = $x.Nom
    $r = (Invoke-WebRequest "$base/DownloadDialog.aspx" -Method Post -Body @{ updateIDs = "[{`"size`":0,`"languages`":`"`",`"uidInfo`":`"$($z.Guid)`",`"updateID`":`"$($z.Guid)`"}]" } -UseBasicParsing).Content
    $u = [regex]::Match($r, "https?://[^'`"]+\.(cab|exe)").Value; $dos = "$d\Divers\" + ($x.Nom -replace '[^\w\-]', '_'); New-Item -ItemType Directory -Force $dos | Out-Null
    curl.exe -sfL -o "$dos.cab" $u; expand.exe -F:* "$dos.cab" $dos | Out-Null
    $ko = (Get-Item "$dos.cab").Length / 1KB; $total += $ko; $s = Get-Date; $ids = @(Get-IdsPilote $dos); $ms = [int]((Get-Date) - $s).TotalMilliseconds
    $pris = $ids -contains ($x.Id -replace '^(PCI|ACPI)\\', '' -replace '&REV_..$', ''); $neufs = @($ids | Where-Object { -not $index[$_] }); $ids | ForEach-Object { $index[$_] = $true }
    "$(if ($pris) { 'ok   ' } else { 'ABSENT' }) $($x.Nom) : $($z.Titre) | $([int]$ko) Ko | $(@(Get-ChildItem $dos -Recurse -Filter *.inf).Count) inf | $($ids.Count) puces, $($neufs.Count) nouvelles | windows $(Test-InfWindows $dos) | $ms ms | $(@($ids | Where-Object { $_ -notlike 'VEN_*' }) -join ' ')"
}
"$([int]$total) Ko au total, $($index.Count) puces, fini en $([int]((Get-Date) - $t).TotalSeconds) s"
"Puces du processeur et de la carte mere couvertes :"; foreach ($p in '9D23 9DA3 02A3 06A3 A323 A3A3 34A3 43A3 A0A3 51A3 7AA3 7A23 54A3 4DA3 31D4 7E22 7F23 7723 AE22 A822 E422 E322 5914 3E34 3EC2 3EC4 9B61 9B53 8A12 9A14 9A36 4C43 4621 4641 4660 4650 4617 461C A706 A708 A700 A740 A715 4E24 3180 7D01 7D02 7D1A 7D1B 7D06 6400 B000 9D60 9DE8 02E8 34E8 31AC 4DE8 54E8 A0E8 51E8 7ACC 7A4C 7E78 7778 7F4C A878 E478 E378 A0FC 51FC' -split ' ') { "$p $(if ($index["VEN_8086&DEV_$p"]) { 'oui' } else { 'NON' })" }
