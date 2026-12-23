# Compare plusieurs facons d'ecrire sur une cle FAT32 : duree, nombre d'ecritures et octets reellement envoyes au disque.
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = $env:GITHUB_WORKSPACE; $etat = 'D:\etat'; New-Item -ItemType Directory -Force $etat, 'D:\src\petits' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
$rap = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\Rapporteur.ps1`" -Depot $($env:GITHUB_REPOSITORY)" -PassThru -WindowStyle Hidden
try {
    Dire "Machine : $((Get-CimInstance Win32_Processor).Name)"
    $h = New-Object Random 7; $o = New-Object byte[] (64MB); $h.NextBytes($o)
    foreach ($n in 1..2) { $s = [IO.File]::Create("D:\src\gros$n.swm"); for ($i = 0; $i -lt 48; $i++) { $s.Write($o, 0, $o.Length) }; $s.Close() }
    foreach ($n in 1..60) { [IO.File]::WriteAllBytes("D:\src\moyen$n.cab", $o[0..(5MB + $n)]) }
    foreach ($n in 1..900) { [IO.File]::WriteAllBytes("D:\src\petits\p$n.dll", $o[$n..($n + 40000)]) }
    Dire "Fichiers : $([math]::Round((Get-ChildItem D:\src -Recurse -File | Measure-Object Length -Sum).Sum / 1GB, 2)) Go"
    function Set-Detail { }
    function Format-Duree($s) { "$([math]::Round($s, 1)) s" }
    function Prendre([string]$Texte, [string[]]$Noms, [string]$Suffixe) {
        $arbre = [Management.Automation.Language.Parser]::ParseInput($Texte, [ref]$null, [ref]$null)
        foreach ($n in $Noms) { $arbre.FindAll({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true) | ForEach-Object { $_.Extent.Text -replace "\b($($Noms -join '|'))\b", "`$1$Suffixe" } }
    }
    $avant = (cmd /c 'git fetch -q --depth 1 origin main 2>&1 && git show FETCH_HEAD:tools/Creer-Cle.ps1') -join "`r`n"
    . ([scriptblock]::Create((Prendre $avant 'Copy-Dossier' 'A') -join "`r`n"))
    $neuf = [IO.File]::ReadAllText("$repo\tools\Creer-Cle.ps1"); $f = 'Copy-Dossier', 'Copy-Fichiers'
    . ([scriptblock]::Create((Prendre $neuf $f 'B') -join "`r`n"))
    . ([scriptblock]::Create((Prendre ($neuf -replace '(?m)^.*\$out\.SetLength.*$', '') $f 'C') -join "`r`n"))
    . ([scriptblock]::Create((Prendre ($neuf -replace ' -and \$f\.Length -ge 1MB', '') $f 'D') -join "`r`n"))
    function Compteur([int]$N) { $c = Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk | Where-Object Name -match "^$N( |$)"; @([double]$c.DiskWritesPersec, [double]$c.DiskWriteBytesPersec) }
    $titre = 'essai'
    $vhd = 'D:\cle.vhdx'; New-VHD -Path $vhd -SizeBytes 30GB -Fixed | Out-Null; $d = Mount-VHD $vhd -Passthru | Get-Disk
    Initialize-Disk -Number $d.Number -PartitionStyle MBR; $p = New-Partition -DiskNumber $d.Number -UseMaximumSize -AssignDriveLetter
    foreach ($tour in 0..3) {
        foreach ($v in @{ N = 'actuel'; F = 'Copy-DossierA' }, @{ N = 'avance + place reservee + petits par la memoire'; F = 'Copy-DossierB' }, @{ N = 'sans place reservee'; F = 'Copy-DossierC' }, @{ N = 'petits fichiers directs'; F = 'Copy-DossierD' }) {
            Format-Volume -Partition $p -FileSystem FAT32 -AllocationUnitSize 32768 -Confirm:$false | Out-Null; Start-Sleep 3
            $a = Compteur $d.Number; $c = [Diagnostics.Stopwatch]::StartNew()
            & $v.F 'D:\src' "$($p.DriveLetter):\" 'copie' 0 1 -Direct | Out-Null
            $t = $c.Elapsed.TotalSeconds; Write-VolumeCache -DriveLetter $p.DriveLetter; $t2 = $c.Elapsed.TotalSeconds; $b = Compteur $d.Number
            Dire ("   MESURE tour {0}, {1} : {2:N1} s (vidage {3:N1} s), {4:N0} ecritures, {5:N2} Go" -f $tour, $v.N, $t2, ($t2 - $t), ($b[0] - $a[0]), (($b[1] - $a[1]) / 1GB))
        }
    }
} catch { Dire "ECHEC : $_ (ligne $($_.InvocationInfo.ScriptLineNumber))" }
Dire 'Fin de l''essai'; Start-Sleep 40; Stop-Process -Id $rap.Id -Force -ErrorAction SilentlyContinue
