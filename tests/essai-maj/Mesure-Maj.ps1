# Verifie le fichier officiel de l'agent GLPI, tel que la cle le telechargerait, puis l'installe et le retire comme la cle (serveur invente)
$ProgressPreference = 'SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
foreach ($v in '1.20', '1.22') {
    $f = "D:\GLPI-Agent-$v-x64.msi"
    try { Invoke-WebRequest "https://github.com/glpi-project/glpi-agent/releases/download/$v/GLPI-Agent-$v-x64.msi" -OutFile $f -UseBasicParsing } catch { "RESULTAT $v : $_"; continue }
    $s = Get-AuthenticodeSignature $f
    "RESULTAT $v : $((Get-FileHash $f -Algorithm SHA256).Hash) ; $([int]((Get-Item $f).Length / 1MB)) Mo ; signature $($s.Status) ; $($s.SignerCertificate.Subject) ; $((Get-Item $f).LastWriteTime)"
}
$f = 'D:\GLPI-Agent-1.22-x64.msi'
if (Test-Path $f) {
    $c = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process msiexec.exe -Wait -PassThru -ArgumentList "/i `"$f`" /quiet /norestart /l*v D:\glpi.log SERVER=`"http://127.0.0.1:8099/`" TAG=`"ESSAI1`" ADDLOCAL=`"feat_AGENT,feat_NETINV,feat_DEPLOY,feat_COLLECT,feat_WOL`" RUNNOW=1 EXECMODE=1 AGENTMONITOR=1 ADD_FIREWALL_EXCEPTION=1 NO_SSL_CHECK=0"
    "RESULTAT installation : code $($p.ExitCode) en $([int]$c.Elapsed.TotalSeconds) s"
    $r = Get-ItemProperty 'HKLM:\SOFTWARE\GLPI-Agent'; "RESULTAT registre : tag $($r.tag), serveur $($r.server)"
    "RESULTAT service : $((Get-Service glpi-agent).Status)"
    $d = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' | Where-Object DisplayName -match '^GLPI Agent'; "RESULTAT nom : $($d.DisplayName) $($d.DisplayVersion)"
    & 'C:\Program Files\GLPI-Agent\glpi-agent.bat' --version 2>&1 | ForEach-Object { "RESULTAT $_" }
    Get-ChildItem 'C:\Program Files\GLPI-Agent\perl\bin\libssl*', 'C:\Program Files\GLPI-Agent\perl\bin\libcrypto*' | ForEach-Object { "RESULTAT $($_.Name) $($_.VersionInfo.ProductVersion)" }
}
