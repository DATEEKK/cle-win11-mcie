# Ce que Windows ne laisse pas regler autrement qu'a l'ecran : ce script clique a la place du technicien (UI Automation de Microsoft,
# prevue pour les lecteurs d'ecran). Lance a part par PostInstall.ps1, qui l'arrete s'il depasse son temps : rien ne peut bloquer l'installation.
#   -Action Messages : decoche tous les messages de « Sécurité et maintenance » (Windows chiffre leur valeur dans le registre)
#   -Action Chrome   : premier lancement de Chrome : Google a l'ecran de choix du moteur (obligatoire en Europe), puis AdBlock installe et visible
#   -Action Pdf      : choisit Adobe pour les fichiers .pdf dans Parametres > Applications par defaut (Windows protege ce choix)
# Derniere ligne ecrite : OK|detail ou NON|detail. Chaque geste est note dans Logs\interface-<action>.log.
param([ValidateSet('Messages', 'Chrome', 'Pdf')][string]$Action)
. "$PSScriptRoot\Common.ps1"
$journalEcran = Join-Path $McieLogs "interface-$Action.log"
function Write-Geste([string]$Texte) { try { [IO.File]::AppendAllText($journalEcran, ('{0:HH:mm:ss} {1}' -f (Get-Date), $Texte) + "`r`n", [Text.Encoding]::UTF8) } catch { } }

