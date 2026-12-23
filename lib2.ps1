# Deuxieme tour : la cle est refaite avec la version actuelle de main, puis installee dans une machine differente
function Refaire-Cle([string]$Ed) {
    if (Get-VM $vm -ErrorAction SilentlyContinue) { Stop-VM $vm -TurnOff -Force -ErrorAction SilentlyContinue; Remove-VM $vm -Force }
    Remove-Item D:\vm\disque.vhdx -Force -ErrorAction SilentlyContinue
    cmd /c "git -C `"$repo`" fetch -q --depth 1 https://github.com/DATEEKK/cle-win11-mcie main 2>&1 && git -C `"$repo`" checkout -q -f FETCH_HEAD 2>&1 && git -C `"$repo`" log --oneline -1 2>&1"
    $s = "$repo\tools\Creer-Cle.ps1"; $t = [IO.File]::ReadAllText($s); [IO.File]::WriteAllText($s, $t.Replace("BusType -eq 'USB'", "BusType -eq 'File Backed Virtual'"), (New-Object Text.UTF8Encoding $true))
    $d = Mount-VHD 'D:\vm\cle.vhdx' -Passthru | Get-Disk
    Remove-Item 'D:\suivi\*' -Force -ErrorAction SilentlyContinue
    $script:creation = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$s`" -Edition $Ed -Suivi D:\suivi -DiskNumber $($d.Number) -TailleDisque $($d.Size)" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$etat\creation-3.txt" -RedirectStandardError "$etat\creation-3-err.txt"
    $null = $script:creation.Handle; $script:debutCreation = Get-Date; "creation lancee, disque $($d.Number)"
}
function Etat-Cle {
    if ($script:creation.HasExited) { "terminee, code $($script:creation.ExitCode), $([int]($script:creation.ExitTime - $script:debutCreation).TotalSeconds) s" } else { "en cours depuis $([int]((Get-Date) - $script:debutCreation).TotalSeconds) s" }
    Get-Content D:\suivi\suivi.txt -Encoding UTF8 -ErrorAction SilentlyContinue
}
function Nouvelle-Machine([switch]$Bios, [int]$Memoire = 4, [int]$DisqueGo = 64) {
    if (Get-DiskImage D:\vm\cle.vhdx | Where-Object Attached) { Dismount-VHD D:\vm\cle.vhdx }
    $g = if ($Bios) { 1 } else { 2 }
    New-VM -Name $vm -Generation $g -MemoryStartupBytes ($Memoire * 1GB) -Path D:\vm -SwitchName MCIE-NAT -NoVHD | Out-Null
    New-VHD D:\vm\disque.vhdx -SizeBytes ($DisqueGo * 1GB) -Dynamic | Out-Null
    Set-VMMemory $vm -DynamicMemoryEnabled $false; Set-VMProcessor $vm -Count 4; Set-VM $vm -CheckpointType Disabled -AutomaticCheckpointsEnabled $false
    if ($Bios) {   # le BIOS d'Hyper-V ne demarre que sur le premier disque : la cle d'abord, le disque passe devant apres la copie de Windows (Passer-Disque)
        Get-VMDvdDrive $vm | Remove-VMDvdDrive
        Add-VMHardDiskDrive -VMName $vm -ControllerType IDE -ControllerNumber 0 -ControllerLocation 0 -Path D:\vm\cle.vhdx
        Add-VMHardDiskDrive -VMName $vm -ControllerType IDE -ControllerNumber 0 -ControllerLocation 1 -Path D:\vm\disque.vhdx
        Set-VMBios $vm -StartupOrder @('IDE', 'CD', 'LegacyNetworkAdapter', 'Floppy')
    } else {
        Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 0 -Path D:\vm\disque.vhdx
        Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 1 -Path D:\vm\cle.vhdx
        Set-VMFirmware $vm -BootOrder (Get-VMHardDiskDrive $vm -ControllerLocation 0), (Get-VMHardDiskDrive $vm -ControllerLocation 1) -EnableSecureBoot Off
    }
    Set-VMVideo $vm -HorizontalResolution 1280 -VerticalResolution 800 -ResolutionType Single -ErrorAction SilentlyContinue
    Start-VM $vm; "machine generation $g, $Memoire Go, disque de $DisqueGo Go"
}
function Passer-Disque {   # apres la copie de Windows : le disque interne devant, la cle toujours branchee derriere
    Stop-VM $vm -TurnOff -Force
    Get-VMHardDiskDrive $vm | Remove-VMHardDiskDrive
    Add-VMHardDiskDrive -VMName $vm -ControllerType IDE -ControllerNumber 0 -ControllerLocation 0 -Path D:\vm\disque.vhdx
    Add-VMHardDiskDrive -VMName $vm -ControllerType IDE -ControllerNumber 0 -ControllerLocation 1 -Path D:\vm\cle.vhdx
    Start-VM $vm; 'disque devant'
}
