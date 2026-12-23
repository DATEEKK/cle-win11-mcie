$ErrorActionPreference = 'Continue'
# Pilote Realtek 8168 : ce que le catalogue de Microsoft repond, plusieurs fois et de plusieurs facons
$ast = [Management.Automation.Language.Parser]::ParseFile("$PWD\tools\Creer-Cle.ps1", [ref]$null, [ref]$null)
$buildMax = 26300; $nomMax = '26H2'
foreach ($f in 'Test-BonWindows', 'Get-Candidats') { . ([scriptblock]::Create($ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $f }, $true).Extent.Text)) }
foreach ($q in 'PCI\VEN_10EC&DEV_8168', 'PCI\VEN_10EC&DEV_8168', 'VEN_10EC&DEV_8168', 'PCI\VEN_10EC&DEV_8168&REV_15', 'PCI\VEN_10EC&DEV_8161', 'PCI\VEN_10EC&DEV_8125', 'PCI\VEN_10EC&DEV_8168') {
    $u = "https://www.catalog.update.microsoft.com/Search.aspx?q=$([Uri]::EscapeDataString($q))"
    $t = curl.exe --silent --location --max-time 60 $u | Out-String
    $lignes = [regex]::Matches($t, '_C1_R\d').Count
    $c = @(Get-Candidats $t 'Net')
    "== $q : $($t.Length) caracteres, $lignes lignes, vide $($t -match 'noResultText|did not find'), candidats $($c.Count) : $($c[0].Titre)"
    $h = @{}
    foreach ($m in [regex]::Matches($t, 'id="([0-9a-fA-F-]{36})_C(\d)_R(\d+)"[^>]*>(.*?)</td>', 'Singleline')) { $h["$($m.Groups[3].Value)-$($m.Groups[2].Value)"] = ([regex]::Replace($m.Groups[4].Value, '<[^>]+>', ' ') -replace '\s+', ' ').Trim() }
    for ($i = 0; $i -lt 25; $i++) { if ($h["$i-1"]) { "   $($h["$i-1"]) | $($h["$i-2"]) | $($h["$i-4"]) | $($h["$i-5"]) | $($h["$i-6"])" } }
    if (-not $lignes) { ([regex]::Replace($t, '(?is)<script.*?</script>|<style.*?</style>|<[^>]+>', ' ') -replace '\s+', ' ').Substring(0, 600) }
    Start-Sleep 2
}
exit 0