# ------------------------------------------------------------------ Lecture de l'ecran
function Initialize-Ecran {
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms
    if (-not ('McieEcran' -as [type])) {
        Add-Type @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public class McieBouton { public IntPtr Poignee; public string Nom; public bool Case, Actif; }
public static class McieEcran {
    delegate bool Visite(IntPtr h, IntPtr p);
    [StructLayout(LayoutKind.Sequential)] public struct Point { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint quoi);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr i);
    [StructLayout(LayoutKind.Sequential)] public struct Cadre { public int Gauche, Haut, Droite, Bas; }
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, Visite v, IntPtr p);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Cadre c);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint f, uint ms, out IntPtr r);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr apres, int x, int y, int l, int t, uint f);
    // Cases a cocher et boutons classiques contenus dans une fenetre, dans l'ordre de la page
    public static List<McieBouton> Boutons(IntPtr fenetre) {
        var liste = new List<McieBouton>();
        EnumChildWindows(fenetre, (h, p) => {
            var classe = new StringBuilder(64); GetClassName(h, classe, 64);
            if (classe.ToString() != "Button" || !IsWindowVisible(h)) return true;
            var nom = new StringBuilder(256); GetWindowText(h, nom, 256); int genre = GetWindowLong(h, -16) & 0xF;
            liste.Add(new McieBouton { Poignee = h, Nom = nom.ToString(), Case = genre == 2 || genre == 3, Actif = IsWindowEnabled(h) }); return true;
        }, IntPtr.Zero);
        return liste;
    }
    public static bool Coche(IntPtr h) { IntPtr r; SendMessageTimeout(h, 0x00F0, IntPtr.Zero, IntPtr.Zero, 2, 3000, out r); return r == (IntPtr)1; }
    // Clic de souris sur une case ou un bouton : seulement s'il est vraiment visible a cet endroit
    public static bool ClicBouton(IntPtr h) {
        Cadre c; if (!GetWindowRect(h, out c)) return false;
        Point p; p.X = c.Gauche + Math.Min((c.Bas - c.Haut) / 2, (c.Droite - c.Gauche) / 2); p.Y = (c.Haut + c.Bas) / 2;
        return WindowFromPoint(p) == h && Clic(GetAncestor(h, 2), p.X, p.Y);
    }
    // Molette au-dessus de la page, pour amener la suite a l'ecran
    public static void Descendre(IntPtr fenetre, int crans) {
        Cadre c; if (!GetWindowRect(fenetre, out c)) return;
        Point p; p.X = (c.Gauche + c.Droite) / 2; p.Y = (c.Haut + c.Bas) / 2; if (GetAncestor(WindowFromPoint(p), 2) != fenetre) return;
        SetCursorPos(p.X, p.Y); mouse_event(0x0800, 0, 0, unchecked((uint)(-120 * crans)), UIntPtr.Zero);
    }
    // Fenetre voulue, ou boite de dialogue ouverte par elle (page de choix du moteur de Chrome)
    public static bool Contient(IntPtr fenetre, IntPtr h) { return h != IntPtr.Zero && (GetAncestor(h, 2) == fenetre || GetAncestor(h, 3) == fenetre); }
    // Clic seulement si ce point appartient bien a la fenetre voulue
    public static bool Clic(IntPtr fenetre, int x, int y) {
        Point p; p.X = x; p.Y = y; if (!Contient(fenetre, WindowFromPoint(p))) return false;
        SetCursorPos(x, y); System.Threading.Thread.Sleep(60); mouse_event(2, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(40); mouse_event(4, 0, 0, 0, UIntPtr.Zero); return true;
    }
}
'@
    }
    [void][McieEcran]::SetProcessDPIAware()   # memes coordonnees pour la lecture et pour les clics
}
# Fenetres ouvertes d'un programme : par leur classe, ou par leur titre exact. Le bureau et la barre des taches, tres longs a lire,
# ne sont jamais parcourus.
$fenetresParametres = 'titre:Paramètres', 'titre:Settings'
function Get-Fenetres([string[]]$Lesquelles) {
    $ae = [Windows.Automation.AutomationElement]
    foreach ($q in $Lesquelles) {
        $condition = if ($q -like 'titre:*') { New-Object Windows.Automation.PropertyCondition($ae::NameProperty, $q.Substring(6)) } else { New-Object Windows.Automation.PropertyCondition($ae::ClassNameProperty, $q) }
        $ae::RootElement.FindAll([Windows.Automation.TreeScope]::Children, $condition)
    }
}
# Elements de ces genres dans une fenetre, dans l'ordre de l'ecran
function Get-Elements($Fenetre, [string[]]$Genres) {
    $ae = [Windows.Automation.AutomationElement]
    $conditions = @(foreach ($g in $Genres) { New-Object Windows.Automation.PropertyCondition($ae::ControlTypeProperty, [Windows.Automation.ControlType]::$g) })
    $filtre = if ($conditions.Count -gt 1) { New-Object Windows.Automation.OrCondition(, [Windows.Automation.Condition[]]$conditions) } else { $conditions[0] }
    try { $poignee = $Fenetre.Current.NativeWindowHandle; $trouves = $Fenetre.FindAll([Windows.Automation.TreeScope]::Descendants, $filtre) } catch { return }   # fenetre refermee
    foreach ($x in $trouves) {
        try { $c = $x.Current; [pscustomobject]@{ Genre = $c.ControlType.ProgrammaticName -replace '^ControlType\.'; Nom = "$($c.Name)"; Actif = $c.IsEnabled; Fenetre = $poignee; Objet = $x } } catch { }
    }
}
function Get-Motif($Element, [string]$Type) { $m = $null; if ($Element.Objet.TryGetCurrentPattern(("Windows.Automation.$Type" -as [type])::Pattern, [ref]$m)) { $m } }
function Test-Coche($Element) { $m = Get-Motif $Element 'TogglePattern'; [bool]($m -and "$($m.Current.ToggleState)" -eq 'On') }
function Test-Actif($Element) { try { [bool]$Element.Objet.Current.IsEnabled } catch { $false } }
function Show-Fenetre([int]$Poignee) { try { [void][McieEcran]::ShowWindow([IntPtr]$Poignee, 9); [void][McieEcran]::SetForegroundWindow([IntPtr]$Poignee) } catch { } }
function Close-Fenetre($Fenetre) { try { $m = $null; if ($Fenetre.TryGetCurrentPattern([Windows.Automation.WindowPattern]::Pattern, [ref]$m)) { $m.Close() } } catch { } }
# Trois facons d'agir sur un element, de la plus sure a la plus simple : l'action prevue par Windows, la touche Espace, la souris
function Invoke-Commande($Element) {
    foreach ($t in 'TogglePattern', 'InvokePattern', 'SelectionItemPattern', 'ExpandCollapsePattern') {
        $m = Get-Motif $Element $t; if (-not $m) { continue }
        switch ($t) { 'InvokePattern' { $m.Invoke() } 'TogglePattern' { $m.Toggle() } 'SelectionItemPattern' { $m.Select() } 'ExpandCollapsePattern' { $m.Expand() } }
        return $true
    }
    return $false
}
function Send-Espace($Element) {
    Show-Fenetre $Element.Fenetre
    $Element.Objet.SetFocus(); Start-Sleep -Milliseconds 150
    if (-not [McieEcran]::Contient([IntPtr]$Element.Fenetre, [McieEcran]::GetForegroundWindow())) { return $false }   # jamais de touche dans une autre fenetre
    [Windows.Forms.SendKeys]::SendWait(' '); return $true
}
function Send-Clic($Element) {
    Show-Fenetre $Element.Fenetre; Start-Sleep -Milliseconds 150
    $r = $Element.Objet.Current.BoundingRectangle
    if ($r.IsEmpty -or $Element.Objet.Current.IsOffscreen) { return $false }
    return [McieEcran]::Clic([IntPtr]$Element.Fenetre, [int]($r.X + [Math]::Min(12, $r.Width / 2)), [int]($r.Y + $r.Height / 2))
}
$gestes = @(@('action', { param($e) Invoke-Commande $e }), @('Espace', { param($e) Send-Espace $e }), @('souris', { param($e) Send-Clic $e }))
# Agit sur l'element jusqu'a ce que $Fait soit vrai. Renvoie le nom du geste qui a marche, '' sinon.
function Set-Element($Element, [scriptblock]$Fait, [double]$Secondes = 2) {
    foreach ($g in $gestes) {
        try { $envoye = & $g[1] $Element } catch { Write-Geste "$($g[0]) sur « $($Element.Nom) » : $($_.Exception.Message)"; $envoye = $false }
        if (-not $envoye) { continue }
        if (Wait-Pour $Fait $Secondes) { return $g[0] }
    }
    return ''
}
function Wait-Pour([scriptblock]$Fait, [double]$Secondes) {
    $limite = (Get-Date).AddSeconds($Secondes)
    while ($true) { try { $r = & $Fait; if ($r) { return $r } } catch { }; if ((Get-Date) -ge $limite) { return $null }; Start-Sleep -Milliseconds 250 }
}
# En cas d'echec : ce qu'il y avait a l'ecran, pour corriger sans deviner
function Write-Ecran([object[]]$Fenetres) {
    foreach ($f in $Fenetres) {
        try { Write-Geste "Fenetre « $($f.Current.Name) »" } catch { continue }
        foreach ($x in @(Get-Elements $f 'CheckBox', 'RadioButton', 'Button', 'Hyperlink', 'ListItem', 'Text', 'ComboBox', 'Edit') | Select-Object -First 150) { Write-Geste "   $($x.Genre)$(if (-not $x.Actif) { ' (grise)' }) : $($x.Nom)" }
    }
}

