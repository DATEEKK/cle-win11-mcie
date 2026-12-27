// Ce que l'ancien disque contient : disques branches, profils Windows, dossiers de l'utilisateur, Outlook, Chrome et Firefox.
// Lecture seule. Les tailles sont calculees en arriere-plan, la fenetre les affiche des qu'elles arrivent.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Web.Script.Serialization;

namespace Mcie
{
    class Profil
    {
        public string Dossier, Nom, Lettre, Disque; public bool WindowsOld, Usb; public DateTime Utilise;
        public string Ligne { get { return Lettre + "  ·  " + Disque + (Utilise > DateTime.MinValue ? "  ·  utilisé le " + Utilise.ToString("dd/MM/yyyy") : ""); } }
    }

    // Une partie a copier : un dossier (avec ce qu'il faut sauter), ou un seul fichier
    class Source
    {
        public string De, Vers; public bool Fichier;
        public bool Remplacer;          // donnees d'un logiciel : la version de l'ancien PC remplace celle, encore vide, du nouveau
        public bool Sauvegarder;        // dossier deja present sur ce PC : renomme « … avant-transfert » avant la copie
        public Func<string, Entree, bool> Garder = (rel, e) => true;   // chemin relatif a De
    }

    class Element
    {
        public string Id, Nom, Detail = "", Note = ""; public bool Coche, Present, Appli, Perso;
        public List<Source> Sources = new List<Source>();
        public volatile bool Mesure; public long Taille, Nuage; public int Fichiers;
        public string Vers;            // dossier ajoute a la main : ou il arrive sur ce PC
        public string Manque;          // logiciel absent de ce PC : ses donnees attendent son installation
        public List<string> PstTrouves = new List<string>();
        public string LocalState, LocalStateIci;    // Chrome : liste de ses profils
    }

    static class Analyse
    {
        static readonly string[] PasDesProfils = { "public", "default", "default user", "all users", "defaultuser0", "defaultuser100000", "wdagutilityaccount", "defaultapppool" };
        static readonly string[] Inutiles = { "desktop.ini", "thumbs.db", "ehthumbs.db", ".ds_store" };
        public static bool Inutile(string nom) { var n = nom.ToLowerInvariant(); return Inutiles.Contains(n) || n.StartsWith("~$") || n.EndsWith(".mcie-tmp"); }

