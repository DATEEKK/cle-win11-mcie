# Passe "specialize" : copie des reponses pour le rapport, reglages machine.
# Le nom du PC, le compte administrateur local et l'ouverture de session automatique sont dans unattend.xml
# (passe oobeSystem, nom ecrit par Ask.cmd) : un compte cree ici par script n'est pas reconnu
# par l'accueil Windows, qui ouvre alors la session avec son compte temporaire defaultuser0 et
# reste bloque sur "Veuillez patienter". Le mot de passe est mis par PostInstall.ps1.
. "$PSScriptRoot\Common.ps1"
Start-Transcript -Path (Join-Path $McieLogs 'specialize.log') -Append | Out-Null

$a = Get-McieAnswers
$pc = $a.NOMPC.ToUpper()

# Copie sans mot de passe pour le rapport final
$a.GetEnumerator() | Where-Object { $_.Key -ne 'MOTDEPASSE' } |
    ForEach-Object { '{0}={1}' -f $_.Key, $_.Value } |
    Set-Content -LiteralPath (Join-Path $McieLogs 'attendu.ini') -Encoding UTF8

# --- Nom du PC : donne par unattend.xml (ComputerName ecrit par Ask.cmd) ; PostInstall.ps1 corrige si besoin ---
Write-McieLog "Nom du PC attendu : $pc (actuel : $env:COMPUTERNAME)"

# --- Pas de compte Microsoft ni de reseau obligatoire pendant l'accueil ---
Set-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE' 'BypassNRO' 1

Stop-Transcript | Out-Null
