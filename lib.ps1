# Lance un script dans la session ouverte de la machine, avec les droits administrateur, et rend sa sortie
function Dans-Session([string]$Adresse, [int]$Secondes = 60) {
    $f = 'D:\vm\exp.ps1'; curl.exe -sSL --fail -o $f $Adresse; $t = [IO.File]::ReadAllText($f)
    $script:texteExp = $t; $script:attenteExp = $Secondes
    $id = if ($idv) { $idv } else { New-Object Management.Automation.PSCredential 'MCIE07', (ConvertTo-SecureString 'Essai-Mcie-2026!' -AsPlainText -Force) }
    Invoke-Command -VMName $vm -Credential $id -ArgumentList $t, $Secondes {
        param($t, $s)
        New-Item -ItemType Directory -Force C:\exp | Out-Null; [IO.File]::WriteAllText('C:\exp\exp.ps1', $t, (New-Object Text.UTF8Encoding $true)); Remove-Item C:\exp\sortie.txt -ErrorAction SilentlyContinue
        $u = (Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | Select-Object -First 1 | Invoke-CimMethod -MethodName GetOwner).User
        $a = New-ScheduledTaskAction -Execute powershell.exe -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "& C:\exp\exp.ps1 *>&1 | Out-File C:\exp\sortie.txt -Encoding utf8 -Width 250; ''FINI'' | Out-File C:\exp\sortie.txt -Append -Encoding utf8"'
        $r = Register-ScheduledTask exp -Action $a -Principal (New-ScheduledTaskPrincipal -UserId $u -LogonType Interactive -RunLevel Highest) -Force; Start-ScheduledTask exp
        for ($i = 0; $i -lt $s; $i++) { Start-Sleep 1; if ((Get-Content C:\exp\sortie.txt -Tail 1 -ErrorAction SilentlyContinue) -eq 'FINI') { break } }
        Get-Content C:\exp\sortie.txt -Encoding UTF8
    }
}
