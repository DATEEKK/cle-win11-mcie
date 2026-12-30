// MCIE-CLE.exe : outils communs (GitHub, token, cles USB, fichiers du PC, versions de Windows 11).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Mcie
{
    class VersionWindows
    {
        public string Nom;      // 26H2
        public DateTime Sortie;
        public int Build;       // 26300
    }

    // Resultat du controle fait chaque semaine par GitHub (tests\controle\Veille.ps1), et de l'essai complet du mois
    class Controle
    {
        public DateTime Date; public readonly List<string> Problemes = new List<string>(), Infos = new List<string>();
        public bool Arrete { get { return (DateTime.Now - Date).TotalDays > 21; } }      // GitHub arrete les controles d'un depot sans activite depuis 60 jours
    }

    class DisqueUsb { public int Numero; public string Nom = ""; public long Taille; public string Lettres = ""; public string Etiquette = ""; public string Contenu = "", Date = ""; public bool Protege; }   // Contenu : sorte de cle MCIE deja dessus (Pro, Famille, MiseANiveau). Protege : porte Windows ou MCIE-CLE
    class FichierPc { public string Id, Nom, Detail, Etat; public bool Present; public long Taille; public DateTime Date; }

    static class Outils
    {
        public static string Repo;   // copie GitHub (depot) utilisee, null si introuvable
        public const string UrlDepot = "https://github.com/DATEEKK/cle-win11-mcie.git";
        const string UrlBrut = "https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/{0}/appli/";
        static volatile string revision = "main";      // dernier envoi sur GitHub : son adresse est toujours a jour, alors que « main » a jusqu'a 5 minutes de retard

        // Derniere version du logiciel publiee sur GitHub (appli/version.txt), null si injoignable
        public static Version VersionLogicielEnLigne()
        {
            try
            {
                ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
                try
                {
                    using (var w = new WebClient())
                    {
                        w.Headers[HttpRequestHeader.UserAgent] = "MCIE-CLE"; w.Headers[HttpRequestHeader.Accept] = "application/vnd.github.sha";
                        var s = w.DownloadString("https://api.github.com/repos/DATEEKK/cle-win11-mcie/commits/main").Trim();
                        revision = Regex.IsMatch(s, "^[0-9a-f]{40}$") ? s : "main";
                    }
                }
                catch { revision = "main"; }
                using (var w = new WebClient())
                {
                    w.Headers[HttpRequestHeader.UserAgent] = "MCIE-CLE";
                    w.Headers[HttpRequestHeader.CacheControl] = "no-cache";
                    return new Version(w.DownloadString(string.Format(UrlBrut, revision) + "version.txt").Trim());
                }
            }
            catch { return null; }
        }

        // Ligne « NOM=valeur » de MCIE\config.ini de la configuration, "" si absente
        public static string Reglage(string nom)
        {
            try { return File.ReadAllLines(Path.Combine(Repo, "MCIE", "config.ini")).Where(l => l.StartsWith(nom + "=")).Select(l => l.Substring(nom.Length + 1).Trim()).FirstOrDefault() ?? ""; }
            catch { return ""; }
        }

        // null : GitHub ne repond pas, ou aucun controle encore fait
        public static Controle LireControle()
        {
            try
            {
                string texte; var test = Environment.GetEnvironmentVariable("MCIE_CONTROLE_TEST");
                if (!string.IsNullOrEmpty(test)) texte = File.ReadAllText(test);
                else
                {
                    ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
                    using (var w = new WebClient { Encoding = Encoding.UTF8 })
                    {
                        w.Headers[HttpRequestHeader.UserAgent] = "MCIE-CLE"; w.Headers[HttpRequestHeader.CacheControl] = "no-cache";
                        texte = w.DownloadString("https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/veille/etat.txt");
                    }
                }
                var c = new Controle(); DateTime d;
                foreach (var l in texte.Split('\n'))
                {
                    int i = l.IndexOf('='); if (i < 0) continue;
                    string nom = l.Substring(0, i), v = l.Substring(i + 1).Trim(); if (v == "") continue;
                    if (nom == "DATE" && DateTime.TryParseExact(v, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d)) c.Date = d;
                    else if (nom == "PROBLEME") c.Problemes.Add(v);
                    else if (nom == "INFO") c.Infos.Add(v);
                    else if (nom == "ESSAI" || nom == "ESSAI_NOUVEAU")      // 26H2;2026-12-21;OK;detail
                    {
                        var e = v.Split(new[] { ';' }, 4); if (e.Length < 3 || !DateTime.TryParseExact(e[1], "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d)) continue;
                        var phrase = "Installation complète de Windows 11 " + e[0] + " essayée le " + d.ToString("dd/MM/yyyy") + " : " + (e[2] == "OK" ? "réussie" : "en échec") + (e.Length > 3 && e[3] != "" ? " (" + e[3] + ")" : "");
                        if (e[2] == "OK" || nom == "ESSAI_NOUVEAU") c.Infos.Add(phrase); else c.Problemes.Add(phrase);
                    }
                }
                return c.Date == default(DateTime) ? null : c;
            }
            catch { return null; }
        }

        // ---- Token GitHub de l'utilisateur : lit le depot prive de l'entreprise (mot de passe MCIE07, Bitdefender, AnyDesk).
        // Meme fichier et meme format que CREER-CLE (ConvertFrom-SecureString) : chiffre pour la session Windows de l'utilisateur.
        const string UrlPrive = "https://api.github.com/repos/DATEEKK/cle-win11-mcie-prive/contents/config-prive.ini";
        static string FichierToken { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MCIE", "token-github.txt"); } }

        public static string LireToken()
        {
            try
            {
                var hexa = File.ReadAllText(FichierToken).Trim();
                var octets = Enumerable.Range(0, hexa.Length / 2).Select(i => Convert.ToByte(hexa.Substring(2 * i, 2), 16)).ToArray();
                return Encoding.Unicode.GetString(ProtectedData.Unprotect(octets, null, DataProtectionScope.CurrentUser));
            }
            catch { return ""; }
        }

        public static void EnregistrerToken(string token)
        {
            var octets = ProtectedData.Protect(Encoding.Unicode.GetBytes(token), null, DataProtectionScope.CurrentUser);
            Directory.CreateDirectory(Path.GetDirectoryName(FichierToken));
            File.WriteAllText(FichierToken, string.Concat(octets.Select(o => o.ToString("x2"))), Encoding.ASCII);
        }

        // Date de fin du token, donnee par GitHub au dernier essai (null : sans fin, ou pas de reponse)
        public static DateTime? FinToken;
        // 200 : bon ; 401 : refuse ; 403 / 404 : pas d'acces au depot prive ; 0 : GitHub ne repond pas
        public static int TesterToken(string token)
        {
            FinToken = null;
            try
            {
                ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
                var test = Environment.GetEnvironmentVariable("MCIE_TOKEN_TEST");
                var q = (HttpWebRequest)WebRequest.Create(string.IsNullOrEmpty(test) ? UrlPrive : test);
                q.UserAgent = "MCIE-CLE"; q.Accept = "application/vnd.github+json"; q.Timeout = 20000;
                q.Headers[HttpRequestHeader.Authorization] = "Bearer " + token;
                using (var rep = (HttpWebResponse)q.GetResponse())
                {
                    DateTime d; var fin = rep.Headers["github-authentication-token-expiration"] ?? "";      // 2027-01-20 12:00:00 UTC
                    if (fin.Length >= 10 && DateTime.TryParseExact(fin.Substring(0, 10), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d)) FinToken = d;
                    return (int)rep.StatusCode;
                }
            }
            catch (WebException e) { var rep = e.Response as HttpWebResponse; return rep == null ? 0 : (int)rep.StatusCode; }
            catch { return 0; }
        }

        public static string TelechargerInstallateur()
        {
            var f = Path.Combine(Path.GetTempPath(), "MCIE-CLE-Setup.exe");
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            using (var w = new WebClient()) { w.Headers[HttpRequestHeader.UserAgent] = "MCIE-CLE"; w.DownloadFile(string.Format(UrlBrut, revision) + "MCIE-CLE-Setup.exe", f); }
            return f;
        }
        static string Reglages { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"MCIE\MCIE-CLE.ini"); } }
        public static string DossierParDefaut { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "MCIE-CLE"); } }

        public static bool EstDepot(string d)
        {
            return !string.IsNullOrEmpty(d) && File.Exists(Path.Combine(d, "CREER-CLE.bat")) && Directory.Exists(Path.Combine(d, ".git"));
        }

        // Ordre : dossier de l'exe (copie portable), reglage enregistre, emplacements connus
        public static string TrouverDepot()
        {
            var exe = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            var candidats = new List<string> { exe, Path.GetDirectoryName(exe) };
            try { foreach (var l in File.ReadAllLines(Reglages)) if (l.StartsWith("depot=")) candidats.Add(l.Substring(6).Trim()); } catch { }
            var docs = new[] { Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Documents") };
            candidats.Add(DossierParDefaut);
            foreach (var d in docs)
            {
                if (string.IsNullOrEmpty(d)) continue;
                candidats.Add(Path.Combine(d, "cle-win11-mcie-git"));
                candidats.Add(Path.Combine(d, @"WIN11\cle-win11-mcie"));
                candidats.Add(Path.Combine(d, "cle-win11-mcie"));
            }
            foreach (var c in candidats) if (EstDepot(c)) return c;
            return null;
        }

        public static void Enregistrer(string depot)
        {
            try { Directory.CreateDirectory(Path.GetDirectoryName(Reglages)); File.WriteAllText(Reglages, "depot=" + depot + "\r\n"); } catch { }
            Repo = depot;
        }
        public const string PageVersions = "https://learn.microsoft.com/fr-fr/windows/release-health/windows11-release-information";
        const string PageVersionsEn = "https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information";

        // git sans aucune fenetre ni demande de connexion
        public static string Git(string args, int delaiMs, out int code)
        {
            return Git(args, delaiMs, out code, Repo, false);
        }

        // interactif : autorise la fenetre de connexion GitHub (premier telechargement)
        public static string Git(string args, int delaiMs, out int code, string dossier, bool interactif)
        {
            code = -1;
            try
            {
                var psi = new ProcessStartInfo("git", "-c safe.directory=* " + (interactif ? "" : "-c credential.interactive=never ") + args)   // safe.directory : dossier cree par un autre compte Windows
                {
                    WorkingDirectory = dossier, UseShellExecute = false, CreateNoWindow = true,
                    RedirectStandardOutput = true, RedirectStandardError = true,
                    StandardOutputEncoding = Encoding.UTF8
                };
                psi.EnvironmentVariables["GIT_TERMINAL_PROMPT"] = "0";
                if (!interactif) psi.EnvironmentVariables["GCM_INTERACTIVE"] = "never";
                using (var p = Process.Start(psi))
                {
                    var sortie = p.StandardOutput.ReadToEndAsync();
                    var erreur = p.StandardError.ReadToEndAsync();
                    if (!p.WaitForExit(delaiMs)) { try { p.Kill(); } catch { } return "delai depasse"; }
                    code = p.ExitCode;
                    return (sortie.Result + erreur.Result).Trim();
                }
            }
            catch (System.ComponentModel.Win32Exception) { code = -2; return "Git n'est pas installé sur ce PC."; }
            catch (Exception e) { return e.Message; }
        }

        // git pull. Un verrou laisse par une coupure de courant bloquerait toutes les mises a jour : il est retire s'il est ancien
        public static string Tirer(int delaiMs, out int code)
        {
            var sortie = Git("pull --ff-only origin main", delaiMs, out code);
            if (code != 0 && sortie.Contains("index.lock"))
                try
                {
                    var v = Path.Combine(Repo, ".git", "index.lock");
                    if (File.Exists(v) && (DateTime.Now - File.GetLastWriteTime(v)).TotalMinutes > 10) { File.Delete(v); sortie = Git("pull --ff-only origin main", delaiMs, out code); }
                }
                catch { }
            return sortie;
        }

        // Nombre de changements qui touchent cette sorte de cle depuis l'envoi donne, null si inconnu. Le reste du depot (logiciel, notice...) ne rend pas une cle ancienne
        public static string Retard(string commit, string sorte)
        {
            var quoi = sorte == "MiseANiveau" ? "MCIE tools/Creer-Cle.ps1 appli/MISE-A-NIVEAU-WIN11.exe \":(exclude)MCIE/WinPE\" \":(exclude)MCIE/Scripts/Specialize.ps1\" \":(exclude)MCIE/pilotes.txt\""
                : "MCIE autounattend.xml tools/Creer-Cle.ps1 \":(exclude)MCIE/Scripts/MiseANiveau.ps1\"" + (sorte == "Famille" ? " \":(exclude)MCIE/Aide\"" : "");
            return Git("rev-list --count " + commit + "..HEAD -- " + quoi);
        }

        // Place libre sur le disque des fichiers gardes sur le PC, -1 si inconnue
        public static double Libre() { try { return new DriveInfo(Path.GetPathRoot(Path.GetFullPath(Repo))).AvailableFreeSpace; } catch { return -1; } }

        // Version de l'outil presente dans le depot (appli\MCIE-CLE.exe), null si absente
        public static Version VersionOutilDepot(out string chemin)
        {
            chemin = Repo == null ? null : Path.Combine(Repo, @"appli\MCIE-CLE.exe");
            try { return chemin != null && File.Exists(chemin) ? AssemblyName.GetAssemblyName(chemin).Version : null; } catch { return null; }
        }

        public static string Git(string args)
        {
            int code; var r = Git(args, 30000, out code);
            return code == 0 ? r : null;
        }

        public static List<VersionWindows> VersionsMicrosoft()
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            string html;
            using (var w = new WebClient())
            {
                w.Headers[HttpRequestHeader.UserAgent] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) MCIE-CLE/1.0";
                w.Encoding = Encoding.UTF8;
                var test = Environment.GetEnvironmentVariable("MCIE_PAGE_TEST");
                html = string.IsNullOrEmpty(test) ? w.DownloadString(PageVersionsEn) : File.ReadAllText(test);
            }
            var texte = WebUtility.HtmlDecode(Regex.Replace(html, "<[^>]+>", " "));
            var builds = new Dictionary<string, int>();
            foreach (Match m in Regex.Matches(texte, @"Version\s+(\d{2}H\d)\s*\(OS build (\d{5})\)"))
                if (!builds.ContainsKey(m.Groups[1].Value)) builds[m.Groups[1].Value] = int.Parse(m.Groups[2].Value);

            var liste = new List<VersionWindows>();
            foreach (Match tr in Regex.Matches(html, "<tr[^>]*>(.*?)</tr>", RegexOptions.Singleline | RegexOptions.IgnoreCase))
            {
                var cellules = Regex.Matches(tr.Groups[1].Value, "<t[dh][^>]*>(.*?)</t[dh]>", RegexOptions.Singleline | RegexOptions.IgnoreCase)
                    .Cast<Match>().Select(c => WebUtility.HtmlDecode(Regex.Replace(c.Groups[1].Value, "<[^>]+>", "")).Trim()).ToList();
                if (cellules.Count < 3 || !Regex.IsMatch(cellules[0], @"^\d{2}H\d$")) continue;
                DateTime d;
                var date = cellules.FirstOrDefault(c => DateTime.TryParseExact(c, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d));
                if (date == null || liste.Any(v => v.Nom == cellules[0])) continue;
                int b; builds.TryGetValue(cellules[0], out b);
                liste.Add(new VersionWindows { Nom = cellules[0], Sortie = DateTime.ParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture), Build = b });
            }
            return liste.OrderByDescending(v => v.Sortie).ToList();
        }

        // Cle MCIE branchee : lecteur qui contient MCIE\version.txt
        public static string TrouverCle(out string version)
        {
            version = null;
            foreach (var d in DriveInfo.GetDrives())
            {
                try
                {
                    if (!d.IsReady || d.DriveType == DriveType.CDRom) continue;
                    var f = Path.Combine(d.RootDirectory.FullName, @"MCIE\version.txt");
                    if (File.Exists(f)) { version = File.ReadAllText(f).Trim(); return d.Name.TrimEnd('\\'); }
                }
                catch { }
            }
            return null;
        }

        public static int BuildDe(string texte)
        {
            if (texte == null) return 0;
            var m = Regex.Match(texte, @"\b(2\d{4})\.\d+");
            return m.Success ? int.Parse(m.Groups[1].Value) : 0;
        }

        // Les cles normales d'abord, puis les gros disques (sauvegardes) et les cles trop petites
        // Disque USB qui porte Windows, ce dossier MCIE-CLE (cache compris) ou le dossier temporaire : montre, jamais choisi (Creer-Cle.ps1 le refuse aussi)
        static List<DisqueUsb> Ranger(List<DisqueUsb> l)
        {
            var pris = new List<string>();
            foreach (var c in new[] { Repo, Environment.GetEnvironmentVariable("SystemRoot"), Environment.GetEnvironmentVariable("TEMP") })
                if (!string.IsNullOrEmpty(c) && c.Length > 1 && c[1] == ':' && char.IsLetter(c[0])) pris.Add(char.ToUpperInvariant(c[0]) + ":");
            foreach (var d in l) d.Protege = (d.Lettres ?? "").Split(' ').Any(x => pris.Contains(x.ToUpperInvariant()));
            return l.Where(d => d.Taille > 0).OrderBy(d => d.Taille < CleMini || d.Protege ? 2 : d.Taille >= GrosDisque ? 1 : 0).ThenBy(d => d.Numero).ToList();
        }
        public const long CleMini = 13L << 30, GrosDisque = 260000000000;      // minimum : cle de 16 Go, comme dans Creer-Cle.ps1

        // Cle MCIE entiere : Creer-Cle.ps1 peut la mettre a jour sans la formater (memes conditions que Get-CleMcie, qui la controle ensuite en detail)
        static void Reconnaitre(DisqueUsb d)
        {
            var v = new DriveInfo(d.Lettres.Substring(0, 2)); d.Etiquette = v.VolumeLabel;
            var f = Path.Combine(v.RootDirectory.FullName, @"MCIE\version.txt");
            if (d.Lettres.Length != 2 || v.DriveFormat != "FAT32" || !File.Exists(f)) return;
            var m = Regex.Match(File.ReadAllText(f), @"(\d\d/\d\d/\d{4}).*? - Edition : (\w+)");
            if (m.Success && d.Etiquette == (m.Groups[2].Value == "MiseANiveau" ? "MCIE_W10W11" : "WIN11_MCIE")) { d.Date = m.Groups[1].Value; d.Contenu = m.Groups[2].Value; }
        }
        // ---- Cles USB branchees (disques USB, jamais les disques internes)
        public static List<DisqueUsb> Disques()
        {
            var liste = new List<DisqueUsb>();
            var test = Environment.GetEnvironmentVariable("MCIE_DISQUES_TEST");
            if (!string.IsNullOrEmpty(test))
            {
                foreach (var l in test.Split(';')) { var c = l.Split('|'); if (c.Length >= 4) liste.Add(new DisqueUsb { Numero = int.Parse(c[0]), Nom = c[1], Taille = long.Parse(c[2]), Lettres = c[3], Contenu = c.Length > 4 ? c[4] : "", Date = c.Length > 5 ? c[5] : "" }); }
                return Ranger(liste);
            }
            try
            {
                const string espace = @"\\.\root\Microsoft\Windows\Storage";
                using (var q = new ManagementObjectSearcher(espace, "SELECT Number, FriendlyName, Size FROM MSFT_Disk WHERE BusType = 7"))
                    foreach (ManagementObject d in q.Get())
                        liste.Add(new DisqueUsb { Numero = Convert.ToInt32(d["Number"]), Nom = Convert.ToString(d["FriendlyName"]).Trim(), Taille = Convert.ToInt64(d["Size"]) });
                using (var q = new ManagementObjectSearcher(espace, "SELECT DiskNumber, DriveLetter FROM MSFT_Partition"))
                    foreach (ManagementObject p in q.Get())
                    {
                        var lettre = Convert.ToChar(p["DriveLetter"]);
                        var d = liste.FirstOrDefault(x => x.Numero == Convert.ToInt32(p["DiskNumber"]));
                        if (d != null && char.IsLetter(lettre)) d.Lettres = (d.Lettres + " " + lettre + ":").Trim();
                    }
            }
            catch
            {
                liste.Clear();
                try
                {
                    using (var q = new ManagementObjectSearcher("SELECT Index, Model, Size FROM Win32_DiskDrive WHERE InterfaceType = 'USB'"))
                        foreach (ManagementObject d in q.Get())
                            if (d["Size"] != null) liste.Add(new DisqueUsb { Numero = Convert.ToInt32(d["Index"]), Nom = Convert.ToString(d["Model"]).Trim(), Taille = Convert.ToInt64(d["Size"]) });
                }
                catch { }
            }
            foreach (var d in liste)
            {
                try { Reconnaitre(d); } catch { }
            }
            return Ranger(liste);
        }

        // ---- Fichiers gardes sur le PC (dossier cache du depot). sorte : Pro, Famille ou MiseANiveau, chacune a sa propre image de Windows
        public static List<FichierPc> Fichiers(string sorte)
        {
            bool niveau = sorte == "MiseANiveau";
            var cache = Repo == null ? "" : Path.Combine(Repo, "cache");
            var l = new List<FichierPc>
            {
                new FichierPc { Id = "windows", Nom = "Windows 11", Detail = "Fichier d'origine téléchargé chez Microsoft" },
                new FichierPc { Id = "image", Nom = niveau ? "Image de mise à niveau" : "Image Windows 11 " + sorte, Detail = niveau ? "Windows 11 Pro et Famille, pour cette clé seulement" : "Construite à partir du fichier Microsoft" },
                new FichierPc { Id = "office", Nom = "Office", Detail = "Microsoft 365 et Office 2021" },
                new FichierPc { Id = "logiciels", Nom = "Logiciels", Detail = "Chrome, VLC, WinRAR, Adobe Reader, LibreOffice" },
                new FichierPc { Id = "pilotes", Nom = "Pilotes", Detail = "Graphique, réseau, Wi-Fi, stockage" }
            };
            foreach (var f in l) f.Etat = f.Id == "image" ? "À préparer" : "À télécharger";
            var vus = niveau ? l.GetRange(0, 4) : l;     // sans les pilotes : le PC du client garde les siens
            if (!Directory.Exists(cache)) return vus;
            Mesurer(l[0], Directory.GetFiles(cache, "*.esd"));
            foreach (var d in Directory.GetDirectories(cache, "windows-*"))
            {
                var pret = Path.Combine(d, "pret.txt");
                var nom = Path.GetFileName(d); var pour = nom.StartsWith("windows-famille-") ? "Famille" : nom.StartsWith("windows-niveau-") ? "MiseANiveau" : "Pro";
                if (!File.Exists(pret) || pour != sorte) continue;
                Mesurer(l[1], Tous(d)); l[1].Date = File.GetLastWriteTime(pret);
            }
            Mesurer(l[2], Tous(Path.Combine(cache, @"office" + Path.DirectorySeparatorChar + "Office")));
            var data = Path.Combine(cache, "office", "Office", "Data");
            if (Directory.Exists(data)) foreach (var d in Directory.GetDirectories(data)) l[2].Date = Directory.GetLastWriteTime(d);
            Mesurer(l[3], Tous(Path.Combine(cache, "installeurs")));
            Mesurer(l[4], Tous(Path.Combine(cache, "pilotes")));
            var marques = Directory.Exists(Path.Combine(cache, "pilotes")) ? Directory.GetFiles(Path.Combine(cache, "pilotes"), "guid.txt", SearchOption.AllDirectories) : new string[0];
            if (marques.Length > 0) { l[4].Date = marques.Max(m => File.GetLastWriteTime(m)); l[4].Detail += " : " + marques.Length + (marques.Length > 1 ? " pilotes" : " pilote"); }
            foreach (var f in l) if (f.Taille > 0) { f.Present = true; f.Etat = "Sur ce PC"; }
            // Creer-Cle.ps1 efface le fichier de Microsoft une fois l'image faite : rien ne manque pour creer une cle
            if (!l[0].Present && l[1].Present) { l[0].Present = true; l[0].Etat = "Plus nécessaire"; l[0].Detail = "Effacé une fois l'image prête, repris si besoin"; }
            // logiciels : dire lesquels manquent
            var noms = new[] { "GoogleChrome.msi", "Chrome", "VLC.msi", "VLC", "WinRAR.exe", "WinRAR", "AdobeReader.exe", "Adobe Reader", "LibreOffice.msi", "LibreOffice" };
            var manque = new List<string>();
            for (int i = 0; i < noms.Length; i += 2) if (!File.Exists(Path.Combine(cache, "installeurs", noms[i]))) manque.Add(noms[i + 1]);
            if (l[3].Present && manque.Count > 0) { l[3].Present = false; l[3].Etat = "Incomplet"; l[3].Detail = "Il manque " + string.Join(", ", manque.ToArray()); }
            return vus;
        }
        static string[] Tous(string d) { try { return Directory.Exists(d) ? Directory.GetFiles(d, "*", SearchOption.AllDirectories) : new string[0]; } catch { return new string[0]; } }
        static void Mesurer(FichierPc f, string[] fichiers)
        {
            foreach (var x in fichiers)
                try { var i = new FileInfo(x); f.Taille += i.Length; if (i.LastWriteTime > f.Date) f.Date = i.LastWriteTime; } catch { }
        }

        public static string Go(double octets)
        {
            var fr = CultureInfo.GetCultureInfo("fr-FR");
            return octets >= 1e9 ? (octets / 1073741824.0).ToString("0.0", fr) + " Go" : (octets / 1048576.0).ToString("0", fr) + " Mo";
        }

        public static void Ouvrir(string url)
        {
            try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
        }
    }
}
