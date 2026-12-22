// Arret force de la creation, demande par le bouton « Forcer l'arrêt » de MCIE-CLE. Compile par Creer-Cle.ps1 (C# 5).
// Le logiciel n'a pas les droits administrateur, il ne peut donc pas arreter le script lui-meme : il ecrit forcer.txt, et le script
// s'arrete seul, meme au milieu d'une longue etape de Windows. Rien d'autre que cette creation n'est arrete.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

public static class McieArret
{
    const int Delai = 6000;                                     // temps laisse au script pour s'arreter proprement et faire le menage

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Fiche
    {
        public uint Taille, Usage, Numero; public IntPtr Tas; public uint Module, Fils, Parent; public int Priorite; public uint Options;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Nom;
    }
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint options, uint numero);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, EntryPoint = "Process32FirstW")] static extern bool Premier(IntPtr liste, ref Fiche f);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, EntryPoint = "Process32NextW")] static extern bool Suivant(IntPtr liste, ref Fiche f);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    // A appeler une fois au debut de la creation. dossier : celui de suivi.txt
    public static void Surveiller(string dossier)
    {
        string demande = Path.Combine(dossier, "forcer.txt");
        var t = new Thread(() =>
        {
            while (!File.Exists(demande)) Thread.Sleep(400);
            ArreterEnfants();                                   // si le script attendait l'un d'eux, il reprend la main et s'arrete proprement
            Thread.Sleep(Delai);
            ArreterEnfants();
            Process.GetCurrentProcess().Kill();
        });
        t.IsBackground = true; t.Start();
    }

    // Programme -> programme qui l'a lance
    static Dictionary<int, int> Parents()
    {
        var r = new Dictionary<int, int>();
        var liste = CreateToolhelp32Snapshot(2, 0);
        if (liste == new IntPtr(-1)) return r;
        try
        {
            var f = new Fiche(); f.Taille = (uint)Marshal.SizeOf(typeof(Fiche));
            for (bool ok = Premier(liste, ref f); ok; ok = Suivant(liste, ref f)) r[(int)f.Numero] = (int)f.Parent;
        }
        finally { CloseHandle(liste); }
        return r;
    }

    // Programmes lances par la creation (curl, dism, expand, tar, Office...) et les leurs
    static void ArreterEnfants()
    {
        try
        {
            var parents = Parents();
            using (var moi = Process.GetCurrentProcess()) ArreterEnfants(parents, moi.Id, moi.StartTime, 0);
        }
        catch { }
    }
    static void ArreterEnfants(Dictionary<int, int> parents, int parent, DateTime debut, int niveau)
    {
        if (niveau > 8) return;
        foreach (var p in parents)
        {
            if (p.Value != parent || p.Key == parent) continue;
            try
            {
                using (var enfant = Process.GetProcessById(p.Key))
                {
                    var ne = enfant.StartTime;
                    if (ne < debut) continue;                   // Windows redonne les numeros : celui-ci appartenait a un autre programme
                    var nom = enfant.ProcessName.ToLowerInvariant();
                    if (nom == "conhost") continue;             // se ferme seul
                    if (nom == "wimserv") continue;             // tient l'image Windows ouverte : la prochaine creation la referme proprement
                    enfant.Kill();
                    ArreterEnfants(parents, p.Key, ne, niveau + 1);
                }
            }
            catch { }                                           // deja termine
        }
    }
}
