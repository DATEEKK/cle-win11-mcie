# Rapport de fin envoye a GLPI, avec le vrai agent GLPI sur un vrai Windows (.github\workflows\verifications.yml). Un petit serveur tient la place
# de GLPI, sur cette machine seulement, et regarde si le rapport arrive avec l'inventaire. Puis la meme chose sans agent (client sans contrat) : le nom du PC, le code AnyDesk
# et le rapport, rien d'autre, et plus rien sur le PC ensuite. Installe l'agent : a lancer sur une machine d'essai.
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
$attente = $null; $recu = $null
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
        $script:recu = @{ Texte = $texte; Agent = $c.Request.Headers['GLPI-Agent-ID']; Type = $c.Request.ContentType }   # avant Close, qui les vide
        $r = [Text.Encoding]::UTF8.GetBytes('{"status":"ok","expiration":24,"tasks":{"inventory":{"server":"glpi","version":"11.0.8"}}}')
        $c.Response.ContentType = 'application/json'; $c.Response.OutputStream.Write($r, 0, $r.Length); $c.Response.Close()
        Write-Host "   recu : $($script:recu.Type), $($texte.Length) caracteres"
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

    # --- Client sans contrat. GLPI ne repond pas a la fin de l'installation, et AnyDesk n'a pas encore son code : la tache envoie tout plus tard
    Get-Service glpi-agent | Stop-Service
    $tache = 'MCIE-Envoi-GLPI'; $dossier = Split-Path $McieEnvoi; $rapport = [ordered]@{ v = 1; nom = 'PC-SANS-CONTRAT'; controles = @(); durees = @(); actions = @() }
    $serveur.Stop(); $attente = $null
    Save-McieEnvoiGlpi 'http://127.0.0.1:8099/' 'ESSAI2'
    $lecteurs = @((Get-Acl $McieEnvoi).Access | ForEach-Object { $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value } | Where-Object { $_ -notin 'S-1-5-18', 'S-1-5-32-544' })
    if ($lecteurs) { throw "adresse de GLPI lisible par $($lecteurs -join ', ')" }
    Send-McieEnvoiGlpi $rapport ''
    if (-not (Get-ScheduledTask -TaskName $tache -ErrorAction SilentlyContinue)) { throw 'pas de nouvel essai prevu alors que GLPI n''a pas repondu' }
    $serveur = New-Object Net.HttpListener; $serveur.Prefixes.Add('http://127.0.0.1:8099/'); $serveur.Start()
    New-Item -ItemType Directory -Force "$env:ProgramData\AnyDesk" | Out-Null; Set-Content "$env:ProgramData\AnyDesk\system.conf" 'ad.anynet.id=123456789' -Encoding ASCII
    Start-ScheduledTask -TaskName $tache
    $r = Read-Rapport 180
    if ($r.nom -ne 'PC-SANS-CONTRAT') { throw 'le rapport d''un client sans contrat n''est pas arrive' }
    Write-Host "   envoye : $($recu.Texte -replace '("val":")[^"]{40,}', '$1...')"
    $e = $recu.Texte | ConvertFrom-Json; $c = $e.content
    $noms = { param($o) (@($o.PSObject.Properties.Name) | Sort-Object) -join ',' }
    $voulu = "MCIE-cle|$env:COMPUTERNAME|ESSAI2|123456789|anydesk|MCIE_RAPPORT|action,content,deviceid,itemtype,tag|bios,envs,hardware,remote_mgmt,versionclient|name,uuid|$($recu.Agent)|MCIE-$($recu.Agent)|ssn"
    $lu = "$($c.versionclient)|$($c.hardware.name)|$($e.tag)|$($c.remote_mgmt.id)|$($c.remote_mgmt.type)|$($c.envs.key)|$(& $noms $e)|$(& $noms $c)|$(& $noms $c.hardware)|$($c.hardware.uuid)|$($c.bios.ssn)|$(& $noms $c.bios)"
    if ($lu -ne $voulu -or $recu.Agent -notmatch '^[0-9a-f-]{36}$' -or $recu.Type -notmatch '^application/json' -or $e.deviceid -notmatch '-\d{4}(-\d\d){5}$') { throw "envoi different de ce qui est prevu : $lu, $($recu.Type), $($e.deviceid)" }
    $limite = (Get-Date).AddSeconds(30)
    while ((Get-Date) -lt $limite -and ((Test-Path $McieEnvoi) -or (Get-ScheduledTask -TaskName $tache -ErrorAction SilentlyContinue))) { Start-Sleep 1 }
    $restes = @(Get-ChildItem $dossier -ErrorAction SilentlyContinue | Where-Object Name -ne 'rapport-glpi.json' | ForEach-Object Name) + @(Get-ScheduledTask -TaskName $tache -ErrorAction SilentlyContinue | ForEach-Object TaskName)
    if ($restes) { throw "reste sur le PC apres l'envoi : $($restes -join ', ')" }
    Write-Host 'OK   Client sans contrat : nom du PC, code AnyDesk et rapport recus, puis plus rien sur le PC' -ForegroundColor Green
} catch {
    Get-Content "$env:ProgramFiles\GLPI-Agent\logs\glpi-agent.log" -Tail 60 -ErrorAction SilentlyContinue
    if ($env:GITHUB_ACTIONS) { Write-Host "::error title=Rapport pour GLPI::$_" }
    throw
} finally { $serveur.Stop() }
