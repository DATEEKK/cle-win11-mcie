# Essai de la partie « pilotes » de Ask.cmd avec le vrai cmd de Windows : X: et W: sont de simples dossiers
$ErrorActionPreference = 'Stop'; Set-Location D:\
foreach ($d in 'x', 'w', 'cle\Pilotes\Video', 'cle\Pilotes\Divers\Dossier un', 'src') { New-Item -ItemType Directory -Force "D:\p\$d" | Out-Null }
subst X: D:\p\x; subst W: D:\p\w
1..3 | ForEach-Object { Set-Content "D:\p\src\nv$_.inf" "; $_" }; Set-Content D:\p\src\a.sys ('x' * 200000)
makecab /D CabinetNameTemplate=un.cab /D DiskDirectory1=D:\p\cle\Pilotes\Divers D:\p\src\nv1.inf D:\p\cle\Pilotes\Divers\un.cab | Out-Null
dism /Capture-Image /ImageFile:D:\p\cle\Pilotes\Video\NVIDIA_1.wim /CaptureDir:D:\p\src /Name:x | Out-Null
Set-Content D:\p\cle\Pilotes\Divers\mauvais.cab 'pas une archive'
Copy-Item D:\p\src\nv2.inf 'D:\p\cle\Pilotes\Divers\Dossier un'
$pci = @(Get-ChildItem HKLM:\SYSTEM\CurrentControlSet\Enum\PCI -ErrorAction SilentlyContinue | ForEach-Object PSChildName); $acpi = @(Get-ChildItem HKLM:\SYSTEM\CurrentControlSet\Enum\ACPI -ErrorAction SilentlyContinue | ForEach-Object PSChildName)
"PCI : $($pci -join ' ')"; "ACPI : $($acpi -join ' ')"
$h = $acpi | Where-Object { $_ -notmatch ' ' } | Select-Object -First 1
Set-Content D:\p\cle\Pilotes\index.txt "$h;Video\NVIDIA_1.wim;nv2.inf", "$h;Divers\un.cab", 'VEN_FFFF&DEV_0001;Divers\absent.cab', "$h;Divers\mauvais.cab", "$h;Divers\un.cab", 'TOUS;Divers\Dossier un' -Encoding ASCII
$t = [IO.File]::ReadAllText("$env:GITHUB_WORKSPACE\MCIE\WinPE\Ask.cmd")
$i = $t.IndexOf("`r`n:PILOTES`r`n") + 2; $j = $t.IndexOf('rem  :FIN_COPIE')
$test = "@echo off`r`nsetlocal EnableExtensions EnableDelayedExpansion`r`nset ""SRC=D:\p\cle""`r`ncall :PILOTES`r`necho PRIS=[%PRIS%] VIDEO=[%VIDEO_CLE%] APRES=[%PIL_APRES%]`r`nmkdir W:\MCIE-Temp`r`n>X:\fond.cmd echo @echo off`r`n>>X:\fond.cmd echo cmd /c X:\pilotes.cmd`r`n>>X:\fond.cmd echo ^>X:\pilotes-finis.txt echo 1`r`n>>X:\fond.cmd echo ^>X:\apres.txt echo suite`r`nstart """" /b cmd /c X:\fond.cmd`r`necho pendant`r`ncall :FIN_PILOTES`r`necho fini`r`nexit /b`r`n" + $t.Substring($i, $j - $i)
[IO.File]::WriteAllText('D:\p\test.cmd', $test); cmd /c D:\p\test.cmd; Start-Sleep 2
'--- pilotes.cmd'; Get-Content X:\pilotes.cmd; '--- journal'; Get-Content X:\pilotes-journal.txt; "un-par-un : $(Test-Path X:\un-par-un.txt), suite : $(Test-Path X:\apres.txt)"
'--- disque'; Get-ChildItem W:\ -Recurse -File | ForEach-Object FullName
