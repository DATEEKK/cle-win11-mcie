# Que contiennent les pilotes Intel vus sur la page Windows Update d'un vrai PC, et quelles recherches Windows Update accepte
$ProgressPreference = 'SilentlyContinue'; $ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
$base = 'https://www.catalog.update.microsoft.com'
foreach ($q in 'Intel System 11.7.0.1000', 'Intel 11.7.0.1000', 'INTEL System 10.1.30.4', 'Intel 10.1.30.4') {
    "=== $q"
    try { $h = (Invoke-WebRequest "$base/Search.aspx?q=$([uri]::EscapeDataString($q))" -UseBasicParsing).Content } catch { "$_"; continue }
    $ids = [regex]::Matches($h, "goToDetails\(""?'?([0-9a-f-]{36})") | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
    "$($ids.Count) resultat(s)"
    foreach ($i in $ids | Select-Object -First 8) {
        try {
            $d = (Invoke-WebRequest "$base/ScopedViewInline.aspx?updateid=$i" -UseBasicParsing).Content
            $t = [Net.WebUtility]::HtmlDecode(($d -replace '(?s)<script.*?</script>', '' -replace '(?s)<style.*?</style>', '' -replace '<[^>]+>', ' ')) -replace '\s+', ' '
            $titre = [regex]::Match($d, 'titleText"[^>]*>([^<]+)').Groups[1].Value
            $hw = [regex]::Matches($t, '(?i)(pci|acpi|swc|hdaudio|usb|root)\\[^\s,]+') | ForEach-Object { $_.Value } | Select-Object -Unique
            "-- $titre | $i"
            "   $([regex]::Match($t, 'Supported products: ?(.{0,160})').Groups[1].Value)"
            "   $([regex]::Match($t, 'Driver Manufacturer.{0,260}').Value)"
            "   $($hw.Count) identifiants : $(($hw | Select-Object -First 40) -join ' ')"
        } catch { "$_" }
    }
}
$s = New-Object -ComObject Microsoft.Update.Session; $m = New-Object -ComObject Microsoft.Update.ServiceManager
$m.Services | ForEach-Object { "service $($_.ServiceID) $($_.Name) defaut=$($_.IsDefaultAUService)" }
foreach ($e in @(@('defaut', 0, ''), @('WU', 2, ''), @('DCat', 3, '8b24b027-1dee-babb-9a95-3517dfb9c552'))) {
    foreach ($c in "IsInstalled=0 and IsHidden=0", "IsInstalled=0 and DeploymentAction='OptionalInstallation'", "IsInstalled=0 and DeploymentAction=*") {
        $h = $s.CreateUpdateSearcher(); $h.ServerSelection = $e[1]; if ($e[2]) { $h.ServiceID = $e[2] }; $t = Get-Date
        try { $r = $h.Search($c); "== $($e[0]) | $c | code $($r.ResultCode) | $($r.Updates.Count) | $([int]((Get-Date) - $t).TotalSeconds) s"; $r.Updates | ForEach-Object { "     $($_.Title) | type $($_.Type) browse $($_.BrowseOnly) action $($_.DeploymentAction)" } } catch { "== $($e[0]) | $c | ERREUR $($_.Exception.Message)" }
    }
}
