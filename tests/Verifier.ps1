# Verifications automatiques du depot, sans toucher a un disque ni a une cle. Lance a chaque envoi sur GitHub (.github\workflows\verifications.yml),
# sur un vrai Windows, et a la main : powershell -ExecutionPolicy Bypass -File tests\Verifier.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$script:ko = 0
function Resultat([string]$Nom, [string[]]$Erreurs) {
    if (-not $Erreurs) { Write-Host "OK   $Nom" -ForegroundColor Green; return }
    $script:ko += $Erreurs.Count
    foreach ($e in $Erreurs) { Write-Host "KO   $Nom : $e" -ForegroundColor Red; if ($env:GITHUB_ACTIONS) { Write-Host "::error title=$Nom::$e" } }
}
function Lire([string]$Chemin) { [IO.File]::ReadAllText((Join-Path $repo ($Chemin -replace '\\', [IO.Path]::DirectorySeparatorChar))) }
function Lignes([string]$Chemin) { @((Lire $Chemin) -split "`r?`n" | Where-Object { $_ -and $_ -notmatch '^\s*#' }) }
$fichiers = @(Get-ChildItem $repo -Recurse -File -Force | Where-Object { $_.FullName -notmatch '[\\/](\.git|cache|travail|CLE|VM-TEST|VM-HYPERV|out|prive)[\\/]' })

# Scripts : lisibles par Windows PowerShell 5.1 (sans BOM, il lirait mal les accents)
Resultat 'Scripts PowerShell sans erreur de syntaxe' @(foreach ($f in $fichiers | Where-Object Extension -eq '.ps1') {
    $err = $null; [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$err)
    foreach ($e in $err) { "$($f.Name) ligne $($e.Extent.StartLineNumber) : $($e.Message)" }
})
# Une fonction ecrite dans un "if" n'existe pas quand ce "if" est saute : l'appeler plus loin echouerait, par exemple apres un redemarrage
Resultat 'Fonctions toujours definies avant leur appel' @(foreach ($f in $fichiers | Where-Object { $_.Extension -eq '.ps1' -and $_.FullName -match '[\\/](MCIE|tools)[\\/]' }) {
    $arbre = [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
    $fonctions = @($arbre.FindAll({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] }, $true))
    $appels = @($arbre.FindAll({ param($x) $x -is [Management.Automation.Language.CommandAst] }, $true))
    foreach ($d in $fonctions) {
        $si = $null; $p = $d.Parent
        while ($p -and $p -isnot [Management.Automation.Language.FunctionDefinitionAst]) { if ($p -is [Management.Automation.Language.IfStatementAst]) { $si = $p }; $p = $p.Parent }
        if (-not $si -or $p -or @($fonctions | Where-Object { $_.Name -eq $d.Name }).Count -gt 1) { continue }
        foreach ($a in $appels) { if ($a.GetCommandName() -eq $d.Name -and ($a.Extent.StartOffset -lt $si.Extent.StartOffset -or $a.Extent.StartOffset -gt $si.Extent.EndOffset)) { "$($f.Name) ligne $($a.Extent.StartLineNumber) : $($d.Name) n'est definie que dans le bloc de la ligne $($si.Extent.StartLineNumber)" } }
    }
})
Resultat 'Accents lisibles par Windows' @(foreach ($f in $fichiers | Where-Object { $_.Extension -in '.ps1', '.cs' }) {
    $o = [IO.File]::ReadAllBytes($f.FullName)
    if (-not ($o.Length -ge 3 -and $o[0] -eq 0xEF -and $o[1] -eq 0xBB -and $o[2] -eq 0xBF) -and @($o | Where-Object { $_ -gt 127 } | Select-Object -First 1).Count) { "$($f.Name) : accents sans marque UTF-8" }
})
Resultat 'Fichiers de commandes au format de Windows' @(foreach ($f in $fichiers | Where-Object { $_.Extension -in '.cmd', '.bat' }) {
    $t = [IO.File]::ReadAllText($f.FullName)
    if ($t -match '[^\x00-\x7F]') { "$($f.Name) : caracteres accentues" }
    if ($t -match '(?<!\r)\n') { "$($f.Name) : fins de ligne Linux" }
    # Etiquette appelee mais absente : la fenetre se fermerait sans rien dire
    $etiquettes = @([regex]::Matches($t, '(?m)^\s*(?:echo\s+)?:(\w[\w-]*)') | ForEach-Object { $_.Groups[1].Value })
    foreach ($m in [regex]::Matches($t, '(?im)\b(?:goto\s+:?|call\s+:)([A-Za-z_][\w-]*)')) { if ($m.Groups[1].Value -ne 'eof' -and $m.Groups[1].Value -notin $etiquettes) { "$($f.Name) : etiquette $($m.Groups[1].Value) absente" } }
})
Resultat 'Fichiers XML valides' @(foreach ($f in $fichiers | Where-Object Extension -eq '.xml') { try { $x = New-Object Xml.XmlDocument; $x.Load($f.FullName) } catch { "$($f.Name) : $($_.Exception.Message)" } })

