// Travail de fond : copie de la cle vers C:, puis installateur de Microsoft en mise a niveau sur place. Aucun reglage du client n'est change ici.
// Deux passages : le premier, lance depuis la cle, copie tout ; le second (/suite), lance depuis C:\MCIE, laisse retirer la cle et fait la suite.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;

using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using Microsoft.Win32;

namespace Mcie
{
    class Reponses
    {
        public string Profil = "", Office = "AUCUNE", CleOffice = "", Tag = "", NomEntreprise = "", Absence = "";      // Profil : PRO, CONTRAT ou PARTICULIER ; Absence : ABSENTE ou NON_VERIFIEE, sans entreprise de la liste
        public bool Secours = true, PowerShell = true, Glpi, ToutesApps; public readonly HashSet<string> Apps = new HashSet<string>();
        public bool Particulier { get { return Profil == "PARTICULIER"; } }
    }
    class Fichier { public string Source, Cible; public long Octets; }

    static class Lieux
    {
        // MCIE_RACINE_TEST : dossier utilise a la place de C:\ pour les essais
        public static readonly string C = Environment.GetEnvironmentVariable("MCIE_RACINE_TEST") ?? Path.GetPathRoot(Environment.SystemDirectory);
        public static readonly string Mcie = Path.Combine(C, "MCIE"), Sources = Path.Combine(C, "MCIE-W11"), Logs = Path.Combine(Mcie, "Logs"), Programme = Path.Combine(Mcie, "MISE-A-NIVEAU-WIN11.exe");
        public static void Journal(string texte)
        {
            try { Directory.CreateDirectory(Logs); File.AppendAllText(Path.Combine(Logs, "mise-a-niveau.log"), DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + texte + "\r\n", Encoding.UTF8); } catch { }
        }
        // Duree des etapes pour le rapport final (meme fichier que Start-McieEtape)
        public static void Etape(string nom) { try { File.AppendAllText(Path.Combine(Logs, "durees.txt"), DateTime.UtcNow.Ticks + "|" + nom + "\r\n", new UTF8Encoding(false)); } catch { } }
        // Lance un programme sans fenetre et attend sa fin
        public static int Lancer(string programme, string arguments, Func<bool> attendre = null)
        {
            var i = new ProcessStartInfo(programme, arguments) { UseShellExecute = false, CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden };
            using (var p = Process.Start(i)) { while (!p.WaitForExit(1000)) if (attendre != null) attendre(); return p.ExitCode; }
        }
        public static int Script(string etape)
        {
            var essai = Environment.GetEnvironmentVariable("MCIE_LANCE_TEST");
            if (essai != null) return Lancer(essai, "script " + etape);
            return Lancer(Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"), "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(Mcie, @"Scripts\MiseANiveau.ps1") + "\" -Etape " + etape);
        }
        public static void Effacer(string dossier)
        {
            if (!Directory.Exists(dossier)) return;
            foreach (var f in Directory.GetFiles(dossier, "*", SearchOption.AllDirectories)) try { File.SetAttributes(f, FileAttributes.Normal); } catch { }
            Directory.Delete(dossier, true);
        }
    }

