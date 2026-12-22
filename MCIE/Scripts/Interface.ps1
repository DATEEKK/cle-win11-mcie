# Ce que Windows ne laisse pas regler autrement qu'a l'ecran : ce script clique a la place du technicien (UI Automation de Microsoft,
# prevue pour les lecteurs d'ecran). Lance a part par PostInstall.ps1, qui l'arrete s'il depasse son temps : rien ne peut bloquer l'installation.
#   -Action Messages : decoche tous les messages de « Sécurité et maintenance » (leur valeur est chiffree par Windows dans le registre)
#   -Action Compte   : connecte le compte Office demande au debut, dans la fenetre de Microsoft
# Derniere ligne ecrite : OK|detail ou NON|detail
param([ValidateSet('Messages', 'Compte')][string]$Action, [string]$Adresse = '')
. "$PSScriptRoot\Common.ps1"

# ------------------------------------------------------------------ Lecture de l'ecran
function Initialize-Ecran { Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes }
function Get-Programme([int]$Id) { try { [Diagnostics.Process]::GetProcessById($Id).ProcessName } catch { '' } }
# Elements utiles (champs, boutons, liens, cases) des fenetres de ces programmes. Une fenetre refermee pendant la lecture est ignoree.
function Get-Elements([string[]]$Programmes, [string[]]$Genres) {
    $ae = [Windows.Automation.AutomationElement]; $portee = [Windows.Automation.TreeScope]
    $conditions = @(foreach ($g in $Genres) { New-Object Windows.Automation.PropertyCondition($ae::ControlTypeProperty, [Windows.Automation.ControlType]::$g) })
    $filtre = if ($conditions.Count -gt 1) { New-Object Windows.Automation.OrCondition(, [Windows.Automation.Condition[]]$conditions) } else { $conditions[0] }
    foreach ($fenetre in $ae::RootElement.FindAll($portee::Children, [Windows.Automation.Condition]::TrueCondition)) {
        try {
            if ($Programmes -notcontains (Get-Programme $fenetre.Current.ProcessId)) { continue }
            foreach ($x in $fenetre.FindAll($portee::Descendants, $filtre)) {
                try {
                    $c = $x.Current
                    [pscustomobject]@{ Genre = $c.ControlType.ProgrammaticName -replace '^ControlType\.'; Id = $c.AutomationId; Nom = $c.Name; Secret = $c.IsPassword; Actif = $c.IsEnabled; Programme = Get-Programme $c.ProcessId; Fenetre = $fenetre.Current.NativeWindowHandle; Classe = $fenetre.Current.ClassName; Objet = $x }
                } catch { }
            }
        } catch { }
    }
}
function Get-Motif($Element, [string]$Type) { $m = $null; if ($Element.Objet.TryGetCurrentPattern(("Windows.Automation.$Type" -as [type])::Pattern, [ref]$m)) { $m } }
function Invoke-Element($Element) {
    $m = Get-Motif $Element 'InvokePattern'
    if ($m) { $m.Invoke(); return $true }
    return $false
}
function Test-Coche($Element) { $m = Get-Motif $Element 'TogglePattern'; $m -and "$($m.Current.ToggleState)" -eq 'On' }
function Switch-Case($Element) { $m = Get-Motif $Element 'TogglePattern'; if ($m) { $m.Toggle() } }
function Set-Texte($Element, [string]$Texte) { $m = Get-Motif $Element 'ValuePattern'; if ($m -and -not $m.Current.IsReadOnly) { $m.SetValue($Texte); return $true }; return $false }
function Close-Fenetre([int]$Poignee) { try { $m = $null; $f = [Windows.Automation.AutomationElement]::FromHandle([IntPtr]$Poignee); if ($f.TryGetCurrentPattern([Windows.Automation.WindowPattern]::Pattern, [ref]$m)) { $m.Close() } } catch { } }

