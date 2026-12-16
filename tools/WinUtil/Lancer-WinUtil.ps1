# Lance WinUtil (Chris Titus Tech) avec des choix enregistres, sans cliquer dans ses menus.
#
# 1. COMMANDE : la commande "irm ... | iex" a lancer (WinUtil par defaut).
# 2. CHOIX : le fichier winutil-config.json a cote de ce script.
#    Pour le remplir : lancer WinUtil une fois a la main, cocher les reglages / applications voulus,
#    puis menu (roue dentee en haut a droite) > Export : enregistrer sous winutil-config.json ici.
# Le PC doit avoir Internet (a lancer une fois arrive au bureau, pas pendant l'installation hors ligne).

$Commande = 'https://christitus.com/win'                 # adresse utilisee par : irm "<adresse>" | iex
$Config   = Join-Path $PSScriptRoot 'winutil-config.json'

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}
if (-not (Test-Path $Config)) {
    Write-Host "Fichier de choix introuvable : $Config" -ForegroundColor Red
    Write-Host 'Lancez WinUtil a la main, cochez vos choix, puis roue dentee > Export vers ce fichier.'
    Read-Host 'Entree pour fermer'; exit 1
}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Write-Host "Telechargement de WinUtil ($Commande)..." -ForegroundColor Cyan
$script = Invoke-RestMethod $Commande
# Garder le controle : afficher les choix du fichier, puis demander comment les appliquer
$choix = Get-Content $Config -Raw | ConvertFrom-Json
Write-Host ''
Write-Host 'Choix enregistres dans winutil-config.json :' -ForegroundColor Yellow
foreach ($groupe in $choix.PSObject.Properties) {
    $liste = @($groupe.Value) | Where-Object { $_ } | ForEach-Object { "$_" }
    if ($liste) { Write-Host ("  {0} : {1}" -f $groupe.Name, ($liste -join ', ')) }
}
Write-Host ''
Write-Host '  A = appliquer ces choix automatiquement'
Write-Host '  V = ouvrir WinUtil avec ces choix deja coches (vous verifiez et cliquez vous-meme)'
Write-Host '  Q = quitter'
switch ((Read-Host 'Votre choix (A/V/Q)').Trim().ToUpper()) {
    'A'     { & ([ScriptBlock]::Create($script)) -Config $Config -Run }   # mode automatique officiel de WinUtil
    'V'     { & ([ScriptBlock]::Create($script)) -Config $Config }        # interface WinUtil, choix pre-coches
    default { Write-Host 'Annule.' }
}
