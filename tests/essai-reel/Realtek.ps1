$ErrorActionPreference = 'Continue'
# Pour chaque ligne de pilotes.txt : place du pilote choisi dans la premiere page du catalogue (25 lignes). Trop pres de la fin, il peut disparaitre.
$ast = [Management.Automation.Language.Parser]::ParseFile("$PWD\tools\Creer-Cle.ps1", [ref]$null, [ref]$null)
$buildMax = 26300; $nomMax = '26H2'
foreach ($f in 'Test-BonWindows', 'Get-Candidats') { . ([scriptblock]::Create($ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $f }, $true).Extent.Text)) }
function Place($t, $g) { [int][regex]::Match($t, 'id="' + $g + '_C1_R(\d+)"').Groups[1].Value }
function Lire([string]$q, [string]$mot, [string]$nom) {
    $u = "https://www.catalog.update.microsoft.com/Search.aspx?q=$([Uri]::EscapeDataString($q))"
    $t = curl.exe --silent --location --retry 2 --max-time 60 $u | Out-String
    $lignes = [regex]::Matches($t, '_C1_R\d').Count
    $c = @(Get-Candidats $t $mot)
    if (-not $c) { "{0,-45} lignes {1,2}  AUCUN CANDIDAT" -f $nom, $lignes; return }
    $places = @($c | ForEach-Object { Place $t $_.Guid } | Sort-Object)
    "{0,-45} lignes {1,2}  candidats {2,2}  choix en {3,2}, premier {4,2}  {5:yyyy-MM-dd}  {6}" -f $nom, $lignes, $c.Count, (Place $t $c[0].Guid), $places[0], $c[0].Date, $c[0].Titre
}
foreach ($l in Get-Content MCIE\pilotes.txt | Where-Object { $_ -and $_ -notmatch '^\s*#' }) {
    $cat, $nom, $hwid, $mot = $l.Split(';')
    if ($hwid -in 'NVIDIA', 'AMD') { continue }
    Lire $hwid $mot $nom
}
'--- autres recherches'
foreach ($r in '&REV_15', '&REV_0C', '&REV_10', '&REV_16', '&REV_1A', '&REV_06', '&REV_07', '&REV_09') { Lire "PCI\VEN_10EC&DEV_8168$r" 'Net' "8168$r" }
Lire 'PCI\VEN_10EC&DEV_8168 "Net Driver Update"' 'Net' '8168 + mots'
'--- puces des pilotes Realtek'
$d = "$env:RUNNER_TEMP\rt"; New-Item -ItemType Directory -Force $d | Out-Null
foreach ($r in 'PCI\VEN_10EC&DEV_8168&REV_15', 'PCI\VEN_10EC&DEV_8161', 'PCI\VEN_10EC&DEV_8168') {
    $t = curl.exe --silent --location --max-time 60 "https://www.catalog.update.microsoft.com/Search.aspx?q=$([Uri]::EscapeDataString($r))" | Out-String
    $c = @(Get-Candidats $t 'Net')[0]; if (-not $c) { "$r : rien"; continue }
    $corps = '[{"size":0,"languages":"","uidInfo":"' + $c.Guid + '","updateID":"' + $c.Guid + '"}]'
    $x = (Invoke-WebRequest 'https://www.catalog.update.microsoft.com/DownloadDialog.aspx' -Method Post -Body @{ updateIDs = $corps } -UseBasicParsing).Content
    $u = [regex]::Match($x, "url\s*=\s*'(https?://[^']+)'").Groups[1].Value
    $k = "$d\$($c.Guid)"; New-Item -ItemType Directory -Force $k | Out-Null
    curl.exe --silent --location --output "$k.cab" $u; expand.exe "$k.cab" -F:*.inf $k | Out-Null
    "$r -> $($c.Titre)"
    foreach ($i in Get-ChildItem $k -Recurse -Filter *.inf) {
        $s = [IO.File]::ReadAllText($i.FullName)
        "   $($i.Name) : $(@([regex]::Matches($s, '(?i)PCI\\VEN_10EC&DEV_81[0-9A-F]{2}(&REV_[0-9A-F]{2})?(?![&\w])') | ForEach-Object { $_.Value.ToUpper() } | Sort-Object -Unique) -join ' ')"
        "   $(@([regex]::Matches($s, '(?im)^.*NTamd64.*$') | Select-Object -First 4 | ForEach-Object { $_.Value.Trim() }) -join ' / ')"
        "   lignes 8168 avec un fabricant : $([regex]::Matches($s, '(?i)DEV_8168&SUBSYS').Count)"
    }
}
exit 0