# ------------------------------------------------------------------ Messages de « Sécurité et maintenance »
function Get-CasesMessages {
    # « Modifier les paramètres du Centre de sécurité et de maintenance », dans la colonne de gauche
    for ($i = 0; $i -lt 25; $i++) {
        # CabinetWClass : fenetre du Panneau de configuration (le bureau et la barre des taches sont aussi dans l'explorateur)
        $cases = @(Get-Elements 'explorer' 'CheckBox' | Where-Object Classe -eq 'CabinetWClass' | Group-Object Fenetre | Where-Object Count -ge 5 | ForEach-Object Group)
        if ($cases) { return $cases }
        if ($i % 8 -eq 2) {
            $lien = Get-Elements 'explorer' 'Hyperlink', 'Button' | Where-Object { $_.Classe -eq 'CabinetWClass' -and $_.Nom -match '^(Modifier les param|Change ).*maintenance' } | Select-Object -First 1
            if ($lien) { [void](Invoke-Element $lien) } else { Start-Process control.exe -ArgumentList '/name Microsoft.ActionCenter' }
        }
        Start-Sleep -Milliseconds 800
    }
}
function Disable-Messages {
    $cases = @(Get-CasesMessages)
    if (-not $cases) { return 'NON|la page des messages ne s''est pas ouverte' }
    $avant = @($cases | Where-Object { Test-Coche $_ })
    foreach ($c in $avant) { if ($c.Actif) { try { Switch-Case $c } catch { Write-McieLog "Message $($c.Nom) : $_" } } }
    $fenetre = $cases[0].Fenetre
    $ok = Get-Elements 'explorer' 'Button' | Where-Object { $_.Fenetre -eq $fenetre -and $_.Nom -eq 'OK' } | Select-Object -First 1
    if (-not $ok -or -not (Invoke-Element $ok)) { Close-Fenetre $fenetre; return 'NON|bouton OK introuvable, rien n''est enregistre' }
    # Relu apres coup : Windows a bien garde le choix
    Start-Sleep 2
    $cases = @(Get-CasesMessages); $reste = @($cases | Where-Object { Test-Coche $_ })
    if ($cases) { Close-Fenetre $cases[0].Fenetre }
    if (-not $cases) { return "NON|$($avant.Count) cases decochees, relecture impossible" }
    if ($reste) { return "NON|encore coches : $(@($reste | ForEach-Object Nom) -join ', ')" }
    return "OK|Toutes les cases sont decochees ($($cases.Count))"
}

