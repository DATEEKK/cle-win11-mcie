# Tests du materiel par le technicien, juste apres la fenetre PowerShell (cles Pro et Famille, pas la mise a niveau) : haut-parleurs,
# casque et camera. Une page avec les trois tests : un bouton fait le son (ou ouvre la camera), le technicien valide ou signale un probleme.
# Rien n'est decide a sa place : sans reponse (bouton « Passer les tests » ou croix), le test est note « passe ». Resultat dans Logs\tests-materiel.ini, repris par Verify.ps1
# (jamais une erreur : un probleme de son ou de camera est une ATTENTION dans le rapport). Lance par PostInstall.ps1 en -STA.
param([string]$Sortie = 'C:\MCIE\Logs\tests-materiel.ini')
$ErrorActionPreference = 'Stop'
# Page qui ne s'ouvre pas (erreur) : la raison va dans le rapport, au lieu d'un simple « Test passe »
trap {
    $msg = "$_" -replace '[\r\n=]+', ' '
    try { [IO.File]::WriteAllLines($Sortie, [string[]]@('HAUTPARLEURS=PASSE', 'CASQUE=PASSE', 'CAMERA=PASSE', "ERREUR=$msg", "DATE=$(Get-Date -Format 'dd/MM/yyyy HH:mm')"), (New-Object Text.UTF8Encoding $false)) } catch { }
    exit 1
}
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
try { Add-Type -Namespace Mcie -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'; [void][Mcie.Dpi]::SetProcessDPIAware() } catch { }
try { Add-Type -Namespace Mcie -Name Fenetre -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c); [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);' } catch { }
[Windows.Forms.Application]::EnableVisualStyles()

# Son de test fabrique ici (aucun fichier de Windows necessaire) : une note a gauche, puis a droite, puis des deux cotes
function New-SonTest {
    $taux = 44100; $parti = [int]($taux * 0.7); $blanc = [int]($taux * 0.15); $n = 3 * $parti + 2 * $blanc
    $ms = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $ms
    $w.Write([Text.Encoding]::ASCII.GetBytes('RIFF')); $w.Write([int](36 + $n * 4)); $w.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
    $w.Write([int]16); $w.Write([int16]1); $w.Write([int16]2); $w.Write([int]$taux); $w.Write([int]($taux * 4)); $w.Write([int16]4); $w.Write([int16]16)
    $w.Write([Text.Encoding]::ASCII.GetBytes('data')); $w.Write([int]($n * 4))
    foreach ($cote in 'G', 'pause', 'D', 'pause', 'GD') {
        if ($cote -eq 'pause') { for ($i = 0; $i -lt $blanc; $i++) { $w.Write([int16]0); $w.Write([int16]0) }; continue }
        for ($i = 0; $i -lt $parti; $i++) {
            $env = [Math]::Min(1.0, [Math]::Min($i, $parti - $i) / 2000.0)   # sans claquement au debut et a la fin
            $v = [int16](9000 * $env * [Math]::Sin(2 * [Math]::PI * 660 * $i / $taux))
            $w.Write([int16]$(if ($cote -match 'G') { $v } else { 0 })); $w.Write([int16]$(if ($cote -match 'D') { $v } else { 0 }))
        }
    }
    $w.Flush(); $ms.Position = 0; return $ms
}
$son = $null
function Start-Son { try { if ($script:son) { $script:son.Stop() }; $script:son = New-Object Media.SoundPlayer (New-SonTest); $script:son.Play() } catch { [void][Windows.Forms.MessageBox]::Show("Le son n'a pas pu etre joue : $_", 'Tests MCIE') } }

$camera = try { @(Get-CimInstance Win32_PnPEntity -Filter "PNPClass='Camera' OR PNPClass='Image'" -OperationTimeoutSec 20 -ErrorAction Stop | Where-Object { $_.Status -eq 'OK' }).Count } catch { -1 }

$fond = [Drawing.Color]::FromArgb(16, 28, 52); $carte = [Drawing.Color]::FromArgb(28, 44, 76); $texte = [Drawing.Color]::White
$gris = [Drawing.Color]::FromArgb(176, 190, 214); $vert = [Drawing.Color]::FromArgb(46, 160, 90); $rouge = [Drawing.Color]::FromArgb(196, 64, 64); $bleu = [Drawing.Color]::FromArgb(52, 120, 246)
$f = New-Object Windows.Forms.Form
$f.Text = 'Tests du son et de la caméra - MCIE'; $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
$f.TopMost = $true; $f.BackColor = $fond; $f.ForeColor = $texte; $f.Font = New-Object Drawing.Font('Segoe UI', 10.5); $f.AutoScaleMode = 'Dpi'
$f.ClientSize = New-Object Drawing.Size(720, 600)
$titre = New-Object Windows.Forms.Label; $titre.Text = 'Tests du son et de la caméra'; $titre.Font = New-Object Drawing.Font('Segoe UI Semibold', 18)
$titre.SetBounds(28, 18, 660, 40); $f.Controls.Add($titre)
$sous = New-Object Windows.Forms.Label; $sous.Text = 'Faites chaque test, puis validez-le. L''installation reprend ensuite toute seule.'; $sous.ForeColor = $gris
$sous.SetBounds(30, 60, 660, 24); $f.Controls.Add($sous)

$reponses = [ordered]@{ HAUTPARLEURS = ''; CASQUE = ''; CAMERA = '' }
$terminer = New-Object Windows.Forms.Button
function Update-Fin { $terminer.Enabled = -not @($reponses.Values | Where-Object { -not $_ }).Count }
# Pas de parametre $Texte : PowerShell ne distingue pas les majuscules, il cacherait la couleur $texte (page en erreur, vu le 31/12)
function New-Bouton([string]$Mot, [Drawing.Color]$Couleur, [int]$X, [int]$Y, [int]$L) {
    $b = New-Object Windows.Forms.Button; $b.Text = $Mot; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.BackColor = $Couleur; $b.ForeColor = $texte
    $b.SetBounds($X, $Y, $L, 36); $b.Cursor = [Windows.Forms.Cursors]::Hand; return $b
}
# Une carte par test : titre, consigne, bouton d'action, puis « OK » / « Probleme » (et « Pas de camera » pour la camera)
function Add-Test([string]$Cle, [int]$Y, [string]$Nom, [string]$Consigne, [string]$Action, [scriptblock]$Faire, [string[]]$Choix) {
    $p = New-Object Windows.Forms.Panel; $p.BackColor = $carte; $p.SetBounds(28, $Y, 664, 140); $f.Controls.Add($p)
    $t = New-Object Windows.Forms.Label; $t.Text = $Nom; $t.Font = New-Object Drawing.Font('Segoe UI Semibold', 13); $t.SetBounds(18, 12, 440, 28); $p.Controls.Add($t)
    $etat = New-Object Windows.Forms.Label; $etat.Text = 'À faire'; $etat.ForeColor = $gris; $etat.TextAlign = 'MiddleRight'; $etat.SetBounds(460, 12, 186, 28); $p.Controls.Add($etat)
    $c = New-Object Windows.Forms.Label; $c.Text = $Consigne; $c.ForeColor = $gris; $c.SetBounds(18, 42, 630, 42); $p.Controls.Add($c)
    $a = New-Bouton $Action $bleu 18 90 200; $a.Add_Click($Faire); $p.Controls.Add($a)
    $x = 646
    foreach ($ch in @($Choix)[($Choix.Count - 1)..0]) {
        $valeur, $libelle = $ch -split '\|', 2
        $l = [Math]::Max(110, 24 + [Windows.Forms.TextRenderer]::MeasureText($libelle, $f.Font).Width); $x -= $l
        $b = New-Bouton $libelle $(if ($valeur -eq 'OK') { $vert } elseif ($valeur -eq 'NON') { $rouge } else { [Drawing.Color]::FromArgb(70, 86, 118) }) $x 90 $l
        $b.Tag = @{ Cle = $Cle; Valeur = $valeur; Libelle = $libelle; Etat = $etat }
        $b.Add_Click({ $i = $this.Tag; $reponses[$i.Cle] = $i.Valeur; $i.Etat.Text = $i.Libelle; $i.Etat.ForeColor = $(if ($i.Valeur -eq 'OK') { [Drawing.Color]::FromArgb(110, 220, 150) } elseif ($i.Valeur -eq 'NON') { [Drawing.Color]::FromArgb(255, 130, 130) } else { $gris }); Update-Fin })
        $p.Controls.Add($b); $x -= 10
    }
}
Add-Test 'HAUTPARLEURS' 100 'Haut-parleurs du PC' 'Débranchez tout casque, puis cliquez sur « Jouer le son » : une note à gauche, puis à droite, puis des deux côtés.' 'Jouer le son' { Start-Son } @('OK|Le son est bon', 'NON|Problème')
Add-Test 'CASQUE' 252 'Casque' 'Branchez un casque (prise jack ou USB), puis cliquez sur « Jouer le son » : la note doit sortir dans le casque, à gauche puis à droite.' 'Jouer le son' { Start-Son } @('OK|Le son est bon', 'NON|Problème', 'SANS|Pas de casque')
$consigneCam = if ($camera -eq 0) { 'Aucune caméra détectée sur ce PC. Si le PC en a une, vérifiez son bouton ou son volet, ou le BIOS.' } else { 'Cliquez sur « Ouvrir la caméra » : l''image doit apparaître dans l''application Caméra. Fermez-la ensuite.' }
Add-Test 'CAMERA' 404 'Caméra' $consigneCam 'Ouvrir la caméra' {
    try { Start-Process 'microsoft.windows.camera:' -ErrorAction Stop } catch { [void][Windows.Forms.MessageBox]::Show("L'application Caméra ne s'ouvre pas : $_", 'Tests MCIE') }
} @('OK|L''image est bonne', 'NON|Problème', 'ABSENTE|Pas de caméra')

$passer = New-Bouton 'Passer les tests' ([Drawing.Color]::FromArgb(70, 86, 118)) 28 552 160; $f.Controls.Add($passer)
$passer.Add_Click({ foreach ($k in @($reponses.Keys)) { if (-not $reponses[$k]) { $reponses[$k] = 'PASSE' } }; $f.Close() })
$terminer.Text = 'Valider et continuer'; $terminer.FlatStyle = 'Flat'; $terminer.FlatAppearance.BorderSize = 0; $terminer.BackColor = $vert; $terminer.ForeColor = $texte
$terminer.SetBounds(472, 552, 220, 36); $terminer.Enabled = $false; $terminer.Add_Click({ $f.Close() }); $f.Controls.Add($terminer)
# Fenetre fermee par la croix : ce qui n'a pas ete valide est note « passe »
$f.Add_FormClosing({ foreach ($k in @($reponses.Keys)) { if (-not $reponses[$k]) { $reponses[$k] = 'PASSE' } } })
# Lance par PostInstall.ps1 avec -WindowStyle Hidden : Windows cache la premiere fenetre affichee par le programme. Avec ShowDialog, la fenetre
# cachee se fermait aussitot et les trois tests etaient notes « passe » sans avoir ete vus (Acer de Val, 31/12). La page est donc ouverte sans
# ShowDialog, remontree si elle est cachee, et gardee devant le bandeau de l'ecran de progression jusqu'a ce que le technicien la ferme.
$garde = New-Object Windows.Forms.Timer; $garde.Interval = 1000
$garde.Add_Tick({
    try {
        if (-not $f.IsHandleCreated -or $f.IsDisposed) { return }
        if ($f.WindowState -eq 'Minimized') { $f.WindowState = 'Normal' }
        if (-not [Mcie.Fenetre]::IsWindowVisible($f.Handle)) { [void][Mcie.Fenetre]::ShowWindow($f.Handle, 5); [void][Mcie.Fenetre]::SetForegroundWindow($f.Handle) }
        if (-not $f.TopMost) { $f.TopMost = $true }
    } catch { }
})
$f.Add_Shown({ $f.Activate() })
$f.Add_FormClosed({ $garde.Stop() })
$garde.Start()
[Windows.Forms.Application]::Run($f)
try { if ($son) { $son.Stop() } } catch { }
$lignes = @($reponses.Keys | ForEach-Object { "$_=$($reponses[$_])" }) + "CAMERA_DETECTEE=$camera" + "DATE=$(Get-Date -Format 'dd/MM/yyyy HH:mm')"
[IO.File]::WriteAllLines($Sortie, [string[]]$lignes, (New-Object Text.UTF8Encoding $false))
