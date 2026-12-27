// Acces aux fichiers du transfert. Sous Windows : appels directs de Windows, avec les chemins longs (\\?\, plus de 260 caracteres,
// frequents dans les vieux profils) et le privilege de sauvegarde des administrateurs (lit un profil d'un autre PC, dont les droits
// portent sur des comptes qui n'existent pas ici). Sous Linux (essais du depot avec mono) : les classes .NET habituelles.
// Rien n'est jamais ecrit sur l'ancien disque : il est seulement lu.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace Mcie
{
    class Entree
    {
        public string Nom; public bool Dossier; public long Taille; public long Ecrit, Cree; public uint Attributs, Reparse;
        // Raccourci de dossier (jonction, « Ma musique » des vieux profils, lien symbolique) : jamais suivi, il peut boucler ou mener ailleurs
        public bool Lien { get { return (Attributs & 0x400) != 0 && (Reparse == 0xA0000003 || Reparse == 0xA000000C || Reparse == 0x8000001B); } }
        // Fichier OneDrive (ou autre nuage) resté en ligne : rien a lire sur ce disque
        public bool Nuage { get { return (Attributs & (0x400000 | 0x40000 | 0x1000)) != 0; } }
        public DateTime Date { get { try { return DateTime.FromFileTimeUtc(Ecrit).ToLocalTime(); } catch { return DateTime.MinValue; } } }
    }

    static class Fs
    {
        public static readonly bool Windows = Environment.OSVersion.Platform == PlatformID.Win32NT;
        public const int ErreurNuage = 362;   // ERROR_CLOUD_FILE_PROVIDER_NOT_RUNNING et voisines (358 a 400) : fichier OneDrive illisible hors de son PC

        // ------------------------------------------------------------------ Windows
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode, Pack = 4)]   // FILETIME : aligne sur 4 octets, comme dans Windows
        struct Trouve
        {
            public uint Attr; public long Cree, Lu, Ecrit; public uint TailleHaut, TailleBas, Reserve0, Reserve1;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Nom;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string Court;
        }
        [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Infos { public uint Attr; public long Cree, Lu, Ecrit; public uint TailleHaut, TailleBas; }
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr FindFirstFileExW(string chemin, int niveau, out Trouve t, int op, IntPtr filtre, int options);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool FindNextFileW(IntPtr h, out Trouve t);
        [DllImport("kernel32.dll")] static extern bool FindClose(IntPtr h);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern SafeFileHandle CreateFileW(string chemin, uint acces, uint partage, IntPtr secu, uint creation, uint options, IntPtr modele);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateDirectoryW(string chemin, IntPtr secu);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetFileAttributesExW(string chemin, int niveau, out Infos i);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetFileAttributesW(string chemin, uint attr);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool MoveFileExW(string de, string vers, uint options);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool DeleteFileW(string chemin);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetFileTime(SafeFileHandle h, ref long cree, ref long lu, ref long ecrit);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetDiskFreeSpaceExW(string chemin, out long libre, out long total, out long toutLibre);
        [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr processus, uint acces, out IntPtr jeton);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool LookupPrivilegeValueW(string systeme, string nom, out long luid);
        [DllImport("advapi32.dll", SetLastError = true)] static extern bool AdjustTokenPrivileges(IntPtr jeton, bool tout, ref Privilege nouveau, int taille, IntPtr ancien, IntPtr retour);
        [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
        [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Privilege { public int Nombre; public long Luid; public int Etat; }

        // Dossier parent, sans les verifications de .NET qui refusent les chemins de plus de 260 caracteres
        public static string Parent(string p)
        {
            int i = p.TrimEnd('\\', '/').LastIndexOfAny(new[] { '\\', '/' });
            if (i <= 0) return null;
            var r = p.Substring(0, i);
            return r.EndsWith(":") ? r + "\\" : r;
        }
        static string Long(string p)
        {
            if (p.StartsWith(@"\\?\")) return p;
            if (p.StartsWith(@"\\")) return @"\\?\UNC\" + p.Substring(2);
            return @"\\?\" + p;
        }
        static Win32Exception Erreur() { return new Win32Exception(Marshal.GetLastWin32Error()); }

        // Lecture des profils d'un autre PC : les administrateurs ont le droit de « sauvegarder » tout fichier, il faut seulement l'activer
        public static void Privileges()
        {
            if (!Windows) return;
            try
            {
                IntPtr jeton; if (!OpenProcessToken(GetCurrentProcess(), 0x28, out jeton)) return;
                foreach (var nom in new[] { "SeBackupPrivilege", "SeRestorePrivilege" })
                {
                    long luid; if (!LookupPrivilegeValueW(null, nom, out luid)) continue;
                    var p = new Privilege { Nombre = 1, Luid = luid, Etat = 2 };
                    AdjustTokenPrivileges(jeton, false, ref p, 0, IntPtr.Zero, IntPtr.Zero);
                }
            }
            catch { }
        }

        // Contenu d'un dossier, sans « . » ni « .. ». Exception si le dossier ne peut pas etre lu.
        public static List<Entree> Lister(string dossier)
        {
            var l = new List<Entree>();
            if (!Windows)
            {
                foreach (var i in new DirectoryInfo(dossier).GetFileSystemInfos())
                {
                    bool d = (i.Attributes & FileAttributes.Directory) != 0;
                    l.Add(new Entree { Nom = i.Name, Dossier = d, Taille = d ? 0 : ((FileInfo)i).Length, Ecrit = i.LastWriteTimeUtc.ToFileTimeUtc(), Cree = i.CreationTimeUtc.ToFileTimeUtc(), Attributs = (uint)i.Attributes & ~0x400u });
                }
                return l;
            }
            Trouve t;
            var h = FindFirstFileExW(Long(Path.Combine(dossier, "*")), 1, out t, 0, IntPtr.Zero, 2);
            if (h == new IntPtr(-1)) { int c = Marshal.GetLastWin32Error(); if (c == 2 || c == 18) return l; throw new Win32Exception(c); }
            try
            {
                do
                {
                    if (t.Nom == "." || t.Nom == "..") continue;
                    bool d = (t.Attr & 0x10) != 0;
                    l.Add(new Entree { Nom = t.Nom, Dossier = d, Taille = d ? 0 : ((long)t.TailleHaut << 32) | t.TailleBas, Ecrit = t.Ecrit, Cree = t.Cree, Attributs = t.Attr, Reparse = (t.Attr & 0x400) != 0 ? t.Reserve0 : 0 });
                } while (FindNextFileW(h, out t));
            }
            finally { FindClose(h); }
            return l;
        }

        // Fichier ou dossier existant : ses informations, sinon null
        public static Entree Lire(string chemin)
        {
            if (!Windows)
            {
                if (Directory.Exists(chemin)) { var d = new DirectoryInfo(chemin); return new Entree { Nom = d.Name, Dossier = true, Ecrit = d.LastWriteTimeUtc.ToFileTimeUtc() }; }
                if (!File.Exists(chemin)) return null;
                var f = new FileInfo(chemin); return new Entree { Nom = f.Name, Taille = f.Length, Ecrit = f.LastWriteTimeUtc.ToFileTimeUtc(), Cree = f.CreationTimeUtc.ToFileTimeUtc(), Attributs = (uint)f.Attributes };
            }
            Infos i; if (!GetFileAttributesExW(Long(chemin), 0, out i)) return null;
            return new Entree { Nom = Path.GetFileName(chemin), Dossier = (i.Attr & 0x10) != 0, Taille = ((long)i.TailleHaut << 32) | i.TailleBas, Ecrit = i.Ecrit, Cree = i.Cree, Attributs = i.Attr };
        }
        public static bool Existe(string chemin) { return Lire(chemin) != null; }

        public static Stream Lecture(string chemin)
        {
            if (!Windows) return new FileStream(chemin, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 20);
            // FILE_FLAG_BACKUP_SEMANTICS (privilege de sauvegarde) et lecture d'un bout a l'autre
            var h = CreateFileW(Long(chemin), 0x80000000, 7, IntPtr.Zero, 3, 0x02000000 | 0x08000000, IntPtr.Zero);
            if (h.IsInvalid) throw Erreur();
            return new FileStream(h, FileAccess.Read, 1 << 20);
        }
        public static FileStream Ecriture(string chemin)
        {
            if (!Windows) return new FileStream(chemin, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20);
            var h = CreateFileW(Long(chemin), 0x40000000 | 0x100, 0, IntPtr.Zero, 2, 0x80, IntPtr.Zero);
            if (h.IsInvalid) throw Erreur();
            return new FileStream(h, FileAccess.Write, 1 << 20);
        }
        // Dates d'origine, a poser avant de fermer le fichier ecrit
        public static void Dates(FileStream f, string chemin, long cree, long ecrit)
        {
            if (!Windows) { f.Flush(); return; }
            f.Flush(); long lu = ecrit; if (!SetFileTime(f.SafeFileHandle, ref cree, ref lu, ref ecrit)) throw Erreur();
        }
        public static void DatesApres(string chemin, long cree, long ecrit)
        {
            if (Windows) return;
            File.SetLastWriteTimeUtc(chemin, DateTime.FromFileTimeUtc(ecrit)); try { File.SetCreationTimeUtc(chemin, DateTime.FromFileTimeUtc(cree)); } catch { }
        }

        public static void CreerDossier(string chemin)
        {
            if (!Windows) { Directory.CreateDirectory(chemin); return; }
            if (Existe(chemin)) return;
            var parent = Parent(chemin);
            if (!string.IsNullOrEmpty(parent) && parent != chemin && !Existe(parent)) CreerDossier(parent);
            if (!CreateDirectoryW(Long(chemin), IntPtr.Zero) && Marshal.GetLastWin32Error() != 183) throw Erreur();
        }
        public static void Attributs(string chemin, uint attr)
        {
            if (!Windows) { if ((attr & 1) != 0) File.SetAttributes(chemin, File.GetAttributes(chemin) | FileAttributes.ReadOnly); return; }
            SetFileAttributesW(Long(chemin), attr == 0 ? 0x80u : attr);
        }
        // Remplace : la cible en lecture seule est d'abord rendue modifiable
        public static void Deplacer(string de, string vers, bool remplacer)
        {
            if (!Windows)
            {
                if (remplacer && File.Exists(vers)) { File.SetAttributes(vers, FileAttributes.Normal); File.Delete(vers); }
                if (Directory.Exists(de)) Directory.Move(de, vers); else File.Move(de, vers);
                return;
            }
            if (remplacer) { var i = Lire(vers); if (i != null && (i.Attributs & 1) != 0) SetFileAttributesW(Long(vers), i.Attributs & ~1u); }
            if (!MoveFileExW(Long(de), Long(vers), remplacer ? 1u | 2u : 2u)) throw Erreur();
        }
        public static void Effacer(string chemin)
        {
            try { if (!Windows) File.Delete(chemin); else DeleteFileW(Long(chemin)); } catch { }
        }
        public static long Libre(string chemin)
        {
            try
            {
                if (!Windows) return new DriveInfo(Path.GetPathRoot(Path.GetFullPath(chemin))).AvailableFreeSpace;
                long l, t, tl; return GetDiskFreeSpaceExW(Path.GetPathRoot(chemin), out l, out t, out tl) ? l : -1;
            }
            catch { return -1; }
        }

        public static string Taille(long o)
        {
            if (o < 0) return "…";
            if (o < 1024) return o + " o";
            string[] u = { "Ko", "Mo", "Go", "To" }; double v = o / 1024.0; int k = 0;
            while (v >= 1000 && k < u.Length - 1) { v /= 1024; k++; }
            var fr = System.Globalization.CultureInfo.GetCultureInfo("fr-FR");
            return (v < 10 ? v.ToString("0.0", fr) : v.ToString("0", fr)) + " " + u[k];
        }
    }
}