# ------------------------------------------------------------------ Compte Office
$programmesConnexion = 'WINWORD', 'Microsoft.AAD.BrokerPlugin', 'ApplicationFrameHost', 'msedgewebview2'
function Connect-Compte([string]$Adresse, [string]$MotDePasse, [int]$Secondes = 420) {
    $word = Join-Path $env:ProgramFiles 'Microsoft Office\root\Office16\WINWORD.EXE'
    if (-not (Test-Path $word)) { return 'NON|Word n''est pas installe' }
    $dejaOuverts = @(Get-Process WINWORD -ErrorAction SilentlyContinue | ForEach-Object Id)
    Start-Process explorer.exe -ArgumentList "`"$word`""      # par l'explorateur : Word s'ouvre sans les droits d'administrateur
    $debut = Get-Date; $adresseMise = $null; $envoi = $null; $clic = $null; $clics = 0; $demande = $false; $resultat = ''
    while (-not $resultat) {
        Start-Sleep -Milliseconds 1200
        if (Test-McieCompteOffice $Adresse) { Start-Sleep 10; $resultat = 'OK|Connecte'; break }   # le temps qu'Office prenne sa licence
        $ecoule = ((Get-Date) - $debut).TotalSeconds
        if ($ecoule -gt $Secondes) { $resultat = $(if ($envoi) { 'NON|validation non terminee (double authentification ?)' } elseif ($adresseMise) { 'NON|la page du mot de passe n''est pas arrivee' } else { 'NON|la fenetre de connexion ne s''est pas ouverte' }); break }
        if (-not $adresseMise -and $ecoule -gt 150) { $resultat = 'NON|la fenetre de connexion ne s''est pas ouverte'; break }
        $tous = @(Get-Elements $programmesConnexion 'Edit', 'Button', 'Hyperlink' | Where-Object Actif)
        $secret = @($tous | Where-Object { $_.Genre -eq 'Edit' -and $_.Secret })[0]
        # Dans Word, seul le champ de la page de Microsoft compte : la zone de recherche est aussi un champ
        $mail = @($tous | Where-Object { $_.Genre -eq 'Edit' -and -not $_.Secret -and ($_.Id -in 'i0116', 'usernameEntry' -or $_.Programme -in 'Microsoft.AAD.BrokerPlugin', 'msedgewebview2') })[0]
        $suite = { param($Champ) @($tous | Where-Object { $_.Fenetre -eq $Champ.Fenetre -and $_.Genre -eq 'Button' -and ($_.Id -eq 'idSIButton9' -or $_.Nom -match '^(Suivant|Se connecter|Connexion|Next|Sign in)$') } | Sort-Object { $_.Id -ne 'idSIButton9' })[0] }
        if ($secret) {
            if ($envoi) {   # une seule tentative : pas de compte bloque par des essais repetes
                if (((Get-Date) - $envoi).TotalSeconds -gt 12) { $resultat = 'NON|mot de passe refuse par Microsoft' }
                continue
            }
            $bouton = & $suite $secret
            if (-not $bouton -or -not (Set-Texte $secret $MotDePasse)) { if ($ecoule -gt 90) { $resultat = 'NON|champ du mot de passe non rempli' }; continue }
            Start-Sleep -Milliseconds 400
            [void](Invoke-Element $bouton); $envoi = Get-Date; $MotDePasse = ''
            continue
        }
        if ($envoi) {
            # Apres le mot de passe : ce compte pour Office seulement, le PC du client n'est pas rattache a une entreprise
            $non = @($tous | Where-Object { $_.Programme -ne 'WINWORD' -and $_.Nom -match '^(Non,.*application|No,.*app)|(cette application uniquement|this app only)$' })[0]
            if (-not $non) { $non = @($tous | Where-Object { $_.Programme -ne 'WINWORD' -and $_.Genre -eq 'Button' -and $_.Nom -match '^(Terminé|Done)$' })[0] }
            if ($non) { [void](Invoke-Element $non); Start-Sleep 2; continue }
            if (-not $demande -and ((Get-Date) - $envoi).TotalSeconds -gt 25) { $demande = $true; 'ATTENTE' | Set-Content $McieAttenteCompte -Encoding ASCII }
            continue
        }
        if ($mail) {
            if ($adresseMise -and ((Get-Date) - $adresseMise).TotalSeconds -lt 20) { continue }
            if ($adresseMise) { $resultat = 'NON|adresse refusee par Microsoft'; continue }
            $bouton = & $suite $mail
            if (-not $bouton -or -not (Set-Texte $mail $Adresse)) { if ($ecoule -gt 90) { $resultat = 'NON|champ de l''adresse non rempli' }; continue }
            Start-Sleep -Milliseconds 400
            [void](Invoke-Element $bouton); $adresseMise = Get-Date
            continue
        }
        # Pas encore la page de Microsoft : bouton « Se connecter » de Word
        if (-not $adresseMise -and $clics -lt 4 -and (-not $clic -or ((Get-Date) - $clic).TotalSeconds -gt 12)) {
            $b = @($tous | Where-Object { $_.Programme -eq 'WINWORD' -and $_.Genre -ne 'Edit' -and $_.Nom -match '^(Se connecter|Connexion|Sign in)' })[0]
            if ($b) { [void](Invoke-Element $b); $clic = Get-Date; $clics++ }
        }
    }
    # Word ouvert ici est referme ; la fenetre de Microsoft avec lui
    Get-Process WINWORD -ErrorAction SilentlyContinue | Where-Object { $dejaOuverts -notcontains $_.Id } | Stop-Process -Force -ErrorAction SilentlyContinue
    return $resultat
}

if (-not $Action) { return }   # charge par les tests
try {
    Initialize-Ecran
    if ($Action -eq 'Messages') { Disable-Messages }
    else {
        $mdp = Read-McieMotCompte   # lu une fois : le fichier est efface aussitot
        if (-not $mdp) { 'NON|mot de passe non saisi' } else { Connect-Compte $Adresse $mdp }
    }
} catch { "NON|$_" }
