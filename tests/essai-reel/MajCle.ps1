# Essai : cle Pro creee, mise a jour apres des changements, puis refaite entierement. La reconnaissance de la cle est celle du logiciel.
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent; $etat = 'D:\etat'; New-Item -ItemType Directory -Force $etat, 'D:\vm', 'D:\suivi' | Out-Null
function Dire([string]$t) { $l = "$(Get-Date -Format 'HH:mm:ss') $t"; Write-Host $l; Add-Content "$etat\essai.txt" $l -Encoding UTF8 }
try {
    Set-Content "$repo\config-prive.ini" "COMPTE_ADMIN2=MCIE07`r`nMDP_ADMIN2=Essai-Mcie-2026!" -Encoding ASCII
    $script = "$repo\tools\Creer-Cle.ps1"; $t = [IO.File]::ReadAllText($script)
    [IO.File]::WriteAllText($script, $t.Replace("BusType -eq 'USB'", "BusType -eq 'File Backed Virtual'"), (New-Object Text.UTF8Encoding $true))
    New-VHD -Path D:\vm\cle.vhdx -SizeBytes 58GB -Dynamic | Out-Null
    $d = Mount-VHD D:\vm\cle.vhdx -Passthru | Get-Disk
    Initialize-Disk -Number $d.Number -PartitionStyle MBR; $p = New-Partition -DiskNumber $d.Number -UseMaximumSize -AssignDriveLetter; Format-Volume -Partition $p -FileSystem exFAT -Confirm:$false | Out-Null
    $asm = [Reflection.Assembly]::LoadFrom("$repo\appli\MCIE-CLE.exe"); $prive = [Reflection.BindingFlags]'Static, NonPublic, Public'
    function Lettre { (Get-Partition -DiskNumber $d.Number | Where-Object DriveLetter | Select-Object -First 1).DriveLetter }
    function Reconnue([string]$quand) {
        $x = [Activator]::CreateInstance($asm.GetType('Mcie.DisqueUsb'), $true); $x.Lettres = "$(Lettre):"
        try { [void]$asm.GetType('Mcie.Outils').GetMethod('Reconnaitre', $prive).Invoke($null, @($x)) } catch { Dire "   exception : $_" }
        Dire "Logiciel, $quand : contenu « $($x.Contenu) », date « $($x.Date) », nom « $($x.Etiquette) »"
    }
    function Creer([string]$titre, [string]$plus) {
        $c = [Diagnostics.Stopwatch]::StartNew(); $avant = @(Get-ChildItem "$repo\cache\journaux\*.txt" -ErrorAction SilentlyContinue).FullName
        $pr = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -Edition Pro -Suivi D:\suivi -DiskNumber $($d.Number) -TailleDisque $($d.Size) $plus" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$etat\sortie.txt" -RedirectStandardError "$etat\erreurs.txt"
        $null = $pr.Handle; $ecrit = ''
        while (-not $pr.HasExited) { Start-Sleep 3; $s = @{}; try { Get-Content D:\suivi\suivi.txt -Encoding UTF8 -ErrorAction Stop | ForEach-Object { $k, $v = $_.Split('=', 2); $s[$k] = $v } } catch { }; if ($s.ETAPE -and $s.ETAPE -ne $ecrit) { $ecrit = $s.ETAPE; Dire "   $($s.PCT) % $ecrit" } }
        Dire "$titre : code $($pr.ExitCode), $([int]$c.Elapsed.TotalSeconds) s $($s.MESSAGE)"
        Get-ChildItem "$repo\cache\journaux\*.txt" | Where-Object { $_.FullName -notin $avant } | ForEach-Object { Get-Content $_.FullName -Encoding UTF8 } | Where-Object { $_ -match 'relus? sur la cle|Go copies|formatee|a effacer|refaite|Cle Windows' } | ForEach-Object { Dire "      $_" }
        if ($pr.ExitCode) { throw "$titre en echec" }
    }
    Reconnue 'cle vide'
    Creer 'Creation' ''
    Reconnue 'apres la creation'
    $l = Lettre
    New-Item -ItemType Directory -Force "${l}:\Rapports" | Out-Null; Set-Content "${l}:\Rapports\client.html" 'rapport'; Set-Content "${l}:\perso.txt" 'a moi'
    Set-Content "${l}:\MCIE\pilotes.txt" 'abime'; Remove-Item "${l}:\MCIE\apps.txt"; Add-Content "$repo\MCIE\Scripts\Verify.ps1" "`r`n# nouvelle version"
    Creer 'Mise a jour' ''
    $l = Lettre
    Dire "Apres la mise a jour : rapport $(Test-Path "${l}:\Rapports\client.html"), perso.txt $(Test-Path "${l}:\perso.txt"), apps.txt $(Test-Path "${l}:\MCIE\apps.txt"), script nouveau $([bool](Select-String -Path "${l}:\MCIE\Scripts\Verify.ps1" -Pattern 'nouvelle version' -Quiet)), pilotes.txt repare $((Get-Content "${l}:\MCIE\pilotes.txt").Count -gt 5)"
    Reconnue 'apres la mise a jour'
    Set-Content "${l}:\perso.txt" 'a moi'
    Creer 'Refaire la cle' '-FormaterCle'
    $l = Lettre
    Dire "Cle refaite : rapport $(Test-Path "${l}:\Rapports\client.html"), perso.txt $(Test-Path "${l}:\perso.txt")"
    Reconnue 'apres la cle refaite'
    Dire 'FINI'
} catch { Dire "ECHEC : $_ (ligne $($_.InvocationInfo.ScriptLineNumber))"; Copy-Item "$repo\cache\journaux\*.txt" $etat -ErrorAction SilentlyContinue }