# ------------------------------------------------------------------ Messages de « Sécurité et maintenance »
# Les cases de cette page sont des cases Windows classiques, que UI Automation ne presente pas comme telles : elles sont lues directement.
# Windows n'enregistre le choix que s'il vient de vrais clics de souris (vu sur un vrai Windows 11 26H2, le 23/12/2026).
$lienMessages = '^(Modifier les param|Change ).*maintenance'
function Get-PageMessages {
    foreach ($f in Get-Fenetres 'CabinetWClass') {
        try { $h = [IntPtr]$f.Current.NativeWindowHandle } catch { continue }
        $boutons = @([McieEcran]::Boutons($h)); $cases = @($boutons | Where-Object Case)
        if ($cases.Count -ge 5) { return @{ Fenetre = $f; Poignee = $h; Cases = $cases; Ok = $boutons | Where-Object { -not $_.Case -and $_.Nom -eq 'OK' } | Select-Object -First 1 } }
    }
}
function Open-Messages {
    $page = Get-PageMessages; if ($page) { return $page }
    foreach ($essai in 1, 2) {
        $lien = { foreach ($f in Get-Fenetres 'CabinetWClass') { $l = Get-Elements $f 'Hyperlink', 'Button', 'Text' | Where-Object { $_.Nom -match $lienMessages } | Select-Object -First 1; if ($l) { return $l } } }
        $l = & $lien
        if (-not $l) { Start-Process control.exe -ArgumentList '/name Microsoft.ActionCenter'; $l = Wait-Pour $lien 25 }
        if (-not $l) { Write-Geste "Essai $essai : lien vers les messages introuvable"; continue }
        $geste = Set-Element $l { Get-PageMessages } 8
        Write-Geste "Page des messages : $(if ($geste) { "ouverte ($geste)" } else { 'pas ouverte' })"
        $page = Get-PageMessages; if ($page) { Start-Sleep 1; return Get-PageMessages }
    }
}
# Devant tout le reste, en haut de l'ecran et au-dessus du bandeau de progression, qui cacherait le bouton OK
function Set-PlacePage([IntPtr]$Poignee) {
    [void][McieEcran]::ShowWindow($Poignee, 9)
    $z = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $k = [Math]::Max(1, [Windows.Forms.Screen]::PrimaryScreen.Bounds.Height / 1080)
    [void][McieEcran]::SetWindowPos($Poignee, [IntPtr](-1), $z.X, $z.Y, [int][Math]::Min($z.Width, 1100 * $k), [int]($z.Height - 116 * $k), 0x40)
    [void][McieEcran]::SetForegroundWindow($Poignee); Start-Sleep -Milliseconds 700
}
# Clique une case ou un bouton ; s'il n'est pas a l'ecran, fait defiler la page
function Invoke-BoutonPage($Page, $Bouton) {
    foreach ($i in 0..8) {
        if ([McieEcran]::ClicBouton($Bouton.Poignee)) { return $true }
        if ($i -eq 4) { Set-PlacePage $Page.Poignee } else { [McieEcran]::Descendre($Page.Poignee, $(if ($i -lt 4) { 2 } else { -2 })); Start-Sleep -Milliseconds 350 }
    }
    return $false
}
function Disable-Messages {
    foreach ($tour in 1, 2, 3) {
        $page = Open-Messages
        if (-not $page) { Write-Ecran (Get-Fenetres 'CabinetWClass'); return 'NON|la page des messages ne s''est pas ouverte' }
        # Relu dans une nouvelle page a chaque tour : Windows a bien garde le choix. Les cases grisees ne se reglent pas, meme a la main.
        $modifiables = @($page.Cases | Where-Object Actif); $cochees = @($modifiables | Where-Object { [McieEcran]::Coche($_.Poignee) })
        Write-Geste "Tour $tour : $($page.Cases.Count) cases, dont $($modifiables.Count) modifiables et $($cochees.Count) cochees$(if ($cochees) { " : $(@($cochees | ForEach-Object Nom) -join ', ')" })"
        if (-not $cochees) { Close-Fenetre $page.Fenetre; return "OK|Toutes les cases modifiables sont decochees ($($modifiables.Count))" }
        if ($tour -eq 3) { break }
        Set-PlacePage $page.Poignee
        foreach ($c in $cochees) {
            $clic = Invoke-BoutonPage $page $c
            $vide = $clic -and (Wait-Pour { -not [McieEcran]::Coche($c.Poignee) } 2)
            Write-Geste "« $($c.Nom) » : $(if ($vide) { 'decochee' } elseif ($clic) { 'reste cochee apres le clic' } else { 'pas atteinte' })"
        }
        if (-not $page.Ok) { Write-Geste 'Bouton OK introuvable' }
        else {
            $clic = Invoke-BoutonPage $page $page.Ok
            Write-Geste "OK : $(if (-not $clic) { 'pas atteint' } elseif (Wait-Pour { -not (Get-PageMessages) } 6) { 'page refermee' } else { 'sans effet' })"
        }
        foreach ($f in Get-Fenetres 'CabinetWClass') { try { if ($f.Current.NativeWindowHandle -eq [int64]$page.Poignee) { Close-Fenetre $f } } catch { } }
        Start-Sleep 2
    }
    Close-Fenetre $page.Fenetre
    return "NON|encore coches : $(@($cochees | ForEach-Object Nom) -join ', ')"
}