# Listes lues par la creation de la cle
Resultat 'Liste des pilotes' @(
    $vus = @{}
    foreach ($l in Lignes 'MCIE\pilotes.txt') {
        $c = $l.Split(';')
        if ($c.Count -ne 4) { "$l : 4 colonnes attendues"; continue }
        if ($c[0] -notin 'Stockage', 'Wifi', 'Reseau', 'Divers', 'Video') { "$($c[1]) : categorie $($c[0]) inconnue" }
        if ($c[2] -notmatch '^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}(&REV_[0-9A-F]{2})?|USB\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}|NVIDIA|AMD)$') { "$($c[1]) : numero de puce $($c[2]) mal ecrit" }
        foreach ($q in "nom $($c[0]) $($c[1])", "puce $($c[2]) $(if ($c[2] -in 'NVIDIA', 'AMD') { $c[1] })") { if ($vus[$q]) { "$q en double" }; $vus[$q] = $true }
        if ($c[2] -notin 'NVIDIA', 'AMD') { try { [void][regex]$c[3] } catch { "$($c[1]) : mot attendu illisible" } }
    }
)
Resultat 'Liste des logiciels' @(foreach ($l in Lignes 'MCIE\apps.txt') { $c = $l.Split(';'); if ($c.Count -lt 7 -or $c[0] -notmatch '^\d+$' -or $c[2] -notin 'fichier', 'winget', 'bitdefender') { "$l : ligne mal ecrite" } })
Resultat 'Fichiers indispensables' @('autounattend.xml', 'CREER-CLE.bat', 'HISTORIQUE.md', 'appli\version.txt', 'appli\MCIE-CLE.exe', 'appli\MCIE-CLE-Setup.exe', 'appli\MISE-A-NIVEAU-WIN11.exe',
    'MCIE\config.ini', 'MCIE\WinPE\Ask.cmd', 'MCIE\WinPE\mcie-boot.cmd', 'MCIE\WinPE\MCIE-Demarrage.exe', 'MCIE\Aide\maj.txt', 'MCIE\Aide\MCIE-Aide.exe', 'MCIE\Aide\MCIE-Aide-Setup.exe',
    'MCIE\Scripts\PostInstall.ps1', 'MCIE\Scripts\Specialize.ps1', 'MCIE\Scripts\Verify.ps1', 'MCIE\Scripts\Common.ps1' | Where-Object { -not (Test-Path (Join-Path $repo ($_ -replace '\\', [IO.Path]::DirectorySeparatorChar))) } | ForEach-Object { "$_ absent" })
Resultat 'Historique des trois blocs' @(foreach ($p in 'Pro', 'Famille', 'Mise à niveau') { if ((Lire 'HISTORIQUE.md') -notmatch "(?m)^## $p\s*$") { "partie $p absente" } })
Resultat 'Version du logiciel' @(
    $source = [regex]::Match((Lire 'tools\app\McieCle.cs'), 'AssemblyVersion\("(\d+\.\d+\.\d+)').Groups[1].Value
    $publiee = (Lire 'appli\version.txt').Trim()
    if ($source -ne $publiee) { "source $source, version publiee $publiee" }
)
# Le depot est public
$secrets = 'ghp_[A-Za-z0-9]{20}', 'github_pat_[A-Za-z0-9_]{20}', '-----BEGIN [A-Z ]*PRIVATE KEY', '(?m)^\s*(WIFI_MDP|MDP_ADMIN2|CLE_WINDOWS|CLE_OFFICE2021|LIEN_BITDEFENDER\w*|GLPI_SERVEUR)[ \t]*=[ \t]*[^\s#;$''")]'
Resultat 'Aucun secret dans le depot' @(foreach ($f in $fichiers | Where-Object { $_.Extension -in '.ps1', '.cs', '.c', '.ini', '.txt', '.md', '.xml', '.cmd', '.bat', '.sh', '.py', '.nsi', '.yml' -and $_.Name -notin 'Verifier.ps1', 'config-prive.ini' }) {
    $t = [IO.File]::ReadAllText($f.FullName); foreach ($s in $secrets) { if ($t -cmatch $s) { "$($f.Name) : ressemble a $($s.Substring(0, [Math]::Min(18, $s.Length)))" } }
})

# Sous Windows : les logiciels se compilent avec le compilateur fourni avec Windows, comme l'ecran de progression sur le PC du client
$csc = "$env:WINDIR" + '\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if ($env:WINDIR -and (Test-Path $csc)) {
    $sortie = Join-Path ([IO.Path]::GetTempPath()) "mcie-verif-$PID"; New-Item -ItemType Directory -Force $sortie | Out-Null
    $r = '/r:System.Windows.Forms.dll', '/r:System.Drawing.dll', '/r:System.Management.dll', '/r:System.Security.dll', '/r:System.Xml.dll'
    foreach ($a in @('MCIE-CLE', 'tools\app\*.cs', 'MCIE\Scripts\Verre.cs'), @('MCIE-Aide', 'tools\aide\*.cs', 'tools\app\Socle.cs', 'MCIE\Scripts\Verre.cs'), @('MISE-A-NIVEAU', 'tools\miseaniveau\*.cs', 'tools\app\Socle.cs', 'MCIE\Scripts\Verre.cs')) {
        $texte = & $csc /nologo /target:winexe "/out:$sortie\$($a[0]).exe" $r ($a[1..9] | Where-Object { $_ } | ForEach-Object { Join-Path $repo $_ })
        Resultat "Compilation de $($a[0])" @(if ($LASTEXITCODE) { $texte | Where-Object { $_ -match 'error' } })
    }
    foreach ($f in @('tools\Fat32.cs', ''), @('tools\Arret.cs', ''), @('MCIE\Scripts\Verre.cs', 'MCIE\Scripts\Progression.cs')) {
        $err = @(); $sources = @($f | Where-Object { $_ } | ForEach-Object { Join-Path $repo $_ })
        try { Add-Type -IgnoreWarnings -ReferencedAssemblies System.Windows.Forms, System.Drawing -Path $sources } catch { $err = @("$($_.Exception.Message)") }
        Resultat "Compilation de $($f -join ' ')" $err
    }
    Remove-Item $sortie -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:ko) { Write-Host "`n$script:ko probleme(s)" -ForegroundColor Red; exit 1 }
Write-Host "`nTout est bon." -ForegroundColor Green
