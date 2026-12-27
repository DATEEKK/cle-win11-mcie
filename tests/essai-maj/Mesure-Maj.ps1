# Duree des questions posees a Windows par la verification finale
$ErrorActionPreference = 'Continue'
. "$env:GITHUB_WORKSPACE\MCIE\Scripts\Common.ps1"
function T($n, [scriptblock]$b) { $s = [Diagnostics.Stopwatch]::StartNew(); $r = try { & $b } catch { "ERREUR $_" }; "DUREE {0,6:N1} s  {1}  ({2})" -f $s.Elapsed.TotalSeconds, $n, @($r).Count }
foreach ($tour in 1, 2) {
    "DUREE tour $tour"
    T 'Win32_OperatingSystem' { Get-CimInstance Win32_OperatingSystem }
    T 'Licence Windows (toutes les proprietes)' { Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'" }
    T 'Licence Windows (proprietes utiles)' { Get-CimInstance -Query "SELECT Name, LicenseStatus, ID FROM SoftwareLicensingProduct WHERE ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" }
    T 'Licences Office' { Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Office%'" }
    T 'Get-AppxPackage -AllUsers' { Get-AppxPackage -AllUsers }
    T 'Get-AppxProvisionedPackage' { Get-AppxProvisionedPackage -Online }
    T 'Get-ScheduledTask' { Get-ScheduledTask -TaskName 'x' -ErrorAction SilentlyContinue }
    T 'Win32_PnPEntity' { Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode=28' }
    T 'Win32_VideoController' { Get-CimInstance Win32_VideoController }
    T 'Win32_EncryptableVolume' { Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter "DriveLetter='C:'" -ErrorAction SilentlyContinue }
    T 'Get-McieInstalles' { Get-McieInstalles }
    T 'bcdedit' { bcdedit /enum '{bootmgr}' }
    T 'Win32_BIOS + ComputerSystem' { Get-CimInstance Win32_BIOS; Get-CimInstance Win32_ComputerSystem }
    T 'Get-NetAdapter' { Get-NetAdapter -Physical }
    T 'Get-NetConnectionProfile' { Get-NetConnectionProfile }
    T 'Win32_PnPSignedDriver' { Get-CimInstance Win32_PnPSignedDriver }
    T 'Get-WindowsCapability' { Get-WindowsCapability -Online }
    T 'Win32_Process' { Get-CimInstance Win32_Process }
}
