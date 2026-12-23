# Quels pilotes chipset Intel et AMD existent dans le catalogue Microsoft : pour chaque puce, le plus recent, sa taille, et ce qu'il couvre
$ProgressPreference = 'SilentlyContinue'; $ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
git fetch -q --depth 1 origin essai-b-scripts; git checkout -q FETCH_HEAD -- tools/Creer-Cle.ps1
$ast = [Management.Automation.Language.Parser]::ParseFile("$PWD\tools\Creer-Cle.ps1", [ref]$null, [ref]$null)
foreach ($f in 'Test-BonWindows', 'Test-InfWindows', 'Get-Candidats') { Invoke-Expression ($ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $f }, $true).Extent.Text) }
$buildMax = 26300; $base = 'https://www.catalog.update.microsoft.com'
$puces = [ordered]@{
 'INF 8e portable' = 'PCI\VEN_8086&DEV_9D4E PCI\VEN_8086&DEV_5914 PCI\VEN_8086&DEV_9D84 PCI\VEN_8086&DEV_3E34'
 'INF 8e-9e bureau' = 'PCI\VEN_8086&DEV_A305 PCI\VEN_8086&DEV_A304 PCI\VEN_8086&DEV_A303 PCI\VEN_8086&DEV_A30D PCI\VEN_8086&DEV_3EC2 PCI\VEN_8086&DEV_3E1F'
 'INF 10e' = 'PCI\VEN_8086&DEV_0284 PCI\VEN_8086&DEV_9B61 PCI\VEN_8086&DEV_068D PCI\VEN_8086&DEV_0685 PCI\VEN_8086&DEV_0687 PCI\VEN_8086&DEV_9B53 PCI\VEN_8086&DEV_A3DA PCI\VEN_8086&DEV_3482 PCI\VEN_8086&DEV_8A12'
 'INF 11e' = 'PCI\VEN_8086&DEV_A082 PCI\VEN_8086&DEV_9A14 PCI\VEN_8086&DEV_4385 PCI\VEN_8086&DEV_4388 PCI\VEN_8086&DEV_4C53 PCI\VEN_8086&DEV_438B PCI\VEN_8086&DEV_9A36'
 'INF 12e' = 'PCI\VEN_8086&DEV_5182 PCI\VEN_8086&DEV_4621 PCI\VEN_8086&DEV_4641 PCI\VEN_8086&DEV_7A84 PCI\VEN_8086&DEV_7A86 PCI\VEN_8086&DEV_7A87 PCI\VEN_8086&DEV_4660 PCI\VEN_8086&DEV_4650'
 'INF 13e-14e' = 'PCI\VEN_8086&DEV_519D PCI\VEN_8086&DEV_A706 PCI\VEN_8086&DEV_A708 PCI\VEN_8086&DEV_7A04 PCI\VEN_8086&DEV_7A06 PCI\VEN_8086&DEV_A700 PCI\VEN_8086&DEV_A740'
 'INF Celeron' = 'PCI\VEN_8086&DEV_5481 PCI\VEN_8086&DEV_461C PCI\VEN_8086&DEV_4617 PCI\VEN_8086&DEV_4D87 PCI\VEN_8086&DEV_4E24 PCI\VEN_8086&DEV_3197 PCI\VEN_8086&DEV_3180 PCI\VEN_8086&DEV_31F0'
 'INF Ultra' = 'PCI\VEN_8086&DEV_7E02 PCI\VEN_8086&DEV_7D01 PCI\VEN_8086&DEV_7F04 PCI\VEN_8086&DEV_7D1A PCI\VEN_8086&DEV_7702 PCI\VEN_8086&DEV_AE0D PCI\VEN_8086&DEV_A807 PCI\VEN_8086&DEV_6400 PCI\VEN_8086&DEV_E302 PCI\VEN_8086&DEV_B000'
 'Intel SPI-SRAM-UART' = 'PCI\VEN_8086&DEV_A0A4 PCI\VEN_8086&DEV_A0EF PCI\VEN_8086&DEV_A0A8 PCI\VEN_8086&DEV_51A4 PCI\VEN_8086&DEV_51EF PCI\VEN_8086&DEV_9DF9 PCI\VEN_8086&DEV_A0FC PCI\VEN_8086&DEV_51FC'
 'Intel MEI autres' = 'PCI\VEN_8086&DEV_9D3A PCI\VEN_8086&DEV_9DE0 PCI\VEN_8086&DEV_A360 PCI\VEN_8086&DEV_02E0 PCI\VEN_8086&DEV_51E0 PCI\VEN_8086&DEV_7AE8 PCI\VEN_8086&DEV_54E0 PCI\VEN_8086&DEV_7E70 PCI\VEN_8086&DEV_A870'
 'Intel chien de garde' = 'ACPI\INT3F0D ACPI\INTC1099'
 'Intel GPIO' = 'ACPI\INT344B ACPI\INT34BB ACPI\INT3450 ACPI\INT3451 ACPI\INT3455 ACPI\INT34C5 ACPI\INT34C6 ACPI\INT34C8 ACPI\INTC1055 ACPI\INTC1056 ACPI\INTC1057 ACPI\INTC1085 ACPI\INTC1083 ACPI\INTC1082 ACPI\INTC105E ACPI\INTC10B5'
 'Intel HID-IPF' = 'ACPI\INT33D5 ACPI\INTC1051 ACPI\INTC1054 ACPI\INTC1070 ACPI\INTC1078 ACPI\INTC1041 ACPI\INTC1042 ACPI\INT33A1'
 'AMD PSP' = 'PCI\VEN_1022&DEV_1456 PCI\VEN_1022&DEV_1486 PCI\VEN_1022&DEV_15DF PCI\VEN_1022&DEV_15C7 PCI\VEN_1022&DEV_1649 PCI\VEN_1022&DEV_14CA PCI\VEN_1022&DEV_17E0'
 'AMD PCI' = 'PCI\VEN_1022&DEV_790B PCI\VEN_1022&DEV_790E PCI\VEN_1022&DEV_1630 PCI\VEN_1022&DEV_14B5 PCI\VEN_1022&DEV_14E8 PCI\VEN_1022&DEV_1480 PCI\VEN_1022&DEV_1483 PCI\VEN_1022&DEV_14D8 PCI\VEN_1022&DEV_43EE PCI\VEN_1022&DEV_43EB PCI\VEN_1022&DEV_162E'
 'AMD GPIO' = 'ACPI\AMDI0030 ACPI\AMDI0031 ACPI\AMDI0033 ACPI\AMDIF030 ACPI\AMDIF031'
 'AMD I2C-UART-SPI' = 'ACPI\AMDI0010 ACPI\AMDI0011 ACPI\AMDI0019 ACPI\AMDI0020 ACPI\AMDI0022 ACPI\AMDI0060 ACPI\AMDI0061 ACPI\AMDI0062 ACPI\AMDI0063'
 'AMD energie' = 'ACPI\AMDI0004 ACPI\AMDI0005 ACPI\AMDI0006 ACPI\AMDI0007 ACPI\AMDI0008 ACPI\AMDI0009 ACPI\AMDI000A ACPI\AMDI000B ACPI\AMDI0080 ACPI\AMDI0081 ACPI\AMDI0100 ACPI\AMDI0101 ACPI\AMDI0102 ACPI\AMDI0103 ACPI\AMDI0105 ACPI\AMDI0107 ACPI\AMDI0051 ACPI\AMDI0052'
}
$d = 'D:\cat'; New-Item -ItemType Directory -Force $d | Out-Null; $n = 0; $liste = @()
foreach ($k in $puces.Keys) { foreach ($h in $puces[$k].Split(' ')) { $n++; $liste += [pscustomobject]@{ Groupe = $k; Id = $h; F = "$d\$n.html" } } }
$t = Get-Date
for ($i = 0; $i -lt $liste.Count; $i += 10) {
    $p = foreach ($x in $liste[$i..([Math]::Min($i + 9, $liste.Count - 1))]) { Start-Process curl.exe -PassThru -NoNewWindow -ArgumentList "-sfL --retry 2 --max-time 60 -A Mozilla/5.0 -o `"$($x.F)`" `"$base/Search.aspx?q=$([uri]::EscapeDataString($x.Id))`"" }
    $p | ForEach-Object { $_.WaitForExit(90000) | Out-Null }
}
"$($liste.Count) recherches en $([int]((Get-Date) - $t).TotalSeconds) s"
$paquets = [ordered]@{}; $g0 = ''
foreach ($x in $liste) {
    if ($x.Groupe -ne $g0) { $g0 = $x.Groupe; "=== $g0" }
    if (-not (Test-Path $x.F)) { "$($x.Id) : pas de reponse"; continue }
    $page = [IO.File]::ReadAllText($x.F); $c = @(Get-Candidats $page '.')
    if (-not $c) { "$($x.Id) : rien ($([regex]::Matches($page, '_C1_R\d+').Count) lignes)"; continue }
    $par = $c | Group-Object { ($_.Titre -replace '[\d.]+$', '').Trim() }
    "$($x.Id) : $($c.Count) | " + (($par | ForEach-Object { $z = $_.Group[0]; "$($z.Titre) du $($z.Date.ToString('yyyy-MM-dd')) $([Math]::Round($z.Octets / 1MB, 2)) Mo ($($z.Guid.Substring(0, 8)))" }) -join ' | ')
    foreach ($q in $par) { $z = $q.Group[0]; if (-not $paquets.Contains($z.Guid)) { $paquets[$z.Guid] = [pscustomobject]@{ T = $z.Titre; O = $z.Octets; Ids = @() } }; $paquets[$z.Guid].Ids += $x.Id }
}
"=== Contenu des paquets"
foreach ($g in $paquets.Keys) {
    $p = $paquets[$g]; if ($p.O -gt 30MB) { "$($g.Substring(0, 8)) $($p.T) : $([int]($p.O / 1MB)) Mo, pas ouvert"; continue }
    try {
        $r = (Invoke-WebRequest "$base/DownloadDialog.aspx" -Method Post -Body @{ updateIDs = "[{`"size`":0,`"languages`":`"`",`"uidInfo`":`"$g`",`"updateID`":`"$g`"}]" } -UseBasicParsing).Content
        $u = [regex]::Match($r, "https?://[^'`"]+\.(cab|exe)").Value; $x = "$d\$g"; New-Item -ItemType Directory -Force $x | Out-Null
        curl.exe -sfL -o "$x.cab" $u; expand.exe -F:* "$x.cab" $x | Out-Null
        $inf = Get-ChildItem $x -Recurse -Filter *.inf
        $txt = ($inf | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n"
        $ids = @([regex]::Matches($txt, '(?i)(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}(&SUBSYS_[0-9A-F]{8})?(&REV_[0-9A-F]{2})?|ACPI\\[A-Z0-9_&]+|SWC\\[^\s,;]+|ROOT\\[^\s,;]+|\*[A-Z]{3,4}[0-9A-F]{4})') | ForEach-Object { $_.Value.ToUpper() } | Select-Object -Unique)
        "$($g.Substring(0, 8)) $($p.T) | inf $($inf.Name -join ',') | classe $([regex]::Match($txt, '(?im)^\s*Class\s*=\s*(\S+)').Groups[1].Value) | $([regex]::Match($txt, '(?im)^\s*DriverVer\s*=\s*(.+)$').Groups[1].Value.Trim()) | Windows ok $(Test-InfWindows $x) | $([Math]::Round((Get-Item "$x.cab").Length / 1KB)) Ko | $($ids.Count) ids : $($ids -join ' ')"
    } catch { "$($g.Substring(0, 8)) $($p.T) : $_" }
}