        // ------------------------------------------------------------------ Disques et profils
        // Essais sous Linux : MCIE_TRANSFERT_DISQUES="racine|lettre|nom;..."
        public static List<Profil> Profils(string systeme, List<string> illisibles)
        {
            var l = new List<Profil>();
            var test = Environment.GetEnvironmentVariable("MCIE_TRANSFERT_DISQUES");
            var racines = new List<string[]>();
            if (!string.IsNullOrEmpty(test)) foreach (var d in test.Split(';')) { var p = d.Split('|'); if (p.Length >= 3) racines.Add(new[] { p[0], p[1], p[2], p.Length > 3 ? p[3] : "" }); }
            else
            {
                var noms = NomsDisques();
                foreach (var d in DriveInfo.GetDrives())
                {
                    if (d.DriveType != DriveType.Fixed && d.DriveType != DriveType.Removable) continue;
                    var lettre = d.Name.Substring(0, 2);
                    if (!d.IsReady) { illisibles.Add(lettre); continue; }
                    string[] n; noms.TryGetValue(lettre.ToUpperInvariant(), out n);
                    string label = ""; long taille = 0; try { label = d.VolumeLabel; taille = d.TotalSize; } catch { }
                    var nom = n != null ? n[0] : label != "" ? label : "Disque";
                    racines.Add(new[] { d.Name, lettre, nom + (taille > 0 ? " (" + Fs.Taille(taille) + ")" : ""), n != null && n[1] == "USB" ? "USB" : "" });
                }
            }
            foreach (var r in racines)
            {
                bool sys = systeme != null && r[0].TrimEnd('\\').Equals(systeme.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
                // Le disque de ce PC : seulement son ancien Windows (Windows.old), jamais ses propres profils
                if (!sys) Chercher(l, Path.Combine(r[0], "Users"), r, false);
                Chercher(l, Path.Combine(Path.Combine(r[0], "Windows.old"), "Users"), r, true);
            }
            return l;
        }
        static void Chercher(List<Profil> l, string users, string[] r, bool old)
        {
            List<Entree> d; try { d = Fs.Lister(users); } catch { return; }
            foreach (var e in d)
            {
                if (!e.Dossier || e.Lien || PasDesProfils.Contains(e.Nom.ToLowerInvariant()) || e.Nom.StartsWith(".")) continue;
                var p = Path.Combine(users, e.Nom);
                var ntuser = Fs.Lire(Path.Combine(p, "NTUSER.DAT"));
                if (ntuser == null && !Fs.Existe(Path.Combine(p, "Desktop")) && !Fs.Existe(Path.Combine(p, "Documents"))) continue;
                l.Add(new Profil { Dossier = p, Nom = e.Nom, Lettre = r[1], Disque = r[2] + (old ? "  ·  ancien Windows" : ""), WindowsOld = old, Usb = r[3] == "USB", Utilise = ntuser != null ? ntuser.Date : e.Date });
            }
        }
        // Nom du disque physique par lettre (ex. « Samsung SSD 870 EVO »), et s'il est branche en USB
        static Dictionary<string, string[]> NomsDisques()
        {
            var r = new Dictionary<string, string[]>();
            if (!Fs.Windows) return r;
            try
            {
                using (var s = new System.Management.ManagementObjectSearcher("SELECT DeviceID, Model, InterfaceType, PNPDeviceID FROM Win32_DiskDrive"))
                    foreach (System.Management.ManagementObject d in s.Get())
                    {
                        var modele = ("" + d["Model"]).Replace(" USB Device", "").Replace(" SCSI Disk Device", "").Trim();
                        bool usb = ("" + d["InterfaceType"]) == "USB" || ("" + d["PNPDeviceID"]).StartsWith("USBSTOR") || ("" + d["PNPDeviceID"]).StartsWith("SCSI\\DISK&VEN_") && modele.Contains("USB");
                        foreach (System.Management.ManagementObject p in d.GetRelated("Win32_DiskPartition"))
                            foreach (System.Management.ManagementObject v in p.GetRelated("Win32_LogicalDisk"))
                                r[("" + v["DeviceID"]).ToUpperInvariant()] = new[] { modele + (usb ? ", USB" : ""), usb ? "USB" : "" };
                    }
            }
            catch { }
            return r;
        }

        // Profils du nouveau PC (destination)
        public static List<string> ProfilsIci(string systeme)
        {
            var l = new List<string>();
            var users = Path.Combine(systeme, "Users");
            try { foreach (var e in Fs.Lister(users)) if (e.Dossier && !e.Lien && !PasDesProfils.Contains(e.Nom.ToLowerInvariant()) && !e.Nom.StartsWith(".") && Fs.Existe(Path.Combine(Path.Combine(users, e.Nom), "NTUSER.DAT"))) l.Add(Path.Combine(users, e.Nom)); }
            catch { }
            return l;
        }

        // ------------------------------------------------------------------ Ce qu'on propose de copier
        class Standard { public string Id, Nom; public string[] Ici, Nuage; public Environment.SpecialFolder? Dossier; public string Guid; }
        static readonly Standard[] Standards =
        {
            new Standard { Id = "bureau", Nom = "Bureau", Ici = new[] { "Desktop" }, Nuage = new[] { "Bureau", "Desktop" }, Dossier = Environment.SpecialFolder.DesktopDirectory },
            new Standard { Id = "documents", Nom = "Documents", Ici = new[] { "Documents" }, Nuage = new[] { "Documents" }, Dossier = Environment.SpecialFolder.MyDocuments },
            new Standard { Id = "images", Nom = "Images", Ici = new[] { "Pictures" }, Nuage = new[] { "Images", "Pictures" }, Dossier = Environment.SpecialFolder.MyPictures },
            new Standard { Id = "telechargements", Nom = "Téléchargements", Ici = new[] { "Downloads" }, Nuage = new string[0], Guid = "374DE290-123F-4565-9164-39C4925E467B" },
            new Standard { Id = "musique", Nom = "Musique", Ici = new[] { "Music" }, Nuage = new string[0], Dossier = Environment.SpecialFolder.MyMusic },
            new Standard { Id = "videos", Nom = "Vidéos", Ici = new[] { "Videos" }, Nuage = new string[0], Dossier = Environment.SpecialFolder.MyVideos },
            new Standard { Id = "favoris", Nom = "Favoris", Ici = new[] { "Favorites" }, Nuage = new string[0], Dossier = Environment.SpecialFolder.Favorites },
        };
        static readonly string[] SousNuage = { "bureau", "desktop", "documents", "images", "pictures" };

        // Dossiers OneDrive du profil : « OneDrive », « OneDrive - Entreprise »
        static List<string> OneDrive(string profil)
        {
            try { return Fs.Lister(profil).Where(e => e.Dossier && !e.Lien && e.Nom.StartsWith("OneDrive", StringComparison.OrdinalIgnoreCase)).Select(e => Path.Combine(profil, e.Nom)).ToList(); }
            catch { return new List<string>(); }
        }

        // Dossier du nouveau profil : son vrai emplacement si c'est la session ouverte (il peut etre deplace), sinon le dossier habituel
        public static string DossierIci(string profilIci, string id)
        {
            var s = Standards.FirstOrDefault(x => x.Id == id);
            var defaut = Path.Combine(profilIci, s == null ? "Documents" : s.Ici[0]);
            if (!Fs.Windows || s == null) return defaut;
            var moi = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            if (!moi.Equals(profilIci.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) return defaut;
            try
            {
                string p = s.Guid != null ? Connu(s.Guid) : Environment.GetFolderPath(s.Dossier.Value);
                return string.IsNullOrEmpty(p) ? defaut : p;
            }
            catch { return defaut; }
        }
        [System.Runtime.InteropServices.DllImport("shell32.dll")] static extern int SHGetKnownFolderPath([System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.LPStruct)] Guid id, uint options, IntPtr jeton, out IntPtr chemin);
        static string Connu(string guid)
        {
            IntPtr p; if (SHGetKnownFolderPath(new Guid(guid), 0, IntPtr.Zero, out p) != 0) return null;
            try { return System.Runtime.InteropServices.Marshal.PtrToStringUni(p); } finally { System.Runtime.InteropServices.Marshal.FreeCoTaskMem(p); }
        }

        public static List<Element> Elements(string ancien, string ici)
        {
            var l = new List<Element>();
            var nuages = OneDrive(ancien);
            foreach (var s in Standards)
            {
                var e = new Element { Id = s.Id, Nom = s.Nom };
                var vers = DossierIci(ici, s.Id);
                foreach (var d in s.Ici) { var p = Path.Combine(ancien, d); if (Fs.Existe(p)) e.Sources.Add(new Source { De = p, Vers = vers, Garder = PasOutlook }); }
                // Dossier deplace dans OneDrive sur l'ancien PC (Bureau, Documents, Images) : son contenu deja sur le disque revient au meme endroit
                foreach (var n in nuages) foreach (var d in s.Nuage) { var p = Path.Combine(n, d); if (Fs.Existe(p)) { e.Sources.Add(new Source { De = p, Vers = vers, Garder = PasOutlook }); e.Note = "Avec sa partie dans OneDrive"; } }
                e.Present = e.Coche = e.Sources.Count > 0;
                l.Add(e);
            }
            // Le reste de OneDrive : il revient tout seul en se connectant a OneDrive, donc decoche
            var od = new Element { Id = "onedrive", Nom = "OneDrive", Note = "Revient seul en se connectant à OneDrive" };
            foreach (var n in nuages)
                od.Sources.Add(new Source { De = n, Vers = Path.Combine(DossierIci(ici, "documents"), "OneDrive de l'ancien PC" + (nuages.Count > 1 ? Path.DirectorySeparatorChar + Path.GetFileName(n) : "")), Garder = (rel, x) => !(x.Dossier && rel.IndexOfAny(new[] { '\\', '/' }) < 0 && SousNuage.Contains(rel.ToLowerInvariant())) && PasOutlook(rel, x) });
            od.Present = od.Sources.Count > 0;
            l.Add(od);
            l.Add(Outlook(ancien, ici));
            l.Add(Chrome(ancien, ici));
            l.Add(Firefox(ancien, ici));
            return l;
        }
        // Les .ost d'Outlook sont des copies locales d'une boite en ligne : elles se retelechargent et ne s'ouvrent pas sur un autre PC
        static bool PasOutlook(string rel, Entree e) { return e.Dossier || !(e.Nom.EndsWith(".ost", StringComparison.OrdinalIgnoreCase) || e.Nom.EndsWith(".nst", StringComparison.OrdinalIgnoreCase)); }
        static string Sous(string racine, params string[] parties) { foreach (var p in parties) racine = Path.Combine(racine, p); return racine; }

        static Element Outlook(string ancien, string ici)
        {
            var e = new Element { Id = "outlook", Nom = "Outlook", Appli = true };
            var sig = Sous(ancien, "AppData", "Roaming", "Microsoft", "Signatures");
            var roam = Sous(ancien, "AppData", "Roaming", "Microsoft", "Outlook");
            var local = Sous(ancien, "AppData", "Local", "Microsoft", "Outlook");
            int signatures = 0;
            if (Fs.Existe(sig)) { e.Sources.Add(new Source { De = sig, Vers = Sous(ici, "AppData", "Roaming", "Microsoft", "Signatures") }); try { signatures = Fs.Lister(sig).Count(x => !x.Dossier && x.Nom.EndsWith(".htm", StringComparison.OrdinalIgnoreCase)); } catch { } }
            if (Fs.Existe(roam)) e.Sources.Add(new Source { De = roam, Vers = Sous(ici, "AppData", "Roaming", "Microsoft", "Outlook") });
            if (Fs.Existe(local)) e.Sources.Add(new Source { De = local, Vers = Sous(ici, "AppData", "Local", "Microsoft", "Outlook"), Garder = (rel, x) => PasOutlook(rel, x) && !x.Nom.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase) });
            // Fichiers PST ailleurs dans le profil (Documents\Fichiers Outlook, bureau...) : copies au meme endroit
            var psts = new List<string>(); TrouverPst(ancien, "", 0, psts);
            foreach (var p in psts) if (!p.StartsWith(local + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                e.Sources.Add(new Source { De = p, Fichier = true, Vers = Path.Combine(ici, p.Substring(ancien.Length).TrimStart('\\', '/')) });
            int nbPst = psts.Count;
            var morceaux = new List<string>();
            if (nbPst > 0) morceaux.Add(nbPst + (nbPst > 1 ? " fichiers PST" : " fichier PST"));
            if (signatures > 0) morceaux.Add(signatures + (signatures > 1 ? " signatures" : " signature"));
            if (morceaux.Count == 0 && e.Sources.Count > 0) morceaux.Add("réglages");
            e.Detail = string.Join(", ", morceaux);
            e.Note = "Comptes et mots de passe à refaire dans Outlook, puis ouvrir les PST.";
            e.Present = e.Coche = e.Sources.Count > 0;
            e.PstTrouves = psts;
            return e;
        }
        static readonly string[] SansPst = { "appdata\\local\\packages", "appdata\\local\\temp", "appdata\\local\\google", "appdata\\local\\mozilla", "appdata\\roaming\\mozilla", "appdata\\local\\microsoft\\windows", "appdata\\locallow" };
        static void TrouverPst(string racine, string rel, int profondeur, List<string> l)
        {
            if (profondeur > 12 || l.Count > 200) return;
            List<Entree> d; try { d = Fs.Lister(rel == "" ? racine : Path.Combine(racine, rel)); } catch { return; }
            foreach (var e in d)
            {
                var r = rel == "" ? e.Nom : rel + Path.DirectorySeparatorChar + e.Nom;
                if (e.Dossier) { if (!e.Lien && !SansPst.Contains(r.Replace('/', '\\').ToLowerInvariant())) TrouverPst(racine, r, profondeur + 1, l); }
                else if (e.Nom.EndsWith(".pst", StringComparison.OrdinalIgnoreCase) && !e.Nuage) l.Add(Path.Combine(racine, r));
            }
        }

        // Caches de Chrome : se refont tout seuls, et peuvent peser plusieurs Go
        static readonly string[] CachesChrome = { "cache", "code cache", "gpucache", "dawncache", "dawngraphitecache", "dawnwebgpucache", "grshadercache", "shadercache", "graphitedawncache", "service worker\\cachestorage", "service worker\\scriptcache", "blob_storage", "crashpad", "optimization_guide_model_store" };
        static Element Chrome(string ancien, string ici)
        {
            var e = new Element { Id = "chrome", Nom = "Google Chrome", Appli = true };
            var ud = Sous(ancien, "AppData", "Local", "Google", "Chrome", "User Data");
            var vers = Sous(ici, "AppData", "Local", "Google", "Chrome", "User Data");
            var noms = new List<string>();
            List<Entree> d; try { d = Fs.Lister(ud); } catch { d = new List<Entree>(); }
            var infos = NomsChrome(Path.Combine(ud, "Local State"));
            foreach (var p in d.Where(x => x.Dossier && !x.Lien && Fs.Existe(Path.Combine(Path.Combine(ud, x.Nom), "Preferences"))))
            {
                e.Sources.Add(new Source { De = Path.Combine(ud, p.Nom), Vers = Path.Combine(vers, p.Nom), Remplacer = true, Sauvegarder = true, Garder = (rel, x) => !CachesChrome.Contains(rel.Replace('/', '\\').ToLowerInvariant()) && x.Nom != "LOCK" && !x.Nom.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase) });
                string n; noms.Add(infos.TryGetValue(p.Nom, out n) && n != "" ? n : p.Nom == "Default" ? "Défaut" : p.Nom);
            }
            e.Present = e.Coche = e.Sources.Count > 0;
            e.Detail = e.Present ? (noms.Count > 1 ? noms.Count + " profils : " : "Profil ") + string.Join(", ", noms) : "";
            e.Note = "Favoris, historique, extensions. Mots de passe et connexions aux sites : non.";
            e.LocalState = Path.Combine(ud, "Local State"); e.LocalStateIci = Path.Combine(vers, "Local State");
            if (Fs.Windows && !Fs.Existe(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"Google\Chrome\Application\chrome.exe"))
                && !Fs.Existe(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), @"Google\Chrome\Application\chrome.exe"))) e.Manque = "Chrome n'est pas installé sur ce PC";
            return e;
        }
        // Noms donnes aux profils de Chrome, lus dans « Local State » (profile.info_cache)
        static Dictionary<string, string> NomsChrome(string localState)
        {
            var r = new Dictionary<string, string>();
            try
            {
                var j = LireJson(localState); if (j == null) return r;
                var c = Chemin(j, "profile", "info_cache"); if (c == null) return r;
                foreach (var k in c) { var v = k.Value as Dictionary<string, object>; if (v != null && v.ContainsKey("name")) r[k.Key] = "" + v["name"]; }
            }
            catch { }
            return r;
        }
        public static Dictionary<string, object> LireJson(string chemin)
        {
            string t; using (var s = Fs.Lecture(chemin)) using (var l = new StreamReader(s)) t = l.ReadToEnd();
            return new JavaScriptSerializer { MaxJsonLength = int.MaxValue, RecursionLimit = 400 }.DeserializeObject(t) as Dictionary<string, object>;
        }
        public static Dictionary<string, object> Chemin(Dictionary<string, object> j, params string[] cles)
        {
            foreach (var c in cles) { object o; if (j == null || !j.TryGetValue(c, out o)) return null; j = o as Dictionary<string, object>; }
            return j;
        }

        static Element Firefox(string ancien, string ici)
        {
            var e = new Element { Id = "firefox", Nom = "Mozilla Firefox", Appli = true };
            var ff = Sous(ancien, "AppData", "Roaming", "Mozilla", "Firefox");
            if (Fs.Existe(Path.Combine(ff, "profiles.ini")))
            {
                e.Sources.Add(new Source { De = ff, Vers = Sous(ici, "AppData", "Roaming", "Mozilla", "Firefox"), Remplacer = true, Sauvegarder = true,
                    Garder = (rel, x) => { var r = rel.Replace('/', '\\').ToLowerInvariant(); return r != "crash reports" && r != "pending pings" && x.Nom != "parent.lock" && x.Nom != "lock" && !r.EndsWith("\\cache2"); } });
                int n = 0; try { n = Fs.Lister(Path.Combine(ff, "Profiles")).Count(x => x.Dossier); } catch { }
                e.Detail = n > 1 ? n + " profils" : "1 profil";
            }
            e.Present = e.Coche = e.Sources.Count > 0;
            e.Note = "Favoris, historique, mots de passe enregistrés, extensions.";
            if (Fs.Windows && !Fs.Existe(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"Mozilla Firefox\firefox.exe"))
                && !Fs.Existe(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), @"Mozilla Firefox\firefox.exe"))) e.Manque = "Firefox n'est pas installé sur ce PC";
            return e;
        }

        // Dossier ajoute a la main. Dans l'ancien profil : meme place dans le nouveau. Ailleurs : Documents\Ancien PC\<nom>
        static readonly string[] SystemeRacine = { "$recycle.bin", "system volume information", "pagefile.sys", "hiberfil.sys", "swapfile.sys" };
        public static Element Perso(string dossier, string ancien, string ici)
        {
            dossier = dossier.TrimEnd('\\', '/');
            string vers = dossier.StartsWith(ancien + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)
                ? Path.Combine(ici, dossier.Substring(ancien.Length + 1))
                : Path.Combine(Path.Combine(DossierIci(ici, "documents"), "Ancien PC"), Path.GetFileName(dossier) == "" ? "Disque " + dossier.Substring(0, 1) : Path.GetFileName(dossier));
            var e = new Element { Id = "perso:" + dossier, Nom = Path.GetFileName(dossier) == "" ? dossier : Path.GetFileName(dossier), Perso = true, Present = true, Coche = true, Vers = vers };
            // Racine d'un disque : « E: » seul n'est pas un dossier pour Windows, et ce que Windows y range ne sert a rien ici
            bool racine = dossier.EndsWith(":");
            e.Sources.Add(new Source { De = racine ? dossier + "\\" : dossier, Vers = vers, Garder = racine ? (Func<string, Entree, bool>)((rel, x) => !SystemeRacine.Contains(rel.ToLowerInvariant()) && PasOutlook(rel, x)) : PasOutlook });
            return e;
        }

        // Taille de ce qui sera copie (en arriere-plan)
        public static void Mesurer(Element e, Func<bool> arret)
        {
            long t = 0, n = 0; int f = 0;
            foreach (var s in e.Sources)
            {
                if (s.Fichier) { var i = Fs.Lire(s.De); if (i != null) { t += i.Taille; f++; } continue; }
                Parcourir(s, "", (rel, x) => { if (x.Nuage) n += x.Taille; else { t += x.Taille; f++; } e.Taille = t; e.Fichiers = f; e.Nuage = n; }, null, arret);
            }
            e.Taille = t; e.Fichiers = f; e.Nuage = n; e.Mesure = true;
        }
        // Tous les fichiers d'une source (dossiers d'abord). erreur : dossier illisible
        public static void Parcourir(Source s, string rel, Action<string, Entree> fichier, Action<string, Exception> erreur, Func<bool> arret, Action<string> dossier = null)
        {
            if (arret != null && arret()) return;
            List<Entree> d;
            try { d = Fs.Lister(rel == "" ? s.De : Path.Combine(s.De, rel)); }
            catch (Exception x) { if (erreur != null) erreur(rel, x); return; }
            foreach (var e in d)
            {
                var r = rel == "" ? e.Nom : rel + Path.DirectorySeparatorChar + e.Nom;
                if (e.Lien || !s.Garder(r, e)) continue;
                if (e.Dossier) { if (dossier != null) dossier(r); Parcourir(s, r, fichier, erreur, arret, dossier); }
                else if (!Inutile(e.Nom)) fichier(r, e);
            }
        }
    }
}