    static class Copie
    {
        // Ce qui va sur le PC. ToutesApps : comme si toutes etaient cochees, pour estimer la place
        public static List<Fichier> Lister(Cle cle, Reponses r)
        {
            var l = new List<Fichier>();
            // boot.wim (l'installation qui efface le disque) n'est pas sur cette cle, et n'irait jamais sur le PC. L'installateur de Microsoft n'en a pas besoin
            foreach (var d in new[] { "sources", "boot", "efi", "support" }) Ajouter(l, Path.Combine(cle.Windows, d), Path.Combine(Lieux.Sources, d), x => x.Equals("boot.wim", StringComparison.OrdinalIgnoreCase));
            foreach (var f in new[] { "setup.exe", "bootmgr", "bootmgr.efi" }) Un(l, Path.Combine(cle.Windows, f), Path.Combine(Lieux.Sources, f));
            // La liste des entreprises clientes, et l'acces pour la relire, ne vont jamais sur le PC d'un client
            var absents = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "GLPI/tags.txt", "GLPI/tags.tmp", "GLPI/acces.ini" };
            if (!r.ToutesApps) foreach (var a in cle.Logiciels) if (a.Fichier != "" && (a.Present || !r.Apps.Contains(a.Num))) absents.Add(a.Fichier.Replace('\\', '/'));
            Func<string, bool> sauf = x =>
            {
                x = x.Replace('\\', '/'); Func<string, bool> dans = d => x.StartsWith(d + "/", StringComparison.OrdinalIgnoreCase);
                return x.Equals("mise-a-niveau.ini", StringComparison.OrdinalIgnoreCase) || dans("Logs") || absents.Contains(x) || x.Equals("config.ini", StringComparison.OrdinalIgnoreCase)
                    || ((!(r.Glpi && r.Profil == "CONTRAT") && dans("GLPI")) || (r.Office != "365" && r.Office != "2021" && dans("Office/Office")) || (r.Office != "LIBRE" && dans("LibreOffice")) || (r.Particulier && dans("Aide")));
            };
            Ajouter(l, cle.Mcie, Lieux.Mcie, sauf);
            return l;
        }
        static void Un(List<Fichier> l, string source, string cible) { var f = new FileInfo(source); if (f.Exists) l.Add(new Fichier { Source = source, Cible = cible, Octets = f.Length }); }
        static void Ajouter(List<Fichier> l, string source, string cible, Func<string, bool> sauf)
        {
            if (!Directory.Exists(source)) return;
            foreach (var f in new DirectoryInfo(source).GetFiles("*", SearchOption.AllDirectories))
            { var rel = f.FullName.Substring(source.Length).TrimStart('\\', '/'); if (!sauf(rel)) l.Add(new Fichier { Source = f.FullName, Cible = Path.Combine(cible, rel), Octets = f.Length }); }
        }
        // Dossier reserve aux administrateurs avant d'y ecrire quoi que ce soit : il contient des scripts lances avec tous les droits, et un mot de passe
        static void Reserver(string dossier)
        {
            Directory.CreateDirectory(dossier);
            if (Environment.OSVersion.Platform != PlatformID.Win32NT) return;
            var icacls = Path.Combine(Environment.SystemDirectory, "icacls.exe");
            Lieux.Lancer(icacls, "\"" + dossier + "\" /setowner *S-1-5-32-544 /C /Q");
            if (Lieux.Lancer(icacls, "\"" + dossier + "\" /inheritance:r /grant:r *S-1-5-32-544:(OI)(CI)F *S-1-5-18:(OI)(CI)F /Q") != 0) throw new IOException("Le dossier " + dossier + " ne peut pas être protégé.");
        }
        public static void Faire(Cle cle, Poste poste, Reponses r, Action<double, string> avance, Func<bool> arret)
        {
            // Restes d'un essai precedent. Un ancien dossier C:\MCIE (PC deja installe par MCIE) garde ses journaux, mis de cote
            Lieux.Effacer(Lieux.Sources);
            if (Directory.Exists(Lieux.Mcie))
                foreach (var d in Directory.GetFileSystemEntries(Lieux.Mcie))
                {
                    var n = Path.GetFileName(d);
                    if (n.Equals("Logs", StringComparison.OrdinalIgnoreCase)) Directory.Move(d, Path.Combine(Lieux.Mcie, "Logs-avant-" + DateTime.Now.ToString("yyyyMMdd-HHmmss")));
                    else if (!n.StartsWith("Logs", StringComparison.OrdinalIgnoreCase)) { if (Directory.Exists(d)) Lieux.Effacer(d); else { File.SetAttributes(d, FileAttributes.Normal); File.Delete(d); } }
                }
            Reserver(Lieux.Mcie); Reserver(Lieux.Sources); Directory.CreateDirectory(Lieux.Logs);
            Lieux.Etape("Copie sur le PC");
            var liste = Lister(cle, r); double total = Math.Max(1, liste.Sum(f => (double)f.Octets)), fait = 0; var tampon = new byte[4 << 20]; var chrono = Stopwatch.StartNew(); long vu = 0;
            foreach (var f in liste)
            {
                Directory.CreateDirectory(Path.GetDirectoryName(f.Cible)); long ecrits = 0;
                using (var s = new FileStream(f.Source, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 16, FileOptions.SequentialScan)) using (var d = new FileStream(f.Cible, FileMode.Create, FileAccess.Write))
                    for (int n; (n = s.Read(tampon, 0, tampon.Length)) > 0; )
                    {
                        if (arret()) throw new OperationCanceledException();
                        d.Write(tampon, 0, n); ecrits += n; fait += n;
                        if (chrono.ElapsedMilliseconds - vu > 200) { vu = chrono.ElapsedMilliseconds; avance(fait / total, string.Format("{0:0.0} Go sur {1:0.0}", fait / 1e9, total / 1e9)); }
                    }
                if (ecrits != f.Octets) throw new IOException("Fichier mal lu sur la clé : " + Path.GetFileName(f.Source));
            }
            EcrireConfig(cle, r); EcrireReponses(cle, poste, r);
            File.Copy(System.Reflection.Assembly.GetExecutingAssembly().Location, Lieux.Programme, true);
            Lieux.Journal("Copie terminee : " + liste.Count + " fichiers, " + (total / 1e9).ToString("0.0") + " Go");
        }
        // config.ini de ce PC : seulement ce qui sert au profil choisi. Ni cle Windows (la licence du PC reste), ni Wi-Fi de l'atelier.
        static void EcrireConfig(Cle cle, Reponses r)
        {
            var lignes = File.ReadAllLines(Path.Combine(cle.Mcie, "config.ini")).ToList();
            Action<string, string> regle = (n, v) => { int i = lignes.FindIndex(x => x.StartsWith(n + "=")); if (i >= 0) lignes[i] = n + "=" + v; else lignes.Add(n + "=" + v); };
            regle("EDITION", r.Particulier ? "Famille" : "Pro"); regle("LIEN_BITDEFENDER", r.Particulier ? cle.LienFamille : cle.LienPro);
            regle("CLE_WINDOWS", ""); regle("WIFI_SSID", ""); regle("WIFI_MDP", ""); regle("POINT_RESTAURATION", "MCIE - Mise a niveau terminee");
            if (r.Particulier || !r.Secours) { regle("COMPTE_ADMIN2", ""); regle("MDP_ADMIN2", ""); }
            File.WriteAllLines(Path.Combine(Lieux.Mcie, "config.ini"), lignes, new UTF8Encoding(true));
        }
        static void EcrireReponses(Cle cle, Poste p, Reponses r)
        {
            var l = new List<string> { "MODE=MISEANIVEAU", "UTILISATEUR=" + p.Session, "NOMPC=" + p.Nom };
            if (!r.Particulier) { l.Add("CLIENT=" + r.Profil); l.Add("ADMIN_SECOURS=" + (r.Secours ? "OUI" : "NON")); }
            l.Add("OFFICE=" + r.Office); l.Add("APPS=" + string.Join(" ", cle.Logiciels.Where(a => r.Apps.Contains(a.Num)).Select(a => a.Num))); l.Add("POWERSHELL=" + (r.PowerShell ? "OUI" : "NON"));
            if (r.Office == "2021" && r.CleOffice != "") l.Add("CLE_OFFICE2021=" + r.CleOffice);
            l.Add("GLPI=" + (r.Glpi ? "OUI" : "NON")); if (r.Glpi) l.Add("GLPI_TAG=" + r.Tag);
            if (cle.GlpiLa && !r.Particulier) l.Add("ENTREPRISE=" + (r.Absence == "" ? "LISTE" : r.Absence));       // pour le rapport de fin
            l.AddRange(new[] { "EDITION_WINDOWS=" + p.Edition, "COMPTE=" + p.Compte, "COMPTE_SID=" + p.Sid, "FOND=" + (p.FondClient ? "CLIENT" : "MCIE"), "VERROU=" + (p.VerrouClient ? "CLIENT" : "MCIE"), "BUILD_AVANT=" + p.Build, "WINDOWS_AVANT=" + p.Windows, "IMAGE=" + cle.Index(p.Edition) });
            File.WriteAllLines(Path.Combine(Lieux.Mcie, "answers.ini"), l, new UTF8Encoding(true));
        }
    }

    // Installateur de Microsoft. Options : learn.microsoft.com, « Windows Setup Command-Line Options »
    static class Installateur
    {
        public static string Commande(string index)
        {
            var image = new[] { "install.swm", "install.wim" }.Select(x => Path.Combine(Lieux.Sources, "sources", x)).First(File.Exists);
            return "/auto upgrade /eula accept /quiet /noreboot /dynamicupdate disable /compat ignorewarning /migratedrivers all /showoobe none /bitlocker alwayssuspend /telemetry disable"
                + " /installfrom \"" + image + "\" /imageindex " + index + " /postoobe \"" + Path.Combine(Lieux.Mcie, "MiseANiveau", "setupcomplete.cmd") + "\"";
        }
        // Renvoie null si Windows 11 est pret pour le redemarrage, sinon l'explication
        public static string Faire(Action<double> avance)
        {
            var programme = Environment.GetEnvironmentVariable("MCIE_SETUP_TEST") ?? Path.Combine(Lieux.Sources, "setup.exe");
            var arguments = Commande(Cle.Val(Cle.Lire(Path.Combine(Lieux.Mcie, "answers.ini")), "IMAGE")); Lieux.Journal("setup.exe " + arguments);
            var chrono = Stopwatch.StartNew(); double vu = 0;
            uint code = unchecked((uint)Lieux.Lancer(programme, arguments, () =>
            {
                double p = Avancement(); if (p < 0) p = 95 * (1 - Math.Exp(-chrono.Elapsed.TotalMinutes / 18));     // Windows ne donne pas encore de pourcentage
                vu = Math.Max(vu, Math.Min(100, p)); avance(vu / 100); return true;
            }));
            Lieux.Journal("setup.exe : code 0x" + code.ToString("X8") + " en " + (int)chrono.Elapsed.TotalMinutes + " min");
            if (code == 0 || code == 3010 || code == 0xC1900210) return null;
            return Raison(code);
        }
        static double Avancement()
        {
            try { using (var r = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64)) using (var k = r.OpenSubKey(@"SYSTEM\Setup\MoSetup\Volatile")) { var v = k == null ? null : k.GetValue("SetupProgress"); return v == null ? -1 : Convert.ToDouble(v); } } catch { return -1; }
        }
        public static string Raison(uint code)
        {
            switch (code)
            {
                case 0xC1900200: return "Ce PC ne remplit pas les conditions de Windows 11 (TPM, démarrage UEFI ou processeur). Puce TPM désactivée dans le BIOS (Intel PTT, AMD fTPM) : activez-la, puis relancez. Sinon, seule une installation complète avec la clé est possible.";
                case 0xC1900202: return "Ce PC n'a pas assez de mémoire pour Windows 11 (4 Go au minimum).";
                case 0xC1900201: return "La partition de démarrage de Windows est trop petite ou inutilisable.";
                case 0xC1900204: return "Microsoft refuse de garder les logiciels : la langue ou l'édition de Windows 10 ne correspond pas à celle de la clé.";
                case 0xC1900208: var b = Bloquants(); return "Un logiciel ou un pilote empêche la mise à niveau" + (b != "" ? " : " + b + "." : ".") + " Mettez-le à jour ou retirez-le avec l'accord du client, puis relancez.";
                case 0xC190020E: case 0x80070070: return "Il n'y a pas assez de place sur C:. Libérez de la place, puis relancez.";
                case 0xC1900215: return "L'édition de Windows demandée n'est pas sur la clé. Recréez la clé avec MCIE-CLE.";
                case 0xC1900107: return "Windows doit d'abord finir de nettoyer une mise à niveau précédente. Redémarrez le PC, puis relancez.";
                case 0xC1900209: var n = Bloquants(); return "Un logiciel installé sur ce PC n'est pas compatible avec Windows 11" + (n != "" ? " : " + n : "") + ". Mettez-le à jour ou retirez-le avec l'accord du client, puis relancez.";
                case 0xC1900101: case 0x800F0923: return "Un pilote ou un antivirus a fait échouer la préparation de Windows 11. Mettez à jour les pilotes du fabricant (graphique, Wi-Fi, stockage), débranchez les périphériques USB inutiles, désactivez l'antivirus tiers avec l'accord du client, puis relancez.";
                case 0x80070652: return "Une autre installation est en cours sur ce PC (mise à jour de Windows ou d'un logiciel). Redémarrez le PC, puis relancez.";
                default: return "L'installateur de Microsoft s'est arrêté (code 0x" + code.ToString("X8") + "). Détail pour MCIE : C:\\$WINDOWS.~BT\\Sources\\Panther\\setupact.log.";
            }
        }
        // Noms donnes par l'installateur dans ses rapports de compatibilite
        static string Bloquants()
        {
            try
            {
                var noms = new List<string>();
                foreach (var f in Directory.GetFiles(Path.Combine(Lieux.C, @"$WINDOWS.~BT\Sources\Panther".Replace('\\', Path.DirectorySeparatorChar)), "CompatData*.xml").OrderByDescending(File.GetLastWriteTime).Take(1))
                {
                    var x = new System.Xml.XmlDocument(); x.Load(f);
                    foreach (System.Xml.XmlElement e in x.GetElementsByTagName("*"))
                    {
                        if (e.LocalName == "Program" && e.GetElementsByTagName("CompatibilityInfo").Cast<System.Xml.XmlElement>().Any(i => i.GetAttribute("BlockingType") == "Hard")) noms.Add(e.GetAttribute("Name"));
                        if (e.LocalName == "DriverPackage" && e.GetAttribute("BlockMigration") == "True") noms.Add("pilote " + e.GetAttribute("Inf"));
                    }
                }
                return string.Join(", ", noms.Where(n => n != "").Distinct().Take(4));
            }
            catch { return ""; }
        }
        public static void Redemarrer()
        {
            Lieux.Journal("Redemarrage vers Windows 11");
            var essai = Environment.GetEnvironmentVariable("MCIE_LANCE_TEST");
            if (essai != null) Lieux.Lancer(essai, "redemarrage"); else Lieux.Lancer(Path.Combine(Environment.SystemDirectory, "shutdown.exe"), "/r /f /t 0");
        }
    }
}