# ------------------------------------------------------------------ Premier lancement de Chrome
# Chrome demande au premier lancement de se connecter, puis (loi europeenne) de choisir un moteur de recherche. MCIE choisit Google ici ;
# le client peut en changer dans les parametres de Chrome. AdBlock s'installe pendant ce temps, s'il y a Internet.
$chromePasser = '^(Rester déconnecté|Utiliser .+ sans compte|Non,? merci|Ignorer|Passer|Pas maintenant|Démarrer .*Chrome|Commencer.*|Stay signed out|Use .+ without an account|No,? thanks|Skip|Not now|Start .*Chrome|Get started)$'
$chromeValider = '^(Définir par défaut|Confirmer|Suivant|Plus|Set as default|Confirm|Next|More)$'
function Get-FenetresChrome { foreach ($f in Get-Fenetres 'Chrome_WidgetWin_1') { try { if ((Get-Process -Id $f.Current.ProcessId).ProcessName -eq 'chrome') { $f } } catch { } } }   # Edge et d'autres ont la meme classe
# Chrome ne donne pas de nom aux boutons de sa page de choix : le nom du moteur est sur la ligne qui contient le bouton
function Get-ChoixGoogle {
    foreach ($f in Get-FenetresChrome) {
        foreach ($x in Get-Elements $f 'RadioButton') {
            $ligne = ''; try { $ligne = "$([Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($x.Objet).Current.Name)" } catch { }
            if ($x.Actif -and ($x.Nom -match '^Google\b' -or $ligne -match '^Google\b')) { $x.Nom = 'Google'; return $x }
        }
    }
}
function Get-ValiderChoix($Radio) {
    $w = [Windows.Automation.TreeWalker]::ControlViewWalker; $page = $w.GetParent($Radio.Objet)
    while ($page -and $page.Current.ControlType -ne [Windows.Automation.ControlType]::Document) { $page = $w.GetParent($page) }
    if (-not $page) { return }
    $b = Wait-Pour { Get-Elements $page 'Button' | Where-Object { $_.Actif -and $_.Nom -match $chromeValider } | Select-Object -First 1 } 3
    if ($b) { $b.Fenetre = $Radio.Fenetre; $b }
}
function Set-Chrome {
    $exe = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe' -ErrorAction SilentlyContinue).'(default)')"
    if (-not $exe -or -not (Test-Path $exe)) { return 'NON|Chrome n''est pas installe' }
    # Ouvert par l'explorateur, donc avec les droits normaux du client : le profil de Chrome lui appartient
    $lien = Join-Path $McieRoot 'premier-lancement.lnk'
    $l = (New-Object -ComObject WScript.Shell).CreateShortcut($lien); $l.TargetPath = $exe; $l.Arguments = '--force-renderer-accessibility'; $l.Save()
    Start-Process explorer.exe -ArgumentList "`"$lien`""
    $elements = { foreach ($f in Get-FenetresChrome) { Get-Elements $f 'Button', 'RadioButton', 'Edit' } }
    $internet = [bool](Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { "$($_.IPv4Connectivity) $($_.IPv6Connectivity)" -match 'Internet' })
    $google = ''; $adblock = $false; $pages = 0; $calme = $null
    $fin = (Get-Date).AddSeconds(110)
    while ((Get-Date) -lt $fin) {
        $tous = @(& $elements)
        $radio = Get-ChoixGoogle
        $bouton = $null
        if ($radio) {
            $pris = { $m = Get-Motif $radio 'SelectionItemPattern'; [bool]($m -and $m.Current.IsSelected) }
            if (-not (& $pris)) { $geste = Set-Element $radio $pris; Write-Geste "Moteur « $($radio.Nom) » : $(if ($geste) { "choisi ($geste)" } else { 'pas confirme' })" }
            # Le bouton de cette page seulement : Chrome propose aussi, ailleurs dans sa fenetre, de devenir le lecteur PDF par defaut
            if (& $pris) { $google = 'choisi'; $bouton = Get-ValiderChoix $radio }
        }
        else { $bouton = $tous | Where-Object { $_.Genre -eq 'Button' -and $_.Actif -and $_.Nom -match $chromePasser } | Select-Object -First 1 }
        if ($bouton) {
            $calme = $null
            if (++$pages -gt 15) { break }   # une page qui ne se ferme pas
            $geste = Set-Element $bouton { -not (Test-Actif $bouton) -or $bouton.Objet.Current.IsOffscreen } 3
            Write-Geste "Bouton « $($bouton.Nom) » : $(if ($geste) { $geste } else { 'sans effet visible' })"
            continue
        }
        $adblock = [bool]($tous | Where-Object { $_.Nom -match 'AdBlock' })
        $ouvert = [bool]($tous | Where-Object { $_.Genre -eq 'Edit' -and $_.Nom -match '^(Barre d.adresse|Address and search)' })
        # Fini : la fenetre normale est la depuis 12 secondes sans rien demander, et AdBlock est en haut (il n'arrive pas sans Internet)
        if (-not $ouvert -or $radio) { $calme = $null } elseif (-not $calme) { $calme = Get-Date }
        if ($calme -and ((Get-Date) - $calme).TotalSeconds -ge 12 -and ($adblock -or -not $internet)) { break }
        Start-Sleep -Milliseconds 700
    }
    $fenetres = @(Get-FenetresChrome)
    if (-not $calme -or ($internet -and -not $adblock)) { Write-Ecran $fenetres }
    foreach ($f in $fenetres) { Close-Fenetre $f }
    Remove-Item $lien -Force -ErrorAction SilentlyContinue
    if (-not $calme) { return 'NON|premier lancement pas termine : ouvrir Chrome et choisir Google' }
    $texte = if ($google) { 'Google choisi comme moteur de recherche' } else { 'Google par defaut (Chrome n''a pas demande de choix)' }
    if ($adblock) { return "OK|$texte, AdBlock visible en haut" }
    if (-not $internet) { return "OK|$texte ; AdBlock s'installera a la premiere connexion a Internet" }
    return "NON|$texte, mais AdBlock n'est pas encore visible (il s'installe seul, ouvrir Chrome pour verifier)"
}

# ------------------------------------------------------------------ Adobe Reader pour les fichiers .pdf
# Parametres > Applications > Applications par defaut > Adobe Acrobat : la ligne .pdf, Adobe dans la liste, puis « Définir par défaut »
$boutonDefaut = '^(Définir par défaut|Définir la valeur par défaut|Set default|OK)$'
function Set-Pdf {
    $voulu = Get-McieProgIdAdobe
    if (-not $voulu) { return 'NON|Adobe Reader n''est pas installe' }
    $fait = { (Get-McieProgId '.pdf') -eq $voulu }
    if (& $fait) { return 'OK|Deja Adobe Reader' }
    $elements = { foreach ($f in Get-Fenetres $fenetresParametres) { Get-Elements $f 'Button', 'ListItem', 'Text', 'ComboBox', 'Hyperlink' } }
    Start-Process "ms-settings:defaultapps?registeredAppMachine=$([Uri]::EscapeDataString((Get-McieNomAdobe)))"
    # La ligne .pdf : un bouton qui porte ce nom, sinon le premier bouton apres le texte « .pdf »
    $trouve = Wait-Pour {
        $tous = @(& $elements); $motif = '(^|[\s,;(])\.pdf($|[\s,;)])'
        $b = $tous | Where-Object { $_.Genre -ne 'Text' -and $_.Actif -and $_.Nom -match $motif } | Select-Object -First 1
        if ($b) { return $b }
        for ($i = 0; $i -lt $tous.Count; $i++) { if ($tous[$i].Genre -eq 'Text' -and $tous[$i].Nom -match $motif) { return $tous[($i + 1)..($i + 6)] | Where-Object { $_ -and $_.Genre -in 'Button', 'ListItem', 'ComboBox' -and $_.Actif } | Select-Object -First 1 } }
    } 25
    if (-not $trouve) { Write-Ecran (Get-Fenetres $fenetresParametres); return 'NON|la ligne .pdf n''est pas apparue dans les Parametres' }
    # Seulement ce qui apparait apres le clic : la page elle-meme contient deja des lignes « Adobe »
    $deja = @(& $elements | Where-Object Genre -eq 'ListItem' | ForEach-Object { $_.Objet.GetRuntimeId() -join '.' })
    $liste = { & $elements | Where-Object { $_.Genre -eq 'ListItem' -and $_.Actif -and $_.Nom -match 'Adobe' -and $deja -notcontains ($_.Objet.GetRuntimeId() -join '.') } | Select-Object -First 1 }
    $geste = Set-Element $trouve { & $liste } 6
    Write-Geste "Ligne « $($trouve.Nom) » : $(if ($geste) { "liste ouverte ($geste)" } else { 'liste pas ouverte' })"
    $adobe = & $liste
    if (-not $adobe) { Write-Ecran (Get-Fenetres $fenetresParametres); return 'NON|Adobe n''est pas dans la liste de Windows' }
    $valider = { & $elements | Where-Object { $_.Genre -eq 'Button' -and $_.Actif -and $_.Nom -match $boutonDefaut } | Select-Object -Last 1 }
    $geste = Set-Element $adobe $valider 3
    $bouton = & $valider
    if ($bouton) { $geste = Set-Element $bouton $fait 6; Write-Geste "« $($bouton.Nom) » : $(if ($geste) { $geste } else { 'sans effet' })" }
    if (Wait-Pour $fait 4) { foreach ($f in Get-Fenetres $fenetresParametres) { Close-Fenetre $f }; return 'OK|Adobe Reader choisi dans les Parametres' }
    Write-Ecran (Get-Fenetres $fenetresParametres)
    return 'NON|Windows n''a pas garde ce choix'
}

if (-not $Action) { return }   # charge par les tests
try {
    Remove-Item $journalEcran -Force -ErrorAction SilentlyContinue
    Initialize-Ecran
    $r = switch ($Action) { 'Messages' { Disable-Messages } 'Chrome' { Set-Chrome } 'Pdf' { Set-Pdf } }
    Write-Geste "$r"; "$r"
} catch { Write-Geste "Erreur : $_ $($_.InvocationInfo.PositionMessage)"; "NON|$_" }
