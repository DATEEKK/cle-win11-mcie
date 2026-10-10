# Fonctions partagees par les scripts MCIE.
$ErrorActionPreference = 'Continue'
$Global:McieRoot = 'C:\MCIE'
$Global:McieLogs = Join-Path $McieRoot 'Logs'
New-Item -ItemType Directory -Force -Path $McieLogs | Out-Null

function Read-McieIni([string]$Path) {
    $h = [ordered]@{}
    if (Test-Path $Path) {
        foreach ($line in Get-Content -LiteralPath $Path) {
            if ($line -match '^\s*#' -or $line -notmatch '=') { continue }
            $i = $line.IndexOf('=')
            $h[$line.Substring(0, $i).Trim()] = $line.Substring($i + 1).Trim()
        }
    }
    return $h
}

function Get-McieApps {
    Get-Content -LiteralPath (Join-Path $McieRoot 'apps.txt') |
        Where-Object { $_ -and $_ -notmatch '^\s*#' } |
        ForEach-Object {
            $f = $_.Split(';')
            [pscustomobject]@{ Num = $f[0].Trim(); Nom = $f[1]; Type = $f[2]; Valeur = $f[3]; Args = $f[4]; Detection = $f[5] }
        }
}

# Reponses donnees au debut de l'installation. answers.ini contient le mot de passe et est
# supprime a la fin ; attendu.ini garde les memes valeurs sans le mot de passe pour le rapport.
function Get-McieAnswers {
    $a = Read-McieIni (Join-Path $McieRoot 'answers.ini')
    if ($a.Count -eq 0) { $a = Read-McieIni (Join-Path $McieLogs 'attendu.ini') }
    return $a
}

function Get-McieConfig { Read-McieIni (Join-Path $McieRoot 'config.ini') }

function Write-McieLog([string]$Message, [string]$Level = 'INFO') {
    $line = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Level, $Message
    $color = @{ INFO = 'Gray'; OK = 'Green'; ERREUR = 'Red'; ETAPE = 'Cyan' }[$Level]
    if (-not $color) { $color = 'Yellow' }
    Write-Host $line -ForegroundColor $color
    Add-Content -LiteralPath (Join-Path $McieLogs 'mcie.log') -Value $line -Encoding UTF8
}

function Set-McieReg([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord') {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}

function Get-McieReg([string]$Path, [string]$Name) {
    try { (Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop).$Name } catch { $null }
}

# Acces a SystemParametersInfo (effets visuels).
if (-not ('McieSpi' -as [type])) {
    try { Add-Type -ErrorAction Stop @'
using System;
using System.Runtime.InteropServices;
public static class McieSpi {
    [StructLayout(LayoutKind.Sequential)]
    public struct ANIMATIONINFO { public uint cbSize; public int iMinAnimate; }
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, IntPtr pvParam, uint flags);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, ref int pvParam, uint flags);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, ref ANIMATIONINFO pvParam, uint flags);
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool SystemParametersInfo(uint action, uint uParam, string pvParam, uint flags);
}
'@ } catch { Write-Warning "Add-Type McieSpi : $_" }
}

# Pour ces reglages, l'action GET = action SET - 1.
$Global:McieSpiBool = [ordered]@{
    'Animations generales (UIEffects)'                       = @{ Set = 0x103F; Value = $true  }
    'Faire disparaitre ou apparaitre les menus'              = @{ Set = 0x1003; Value = $true  }
    'Fondu des menus'                                        = @{ Set = 0x1013; Value = $true  }
    'Afficher les listes modifiables (animation)'            = @{ Set = 0x1005; Value = $false }
    'Faire defiler regulierement la zone de liste'           = @{ Set = 0x1007; Value = $false }
    'Faire disparaitre les elements du menu apres un clic'   = @{ Set = 0x1015; Value = $false }
    'Faire disparaitre ou apparaitre les infobulles'         = @{ Set = 0x1017; Value = $true  }
    'Fondu des infobulles'                                   = @{ Set = 0x1019; Value = $true  }
    'Ombres sous le pointeur de la souris'                   = @{ Set = 0x101B; Value = $true  }
    'Ombre sous les fenetres'                                = @{ Set = 0x1025; Value = $false }
    'Animer les controles a l''interieur des fenetres'       = @{ Set = 0x1043; Value = $false }
}

function Get-McieSpiBool([uint32]$SetAction) {
    $v = 0
    [void][McieSpi]::SystemParametersInfo($SetAction - 1, 0, [ref]$v, 0)
    return [bool]$v
}

# Lecteur de la cle USB (s'il est encore branche).
function Get-McieUsbRoot {
    foreach ($d in Get-PSDrive -PSProvider FileSystem) {
        if ($d.Root -ne 'C:\' -and (Test-Path (Join-Path $d.Root 'MCIE\WinPE\Ask.cmd'))) { return $d.Root }
    }
    return $null
}
