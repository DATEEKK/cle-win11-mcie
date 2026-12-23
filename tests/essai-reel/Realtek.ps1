$ErrorActionPreference = 'Continue'; $ProgressPreference = 'SilentlyContinue'
# Polices presentes dans l'image de demarrage de Microsoft
$s = (Invoke-WebRequest 'https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/essai-c-etat/secours.txt' -UseBasicParsing).Content -split '\n' | Where-Object { $_ -like 'windows;*' }
$c = $s.Split(';'); New-Item -ItemType Directory -Force D:\p, D:\p\m | Out-Null
$t = Get-Date; curl.exe --silent --location --output D:\p\w.esd $c[5]; "telecharge en $([int]((Get-Date) - $t).TotalSeconds) s : $((Get-Item D:\p\w.esd).Length)"
foreach ($i in 2, 3) {
    Remove-Item D:\p\b.wim -ErrorAction SilentlyContinue
    Export-WindowsImage -SourceImagePath D:\p\w.esd -SourceIndex $i -DestinationImagePath D:\p\b.wim -CompressionType fast | Out-Null
    Mount-WindowsImage -ImagePath D:\p\b.wim -Index 1 -Path D:\p\m -ReadOnly | Out-Null
    "=== image $i"
    Get-ChildItem D:\p\m\Windows\Fonts | Where-Object Name -match 'seg|vari' | ForEach-Object { "   $($_.Name) $($_.Length)" }
    "   $((Get-ChildItem D:\p\m\Windows\Fonts).Count) fichiers"
    Copy-Item D:\p\m\Windows\System32\config\SOFTWARE D:\p\soft -Force
    reg.exe load HKLM\ESSAIP D:\p\soft | Out-Null
    reg.exe query 'HKLM\ESSAIP\Microsoft\Windows NT\CurrentVersion\Fonts' | Select-String -Pattern 'seg|vari'
    reg.exe query 'HKLM\ESSAIP\Microsoft\Windows NT\CurrentVersion\FontSubstitutes' | Select-String -Pattern 'seg|shell'
    [gc]::Collect(); reg.exe unload HKLM\ESSAIP | Out-Null
    Dismount-WindowsImage -Path D:\p\m -Discard | Out-Null
}
exit 0
