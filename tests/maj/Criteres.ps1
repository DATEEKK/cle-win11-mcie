$ErrorActionPreference = 'Continue'
"$((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version) $(Get-ItemPropertyValue 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'UBR')"
Set-Service wuauserv -StartupType Manual -ErrorAction SilentlyContinue; Start-Service wuauserv -ErrorAction SilentlyContinue
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction SilentlyContinue | Format-List | Out-String
$ses = New-Object -ComObject Microsoft.Update.Session; $che = $ses.CreateUpdateSearcher()
$n = 'IsInstalled=0 and IsHidden=0'; $o = "IsInstalled=0 and IsHidden=0 and DeploymentAction='OptionalInstallation'"
$criteres = [ordered]@{ normale = $n; facultative = $o; groupee = "$n or $o"
    groupee2 = "$n and DeploymentAction='Installation' or $n and Type='Driver' and DeploymentAction='OptionalInstallation'"
    groupee3 = "$n or $n and Type='Driver' and DeploymentAction='OptionalInstallation'" }
foreach ($tour in 1, 2) { foreach ($k in $criteres.Keys) {
    $t = Get-Date
    try {
        $r = $che.Search($criteres[$k])
        "== tour $tour $k : $($r.Updates.Count) mise(s) a jour, code $($r.ResultCode), $([Math]::Round(((Get-Date) - $t).TotalSeconds, 1)) s"
        if ($tour -eq 1) { foreach ($u in $r.Updates) { "   $($u.Title) | type $($u.Type) | BrowseOnly $($u.BrowseOnly) | Action $($u.DeploymentAction) | AutoSel $($u.AutoSelectOnWebSites) | AutoSelection $($u.AutoSelection)" } }
    } catch { "== tour $tour $k : ERREUR $_" }
} }
