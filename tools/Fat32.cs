// Formatage FAT32 d'un volume de plus de 32 Go (Windows refuse de le faire au-dela), et relecture de la cle. Compile par Creer-Cle.ps1 (C# 5).
// Structure ecrite d'apres la specification FAT de Microsoft (fatgen103) : secteurs reserves, deux tables, dossier racine.
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;

public static class McieFat32
{
    const int Secteur = 512, ParCluster = 64;                   // clusters de 32 Ko, acceptes par tous les BIOS et UEFI

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFile(string nom, uint acces, uint partage, IntPtr securite, uint creation, uint options, IntPtr modele);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, IntPtr entree, int tailleEntree, IntPtr sortie, int tailleSortie, out int rendu, IntPtr zero);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool FlushFileBuffers(SafeFileHandle h);
    const uint Verrouiller = 0x00090018, Liberer = 0x0009001C, Demonter = 0x00090020;

    // lettre : volume deja cree, vide. octets et debut : taille et position de la partition sur le disque
    public static void Formater(char lettre, long octets, long debut, string nom)
    {
        using (var h = CreateFile(@"\\.\" + lettre + ":", 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero))
        {
            if (h.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
            int n;
            bool verrou = false;
            for (int i = 0; i < 20 && !verrou; i++)             // l'explorateur ou l'antivirus lit parfois le volume juste apres sa creation
            {
                verrou = DeviceIoControl(h, Verrouiller, IntPtr.Zero, 0, IntPtr.Zero, 0, out n, IntPtr.Zero);
                if (!verrou) System.Threading.Thread.Sleep(500);
            }
            if (!verrou) throw new Win32Exception(Marshal.GetLastWin32Error());
            using (var s = new FileStream(h, FileAccess.ReadWrite, Secteur))
            {
                Ecrire(s, octets, debut, nom, unchecked((uint)DateTime.Now.Ticks));
                s.Flush();
                if (!DeviceIoControl(h, Demonter, IntPtr.Zero, 0, IntPtr.Zero, 0, out n, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error());
                DeviceIoControl(h, Liberer, IntPtr.Zero, 0, IntPtr.Zero, 0, out n, IntPtr.Zero);
            }
        }
    }

    // Tout est ecrit pour de bon, puis Windows oublie ce qu'il a garde en memoire : la lecture suivante vient de la cle elle-meme.
    // false : un autre programme lit la cle, elle n'a pas pu etre relachee (tout est ecrit quand meme).
    public static bool Relacher(char lettre)
    {
        using (var h = CreateFile(@"\\.\" + lettre + ":", 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero))
        {
            if (h.IsInvalid) return false;
            int n;
            FlushFileBuffers(h);
            for (int i = 0; i < 12; i++)
            {
                if (DeviceIoControl(h, Verrouiller, IntPtr.Zero, 0, IntPtr.Zero, 0, out n, IntPtr.Zero))
                {
                    bool fait = DeviceIoControl(h, Demonter, IntPtr.Zero, 0, IntPtr.Zero, 0, out n, IntPtr.Zero);
                    DeviceIoControl(h, Liberer, IntPtr.Zero, 0, IntPtr.Zero, 0, out n, IntPtr.Zero);
                    return fait;
                }
                System.Threading.Thread.Sleep(500);
            }
            return false;
        }
    }

    // Contenu compare octet par octet. Une erreur de lecture compte comme une difference.
    public static bool Identiques(string original, string copie)
    {
        using (var c = new McieComparaison(original, copie)) { while (c.Suite()) { } return c.Pareil; }
    }

    public static void Ecrire(Stream s, long octets, long debut, string nom, uint numero)
    {
        long total = octets / Secteur;
        if (total > uint.MaxValue) throw new ArgumentException("volume trop grand pour FAT32");
        // Taille d'une table, puis secteurs reserves completes pour que les fichiers commencent sur un multiple de 1 Mo (vitesse)
        long table = ((total / ParCluster + 2) * 4 + Secteur - 1) / Secteur;
        long reserves = 32 + (2048 - (32 + 2 * table) % 2048) % 2048;
        long donnees = reserves + 2 * table;
        long clusters = (total - donnees) / ParCluster;
        if (clusters < 65525 || clusters > 0x0FFFFFF4) throw new ArgumentException("taille de volume impossible en FAT32");
        var etiquette = Encoding.ASCII.GetBytes(nom.ToUpperInvariant().PadRight(11).Substring(0, 11));

        // Tout ce qui precede les fichiers est mis a zero, dossier racine compris
        var vide = new byte[1024 * 1024];
        s.Seek(0, SeekOrigin.Begin);
        for (long reste = (donnees + ParCluster) * Secteur; reste > 0; reste -= vide.Length) s.Write(vide, 0, (int)Math.Min(reste, vide.Length));

        var b = new byte[Secteur];                              // secteur de demarrage
        b[0] = 0xEB; b[1] = 0x58; b[2] = 0x90;
        Encoding.ASCII.GetBytes("MSDOS5.0").CopyTo(b, 3);
        Mettre(b, 11, Secteur, 2); b[13] = ParCluster; Mettre(b, 14, reserves, 2); b[16] = 2; b[21] = 0xF8;
        Mettre(b, 24, 63, 2); Mettre(b, 26, 255, 2); Mettre(b, 28, debut / Secteur, 4); Mettre(b, 32, total, 4);
        Mettre(b, 36, table, 4); Mettre(b, 44, 2, 4); Mettre(b, 48, 1, 2); Mettre(b, 50, 6, 2);
        b[64] = 0x80; b[66] = 0x29; Mettre(b, 67, numero, 4);
        etiquette.CopyTo(b, 71); Encoding.ASCII.GetBytes("FAT32   ").CopyTo(b, 82);
        b[510] = 0x55; b[511] = 0xAA;

        var f = new byte[Secteur];                              // place libre
        Mettre(f, 0, 0x41615252, 4); Mettre(f, 484, 0x61417272, 4); Mettre(f, 488, clusters - 1, 4); Mettre(f, 492, 3, 4); Mettre(f, 508, 0xAA550000, 4);
        var suite = new byte[Secteur]; suite[510] = 0x55; suite[511] = 0xAA;
        foreach (int copie in new[] { 0, 6 }) { Poser(s, copie, b); Poser(s, copie + 1, f); Poser(s, copie + 2, suite); }

        var t = new byte[Secteur];                              // tables : le cluster 2 est le dossier racine
        Mettre(t, 0, 0x0FFFFFF8, 4); Mettre(t, 4, 0x0FFFFFFF, 4); Mettre(t, 8, 0x0FFFFFFF, 4);
        Poser(s, reserves, t); Poser(s, reserves + table, t);

        var racine = new byte[Secteur];                         // nom de la cle
        etiquette.CopyTo(racine, 0); racine[11] = 0x08;
        var d = DateTime.Now;
        Mettre(racine, 22, d.Hour << 11 | d.Minute << 5 | d.Second / 2, 2); Mettre(racine, 24, (d.Year - 1980) << 9 | d.Month << 5 | d.Day, 2);
        Poser(s, donnees, racine);
    }
    static void Poser(Stream s, long secteur, byte[] b) { s.Seek(secteur * Secteur, SeekOrigin.Begin); s.Write(b, 0, b.Length); }
    static void Mettre(byte[] b, int ou, long valeur, int octets) { for (int i = 0; i < octets; i++) b[ou + i] = (byte)(valeur >> (8 * i)); }
}

// Comparaison de deux fichiers, morceau par morceau pour que la barre d'avancement suive. Les deux sont lus en meme temps : la duree est celle de la cle.
public sealed class McieComparaison : IDisposable
{
    const int Taille = 4 << 20;
    byte[] x, y;
    FileStream a, b;
    public bool Pareil { get; private set; }                    // valable une fois que Suite a rendu false
    public long Lu { get; private set; }

    public McieComparaison(string original, string copie)
    {
        try
        {
            a = Ouvrir(original); b = Ouvrir(copie);
            Pareil = a.Length == b.Length;
            x = new byte[Math.Min(Taille, a.Length + 1)]; y = new byte[x.Length];
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
    static FileStream Ouvrir(string f) { return new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.Read, 4096, FileOptions.SequentialScan); }

    // true : ce morceau est identique, il en reste. false : fini, ou difference trouvee
    public bool Suite()
    {
        if (!Pareil) return false;
        var cle = Task.Factory.StartNew(() => Remplir(b, y));
        int n = Remplir(a, x), m = cle.Result;
        Pareil = n >= 0 && n == m;
        for (int i = 0; Pareil && i < n; i++) if (x[i] != y[i]) Pareil = false;
        if (Pareil) Lu += n;
        return Pareil && n == x.Length;
    }
    // -1 : lecture impossible
    static int Remplir(Stream s, byte[] t)
    {
        try { int fait = 0, n; while (fait < t.Length && (n = s.Read(t, fait, t.Length - fait)) > 0) fait += n; return fait; }
        catch (IOException) { return -1; }
        catch (UnauthorizedAccessException) { return -1; }
    }
    public void Dispose() { if (a != null) a.Dispose(); if (b != null) b.Dispose(); }
}
