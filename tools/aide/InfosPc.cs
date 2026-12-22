// Informations ajoutees au mail (nom du PC, session, code AnyDesk) et reglages gardes pour la prochaine demande.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;

namespace Mcie
{
    static class InfosPc
    {
        public static string NomPc { get { return Environment.MachineName; } }
        public static string Session
        {
            get
            {
                string u = Environment.UserName, d = Environment.UserDomainName;
                return string.IsNullOrEmpty(d) || d.Equals(Environment.MachineName, StringComparison.OrdinalIgnoreCase) ? u : d + "\\" + u;
            }
        }

        // Code AnyDesk : d'abord dans son fichier de configuration, sinon demande a AnyDesk lui-meme
        public static string AnyDesk()
        {
            var racines = new[] { Environment.SpecialFolder.CommonApplicationData, Environment.SpecialFolder.ApplicationData }.Select(Environment.GetFolderPath);
            foreach (var conf in racines.SelectMany(r => Dossiers(r, "AnyDesk*")).SelectMany(d => new[] { d }.Concat(Dossiers(d, "*"))).Select(d => Path.Combine(d, "system.conf")))
                try
                {
                    if (!File.Exists(conf)) continue;
                    string texte; using (var f = new StreamReader(new FileStream(conf, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))) texte = f.ReadToEnd();
                    var m = Regex.Match(texte, @"(?m)^ad\.anynet\.id=(\d{8,12})");
                    if (m.Success) return Lisible(m.Groups[1].Value);
                }
                catch { }
            var programmes = new[] { "ProgramFiles(x86)", "ProgramW6432", "ProgramFiles" }.Select(Environment.GetEnvironmentVariable).Where(p => !string.IsNullOrEmpty(p)).Distinct();
            var exe = programmes.SelectMany(p => Dossiers(p, "AnyDesk*")).SelectMany(d => Fichiers(d, "AnyDesk*.exe")).FirstOrDefault();
            if (exe == null) return "non installé";
            try
            {
                using (var p = Process.Start(new ProcessStartInfo(exe, "--get-id") { UseShellExecute = false, RedirectStandardOutput = true, CreateNoWindow = true }))
                {
                    var sortie = p.StandardOutput.ReadToEndAsync();
                    var id = sortie.Wait(6000) ? Regex.Replace(sortie.Result, @"\s", "") : "";
                    if (Regex.IsMatch(id, @"^\d{8,12}$")) return Lisible(id);
                }
            }
            catch { }
            return "installé, code pas encore attribué";
        }
        // 1234567890 -> 1 234 567 890, comme dans la fenetre d'AnyDesk
        static string Lisible(string id) { return Regex.Replace(id, @"(?<=\d)(?=(\d{3})+$)", " "); }
        static string[] Dossiers(string d, string filtre) { try { return Directory.GetDirectories(d, filtre); } catch { return new string[0]; } }
        static string[] Fichiers(string d, string filtre) { try { return Directory.GetFiles(d, filtre); } catch { return new string[0]; } }
    }

    // Reglages : aide.ini a cote du logiciel (ecrit a l'installation du PC), puis celui de l'utilisateur, qui l'emporte
    static class Reglages
    {
        static readonly Dictionary<string, string> v = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        static string Fichier { get { return Path.Combine(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MCIE"), "aide.ini"); } }

        public static void Charger()
        {
            foreach (var f in new[] { Path.Combine(Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location), "aide.ini"), Fichier })
                try
                {
                    if (File.Exists(f)) foreach (var l in File.ReadAllLines(f, Encoding.UTF8))
                    { int i = l.IndexOf('='); if (i > 0 && !l.StartsWith("#")) v[l.Substring(0, i).Trim()] = l.Substring(i + 1).Trim(); }
                }
                catch { }
                finally { if (f != Fichier) { installe = Lire("PROFIL"); v.Remove("PROFIL_INSTALLE"); foreach (var c in Destination) depart[c] = Lire(c); } }
            // Reinstalle avec l'autre type de client : l'ancien choix fait dans les reglages ne compte plus
            if (Lire("PROFIL_INSTALLE") != installe) foreach (var c in Destination) v[c] = depart[c];
        }
        static readonly string[] Destination = { "PROFIL", "MAIL_CONTRAT", "MAIL_PRO" };
        static readonly Dictionary<string, string> depart = new Dictionary<string, string>(); static string installe = "";
        public static string Installe { get { return installe; } }
        public static string Lire(string cle, string defaut = "") { string s; return v.TryGetValue(cle, out s) && s != "" ? s : defaut; }
        // Seules les valeurs choisies par l'utilisateur sont ecrites : un changement de aide.ini garde son effet
        public static void Ecrire(params string[] clesValeurs)
        {
            try
            {
                var garde = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                if (File.Exists(Fichier)) foreach (var l in File.ReadAllLines(Fichier, Encoding.UTF8)) { int i = l.IndexOf('='); if (i > 0) garde[l.Substring(0, i).Trim()] = l.Substring(i + 1).Trim(); }
                for (int i = 0; i < clesValeurs.Length; i += 2) garde[clesValeurs[i]] = v[clesValeurs[i]] = Regex.Replace(clesValeurs[i + 1], @"[\r\n]+", " ").Trim();
                Directory.CreateDirectory(Path.GetDirectoryName(Fichier));
                File.WriteAllLines(Fichier, garde.Select(p => p.Key + "=" + p.Value).ToArray(), new UTF8Encoding(false));
            }
            catch { }
        }
        public static bool Contrat { get { return !Lire("PROFIL", "PRO").Equals("PRO", StringComparison.OrdinalIgnoreCase); } }
        public static string MailContrat { get { return Lire("MAIL_CONTRAT", "contrat@mcie07.com"); } }
        public static string MailPro { get { return Lire("MAIL_PRO", "pro@mcie07.com"); } }
        public static string Destinataire { get { return Contrat ? MailContrat : MailPro; } }
    }
}
