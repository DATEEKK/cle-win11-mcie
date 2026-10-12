# Passe "specialize" : nom du PC, compte administrateur local, ouverture de session automatique.
. "$PSScriptRoot\Common.ps1"
Start-Transcript -Path (Join-Path $McieLogs 'specialize.log') -Append | Out-Null

$a = Get-McieAnswers
$user = $a.UTILISATEUR
$pass = $a.MOTDEPASSE
$pc   = $a.NOMPC.ToUpper()

# Copie sans mot de passe pour le rapport final
$a.GetEnumerator() | Where-Object { $_.Key -ne 'MOTDEPASSE' } |
    ForEach-Object { '{0}={1}' -f $_.Key, $_.Value } |
    Set-Content -LiteralPath (Join-Path $McieLogs 'attendu.ini') -Encoding UTF8

# --- Nom du PC (NetBIOS + nom d'hote) ---
Write-McieLog "Nom du PC : $pc"
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' 'ComputerName' $pc String
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters' 'Hostname' $pc String
Set-McieReg 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters' 'NV Hostname' $pc String

# --- Compte administrateur local ---
Write-McieLog "Creation du compte $user"
try {
    if ($pass) {
        $sec = ConvertTo-SecureString $pass -AsPlainText -Force
        New-LocalUser -Name $user -Password $sec -PasswordNeverExpires -AccountNeverExpires -ErrorAction Stop | Out-Null
    } else {
        New-LocalUser -Name $user -NoPassword -AccountNeverExpires -ErrorAction Stop | Out-Null
        Set-LocalUser -Name $user -PasswordNeverExpires $true
    }
    Add-LocalGroupMember -SID 'S-1-5-32-544' -Member $user -ErrorAction Stop   # Administrateurs
    Write-McieLog "Compte $user cree et ajoute aux administrateurs" OK
} catch {
    Write-McieLog "New-LocalUser a echoue ($_), essai avec net user" ERREUR
    net user "$user" "$pass" /add /expires:never
    $admins = (New-Object System.Security.Principal.SecurityIdentifier 'S-1-5-32-544').Translate([System.Security.Principal.NTAccount]).Value.Split('\')[-1]
    net localgroup "$admins" "$user" /add
}

# --- Ouverture de session automatique pour lancer PostInstall (retiree a la fin) ---
$wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-McieReg $wl 'AutoAdminLogon' '1' String
Set-McieReg $wl 'DefaultUserName' $user String
Set-McieReg $wl 'DefaultDomainName' '.' String
Set-McieReg $wl 'DefaultPassword' $pass String
Set-McieReg $wl 'AutoLogonCount' 2

# --- Pas de compte Microsoft ni de reseau obligatoire pendant l'accueil ---
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'BypassNRO' 1
# Le compte est cree par ce script et non par l'accueil : sans ce reglage, l'accueil croit qu'il
# n'y a aucun compte, ouvre la session temporaire defaultuser0 et reste bloque sur "Veuillez patienter".
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Setup\OOBE' 'UnattendCreatedUser' 1

Stop-Transcript | Out-Null
