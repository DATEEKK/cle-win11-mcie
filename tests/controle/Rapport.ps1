# Rapport de fin envoye a GLPI, avec le vrai agent GLPI sur un vrai Windows (.github\workflows\verifications.yml). Un petit serveur tient la place
# de GLPI, sur cette machine seulement, et regarde si le rapport arrive avec l'inventaire. Installe l'agent : a lancer sur une machine d'essai.
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. "$repo\MCIE\Scripts\Common.ps1"
$ErrorActionPreference = 'Stop'

# La version de l'agent posee par la cle
$source = [IO.File]::ReadAllText("$repo\tools\Creer-Cle.ps1")
$version, $empreinte = foreach ($v in 'glpiVersion', 'glpiEmpreinte') { [regex]::Match($source, "(?m)^\`$$v = '([^']+)'").Groups[1].Value }
$msi = Join-Path ([IO.Path]::GetTempPath()) 'glpi-agent.msi'
Invoke-WebRequest "https://github.com/glpi-project/glpi-agent/releases/download/$version/GLPI-Agent-$version-x64.msi" -OutFile $msi -UseBasicParsing
if ((Get-FileHash $msi -Algorithm SHA256).Hash -ne $empreinte) { throw 'agent GLPI different de la version officielle attendue' }

$serveur = New-Object Net.HttpListener; $serveur.Prefixes.Add('http://127.0.0.1:8099/'); $serveur.Start()
$attente = $null
# Repond comme GLPI a tout ce que dit l'agent ; rend le rapport trouve dans un inventaire, ou $null passe le delai
function Read-Rapport([int]$Secondes) {
    $fin = (Get-Date).AddSeconds($Secondes)
    while ((Get-Date) -lt $fin) {
        if (-not $script:attente) { $script:attente = $serveur.GetContextAsync() }
        if (-not $script:attente.Wait(1000)) { continue }
        $c = $script:attente.Result; $script:attente = $null
        $m = New-Object IO.MemoryStream; $c.Request.InputStream.CopyTo($m); $m.Position = 0
        if ($c.Request.ContentType -match 'zlib') { [void]$m.ReadByte(); [void]$m.ReadByte(); $flux = New-Object IO.Compression.DeflateStream $m, ([IO.Compression.CompressionMode]::Decompress) }
        elseif ($c.Request.ContentType -match 'gzip') { $flux = New-Object IO.Compression.GZipStream $m, ([IO.Compression.CompressionMode]::Decompress) } else { $flux = $m }
        $texte = (New-Object IO.StreamReader $flux, ([Text.Encoding]::UTF8)).ReadToEnd()
        $r = [Text.Encoding]::UTF8.GetBytes('{"status":"ok","expiration":24,"tasks":{"inventory":{"server":"glpi","version":"11.0.8"}}}')
        $c.Response.ContentType = 'application/json'; $c.Response.OutputStream.Write($r, 0, $r.Length); $c.Response.Close()
        Write-Host "   recu : $($c.Request.ContentType), $($texte.Length) caracteres"
        if ($texte -match '"MCIE_RAPPORT",\s*"val"\s*:\s*"([^"]+)"' -or $texte -match '"val"\s*:\s*"([^"]+)",\s*"key"\s*:\s*"MCIE_RAPPORT"') {
            $gz = New-Object IO.Compression.GZipStream (New-Object IO.MemoryStream (, [Convert]::FromBase64String($Matches[1]))), ([IO.Compression.CompressionMode]::Decompress)
            return (New-Object IO.StreamReader $gz, ([Text.Encoding]::UTF8)).ReadToEnd() | ConvertFrom-Json
        }
    }
}
try {
    # Memes parametres que la cle (PostInstall.ps1), sans inventaire tout de suite
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /quiet /norestart SERVER=`"http://127.0.0.1:8099/`" TAG=`"ESSAI1`" ADDLOCAL=`"feat_AGENT,feat_NETINV,feat_DEPLOY,feat_COLLECT,feat_WOL`" EXECMODE=1 ADD_FIREWALL_EXCEPTION=1 NO_SSL_CHECK=0" -Wait -PassThru
    if ($p.ExitCode -notin 0, 3010) { throw "agent GLPI non installe, code $($p.ExitCode)" }
    if (Read-Rapport 5) { throw 'un rapport est arrive avant la fin de l''installation' }
    Send-McieRapportGlpi ([ordered]@{ v = 1; nom = 'PC-ESSAI'; controles = @(, @('Systeme', 'Edition', 'OK', '', 'Évalué à 100 %')); durees = @(); actions = @() })
    $r = Read-Rapport 240
    if (-not $r) { throw 'le rapport n''est pas arrive avec l''inventaire' }
    if ($r.nom -ne 'PC-ESSAI' -or @($r.controles).Count -ne 1 -or $r.controles[0][4] -ne 'Évalué à 100 %') { throw "rapport abime : $($r | ConvertTo-Json -Depth 5 -Compress)" }
    Write-Host 'OK   Rapport de fin recu avec l''inventaire de l''agent GLPI' -ForegroundColor Green
    # Le reglage reste, pour un PC sans Internet a la fin de l'installation : le service le lit apres un redemarrage
    Restart-Service glpi-agent; Start-Sleep 5
    [void](Invoke-WebRequest 'http://127.0.0.1:62354/now' -UseBasicParsing)
    $r = Read-Rapport 240
    if (-not $r) { throw 'le service de l''agent n''envoie pas le rapport' }
    Write-Host 'OK   Rapport envoye aussi par le service de l''agent' -ForegroundColor Green
} catch {
    Get-Content "$env:ProgramFiles\GLPI-Agent\logs\glpi-agent.log" -Tail 60 -ErrorAction SilentlyContinue
    if ($env:GITHUB_ACTIONS) { Write-Host "::error title=Rapport pour GLPI::$_" }
    throw
} finally { $serveur.Stop() }
