# Range les icones du bureau en bas a gauche, en carre (4 lignes au plus) :
#   cles Pro : Ce PC, Documents, Telechargements, Corbeille ; puis Office ; puis tout le reste.
#   cles Famille : Ce PC, Documents, Telechargements, Corbeille ; puis Acrobat, Chrome, Outlook, VLC ; puis Word, Excel, PowerPoint ; puis AnyDesk et le reste.
#   LibreOffice : Writer, Calc et Impress prennent la place de Word, Excel et PowerPoint, et l'icone blanche LibreOffice celle d'Outlook.
#   Aide MCIE : seul, tout en haut a droite de l'ecran.
# Peut etre relance a tout moment depuis la session de l'utilisateur.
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
    void Items(); void GetSelectionMarkedItem(); void GetFocusedItem(); void GetItemPosition();
    void GetSpacing(ref McPoint p);
    void GetDefaultSpacing(); void GetAutoArrange(); void SelectItem();
    void SelectAndPositionItems(uint n, [MarshalAs(UnmanagedType.LPArray)] IntPtr[] pidl, [MarshalAs(UnmanagedType.LPArray)] McPoint[] pos, uint options);
    void SetGroupBy(); void GetGroupBy(); void SetViewProperty(); void GetViewProperty(); void SetTileViewProperties(); void SetExtendedTileViewProperties(); void SetText();
    void SetCurrentFolderFlags(uint masque, uint valeurs);
    void GetCurrentFolderFlags(); void GetSortColumnCount(); void SetSortColumns(); void GetSortColumns();
    void GetItem(int i, ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}
[ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMcShellItem { void BindToHandler(); void GetParent(); void GetDisplayName(uint forme, [MarshalAs(UnmanagedType.LPWStr)] out string nom); }

public static class McieIcones
{
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("ole32.dll")] static extern void CoTaskMemFree(IntPtr p);

    // Place de chaque icone (colonne, ligne) : groupes cote a cote, 4 lignes au plus par colonne
    // voulus : un texte par groupe, noms separes par « | » (premier groupe : nom exact ; les autres : debut du nom).
    // Un nom plus precis passe devant : « LibreOffice Writer » n'est pas pris par « LibreOffice ».
    // Les icones restantes, par ordre alphabetique, completent le groupe marque « + », sinon forment un groupe a droite.
    public static Dictionary<string, McPoint> Grille(IList<string> noms, string[] voulus, out int lignes)
    {
        var groupes = new List<List<string>>(); var libres = new List<string>(noms); List<string> fin = null;
        for (int k = 0; k < voulus.Length; k++)
        {
            var g = new List<string>();
            foreach (string m in voulus[k].TrimStart('+').Split('|')) foreach (string n in libres.ToArray()) if (k == 0 ? Meme(n, m) : Commence(n, m) && !PlusPrecis(n, m, voulus)) { g.Add(n); libres.Remove(n); }
            groupes.Add(g); if (voulus[k].StartsWith("+")) fin = g;
        }
        libres.Sort(StringComparer.CurrentCultureIgnoreCase);
        if (fin != null) fin.AddRange(libres); else groupes.Add(libres);
        lignes = 1;
        foreach (var g in groupes) lignes = Math.Max(lignes, Math.Min(4, g.Count));
        var places = new Dictionary<string, McPoint>(); int col = 0;
        foreach (var g in groupes)
        {
            for (int i = 0; i < g.Count; i++) places[g[i]] = new McPoint { X = col + i / 4, Y = i % 4 };
            col += (g.Count + 3) / 4;
        }
        return places;
    }
    static bool PlusPrecis(string n, string m, string[] voulus) { foreach (string g in voulus) foreach (string p in g.TrimStart('+').Split('|')) if (p.Length > m.Length && Commence(n, p)) return true; return false; }
    static bool Meme(string a, string b) { return string.Equals(a, b, StringComparison.CurrentCultureIgnoreCase); }
    static bool Commence(string a, string b) { return Meme(a, b) || a.StartsWith(b + " ", StringComparison.CurrentCultureIgnoreCase); }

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
        Guid service = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837"), iidBrowser = typeof(IMcShellBrowser).GUID, iidItem = typeof(IMcShellItem).GUID;
        object o, v; ((IMcServiceProvider)bureau).QueryService(ref service, ref iidBrowser, out o);
        ((IMcShellBrowser)o).QueryActiveShellView(out v);
        var vue = (IMcFolderView2)v;
        vue.SetCurrentFolderFlags(1 | 4, 4);   // reorganisation automatique : non ; aligner sur la grille : oui
        int nb; vue.ItemCount(2, out nb);
        var noms = new List<string>(); var indices = new Dictionary<string, int>();
        for (int i = 0; i < nb; i++)
        {
            object it; string nom; vue.GetItem(i, ref iidItem, out it); ((IMcShellItem)it).GetDisplayName(0, out nom);
            if (nom.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase)) nom = nom.Substring(0, nom.Length - 4);
            while (indices.ContainsKey(nom)) nom += " ";
            noms.Add(nom); indices[nom] = i;
        }
        string seul = noms.Find(n => Meme(n, coin)); if (seul != null) noms.Remove(seul);
        int lignes; var places = Grille(noms, voulus, out lignes);
        var pas = new McPoint(); vue.GetSpacing(ref pas);
        var zone = Screen.PrimaryScreen.WorkingArea; var tout = SystemInformation.VirtualScreen;
        int haut = Math.Max(0, zone.Height / pas.Y - lignes);
        // Deux passages : une icone deja posee sur la place voulue peut en deplacer une autre
        for (int passe = 0; passe < 2; passe++)
        {
            if (seul != null) Poser(vue, indices[seul], HautDroite(zone, tout, pas));
            foreach (var p in places) Poser(vue, indices[p.Key], new McPoint { X = zone.Left - tout.Left + p.Value.X * pas.X, Y = zone.Top - tout.Top + (haut + p.Value.Y) * pas.Y });
        }
        ((IMcShellView)v).SaveViewState();
        return nb + " icones, " + lignes + " lignes";
    }
}
'@
$voulus = if ((Get-McieConfig).EDITION -eq 'Famille') {
    'Ce PC|Documents|Téléchargements|Corbeille', 'Adobe|Google Chrome|Outlook|LibreOffice|VLC', 'Word|LibreOffice Writer|Excel|LibreOffice Calc|PowerPoint|LibreOffice Impress|OneNote|Publisher', '+AnyDesk'
} else { 'Ce PC|Documents|Téléchargements|Corbeille', 'Word|LibreOffice Writer|Excel|LibreOffice Calc|PowerPoint|LibreOffice Impress|Outlook|LibreOffice|OneNote|Publisher' }
for ($i = 1; $i -le 5; $i++) {
    try { Write-McieLog "Icones du bureau rangees : $([McieIcones]::Ranger($voulus, 'Aide MCIE'))" OK; break }
    catch { Write-McieLog "Rangement des icones (essai $i) : $_" ERREUR; Start-Sleep 5 }   # l'explorateur vient peut-etre de redemarrer
}
