# Mesures de vitesse, une fois la cle Pro creee : compression de l'image, pilotes en double, archive d'Adobe. Rien n'est garde ni publie, sauf les durees.
function Chrono([string]$Nom, [scriptblock]$Bloc) {
    $c = [Diagnostics.Stopwatch]::StartNew(); try { $r = & $Bloc } catch { $r = "erreur : $_" }
    Dire ("   MESURE {0} : {1:N1} s {2}" -f $Nom, $c.Elapsed.TotalSeconds, "$($r | Select-Object -Last 1)")
}
function Nouveau-Disque([string]$Fichier, [string]$Parent) {
    if ($Parent) { New-VHD -Path $Fichier -ParentPath $Parent -Differencing | Out-Null; $d = Mount-VHD $Fichier -Passthru | Get-Disk }
    else {
        New-VHD -Path $Fichier -SizeBytes 64GB -Dynamic | Out-Null; $d = Mount-VHD $Fichier -Passthru | Get-Disk
        Initialize-Disk -Number $d.Number -PartitionStyle GPT
        New-Partition -DiskNumber $d.Number -UseMaximumSize | Format-Volume -FileSystem NTFS -Confirm:$false | Out-Null
    }
    $p = Get-Partition -DiskNumber $d.Number | Where-Object Type -eq 'Basic' | Select-Object -First 1
    Get-Partition -DiskNumber $d.Number | Where-Object { $_.DriveLetter -and $_.PartitionNumber -ne $p.PartitionNumber } | Out-Null
    if (-not $p.DriveLetter) { Set-Partition -DiskNumber $d.Number -PartitionNumber $p.PartitionNumber -NewDriveLetter W }
    elseif ($p.DriveLetter -ne 'W') { Set-Partition -DriveLetter $p.DriveLetter -NewDriveLetter W }
    Start-Sleep 2
}
function Mesurer([string]$Cle) {   # lettre de la cle montee
    $b = 'D:\bench'; New-Item -ItemType Directory -Force $b, "$b\temp" | Out-Null
    $esd = (Get-ChildItem "$repo\cache" -Filter *.esd | Select-Object -First 1).FullName
    $i = (Get-WindowsImage -ImagePath $esd | Where-Object { (Get-WindowsImage -ImagePath $esd -Index $_.ImageIndex).EditionId -eq 'Professional' } | Select-Object -First 1).ImageIndex
    Chrono 'image compression rapide, preparation' { dism /Export-Image /SourceImageFile:$esd /SourceIndex:$i /DestinationImageFile:$b\rapide.wim /Compress:fast | Out-Null; '{0:N2} Go' -f ((Get-Item "$b\rapide.wim").Length / 1GB) }
    foreach ($essai in 1, 2) {
        Nouveau-Disque "$b\max$essai.vhdx"
        Chrono "pose de Windows, compression max, essai $essai" { dism /Apply-Image /ImageFile:${Cle}:\sources\install.swm "/SWMFile:${Cle}:\sources\install*.swm" /Index:1 /ApplyDir:W:\ | Out-Null; "code $LASTEXITCODE" }
        Dismount-VHD "$b\max$essai.vhdx"
        Nouveau-Disque "$b\rapide$essai.vhdx"
        Chrono "pose de Windows, compression rapide, essai $essai" { dism /Apply-Image /ImageFile:$b\rapide.wim /Index:1 /ApplyDir:W:\ | Out-Null; "code $LASTEXITCODE" }
        Dismount-VHD "$b\rapide$essai.vhdx"
        Remove-Item "$b\rapide$essai.vhdx" -Force
    }
    Remove-Item "$b\max2.vhdx" -Force
    # Un portable Intel de 12e generation : les pilotes que Ask.cmd ajouterait
    $commun = 'Divers\Intel_MEI.cab', 'Divers\Intel_SMBus_12e-13e_gen.cab', 'Divers\Intel_Serial_IO_I2C_12e-13e_gen__pave_tactile_.cab', 'Divers\Intel_thermique_12e_gen_et_plus.cab', 'Divers\Intel_PMT_12e_gen.cab', 'Divers\Intel_GNA.cab', 'Video\Intel_Iris_Xe_12e-13e_gen.cab'
    $wifi = @(Get-ChildItem "${Cle}:\Pilotes\Wifi\Intel_*.cab" | ForEach-Object { "Wifi\$($_.Name)" })
    $distincts = @($wifi | Group-Object { (Get-FileHash "${Cle}:\Pilotes\$_").Hash } | ForEach-Object { $_.Group[0] })
    Dire "   Wi-Fi Intel : $($wifi.Count) paquets, $($distincts.Count) differents : $($distincts -join ', ')"
    foreach ($f in $wifi) {
        New-Item -ItemType Directory -Force "$b\inf\$f" | Out-Null; expand.exe "${Cle}:\Pilotes\$f" -F:*.inf "$b\inf\$f" | Out-Null
        Dire ("   $f : " + ((Get-ChildItem "$b\inf\$f" -Recurse -Filter *.inf | ForEach-Object { "$($_.Name) $((Select-String -Path $_.FullName -Pattern '^\s*DriverVer\s*=\s*(.+)$' | Select-Object -First 1).Matches.Groups[1].Value.Trim())" }) -join ' ; '))
    }
    $recent = 'Wifi\Intel_BE200.cab'
    foreach ($cas in @{ N = 'huit paquets Wi-Fi'; L = $wifi }, @{ N = 'sans doublon'; L = $distincts }, @{ N = 'le plus recent'; L = @($recent) }, @{ N = 'aucun Wi-Fi'; L = @() }) {
        $v = "$b\pil.vhdx"; Remove-Item $v -Force -ErrorAction SilentlyContinue
        Nouveau-Disque $v "$b\max1.vhdx"
        Chrono "pilotes d'un portable Intel, $($cas.N) : decompression" {
            foreach ($f in $commun + $cas.L) { New-Item -ItemType Directory -Force "W:\MCIE-Pilotes\$f" | Out-Null; expand.exe "${Cle}:\Pilotes\$f" -F:* "W:\MCIE-Pilotes\$f" | Out-Null }
            Copy-Item "${Cle}:\Pilotes\Stockage" 'W:\MCIE-Pilotes\Stockage' -Recurse
            "$(@(Get-ChildItem W:\MCIE-Pilotes -Recurse -Filter *.inf).Count) inf"
        }
        New-Item -ItemType Directory -Force W:\MCIE-Temp | Out-Null
        Chrono "pilotes d'un portable Intel, $($cas.N) : ajout a Windows" { dism /Image:W:\ /Add-Driver /Driver:W:\MCIE-Pilotes /Recurse /ScratchDir:W:\MCIE-Temp | Out-Null; "code $LASTEXITCODE" }
        Dismount-VHD $v
    }
    $adobe = "${Cle}:\MCIE\Installeurs\AdobeReader.exe"
    Chrono 'Adobe : decompression seule' { Start-Process $adobe -ArgumentList "-sfx_o`"$b\adobe`" -sfx_ne" -Wait; (Get-ChildItem "$b\adobe" -Recurse -File | ForEach-Object { "$($_.Name) $([int]($_.Length / 1MB)) Mo" }) -join ', ' }
    Chrono 'copie des logiciels choisis (Office, applis)' { xcopy "${Cle}:\MCIE" "$b\copie\" /e /i /h /y /q | Out-Null; '{0:N2} Go' -f ((Get-ChildItem "$b\copie" -Recurse -File | Measure-Object Length -Sum).Sum / 1GB) }
}
