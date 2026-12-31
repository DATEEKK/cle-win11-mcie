# Range les icones du bureau en bas a gauche, en carre (4 lignes au plus) :
#   Ce PC, Documents, Telechargements, Corbeille ; puis Acrobat, Chrome, Outlook, VLC ; puis Word, Excel, PowerPoint ; puis AnyDesk et le reste.
#   LibreOffice : Writer, Calc et Impress prennent la place de Word, Excel et PowerPoint, et l'icone blanche LibreOffice celle d'Outlook.
#   Aide MCIE (cles Pro) : seul, tout en haut a droite de l'ecran.
# Peut etre relance a tout moment depuis la session de l'utilisateur : meme resultat a chaque fois. Les icones en double (meme logiciel ou meme
# dossier sous deux noms, ou aux deux bureaux) sont d'abord retirees, pour qu'il n'en reste qu'une (Remove-McieDoublonsBureau, Common.ps1).
# Mise a niveau d'un PC client (MiseANiveau.ps1, PostInstall.ps1) : les icones du client ne sont jamais deplacees ni retirees.
#   -Releve <fichier> : sous Windows 10, avant la migration, ecrit le nom et le chemin des icones du client (rien n'est deplace).
#   -Avant <fichier>  : a la fin, seules les icones ajoutees depuis ce releve sont rangees, en bas a gauche, sur des places libres.
param([string]$Releve, [string]$Avant)
. "$PSScriptRoot\Common.ps1"
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;

[StructLayout(LayoutKind.Sequential)] public struct McPoint { public int X, Y; }

