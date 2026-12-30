# Materiel reste sans pilote apres Windows Update (point d'exclamation dans le Gestionnaire de peripheriques) : le pilote est cherche dans le
# catalogue Microsoft Update avec l'identifiant exact de la puce, quelle que soit la marque du PC (AMD, Intel, Realtek...), puis installe.
# Beaucoup de ces pilotes existent chez Microsoft sans etre proposes a tous les PC. Seuls des paquets signes par Microsoft sont acceptes.
# Charge par PostInstall.ps1, une fois Internet disponible.
$catalogueMs = 'https://www.catalog.update.microsoft.com'

function Get-McieSansPilote { @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode=28' -OperationTimeoutSec 60 -ErrorAction SilentlyContinue) }
# Identifiants a chercher, du plus precis au plus general. Ceux d'une simple famille (CC_, Class_, marque seule) trouveraient n'importe quoi.
# ACPI\PNPxxxx (HID sur I2C, WMI...) : numeros communs a tous les PC, cites par des pilotes de fabricant (pave tactile, filtres) qui
# seraient alors installes sur un autre composant. Comme dans Creer-Cle.ps1, ils ne sont jamais cherches.
function Get-McieIdentifiants($Materiel) {
    $motif = '^(PCI\\VEN_\w{4}&DEV_\w{4}|USB\\VID_\w{4}&PID_\w{4}|HDAUDIO\\FUNC_\w\w&VEN_\w{4}&DEV_\w{4}|INTELAUDIO\\FUNC_\w\w&VEN_\w{4}&DEV_\w{4}|ACPI\\VEN_\w{3,4}&DEV_\w{4}|ACPI\\[A-Z]{3,4}[0-9A-F]{4}$)'
    @(@($Materiel.HardwareID) + @($Materiel.CompatibleID) | Where-Object { $_ } | ForEach-Object { "$_".ToUpper() } |
        Where-Object { $_ -match $motif -and $_ -notmatch '&CC_' -and $_ -notmatch '^ACPI\\(VEN_)?PNP' } | Select-Object -Unique)
}
function Read-McieCatalogue([string]$Adresse, [string]$Corps = '') {
    for ($i = 1; ; $i++) {
        try {
            $r = if ($Corps) { Invoke-WebRequest $Adresse -Method Post -Body @{ updateIDs = $Corps } -UseBasicParsing -TimeoutSec 60 } else { Invoke-WebRequest $Adresse -UseBasicParsing -TimeoutSec 60 }
            return "$($r.Content)"
        } catch { if ($i -ge 3) { throw "catalogue Microsoft : $($_.Exception.Message)" }; Start-Sleep 5 }
    }
}
# Pilotes trouves, du plus recent au plus ancien, une seule fois par version (le catalogue repete chacun pour chaque version de Windows).
# Une ligne de resultat = cellules id="<guid>_C<colonne>_R<ligne>" : 1 titre, 2 produits, 4 date, 5 version, 6 taille
function Get-McieCandidats([string]$Page) {
    $res = @{}
    foreach ($m in [regex]::Matches($Page, 'id="([0-9a-fA-F-]{36})_C(\d)_R\d+"[^>]*>(.*?)</td>', 'Singleline')) {
        $g = $m.Groups[1].Value
        if (-not $res[$g]) { $res[$g] = @{ Guid = $g } }
        $res[$g][[int]$m.Groups[2].Value] = ([regex]::Replace($m.Groups[3].Value, '<[^>]+>', ' ') -replace '\s+', ' ').Trim()
    }
    # Pilote fait seulement pour la version 26H1 (28000, quelques nouveaux PC) ou pour une version plus recente que celle du PC : refuse par Windows
    $build = [Environment]::OSVersion.Version.Build
    $nomPc = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue).DisplayVersion)"
    $autre = { param($t) $v = @([regex]::Matches($t, 'version\s+(\d\dH\d)', 'IgnoreCase') | ForEach-Object { $_.Groups[1].Value.ToUpper() }); $v -and $nomPc -match '^\d\dH\d$' -and -not @($v | Where-Object { $_ -le $nomPc -and ($_ -ne '26H1' -or $build -ge 28000) }) }
    $bons = @($res.Values | Where-Object { "$($_[1]) $($_[2])" -notmatch 'ARM64' -and $_[2] -match 'Windows 11' -and -not (& $autre $_[2]) })
    $bons += @($res.Values | Where-Object { "$($_[1]) $($_[2])" -notmatch 'ARM64|Server' -and $_[2] -match 'Windows 10' -and $_[2] -notmatch 'Windows 11' })
    $tous = @($bons | ForEach-Object {
        $d = [datetime]::MinValue; [void][datetime]::TryParseExact("$($_[4])", 'M/d/yyyy', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)
        [pscustomobject]@{ Guid = $_.Guid; Titre = $_[1]; Date = $d; W11 = $_[2] -match 'Windows 11'; Octets = $(if ("$($_[6])" -match '(\d{4,})\s*$') { [double]$Matches[1] } else { 0.0 }) }
    } | Sort-Object W11, Date -Descending)
    $vus = @{}
    foreach ($c in $tous) { $q = "$($c.Date.Ticks) $($c.Octets)"; if (-not $vus[$q]) { $vus[$q] = $true; $c } }
}
# Programme lance sans fenetre et arrete s'il depasse son temps. Renvoie son code de fin.
function Invoke-McieBorne([string]$Programme, [string]$Arguments, [int]$Secondes) {
    $p = Start-Process $Programme -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    $null = $p.Handle
    if (-not $p.WaitForExit(1000 * $Secondes)) { try { $p.Kill() } catch { }; throw "$(Split-Path $Programme -Leaf) : pas de reponse" }
    return $p.ExitCode
}
# Telecharge un paquet, verifie qu'il est signe par Microsoft et qu'il prend bien ce materiel, puis l'installe. Renvoie $true si un redemarrage est demande.
function Install-McieCandidat($Candidat, [string[]]$Ids, [string]$Dossier) {
    Remove-Item $Dossier -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path (Join-Path $Dossier 'p') | Out-Null
    $page = Read-McieCatalogue "$catalogueMs/DownloadDialog.aspx" ('[{"size":0,"languages":"","uidInfo":"' + $Candidat.Guid + '","updateID":"' + $Candidat.Guid + '"}]')
    $lien = [regex]::Match($page, "url\s*=\s*'(https?://[^']+\.cab)'").Groups[1].Value
    if (-not $lien) { throw 'pas de lien de telechargement' }
    $cab = Join-Path $Dossier 'pilote.cab'
    $code = Invoke-McieBorne "$env:SystemRoot\System32\curl.exe" "--fail --location --silent --retry 2 --connect-timeout 20 --max-time 280 --output `"$cab`" `"$lien`"" 300
    if ($code -ne 0) { throw "telechargement : code $code" }
    $sig = Get-AuthenticodeSignature -LiteralPath $cab
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Microsoft') { throw "signature Microsoft invalide ($($sig.Status))" }
    $code = Invoke-McieBorne "$env:SystemRoot\System32\expand.exe" "`"$cab`" -F:* `"$(Join-Path $Dossier 'p')`"" 120
    if ($code -ne 0) { throw "archive illisible (code $code)" }
    $inf = @(Get-ChildItem (Join-Path $Dossier 'p') -Recurse -Filter *.inf)
    $prend = $false
    foreach ($f in $inf) { $t = (Get-Content -LiteralPath $f.FullName -Raw).ToUpper(); foreach ($id in $Ids) { if ($t -match ([regex]::Escape($id) + '(?![\w&])')) { $prend = $true } } }
    if (-not $prend) { throw 'ce paquet ne prend pas cette puce' }
    $code = Invoke-McieBorne "$env:SystemRoot\System32\pnputil.exe" "/add-driver `"$(Join-Path $Dossier 'p')\*.inf`" /subdirs /install" 240
    if ($code -notin 0, 259, 3010, 1641) { throw "installation refusee (code $code)" }
    return ($code -in 3010, 1641)
}
# $Avance : bloc appele avec le nom du materiel en cours. Au plus 12 minutes en tout, et 4 paquets par materiel.
function Install-McieManquants([scriptblock]$Avance = {}, [int]$Minutes = 12) {
    $bilan = [pscustomobject]@{ Installes = @(); Restants = @(); Redemarrer = $false }
    $dossier = Join-Path $McieRoot 'PilotesManquants'
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    $faits = @{}
    try {
        while ($chrono.Elapsed.TotalMinutes -lt $Minutes) {
            $m = Get-McieSansPilote | Where-Object { -not $faits[$_.DeviceID] } | Select-Object -First 1
            if (-not $m) { break }
            $faits[$m.DeviceID] = $true
            $ids = @(Get-McieIdentifiants $m)
            & $Avance "$($m.Name)"
            Write-McieLog "Sans pilote : $($m.Name) ($($m.DeviceID))"
            $essais = 0; $vus = @{}; $pris = ''
            foreach ($id in $ids) {
                if ($pris -or $essais -ge 4 -or $chrono.Elapsed.TotalMinutes -ge $Minutes) { break }
                try { $candidats = @(Get-McieCandidats (Read-McieCatalogue "$catalogueMs/Search.aspx?q=$([Uri]::EscapeDataString($id))")) }
                catch { Write-McieLog "$_" ERREUR; continue }
                foreach ($c in $candidats | Where-Object { $_.Octets -lt 400MB } | Select-Object -First 2) {
                    $q = "$($c.Date.Ticks) $($c.Octets)"
                    if ($vus[$q] -or $essais -ge 4) { continue }
                    $vus[$q] = $true; $essais++
                    try {
                        if (Install-McieCandidat $c $ids $dossier) { $bilan.Redemarrer = $true }
                        Start-Sleep 3
                        if (-not (Get-McieSansPilote | Where-Object DeviceID -eq $m.DeviceID)) { $pris = $c.Titre; break }
                        Write-McieLog "$($c.Titre) : installe, mais $($m.Name) reste sans pilote"
                    } catch { Write-McieLog "$($c.Titre) : $_" }
                }
            }
            if ($pris) { $bilan.Installes += "$($m.Name) : $pris"; Write-McieLog "$($m.Name) : $pris" OK }
        }
    } finally { Remove-Item $dossier -Recurse -Force -ErrorAction SilentlyContinue }
    $bilan.Restants = @(Get-McieSansPilote | ForEach-Object { "$($_.Name) ($(@(Get-McieIdentifiants $_)[0]))" })
    return $bilan
}
