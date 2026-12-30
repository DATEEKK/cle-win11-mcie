# Essai du demarrage une fois l'installation finie : cle retiree, redemarrages, extinction, coupures de courant. Branche d'essai seulement.
# Rien de Windows n'est publie : captures et textes. Variables attendues : $vm, $etat, $repo ; fonctions Dire et Dans-Vm.
$dem = 'D:\dem'; New-Item -ItemType Directory -Force $dem | Out-Null
function Save-Ecran([string]$Fichier) {
    $vsd = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_VirtualSystemSettingData | Where-Object VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized'
    $tete = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_VideoHead -ErrorAction SilentlyContinue | Select-Object -First 1
    $ms = Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService; $codes = @()
    $tailles = @(); if ($tete.CurrentHorizontalResolution) { $tailles += , @([int]$tete.CurrentHorizontalResolution, [int]$tete.CurrentVerticalResolution) }
    foreach ($t in $tailles + @(, @(1280, 800)) + @(, @(1024, 768)) + @(, @(800, 600)) + @(, @(640, 480)) + @(, @(320, 240))) {
        $w, $h = $t
        $r = Invoke-CimMethod $ms -MethodName GetVirtualSystemThumbnailImage -Arguments @{ TargetSystem = $vsd; WidthPixels = [uint16]$w; HeightPixels = [uint16]$h }
        $codes += "${w}x${h}=$($r.ReturnValue)/$(@($r.ImageData).Count)"
        if (-not $r.ImageData) { continue }
        $octets = [byte[]]$r.ImageData; $bmp = New-Object Drawing.Bitmap $w, $h, ([Drawing.Imaging.PixelFormat]::Format16bppRgb565)
        $bd = $bmp.LockBits((New-Object Drawing.Rectangle 0, 0, $w, $h), 'WriteOnly', $bmp.PixelFormat)
        [Runtime.InteropServices.Marshal]::Copy($octets, 0, $bd.Scan0, [Math]::Min($octets.Length, $bd.Stride * $h)); $bmp.UnlockBits($bd)
        $bmp.Save($Fichier, [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose(); break
    }
    return 0.0
}
function Publier-Demarrage {
    $d = 'D:\pub'; Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $d | Out-Null; Copy-Item "$dem\*" $d
    $ErrorActionPreference = 'Continue'; Push-Location $d
    git init -q . 2>&1 | Out-Null; git config user.name essai; git config user.email essai@users.noreply.github.com; git add -A 2>&1 | Out-Null; git commit -q -m 'etat de l''essai' 2>&1 | Out-Null
    git push -q -f "https://x-access-token:$env:JETON@github.com/$env:GITHUB_REPOSITORY" HEAD:refs/heads/essai-2-10-1-ecrans 2>&1 | Out-Null
    Pop-Location; $ErrorActionPreference = 'Stop'
}
function Suivre([string]$Nom, [int]$Secondes) {
    $c = [Diagnostics.Stopwatch]::StartNew(); $avant = ''
    while ($c.Elapsed.TotalSeconds -lt $Secondes) {
        $f = "$dem\$Nom-{0:000}.jpg" -f [int]$c.Elapsed.TotalSeconds
        try { [void](Save-Ecran $f) } catch { }
        if (Test-Path $f) { $h = (Get-FileHash $f).Hash; if ($h -eq $avant) { Remove-Item $f } else { $avant = $h } }
        Start-Sleep 2
    }
    Dire "   demarrage, $Nom : $((Get-VM $vm).State)"
}
function Relever([string]$Nom) {
    $t = Dans-Vm {
        $env:SystemRoot | Out-Null; $o = @('=== BCD'); $o += bcdedit.exe /enum all /v; $o += '=== microprogramme'; $o += bcdedit.exe /enum firmware /v; $o += '=== reagentc'; $o += reagentc.exe /info
        mountvol.exe S: /S; $o += '=== EFI'; $o += Get-ChildItem S:\ -Recurse -Force -File | ForEach-Object { '{0} {1} {2:s}' -f $_.FullName, $_.Length, $_.LastWriteTime }; mountvol.exe S: /D
        $p = Get-Partition | Where-Object { $_.GptType -eq '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}' }; $o += '=== recuperation'
        foreach ($x in $p) { $o += "partition $($x.PartitionNumber) $($x.Size)"; try { $x | Add-PartitionAccessPath -AccessPath 'R:\'; $o += Get-ChildItem R:\ -Recurse -Force -File -ErrorAction SilentlyContinue | ForEach-Object { '{0} {1}' -f $_.FullName, $_.Length }; $x | Remove-PartitionAccessPath -AccessPath 'R:\' } catch { $o += "$_" } }
        $o += '=== Setup'; $o += Get-ItemProperty HKLM:\SYSTEM\Setup | Out-String; $o += Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Boot', 'Microsoft-Windows-TPM-WMI' } -MaxEvents 40 -ErrorAction SilentlyContinue | ForEach-Object { '{0:s} {1} {2}' -f $_.TimeCreated, $_.Id, ($_.Message -replace '\s+', ' ') }
        $o
    }
    Set-Content "$dem\$Nom.txt" $t -Encoding UTF8; Copy-Item "$etat\essai.txt" $dem -ErrorAction SilentlyContinue; Publier-Demarrage
}
function Attendre-Windows([int]$Secondes = 240) { $f = (Get-Date).AddSeconds($Secondes); while ((Get-Date) -lt $f) { try { if (Dans-Vm { (Get-Process explorer -ErrorAction SilentlyContinue).Count }) { return $true } } catch { }; Start-Sleep 5 }; return $false }
try {
    Relever 'fin-installation'
    # La cle est retiree sur le bureau, puis le PC redemarre trois fois
    Get-VMHardDiskDrive $vm -ControllerNumber 0 -ControllerLocation 1 | Remove-VMHardDiskDrive; Dire '   demarrage : cle retiree'
    foreach ($i in 1..3) { try { Dans-Vm { Restart-Computer -Force } } catch { }; Suivre "redemarrage-$i" 60; Dire "   Windows revenu : $(Attendre-Windows)"; Publier-Demarrage }
    try { Dans-Vm { Stop-Computer -Force } } catch { }
    $f = (Get-Date).AddMinutes(3); while ((Get-VM $vm).State -ne 'Off' -and (Get-Date) -lt $f) { Start-Sleep 2 }
    Start-VM $vm; Suivre 'allumage' 50; Dire "   Windows revenu : $(Attendre-Windows)"; Relever 'apres-redemarrages'
    # Courant coupe trois fois pendant le demarrage : Windows passe alors par la recuperation
    foreach ($i in 1..3) { Stop-VM $vm -TurnOff -Force; Start-VM $vm; Start-Sleep 11; [void](Save-Ecran "$dem\coupure-$i.jpg") }
    Stop-VM $vm -TurnOff -Force; Start-VM $vm; Suivre 'apres-coupures' 150; Publier-Demarrage
} catch { Dire "   demarrage, ECHEC : $_ (ligne $($_.InvocationInfo.ScriptLineNumber))" }
Copy-Item "$etat\essai.txt" $dem -ErrorAction SilentlyContinue; Publier-Demarrage
