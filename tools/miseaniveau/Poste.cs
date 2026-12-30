// Ce que l'on sait du PC du client avant de le toucher : version et edition de Windows, place, droits, logiciels deja la, fond d'ecran.
// Lecture seule. Tout ce qui empecherait la migration est dans Bloquants (rien n'est lance), ce qu'il faut savoir est dans ASavoir.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Management;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Mcie
{
    class Entreprise { public string Tag, Nom, Cherche; public bool Contrat; }
    class Logiciel { public string Num, Nom, Type, Fichier; public Regex Detection; public bool Present, SurCle; }

    class Poste
    {
        public string Nom, Windows, Edition, Session, Compte, Sid, AutreAntivirus = "", Bureautique = "";
        public int Build; public double Libre = double.MaxValue;             // Go libres sur C:
        public bool Bitdefender, Glpi, AnyDesk, SessionSecours;
        public readonly List<string> Bloquants = new List<string>(), ASavoir = new List<string>();
        public bool FondClient, VerrouClient; public string Fond = "";
        public const double Place = 21;     // Go demandes par l'installateur de Microsoft, en plus des fichiers copies
        public string NomEdition { get { return Edition == "Core" ? "Famille" : "Pro"; } }

        // ------------------------------------------------------------------ Registre (toujours la vue 64 bits). MCIE_POSTE_TEST : fichier « cle=valeur » lu a la place du PC, pour les essais
        static readonly Dictionary<string, string> essai = Cle.Lire(Environment.GetEnvironmentVariable("MCIE_POSTE_TEST"));
        public static bool Essai { get { return essai.Count > 0; } }
        static string Lire(string id, Func<string> reel)
        {
            string v; if (Essai) return essai.TryGetValue(id, out v) ? v : "";
            try { return reel() ?? ""; } catch { return ""; }
        }
        static object Registre(RegistryHive ruche, string chemin, string nom)
        {
            using (var r = RegistryKey.OpenBaseKey(ruche, RegistryView.Registry64)) using (var k = r.OpenSubKey(chemin)) return k == null ? null : k.GetValue(nom);
        }
        static string Machine(string chemin, string nom) { return Convert.ToString(Registre(RegistryHive.LocalMachine, chemin, nom)); }
        static string Utilisateur(string chemin, string nom) { return Convert.ToString(Registre(RegistryHive.CurrentUser, chemin, nom)); }
        static bool CleLa(string chemin) { using (var r = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64)) using (var k = r.OpenSubKey(chemin)) return k != null; }

        // Redemarrage demande par Windows depuis le dernier demarrage (« oui »), ou deja fait mais reste marque a tort (« ancien ») : ne doit pas bloquer pour toujours
        [DllImport("advapi32.dll")] static extern int RegQueryInfoKey(Microsoft.Win32.SafeHandles.SafeRegistryHandle k, IntPtr a, IntPtr b, IntPtr c, IntPtr d, IntPtr e, IntPtr f, IntPtr g, IntPtr h, IntPtr i, IntPtr j, out long ecrite);
        [DllImport("kernel32.dll")] static extern ulong GetTickCount64();
        static string Redemarrage()
        {
            var demarre = DateTime.UtcNow.AddMilliseconds(-(double)GetTickCount64()); var r = "";
            foreach (var chemin in new[] { @"Component Based Servicing\RebootPending", @"WindowsUpdate\Auto Update\RebootRequired" })
                using (var m = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64)) using (var k = m.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\" + chemin))
                {
                    if (k == null) continue;
                    long t; if (RegQueryInfoKey(k.Handle, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, out t) != 0 || DateTime.FromFileTimeUtc(t) >= demarre) return "oui";
                    r = "ancien";
                }
            return r;
        }

        [DllImport("kernel32.dll")] static extern ushort GetSystemDefaultUILanguage();
        [DllImport("kernel32.dll")] static extern bool IsProcessorFeaturePresent(uint f);
        [DllImport("wtsapi32.dll", CharSet = CharSet.Unicode)] static extern bool WTSQuerySessionInformation(IntPtr serveur, int session, int quoi, out IntPtr texte, out int octets);
        [DllImport("wtsapi32.dll")] static extern void WTSFreeMemory(IntPtr p);
        static string InfoSession(int quoi)
        {
            IntPtr p; int n; if (!WTSQuerySessionInformation(IntPtr.Zero, -1, quoi, out p, out n)) return "";
            try { return Marshal.PtrToStringUni(p) ?? ""; } finally { WTSFreeMemory(p); }
        }
        static IEnumerable<ManagementBaseObject> Wmi(string espace, string requete)
        {
            using (var s = new ManagementObjectSearcher(new ManagementScope(@"\\.\" + espace), new ObjectQuery(requete), new EnumerationOptions { Timeout = TimeSpan.FromSeconds(20), ReturnImmediately = false }))
                return s.Get().Cast<ManagementBaseObject>().ToList();
        }

        // Verification complete, relancable (« Verifier a nouveau »)
        public static Poste Examiner(Cle cle)
        {
            var p = new Poste(); const string cv = @"SOFTWARE\Microsoft\Windows NT\CurrentVersion";
            p.Nom = Lire("NOM", () => Environment.MachineName);
            p.Edition = Lire("EDITION", () => Machine(cv, "EditionID"));
            int.TryParse(Lire("BUILD", () => Machine(cv, "CurrentBuildNumber")), out p.Build);
            var version = Lire("VERSION", () => { var v = Machine(cv, "DisplayVersion"); return v != "" ? v : Machine(cv, "ReleaseId"); });
            p.Windows = (Lire("PRODUIT", () => Machine(cv, "ProductName")) + " " + version).Trim();
            p.Compte = Lire("COMPTE", () => WindowsIdentity.GetCurrent().Name); p.Sid = Lire("SID", () => WindowsIdentity.GetCurrent().User.Value);
            p.Session = p.Compte.Substring(p.Compte.LastIndexOf('\\') + 1);

            // ---- ce qui empeche la migration
            var non = p.Bloquants;
            var client = Lire("TYPE", () => Machine(cv, "InstallationType"));
            if (p.Build >= 22000) non.Add("Ce PC est déjà sous Windows 11 : il n'y a rien à mettre à niveau.");
            else if (p.Build < 10240 || (client != "" && client != "Client")) non.Add("Ce mode est prévu pour Windows 10. Ce PC a : " + (p.Windows != "" ? p.Windows : "un autre système") + ".");
            else
            {
                var archi = Lire("PROCESSEUR", () => Machine(@"SYSTEM\CurrentControlSet\Control\Session Manager\Environment", "PROCESSOR_ARCHITECTURE"));
                if (archi == "ARM64") non.Add("Ce PC a un processeur ARM : la clé ne contient que Windows 11 pour processeurs Intel et AMD (64 bits). Rien n'est possible avec la clé sur ce PC.");
                else if (archi != "AMD64") non.Add("Ce Windows 10 n'est pas en 64 bits. Il faut une installation complète avec la clé.");
                else if (cle.Index(p.Edition) == 0)
                    non.Add(p.Edition == "Core" || p.Edition == "Professional" ? "Cette clé ne contient pas Windows 11 " + p.NomEdition + ". Recréez-la avec MCIE-CLE, bloc « Mise à niveau »."
                        : "L'édition de ce Windows 10 (" + NomEditionAutre(p.Edition) + ") n'est pas sur la clé, qui n'a que Pro et Famille : Microsoft ne garde les logiciels que vers la même édition. Il faut une installation complète avec la clé.");
                // Les scripts de la suite travaillent dans C:\MCIE
                if (!Essai && !string.Equals(Path.GetPathRoot(Environment.SystemDirectory), @"C:\", StringComparison.OrdinalIgnoreCase)) non.Add("Windows n'est pas sur le disque C: de ce PC : la mise à niveau avec la clé n'est pas prévue pour ce cas.");
                if (Lire("LANGUE", () => GetSystemDefaultUILanguage().ToString("X4")) != "040C") non.Add("Windows n'a pas été installé en français sur ce PC : Microsoft refuse alors de garder les logiciels avec une clé en français.");
                var session = Lire("OUVERTE", () => InfoSession(7) + "\\" + InfoSession(5));
                // Compare par SID quand c'est possible : un compte Microsoft ou de domaine n'a pas toujours le meme nom des deux cotes
                if (session.Length > 1 && !session.Equals(p.Compte, StringComparison.OrdinalIgnoreCase) && Lire("OUVERTE_SID", () => new NTAccount(session).Translate(typeof(SecurityIdentifier)).Value) != p.Sid)
                    non.Add("La session « " + session.Substring(session.LastIndexOf('\\') + 1) + " » n'est pas administrateur. Passez ce compte en administrateur le temps de la migration, fermez puis rouvrez sa session, et relancez.");
                // Strategie d'entreprise (GPO) : elle passe avant le « -ExecutionPolicy Bypass » des scripts de la mise a niveau, qui ne se lanceraient pas
                var strategie = Lire("STRATEGIE_PS", () => Machine(@"SOFTWARE\Policies\Microsoft\Windows\PowerShell", "ExecutionPolicy") + " " + Utilisateur(@"SOFTWARE\Policies\Microsoft\Windows\PowerShell", "ExecutionPolicy"));
                if (Regex.IsMatch(strategie, @"\b(AllSigned|Restricted)\b", RegexOptions.IgnoreCase)) non.Add("Une stratégie de l'entreprise (GPO) interdit les scripts PowerShell de la clé sur ce PC (" + strategie.Trim() + "). Faites-la lever pour ce PC le temps de la migration, puis relancez.");
                var redemarrage = Lire("REDEMARRAGE", Redemarrage);
                if (redemarrage == "oui") non.Add("Windows attend un redémarrage pour finir une mise à jour. Redémarrez le PC (« Redémarrer », pas « Arrêter »), puis relancez.");
                else if (redemarrage == "ancien") p.ASavoir.Add("Windows réclame encore un redémarrage déjà fait : la mise à niveau est tentée quand même.");
                if (Lire("SECTEUR", () => SystemInformation.PowerStatus.PowerLineStatus == PowerLineStatus.Offline ? "non" : "oui") == "non") non.Add("Le PC est sur batterie. Branchez-le sur le secteur.");
                double besoin = cle.Octets / 1e9 + Place, libre;
                if (double.TryParse(Lire("LIBRE", () => ((long)(new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)).AvailableFreeSpace / 1e9)).ToString()), out libre) && (p.Libre = libre) < besoin)
                    non.Add(string.Format("Pas assez de place sur le disque C : {0:0} Go libres, il en faut {1:0}. Libérez encore {2:0} Go (Paramètres > Stockage).", libre, Math.Ceiling(besoin), Math.Ceiling(besoin - libre)));
            }
            non.AddRange(cle.Manques);

            // ---- ce qu'il faut savoir
            // Processeur hors liste : accepte (reglage documente par Microsoft). Sans TPM ou en mode BIOS, l'installateur de Microsoft peut refuser.
            var materiel = new List<string>();
            var tpm = Lire("TPM", () => { var t = Wmi(@"root\cimv2\Security\MicrosoftTpm", "SELECT SpecVersion FROM Win32_Tpm").FirstOrDefault(); return t == null ? "aucun" : Convert.ToString(t["SpecVersion"]); });
            if (tpm == "aucun" || tpm == "") materiel.Add("pas de puce TPM active, souvent à activer dans le BIOS sous le nom Intel PTT ou AMD fTPM");
            if (Lire("UEFI", () => CleLa(@"SYSTEM\CurrentControlSet\Control\SecureBoot\State") ? "oui" : "non") == "non") materiel.Add("démarrage en mode BIOS");
            double ram; if (double.TryParse(Lire("RAM", () => { var o = Wmi(@"root\cimv2", "SELECT TotalVisibleMemorySize FROM Win32_OperatingSystem").First(); return (Convert.ToInt64(o["TotalVisibleMemorySize"]) / 1048576).ToString(); }), out ram) && ram < 3) materiel.Add("moins de 4 Go de mémoire");
            if (p.Build >= 19041 && Lire("SSE42", () => IsProcessorFeaturePresent(38) ? "oui" : "non") == "non") materiel.Add("processeur trop ancien");
            if (materiel.Count > 0) p.ASavoir.Add("Ce PC ne remplit pas tout ce que demande Windows 11 (" + string.Join(", ", materiel) + ") : l'installateur de Microsoft peut le refuser. Rien n'est alors modifié.");
            // Avant Windows 10 2004 (build 19041), l'installateur de Microsoft refuse parfois de garder les logiciels
            if (p.Build >= 10240 && p.Build < 19041 && non.Count == 0) p.ASavoir.Add("Windows 10 ancien (" + p.Windows + ") : si l'installateur de Microsoft refuse, mettez d'abord Windows 10 à jour (version 22H2) par Windows Update, puis relancez.");
            if (Lire("BITLOCKER", () => Wmi(@"root\cimv2\Security\MicrosoftVolumeEncryption", "SELECT ProtectionStatus FROM Win32_EncryptableVolume WHERE DriveLetter='C:'").Any(v => Convert.ToInt32(v["ProtectionStatus"]) == 1) ? "oui" : "") == "oui")
                p.ASavoir.Add("Le disque est chiffré par BitLocker : ayez la clé de récupération sous la main.");
            if (Lire("ANYDESK", () => CleLa(@"SYSTEM\CurrentControlSet\Services\AnyDesk") ? "oui" : "") == "oui") p.AnyDesk = true;

            // ---- logiciels deja presents : jamais reinstalles ni modifies
            var programmes = Programmes();
            foreach (var l in cle.Logiciels) l.Present = programmes.Any(x => l.Detection.IsMatch(x));
            p.Glpi = programmes.Any(x => x.StartsWith("GLPI Agent", StringComparison.OrdinalIgnoreCase));
            p.Bitdefender = programmes.Any(x => x.IndexOf("Bitdefender", StringComparison.OrdinalIgnoreCase) >= 0);
            // Office 32 bits : son « App Paths » est dans la vue 32 bits du registre (WOW6432Node)
            if (Lire("WORD", () => Machine(@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe", "") + Machine(@"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe", "")) != "") p.Bureautique = "Office";
            else if (programmes.Any(x => Regex.IsMatch(x, @"^LibreOffice \d"))) p.Bureautique = "LibreOffice";
            var antivirus = Lire("ANTIVIRUS", () => string.Join(", ", Wmi(@"root\SecurityCenter2", "SELECT displayName FROM AntiVirusProduct").Select(x => Convert.ToString(x["displayName"])).Where(x => !Regex.IsMatch(x, "Windows Defender|Microsoft Defender|Bitdefender Endpoint Security", RegexOptions.IgnoreCase)).Distinct()));
            p.AutreAntivirus = antivirus;
            if (cle.CompteSecours != "") p.SessionSecours = Lire("SECOURS", () => { try { new NTAccount(Environment.MachineName, cle.CompteSecours).Translate(typeof(SecurityIdentifier)); return "oui"; } catch (IdentityNotMappedException) { return ""; } }) == "oui";
            AnalyserFond(p);
            return p;
        }
        static string NomEditionAutre(string e)
        {
            switch (e)
            {
                case "CoreSingleLanguage": return "Famille Langue unique";
                case "CoreN": return "Famille N";
                case "CoreCountrySpecific": return "Famille Chine";
                case "ProfessionalN": return "Pro N";
                case "ProfessionalWorkstation": return "Pro pour les stations de travail";
                case "ProfessionalEducation": return "Pro Éducation";
                case "Education": case "EducationN": return "Éducation";
                case "Enterprise": case "EnterpriseN": case "EnterpriseS": case "EnterpriseSN": return "Entreprise";
                case "": return "inconnue";
                default: return e;
            }
        }
        static List<string> Programmes()
        {
            var l = new List<string>(); const string u = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall";
            if (Essai) { l.AddRange(Lire("LOGICIELS", null).Split('|')); return l; }
            foreach (var x in new[] { Tuple.Create(RegistryHive.LocalMachine, u), Tuple.Create(RegistryHive.LocalMachine, u.Replace("SOFTWARE", @"SOFTWARE\WOW6432Node")), Tuple.Create(RegistryHive.CurrentUser, u) })
                try
                {
                    using (var r = RegistryKey.OpenBaseKey(x.Item1, RegistryView.Registry64)) using (var k = r.OpenSubKey(x.Item2))
                        if (k != null) foreach (var n in k.GetSubKeyNames()) using (var e = k.OpenSubKey(n)) { var nom = e == null ? "" : Convert.ToString(e.GetValue("DisplayName")); if (nom != "") l.Add(nom); }
                }
                catch { }
            return l;
        }

        // ------------------------------------------------------------------ Fond d'ecran
        // Remplace par celui de MCIE seulement si c'est, a coup sur, un fond livre avec Windows (ou par le fabricant du PC), ou deja celui de
        // MCIE. Photo, image de l'entreprise, couleur unie, diaporama, fond impose par une strategie, moindre doute : il est garde.
        static void AnalyserFond(Poste p)
        {
            const string bureau = @"Control Panel\Desktop", perso = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers";
            var chemin = Lire("FOND", () => Utilisateur(bureau, "WallPaper")).Trim();
            var type = Lire("FOND_TYPE", () => Utilisateur(perso, "BackgroundType"));          // 0 image, 1 couleur unie, 2 diaporama, 3 Windows a la une
            var strategie = Lire("FOND_IMPOSE", () => Utilisateur(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System", "Wallpaper") + Machine(@"SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP", "DesktopImagePath"));
            var images = new List<string>();
            if (chemin != "" && !chemin.EndsWith("TranscodedWallpaper", StringComparison.OrdinalIgnoreCase)) images.Add(chemin);
            if (Essai) images.AddRange(Lire("FOND_SOURCES", null).Split('|').Where(x => x != ""));
            else try
            {
                // Windows garde ici le vrai chemin de l'image d'origine, un par ecran quand ils sont differents
                using (var k = Registry.CurrentUser.OpenSubKey(bureau)) foreach (var n in k.GetValueNames().Where(x => x.StartsWith("TranscodedImageCache") && !x.EndsWith("Count")))
                { var o = k.GetValue(n) as byte[]; if (o != null && o.Length > 26) { var t = Encoding.Unicode.GetString(o, 24, (o.Length - 24) & ~1); int z = t.IndexOf('\0'); if (z >= 0) t = t.Substring(0, z); if (t != "") images.Add(t); } }
            }
            catch { }
            var differents = images.Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            if (strategie != "" && !DeMcie(strategie)) { p.FondClient = true; p.Fond = "imposé par l'entreprise"; }
            else if (type == "1" || differents.Count == 0) { p.FondClient = true; p.Fond = "couleur unie"; }
            else if (type == "2") { p.FondClient = true; p.Fond = "diaporama"; }
            else if (type == "3") { p.FondClient = true; p.Fond = "Windows à la une"; }
            else if (differents.All(x => DeMcie(x) || DeWindows(x))) { p.FondClient = false; p.Fond = differents.All(DeMcie) ? "MCIE" : "Windows"; }
            else { p.FondClient = true; p.Fond = "image personnelle"; }
            // Ecran de verrouillage : change seulement avec le fond, et jamais s'il a ete choisi par le client ou impose
            var verrou = Lire("VERROU", () => VerrouChoisi());
            p.VerrouClient = p.FondClient || (verrou != "" && !DeMcie(verrou));
        }
        static string VerrouChoisi()
        {
            var s = Machine(@"SOFTWARE\Policies\Microsoft\Windows\Personalization", "LockScreenImage"); if (s != "") return s;
            s = Machine(@"SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP", "LockScreenImagePath"); if (s != "") return s;
            // Image choisie dans Parametres : Windows en garde une copie pour ce compte (LockScreen_Z est celle d'origine). Illisible : dans le doute, elle est gardee
            var d = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), @"Microsoft\Windows\SystemData", WindowsIdentity.GetCurrent().User.Value, "ReadOnly");
            try { return Directory.GetDirectories(d, "LockScreen_*").Any(x => !x.EndsWith("_Z", StringComparison.OrdinalIgnoreCase)) ? "choisi" : ""; }
            catch (DirectoryNotFoundException) { return ""; } catch { return "illisible"; }
        }
        static bool DeMcie(string f) { return Regex.IsMatch(f, @"\\Windows\\Web\\Wallpaper\\MCIE\\|logo-mcie", RegexOptions.IgnoreCase); }
        static bool DeWindows(string f)
        {
            // Dossiers des fabricants, remplis a l'usine
            if (Regex.IsMatch(f, @"^[A-Z]:\\Windows\\Web\\(Wallpaper\\)?(Acer|Asus|Dell|Dynabook|Fujitsu|Gigabyte|HP|Huawei|Lenovo|LG|Medion|Microsoft|MSI|Packard Bell|Samsung|Sony|Surface|Terra|Thomson|Toshiba|VAIO)[^\\]*\\", RegexOptions.IgnoreCase)) return true;
            if (!Regex.IsMatch(f, @"^[A-Z]:\\Windows\\Web\\(Wallpaper|4K|Screen)\\", RegexOptions.IgnoreCase)) return false;
            if (!Regex.IsMatch(Path.GetFileName(f.Replace('\\', '/')), @"^img\d+\w*\.(jpg|png)$", RegexOptions.IgnoreCase)) return false;
            // Une entreprise remplace parfois img0.jpg par son image : le fichier n'appartient alors plus a Windows (TrustedInstaller)
            return Lire("FOND_PROPRIETAIRE", () => File.GetAccessControl(f, AccessControlSections.Owner).GetOwner(typeof(SecurityIdentifier)).Value) == "S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464";
        }
    }

    // ------------------------------------------------------------------ Contenu de la cle
    class Cle
    {
        public readonly string Racine, Mcie, Windows; public string CompteSecours = "", MotSecours = "", LienPro = "", LienFamille = "", ServeurGlpi = "", CleOffice = "";
        public readonly List<string> Manques = new List<string>();
        public readonly List<Logiciel> Logiciels = new List<Logiciel>();
        public readonly List<Entreprise> Entreprises = new List<Entreprise>();
        public double Octets;                                                  // Windows et logiciels courants, sans bureautique
        public bool OfficeLa, LibreLa, GlpiLa, AideLa;
        readonly Dictionary<string, int> editions = new Dictionary<string, int>();
        public int Index(string edition) { int i; return editions.TryGetValue(edition ?? "", out i) ? i : 0; }
        public string ImageWindows { get { return new[] { "install.swm", "install.wim" }.Select(x => Path.Combine(Windows, "sources", x)).FirstOrDefault(File.Exists); } }

        public Cle(string racine)
        {
            Racine = racine; Mcie = Path.Combine(racine, "MCIE"); Windows = Path.Combine(racine, "Windows11");
            if (!File.Exists(Path.Combine(Mcie, "config.ini")) || !File.Exists(Path.Combine(Mcie, "Scripts", "MiseANiveau.ps1")) || !File.Exists(Path.Combine(Windows, "setup.exe")) || ImageWindows == null)
            { Manques.Add("Ce programme se lance depuis une clé de mise à niveau MCIE. Des fichiers manquent ici : recréez-la avec MCIE-CLE, bloc « Mise à niveau »."); return; }
            // Copie de la cle sur le disque du PC : il faudrait « retirer la cle » sans fin, et C:\MCIE serait efface en meme temps que copie
            if (!Poste.Essai && string.Equals(Path.GetPathRoot(Path.GetFullPath(racine)), Path.GetPathRoot(Environment.SystemDirectory), StringComparison.OrdinalIgnoreCase))
            { Manques.Add("Lancez ce programme depuis la clé USB de mise à niveau, pas depuis une copie sur le disque de Windows."); return; }
            var c = Lire(Path.Combine(Mcie, "config.ini"));
            CompteSecours = Val(c, "COMPTE_ADMIN2"); MotSecours = Val(c, "MDP_ADMIN2"); ServeurGlpi = Val(c, "GLPI_SERVEUR"); CleOffice = Val(c, "CLE_OFFICE2021");
            // Fichier fait par CREER-CLE, jamais copie sur les PC : editions de Windows de la cle, lien Bitdefender des particuliers
            var m = Lire(Path.Combine(Mcie, "mise-a-niveau.ini"));
            foreach (var x in Val(m, "EDITIONS").Split('|').Select(x => x.Split(';')).Where(x => x.Length == 2)) editions[x[1]] = int.Parse(x[0]);
            LienPro = Val(c, "LIEN_BITDEFENDER"); LienFamille = Val(m, "LIEN_BITDEFENDER_FAMILLE");
            if (File.Exists(Path.Combine(Mcie, "apps.txt")))
                foreach (var f in File.ReadAllLines(Path.Combine(Mcie, "apps.txt")).Where(l => l.Trim() != "" && !l.TrimStart().StartsWith("#")).Select(l => l.Split(';')).Where(f => f.Length > 5))
                    Logiciels.Add(new Logiciel { Num = f[0].Trim(), Nom = f[1], Type = f[2], Fichier = f[3], Detection = new Regex(f[5], RegexOptions.IgnoreCase), SurCle = f[2] == "bitdefender" || File.Exists(Path.Combine(Mcie, f[3].Replace('\\', Path.DirectorySeparatorChar))) });
            OfficeLa = Directory.Exists(Path.Combine(Mcie, "Office", "Office", "Data")); LibreLa = File.Exists(Path.Combine(Mcie, "LibreOffice", "LibreOffice.msi"));
            AideLa = File.Exists(Path.Combine(Mcie, "Aide", "MCIE-Aide.exe"));      // absent quand Aide MCIE est mis de cote (AIDE_MCIE dans config.ini)
            var tags = Path.Combine(Mcie, "GLPI", "tags.txt");
            if (File.Exists(tags) && ServeurGlpi != "" && File.Exists(Path.Combine(Mcie, "GLPI", "GLPI-Agent.msi"))) LireEntreprises(File.ReadAllLines(tags));
            GlpiLa = Entreprises.Count > 0;
            Octets = Copie.Lister(this, new Reponses { Glpi = true, ToutesApps = true }).Sum(f => (double)f.Octets);
        }
        public void LireEntreprises(IEnumerable<string> lignes)
        {
            Entreprises.Clear();
            foreach (var l in lignes.Where(l => l.Trim() != "" && l[0] != '#'))
            {
                var nue = Regex.Replace(l, @"\s*;\s*sans contrat\s*$", "", RegexOptions.IgnoreCase);       // mention mise par GLPI ; sans elle, l'entreprise est sous contrat
                var f = nue.Split(new[] { ';' }, 2); var tag = f[0].Trim(); var nom = f.Length > 1 && f[1].Trim() != "" ? f[1].Trim() : tag;
                if (tag != "") Entreprises.Add(new Entreprise { Tag = tag, Nom = nom, Cherche = Simplifier(nom + (nom == tag ? "" : " " + tag)), Contrat = nue == l });
            }
            Entreprises.Sort((a, b) => string.Compare(a.Nom, b.Nom, StringComparison.CurrentCultureIgnoreCase));
        }
        // Bouton « Rafraîchir » : la liste du depot prive, relue par Internet et remise sur la cle pour les PC suivants. GLPI\acces.ini (fait par
        // CREER-CLE, jamais copie sur le PC) donne l'adresse et le token en lecture seule. Memes regles que Read-TagsGlpi. Rend null et l'erreur en cas d'echec
        public List<string> RelireListe(out string erreur)
        {
            erreur = ""; var acces = Lire(Path.Combine(Mcie, "GLPI", "acces.ini")); string adresse = Val(acces, "LISTE"), token = Val(acces, "TOKEN"), tags = Path.Combine(Mcie, "GLPI", "tags.txt"), prov = tags.Replace("tags.txt", "tags.tmp");
            if (adresse == "" || token == "") { erreur = "Cette clé ne sait pas le faire : mettez-la à jour avec MCIE-CLE."; return null; }
            byte[] octets = null; int code = 0;
            try
            {
                ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
                var q = (HttpWebRequest)WebRequest.Create(adresse); q.UserAgent = "MCIE-CLE"; q.Accept = "application/vnd.github.raw+json"; q.Headers["Authorization"] = "Bearer " + token; q.AllowAutoRedirect = false; q.Timeout = q.ReadWriteTimeout = 15000;
                using (var r = (HttpWebResponse)q.GetResponse()) using (var s = r.GetResponseStream()) using (var m = new MemoryStream()) { code = (int)r.StatusCode; s.CopyTo(m); octets = m.ToArray(); }
            }
            catch (WebException x) { var r = x.Response as HttpWebResponse; code = r == null ? 0 : (int)r.StatusCode; }
            catch (Exception) { code = 0; }
            if (code != 200) { erreur = code >= 300 && code < 500 ? "Accès refusé à la liste : mettez la clé à jour avec MCIE-CLE." : "Pas de réponse d'Internet. Vérifiez le réseau, puis réessayez."; return null; }
            string texte; try { texte = new UTF8Encoding(false, true).GetString(octets); } catch (ArgumentException) { texte = Encoding.GetEncoding(1252).GetString(octets); }
            var vus = new HashSet<string>(StringComparer.OrdinalIgnoreCase); var l = new List<string>();
            foreach (var ligne in texte.TrimStart('\uFEFF').Split('\n').Select(x => x.Trim()).Where(x => x != "" && x[0] != '#' && !Regex.IsMatch(x, @"(^|;)\s*non utilis", RegexOptions.IgnoreCase)))
            {
                var f = ligne.Split(new[] { ';' }, 2); var tag = f[0].Trim(); var nom = f.Length > 1 ? f[1].Trim() : "";
                if (tag != "" && tag.Length <= 100 && !tag.Any(x => x == '"' || char.IsControl(x)) && vus.Add(tag)) l.Add(nom == "" ? tag : tag + ";" + nom);
            }
            if (l.Count == 0) { erreur = "Pas de réponse d'Internet. Vérifiez le réseau, puis réessayez."; return null; }
            try { File.WriteAllLines(prov, l, new UTF8Encoding(false)); File.Copy(prov, tags, true); File.Delete(prov); } catch (Exception) { }       // cle protegee en ecriture : la liste sert quand meme pour ce PC
            return l;
        }
        // Tous les mots tapes doivent s'y trouver ; les noms qui commencent par la recherche passent devant
        public List<Entreprise> Chercher(string texte)
        {
            var q = Simplifier(texte).Trim(); var mots = q.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            return Entreprises.Where(e => mots.All(e.Cherche.Contains)).OrderBy(e => q != "" && e.Cherche.StartsWith(q) ? 0 : 1).ToList();
        }
        static string Simplifier(string s)
        {
            var b = new StringBuilder();
            foreach (var x in s.Replace("œ", "oe").Replace("Œ", "OE").ToLowerInvariant().Normalize(NormalizationForm.FormD))
                if (System.Globalization.CharUnicodeInfo.GetUnicodeCategory(x) != System.Globalization.UnicodeCategory.NonSpacingMark) b.Append(char.IsLetterOrDigit(x) ? x : ' ');
            return b.ToString();
        }
        public static Dictionary<string, string> Lire(string fichier)
        {
            var d = new Dictionary<string, string>();
            if (!string.IsNullOrEmpty(fichier) && File.Exists(fichier))
                foreach (var l in File.ReadAllLines(fichier)) { int i = l.IndexOf('='); if (i > 0 && !l.TrimStart().StartsWith("#")) d[l.Substring(0, i).Trim()] = l.Substring(i + 1).Trim(); }
            return d;
        }
        public static string Val(Dictionary<string, string> d, string k) { string v; return d.TryGetValue(k, out v) ? v : ""; }
    }
}