[ComImport, Guid("85CB6900-4D95-11CF-960C-0080C7F4EE85"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
interface IMcShellWindows
{
    int Count { get; }
    [return: MarshalAs(UnmanagedType.IDispatch)] object Item(object index);
    [return: MarshalAs(UnmanagedType.IUnknown)] object NewEnum();
    void Register([MarshalAs(UnmanagedType.IDispatch)] object d, int hwnd, int classe, out int cookie);
    void RegisterPending(int fil, ref object lieu, ref object racine, int classe, out int cookie);
    void Revoke(int cookie);
    void OnNavigate(int cookie, ref object lieu);
    void OnActivated(int cookie, [MarshalAs(UnmanagedType.VariantBool)] bool actif);
    [return: MarshalAs(UnmanagedType.IDispatch)] object FindWindowSW(ref object lieu, ref object racine, int classe, out int hwnd, int options);
}
[ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMcServiceProvider { void QueryService(ref Guid service, ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o); }

// Les methodes non utilisees ne sont la que pour garder l'ordre de l'interface COM.
[ComImport, Guid("000214E2-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMcShellBrowser
{
    void GetWindow(); void ContextSensitiveHelp(); void InsertMenusSB(); void SetMenuSB(); void RemoveMenusSB(); void SetStatusTextSB();
    void EnableModelessSB(); void TranslateAcceleratorSB(); void BrowseObject(); void GetViewStateStream(); void GetControlWindow(); void SendControlMsg();
    void QueryActiveShellView([MarshalAs(UnmanagedType.IUnknown)] out object vue);
}
[ComImport, Guid("000214E3-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMcShellView
{
    void GetWindow(); void ContextSensitiveHelp(); void TranslateAccelerator(); void EnableModeless(); void UIActivate(); void Refresh();
    void CreateViewWindow(); void DestroyViewWindow(); void GetCurrentInfo(); void AddPropertySheetPages(); void SaveViewState();
}
[ComImport, Guid("1AF3A467-214F-4298-908E-06B03E0B39F9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMcFolderView2
{
    void GetCurrentViewMode(); void SetCurrentViewMode(); void GetFolder();
    void Item(int i, out IntPtr pidl);
    void ItemCount(uint quoi, out int n);
    void Items(); void GetSelectionMarkedItem(); void GetFocusedItem();
    void GetItemPosition(IntPtr pidl, out McPoint pos);
    void GetSpacing(ref McPoint p);
    void GetDefaultSpacing(); void GetAutoArrange(); void SelectItem();
    void SelectAndPositionItems(uint n, [MarshalAs(UnmanagedType.LPArray)] IntPtr[] pidl, [MarshalAs(UnmanagedType.LPArray)] McPoint[] pos, uint options);
    void SetGroupBy(); void GetGroupBy(); void SetViewProperty(); void GetViewProperty(); void SetTileViewProperties(); void SetExtendedTileViewProperties(); void SetText();
    void SetCurrentFolderFlags(uint masque, uint valeurs);
    void GetCurrentFolderFlags(out uint valeurs); void GetSortColumnCount(); void SetSortColumns(); void GetSortColumns();
    void GetItem(int i, ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}
[ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMcShellItem { void BindToHandler(); void GetParent(); void GetDisplayName(uint forme, [MarshalAs(UnmanagedType.LPWStr)] out string nom); }

public static class McieIcones
{
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("ole32.dll")] static extern void CoTaskMemFree(IntPtr p);

    // Place de chaque icone (colonne, ligne) : groupes cote a cote, 4 lignes au plus par colonne
    // voulus : un texte par groupe, une place par nom, separes par « | » (premier groupe : nom exact ; les autres : debut du nom).
    // « / » : noms pour la meme place (« Outlook/LibreOffice »). Une seule icone par place : une seconde (« Outlook 2016 » gardee chez le client,
    // « Acrobat Reader DC » a cote d'« Adobe Acrobat ») va avec le reste, elle ne fait pas deborder la colonne. La premiere vue gagne (Trier :
    // icones de Windows, puis bureau Public). Un nom plus precis passe devant : « LibreOffice Writer » n'est pas pris par « LibreOffice ».
    // Les icones restantes, par ordre alphabetique, completent le groupe marque « + », sinon forment un groupe a droite.
    public static Dictionary<string, McPoint> Grille(IList<string> noms, string[] voulus, out int lignes) { return Grille(noms, voulus, 0, 0, out lignes); }
    // colonnesMax, lignesMax : taille de l'ecran en cases (0 : sans limite). Trop d'icones pour tenir sur 4 lignes (bureau recopie d'un ancien PC
    // sur un petit ecran) : les colonnes du dernier groupe montent plus haut, alignees en bas, au lieu de sortir de l'ecran a droite.
    // Ligne negative : au-dessus des 4 lignes du bas.
    public static Dictionary<string, McPoint> Grille(IList<string> noms, string[] voulus, int colonnesMax, int lignesMax, out int lignes)
    {
        var groupes = new List<List<string>>(); var libres = new List<string>(noms); List<string> fin = null;
        for (int k = 0; k < voulus.Length; k++)
        {
            var g = new List<string>();
            foreach (string place in voulus[k].TrimStart('+').Split('|'))
            {
                bool prise = false;   // premier groupe : le nom exact d'abord, puis « Ce PC - Raccourci » (raccourci du client garde, icone de Windows masquee)
                foreach (string m in place.Split('/')) for (int passe = 0; passe < (k == 0 ? 2 : 1); passe++) foreach (string n in libres.ToArray())
                    if (!prise && (k == 0 ? Meme(passe == 0 ? n : SansRaccourci(n), m) : Commence(n, m) && !PlusPrecis(n, m, voulus))) { g.Add(n); libres.Remove(n); prise = !voulus[k].StartsWith("+"); }
            }
            groupes.Add(g); if (voulus[k].StartsWith("+")) fin = g;
        }
        libres.Sort(StringComparer.CurrentCultureIgnoreCase);
        if (fin != null) fin.AddRange(libres); else groupes.Add(libres);
        lignes = 1;
        foreach (var g in groupes) lignes = Math.Max(lignes, Math.Min(4, g.Count));
        var places = new Dictionary<string, McPoint>(); int col = 0;
        foreach (var g in groupes)
        {
            int h = 4;
            if (g == groupes[groupes.Count - 1] && colonnesMax > 0 && col + (g.Count + 3) / 4 > colonnesMax)
            {
                int dispo = Math.Max(1, colonnesMax - col);
                h = Math.Max(4, (g.Count + dispo - 1) / dispo);
                if (lignesMax > 0) h = Math.Max(4, Math.Min(h, lignesMax));
            }
            for (int i = 0; i < g.Count; i++) places[g[i]] = new McPoint { X = col + i / h, Y = h > 4 ? lignes - h + i % h : i % 4 };
            col += (g.Count + h - 1) / h;
        }
        return places;
    }
    static bool PlusPrecis(string n, string m, string[] voulus) { foreach (string g in voulus) foreach (string p in g.TrimStart('+').Split('|', '/')) if (p.Length > m.Length && Commence(n, p)) return true; return false; }
    static bool Meme(string a, string b) { return string.Equals(a, b, StringComparison.CurrentCultureIgnoreCase); }
    static string SansRaccourci(string n)
    {
        foreach (string s in new[] { " - Raccourci", " - Shortcut" }) { int i = n.IndexOf(s, StringComparison.CurrentCultureIgnoreCase); if (i > 0) return n.Substring(0, i); }
        return n;
    }
    // « Microsoft Excel », « Microsoft Outlook » (raccourcis d'un ancien Office, gardes chez le client) vont a la place d'Excel et d'Outlook
    static bool Commence(string a, string b)
    {
        if (a.StartsWith("Microsoft ", StringComparison.CurrentCultureIgnoreCase) && !b.StartsWith("Microsoft ", StringComparison.CurrentCultureIgnoreCase)) a = a.Substring(10);
        return Meme(a, b) || a.StartsWith(b + " ", StringComparison.CurrentCultureIgnoreCase);
    }

    static void Poser(IMcFolderView2 vue, int i, McPoint pos)
    {
        IntPtr pidl; vue.Item(i, out pidl);
        try { vue.SelectAndPositionItems(1, new[] { pidl }, new[] { pos }, 0x80); }
        finally { CoTaskMemFree(pidl); }
    }
    // Derniere colonne entiere de la grille, premiere ligne
    public static McPoint HautDroite(System.Drawing.Rectangle zone, System.Drawing.Rectangle tout, McPoint pas)
    {
        return new McPoint { X = zone.Left - tout.Left + Math.Max(0, zone.Width / pas.X - 1) * pas.X, Y = zone.Top - tout.Top };
    }

    public static string Ranger(string[] voulus, string coin)
    {
        try { SetProcessDPIAware(); } catch { }
        var fenetres = (IMcShellWindows)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("9BA05972-F6A8-11CF-A442-00A0C90A8F39")));
        object lieu = 0, racine = null; int hwnd;
        object bureau = fenetres.FindWindowSW(ref lieu, ref racine, 8, out hwnd, 1);
        if (bureau == null) throw new Exception("bureau introuvable");
        Guid service = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837"), iidBrowser = typeof(IMcShellBrowser).GUID;
        object o, v; ((IMcServiceProvider)bureau).QueryService(ref service, ref iidBrowser, out o);
        ((IMcShellBrowser)o).QueryActiveShellView(out v);
        var vue = (IMcFolderView2)v;
        var icones = LireAJour(vue, v); int nb = icones.Count;
        vue.SetCurrentFolderFlags(1 | 4, 4);   // reorganisation automatique : non ; aligner sur la grille : oui
        var noms = new List<string>(); var indices = new Dictionary<string, int>();
        foreach (var x in icones) { noms.Add(x.Unique); indices[x.Unique] = x.Index; }
        string seul = noms.Find(n => Meme(n, coin)); if (seul != null) noms.Remove(seul);
        var pas = new McPoint(); vue.GetSpacing(ref pas);
        if (pas.X <= 0 || pas.Y <= 0) throw new Exception("espacement du bureau illisible");
        var zone = Screen.PrimaryScreen.WorkingArea; var tout = SystemInformation.VirtualScreen;
        int lignes; var places = Grille(noms, voulus, zone.Width / pas.X - (seul != null ? 1 : 0), zone.Height / pas.Y, out lignes);
        int haut = Math.Max(0, zone.Height / pas.Y - lignes);
        // Deux passages : une icone deja posee sur la place voulue peut en deplacer une autre
        for (int passe = 0; passe < 2; passe++)
        {
            if (seul != null) Poser(vue, indices[seul], HautDroite(zone, tout, pas));
            foreach (var p in places) Poser(vue, indices[p.Key], new McPoint { X = zone.Left - tout.Left + p.Value.X * pas.X, Y = zone.Top - tout.Top + (haut + p.Value.Y) * pas.Y });
        }
        ((IMcShellView)v).SaveViewState(); Rafraichir(v);
        return nb + " icones, " + lignes + " lignes";
    }

    // ---- Mise a niveau d'un PC client : ses icones restent ou il les a mises
    static IMcFolderView2 Bureau(out object v)
    {
        var fenetres = (IMcShellWindows)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("9BA05972-F6A8-11CF-A442-00A0C90A8F39")));
        object lieu = 0, racine = null; int hwnd;
        object bureau = fenetres.FindWindowSW(ref lieu, ref racine, 8, out hwnd, 1);
        if (bureau == null) throw new Exception("bureau introuvable");
        Guid service = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837"), iidBrowser = typeof(IMcShellBrowser).GUID;
        object o; ((IMcServiceProvider)bureau).QueryService(ref service, ref iidBrowser, out o);
        ((IMcShellBrowser)o).QueryActiveShellView(out v);
        return (IMcFolderView2)v;
    }
    // Icones du bureau dans un ordre fixe (icones systeme, bureau Public, bureau de l'utilisateur, puis par chemin) : le rangement donne toujours
    // le meme resultat. Un fichier deja efface (doublon retire) que l'Explorateur montre encore est laisse de cote. Deux icones au meme nom :
    // la seconde est rangee sous « nom~2 », elle ne prend pas la place de la premiere dans sa colonne.
    public class McIcone { public int Index; public string Nom, Chemin, Unique; }
    static List<McIcone> Lire(IMcFolderView2 vue)
    {
        Guid iidItem = typeof(IMcShellItem).GUID; int nb; vue.ItemCount(2, out nb);
        var l = new List<McIcone>();
        for (int i = 0; i < nb; i++)
        {
            object it; string nom, chemin = ""; vue.GetItem(i, ref iidItem, out it); var si = (IMcShellItem)it;
            si.GetDisplayName(0, out nom);
            if (nom.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase)) nom = nom.Substring(0, nom.Length - 4);
            try { si.GetDisplayName(0x80028000, out chemin); } catch { }   // chemin du fichier, ou ::{...} pour Ce PC, la Corbeille...
            if (chemin == null) chemin = "";
            if (Efface(chemin)) continue;
            if (Masquee(chemin)) { masquees = true; continue; }
            l.Add(new McIcone { Index = i, Nom = nom, Chemin = chemin });
        }
        Trier(l, Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory));
        return l;
    }
    // Fichier du bureau deja efface. Seulement un chemin « C:\... » : Ce PC et la Corbeille (« ::{...} », deux-points aussi en 2e position)
    // etaient pris pour des fichiers effaces et n'etaient plus ranges (vu par Val le 31/12 : restes en haut a gauche)
    public static bool Efface(string chemin)
    {
        return chemin.Length > 2 && char.IsLetter(chemin[0]) && chemin[1] == ':' && !System.IO.File.Exists(chemin) && !System.IO.Directory.Exists(chemin);
    }
    // Icone de Windows qui vient d'etre masquee (Ce PC en double d'un raccourci du client, Remove-McieDoublonsBureau) : l'Explorateur la montre
    // encore. Elle ne prend pas la place du raccourci, et la vue est rafraichie avant de ranger pour qu'elle disparaisse et laisse sa case libre
    static bool masquees;
    static List<McIcone> LireAJour(IMcFolderView2 vue, object v)
    {
        masquees = false; var l = Lire(vue);
        if (!masquees) return l;
        try { ((IMcShellView)v).Refresh(); } catch { return l; }
        for (int k = 0; k < 10 && masquees; k++) { System.Threading.Thread.Sleep(500); masquees = false; l = Lire(vue); }
        return l;
    }
    static bool Masquee(string chemin)
    {
        if (!chemin.StartsWith("::{")) return false;
        try
        {
            using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel"))
            { object v = k == null ? null : k.GetValue(chemin.Substring(2)); return v is int && (int)v == 1; }
        }
        catch { return false; }
    }
    static void Rafraichir(object v) { if (masquees) try { ((IMcShellView)v).Refresh(); } catch { } }
    public static void Trier(List<McIcone> l, string bureauPublic)
    {
        l.Sort((a, b) => { int r = Rang(a.Chemin, bureauPublic).CompareTo(Rang(b.Chemin, bureauPublic)); return r != 0 ? r : string.Compare(a.Chemin, b.Chemin, StringComparison.OrdinalIgnoreCase); });
        var vus = new Dictionary<string, bool>(StringComparer.CurrentCultureIgnoreCase);   // pas de HashSet : Add-Type ne reference pas System.Core
        foreach (var x in l) { x.Unique = x.Nom; for (int k = 2; vus.ContainsKey(x.Unique); k++) x.Unique = x.Nom + "~" + k; vus[x.Unique] = true; }
    }
    static int Rang(string chemin, string bureauPublic)
    {
        if (chemin.StartsWith("::")) return 0;
        return bureauPublic != "" && chemin.StartsWith(bureauPublic.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase) ? 1 : 2;
    }
    // Releve du bureau du client : « nom<tabulation>chemin » par icone
    public static string[] Noms()
    {
        object v; var vue = Bureau(out v);
        var l = new List<string>(); foreach (var x in Lire(vue)) l.Add(x.Nom + "\t" + x.Chemin);
        return l.ToArray();
    }
    // Icones du client d'apres le releve : par leur chemin ; par leur nom si ce chemin n'est plus au bureau (ou ancien releve, sans chemin)
    public static bool[] Anciennes(IList<McIcone> icones, string[] avant)
    {
        var ici = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase); foreach (var x in icones) ici[x.Chemin] = true;
        var chemins = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase); var noms = new Dictionary<string, bool>(StringComparer.CurrentCultureIgnoreCase);
        foreach (string a in avant)
        {
            int t = a.IndexOf('\t'); string chemin = t < 0 ? "" : a.Substring(t + 1).Trim(), nom = (t < 0 ? a : a.Substring(0, t)).Trim();
            if (chemin != "" && ici.ContainsKey(chemin)) chemins[chemin] = true; else if (nom != "") noms[nom] = true;
        }
        var r = new bool[icones.Count];
        for (int i = 0; i < icones.Count; i++) r[i] = chemins.ContainsKey(icones[i].Chemin) || noms.ContainsKey(icones[i].Nom.Trim());
        return r;
    }
    // Places libres pour le groupe : aucune icone du client sur ces cases (a 3/4 de case pres, la grille peut etre un peu decalee).
    // Decale vers la droite s'il le faut ; -1 s'il n'y a pas la place
    public static int Decalage(ICollection<McPoint> places, ICollection<McPoint> occupees, McPoint origine, McPoint pas, int largeur)
    {
        int colonnes = 0; foreach (var p in places) colonnes = Math.Max(colonnes, p.X + 1);
        for (int decal = 0; decal + colonnes <= largeur; decal++)
        {
            bool libre = true;
            foreach (var p in places) foreach (var o in occupees)
                if (Math.Abs(o.X - (origine.X + (decal + p.X) * pas.X)) * 4 < pas.X * 3 && Math.Abs(o.Y - (origine.Y + p.Y * pas.Y)) * 4 < pas.Y * 3) libre = false;
            if (libre) return decal;
        }
        return -1;
    }
    // Range seulement les icones absentes du releve. Rien n'est fait si le client a choisi « Reorganisation automatique », et le groupe ne va
    // que sur des places ou il n'y a aucune icone du client (decale vers la droite s'il le faut, sinon laisse ou Windows l'a mis).
    public static string RangerNouveaux(string[] voulus, string[] avant)
    {
        try { SetProcessDPIAware(); } catch { }
        object v; var vue = Bureau(out v);
        uint drapeaux; vue.GetCurrentFolderFlags(out drapeaux);
        if ((drapeaux & 1) != 0) return "reorganisation automatique choisie par le client : rien deplace";
        var icones = LireAJour(vue, v); int nb = icones.Count; var anciennes = Anciennes(icones, avant);
        var nouveaux = new List<string>(); var indices = new Dictionary<string, int>(); var occupees = new List<McPoint>();
        for (int k = 0; k < nb; k++)
        {
            if (anciennes[k])
            {
                IntPtr pidl; vue.Item(icones[k].Index, out pidl);
                try { McPoint p; vue.GetItemPosition(pidl, out p); occupees.Add(p); } finally { CoTaskMemFree(pidl); }
                continue;
            }
            nouveaux.Add(icones[k].Unique); indices[icones[k].Unique] = icones[k].Index;
        }
        if (nouveaux.Count == 0) return "aucune icone ajoutee";
        int lignes; var places = Grille(nouveaux, voulus, out lignes);
        var pas = new McPoint(); vue.GetSpacing(ref pas);
        if (pas.X <= 0 || pas.Y <= 0) return "espacement du bureau illisible : rien deplace";
        var zone = Screen.PrimaryScreen.WorkingArea; var tout = SystemInformation.VirtualScreen;
        var origine = new McPoint { X = zone.Left - tout.Left, Y = zone.Top - tout.Top + Math.Max(0, zone.Height / pas.Y - lignes) * pas.Y };
        int decal = Decalage(places.Values, occupees, origine, pas, zone.Width / pas.X);
        if (decal < 0) return "pas de place libre en bas a gauche : icones ajoutees laissees ou Windows les a mises, celles du client en place";
        for (int passe = 0; passe < 2; passe++)
            foreach (var p in places) Poser(vue, indices[p.Key], new McPoint { X = origine.X + (decal + p.Value.X) * pas.X, Y = origine.Y + p.Value.Y * pas.Y });
        ((IMcShellView)v).SaveViewState(); Rafraichir(v);
        return nouveaux.Count + " icone(s) ajoutee(s) rangee(s)" + (decal > 0 ? ", decalees de " + decal + " colonne(s) pour laisser celles du client" : "") + " ; " + (nb - nouveaux.Count) + " du client laissee(s) en place";
    }
}
'@
$voulus = 'Ce PC|Documents|Téléchargements|Corbeille', 'Adobe Acrobat/Acrobat|Google Chrome|Outlook/LibreOffice|VLC', 'Word/LibreOffice Writer|Excel/LibreOffice Calc|PowerPoint/LibreOffice Impress|OneNote|Publisher', '+AnyDesk'
# Mise a niveau rangee sans -Avant (apres une coupure, ou a la main) : meme regle, d'apres le releve fait sous Windows 10 ; sans releve, rien ne bouge
if (-not $Releve -and -not $Avant -and ((Get-McieAnswers).MODE -eq 'MISEANIVEAU' -or (Test-Path -LiteralPath (Join-Path $McieLogs 'bureau-avant.txt')))) {
    $Avant = Join-Path $McieLogs 'bureau-avant.txt'
    if (-not (Test-Path -LiteralPath $Avant)) { Write-McieLog 'Icones du bureau : mise a niveau sans releve des icones du client, rien n''est deplace'; return }
}
# Une seule icone par logiciel ou dossier, avant de ranger (Common.ps1). Mise a niveau : seulement celles ajoutees en double par l'installation
if (-not $Releve) {
    try { $doublons = Remove-McieDoublonsBureau; if ($doublons) { Write-McieLog "Icones en double retirees du bureau : $doublons" OK } } catch { Write-McieLog "Icones en double : $_" ERREUR }
}
if ($Releve -or $Avant) {
    for ($i = 1; $i -le 5; $i++) {
        try {
            if ($Releve) {
                $noms = [string[]][McieIcones]::Noms()
                # Bureau pas encore pret : une liste vide ferait prendre toutes les icones du client pour des nouvelles
                if (-not $noms.Count -and (Get-ChildItem ([Environment]::GetFolderPath('Desktop')), ([Environment]::GetFolderPath('CommonDesktopDirectory')) -Force -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini')) { throw 'bureau pas encore lu' }
                [IO.File]::WriteAllLines($Releve, $noms, [Text.Encoding]::UTF8); Write-McieLog "Icones du bureau du client relevees avant la mise a niveau : $($noms.Count)" OK
            }
            else { Write-McieLog "Icones du bureau ajoutees : $([McieIcones]::RangerNouveaux($voulus, [IO.File]::ReadAllLines($Avant, [Text.Encoding]::UTF8)))" OK }
            break
        } catch { Write-McieLog "Icones du bureau (essai $i) : $_" ERREUR; Start-Sleep 5 }
    }
    return
}
for ($i = 1; $i -le 5; $i++) {
    try { Write-McieLog "Icones du bureau rangees : $([McieIcones]::Ranger($voulus, 'Aide MCIE'))" OK; break }
    catch { Write-McieLog "Rangement des icones (essai $i) : $_" ERREUR; Start-Sleep 5 }   # l'explorateur vient peut-etre de redemarrer
}
