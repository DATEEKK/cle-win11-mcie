# Essai complet sur une machine prete par GitHub : vraie creation de la cle sur un disque virtuel, puis vraie installation dans une machine virtuelle Hyper-V.
# Aucun secret : mots de passe et entreprises inventes. Rien de Windows ni d'Office n'est garde ni publie.
param([ValidateSet('Pro', 'Famille')][string]$Edition = 'Pro', [int]$Minutes = 330, [switch]$Mesures, [ValidateSet('avant', 'apres', 'final')][string]$Version = 'apres')
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = $env:GITHUB_WORKSPACE; $etat = 'D:\etat'; $vm = 'MCIE-ESSAI'; $fin = (Get-Date).AddMinutes($Minutes)
New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
$rap = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\Rapporteur.ps1`" -Depot $($env:GITHUB_REPOSITORY)" -PassThru -WindowStyle Hidden
. "$PSScriptRoot\Machine.ps1"
. "$PSScriptRoot\Mesures.ps1"
try {
    Dire "Machine : $((Get-CimInstance Win32_Processor).Name), $((Get-CimInstance Win32_OperatingSystem).Caption)"
    # "avant" : le code publie (main), pour comparer dans les memes conditions
    if ($Version -eq 'avant') { Set-Location $repo; Dire "Code publie : $(cmd /c 'git fetch -q --depth 1 origin main 2>&1 && git checkout -q FETCH_HEAD -- MCIE tools autounattend.xml 2>&1 && git log -1 --oneline FETCH_HEAD 2>&1')" }
    # Fausse configuration privee : compte de secours, entreprise et serveur GLPI inventes
    Set-Content "$repo\config-prive.ini" "COMPTE_ADMIN2=MCIE07`r`nMDP_ADMIN2=Essai-Mcie-2026!`r`nGLPI_SERVEUR=https://127.0.0.1/`r`nWIFI_SSID=Atelier`r`nWIFI_MDP=motdepasse" -Encoding ASCII
    New-Item -ItemType Directory -Force "$repo\prive" | Out-Null
    Set-Content "$repo\prive\glpi-agent-tag.txt" "ESSAI1;Entreprise Essai Un`r`nESSAI2;Entreprise Essai Deux" -Encoding ASCII
    # Le disque virtuel joue la cle USB de 64 Go : seul le type de connexion attendu change
    $script = "$repo\tools\Creer-Cle.ps1"; $t = [IO.File]::ReadAllText($script)
    $t2 = $t.Replace("BusType -eq 'USB'", "BusType -eq 'File Backed Virtual'"); if ($t2 -eq $t) { throw 'type de disque introuvable dans Creer-Cle.ps1' }
    [IO.File]::WriteAllText($script, $t2, (New-Object Text.UTF8Encoding $true))
    $cle = 'D:\vm\cle.vhdx'; New-VHD -Path $cle -SizeBytes 58GB -Dynamic | Out-Null
    $disque = Mount-VHD $cle -Passthru | Get-Disk
    Initialize-Disk -Number $disque.Number -PartitionStyle MBR; $p = New-Partition -DiskNumber $disque.Number -UseMaximumSize -AssignDriveLetter
    Format-Volume -Partition $p -FileSystem exFAT -Confirm:$false | Out-Null
    New-Item -ItemType Directory "$($p.DriveLetter):\Rapports" | Out-Null; Set-Content "$($p.DriveLetter):\Rapports\ancien-rapport.html" 'garde'
    # Tour 1 : premiere creation. 2 : la meme cle refaite, rien n'a change. 3 : cle abimee, fichier efface, fichiers en trop. 4 : cle rendue meconnaissable, donc formatee
    $lettre = { (Get-Partition -DiskNumber $disque.Number | Where-Object DriveLetter | Select-Object -First 1).DriveLetter }
    $empreintes = @{}
    foreach ($tour in $(if ($Mesures -or $Version -eq 'final') { 1 } elseif ($Version -eq 'avant') { 1, 2 } else { 1, 2, 3, 4 })) {
        if ($tour -eq 3) {
            $l = & $lettre
            foreach ($f in 'MCIE\Scripts\Verify.ps1', 'sources\install2.swm', 'MCIE\Office\setup.exe') {
                $x = Get-Item "${l}:\$f"; $date = $x.LastWriteTime; $x.IsReadOnly = $false
                $s = [IO.File]::Open($x.FullName, 'Open', 'ReadWrite'); $s.Position = [long]($s.Length / 2); $b = $s.ReadByte(); $s.Position--; $s.WriteByte($b -bxor 1); $s.Close(); $x.LastWriteTime = $date
            }
            Remove-Item "${l}:\MCIE\Scripts\Icones.ps1" -Force
            New-Item -ItemType Directory "${l}:\Photos\2020" | Out-Null; Set-Content "${l}:\Photos\2020\vacances.jpg" 'intrus'; Set-Content "${l}:\autorun.inf" 'intrus'
            Dire '   cle abimee expres : 3 fichiers modifies d''un seul bit (meme taille, meme date), 1 efface, 2 en trop'
        }
        if ($tour -eq 4) { Set-Volume -DriveLetter (& $lettre) -NewFileSystemLabel 'AUTRE' }
        Remove-Item 'D:\suivi\*' -Force -ErrorAction SilentlyContinue
        Dire "Creation de la cle $Edition, tour $tour"
        $c = [Diagnostics.Stopwatch]::StartNew()
        $pr = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -Edition $Edition -Suivi D:\suivi -DiskNumber $($disque.Number) -TailleDisque $($disque.Size)" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$etat\creation-$tour.txt" -RedirectStandardError "$etat\creation-$tour-err.txt"
        $null = $pr.Handle; $ecrit = ''
        while (-not $pr.HasExited) {
            Start-Sleep 5
            $s = @{}; try { Get-Content D:\suivi\suivi.txt -Encoding UTF8 -ErrorAction Stop | ForEach-Object { $k, $v = $_.Split('=', 2); $s[$k] = $v } } catch { }
            if ($s.ETAPE -and $s.ETAPE -ne $ecrit) { $ecrit = $s.ETAPE; Dire "   $($s.PCT) % $ecrit" }
        }
        Dire "Tour $tour : code $($pr.ExitCode), $([int]$c.Elapsed.TotalMinutes) min $($c.Elapsed.Seconds) s, etat $($s.ETAT) $($s.MESSAGE)"
        if ($pr.ExitCode) { throw 'creation de la cle en echec' }
        if ($Version -eq 'apres' -and -not $Mesures) {
            $l = & $lettre
            $empreintes[$tour] = @(Get-ChildItem "${l}:\" -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '^.:\\(System Volume Information|Rapports)\\|\\MCIE\\version\.txt$' } | Sort-Object FullName | ForEach-Object { "$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash) $($_.FullName.Substring(2))" })
            $ecarts = if ($tour -gt 1) { @(Compare-Object $empreintes[1] $empreintes[$tour]) }
            Dire "   contenu : $($empreintes[$tour].Count) fichiers$(if ($tour -gt 1) { ", $($ecarts.Count) ecart(s) avec le tour 1 $(($ecarts | Select-Object -First 6 | ForEach-Object { "$($_.SideIndicator)$($_.InputObject.Substring(65))" }) -join ' ')" }), rapport garde : $(Test-Path "${l}:\Rapports\ancien-rapport.html")"
        }
    }
    $l = (Get-Partition -DiskNumber $disque.Number | Where-Object DriveLetter | Select-Object -First 1).DriveLetter
    Get-ChildItem "${l}:\" -Recurse -File -Force | ForEach-Object { '{0,14:N0}  {1}' -f $_.Length, $_.FullName } | Set-Content "$etat\contenu-cle.txt" -Encoding UTF8
    if (Test-Path "${l}:\Pilotes\index.txt") { Copy-Item "${l}:\Pilotes\index.txt" "$etat\index-pilotes.txt" }
    Get-Volume -DriveLetter $l | Format-List FileSystem, Size, SizeRemaining, FileSystemLabel | Out-String | Set-Content "$etat\volume-cle.txt"
    if ($Mesures) { Mesurer $l; Dire 'Mesures terminees'; Start-Sleep 40; Stop-Process -Id $rap.Id -Force; exit 0 }
    Dismount-VHD $cle
    Dire 'Creation de la machine virtuelle'
    New-Reseau
    New-Machine $cle -Bios:($Edition -eq 'Famille')
    Dire 'Machine virtuelle demarree, en attente de commandes'
} catch { Dire "ECHEC : $_ (ligne $($_.InvocationInfo.ScriptLineNumber) : $($_.InvocationInfo.Line.Trim()))" }
Invoke-Commandes $fin
Dire 'Fin de l''essai'; Start-Sleep 40
Stop-Process -Id $rap.Id -Force -ErrorAction SilentlyContinue
