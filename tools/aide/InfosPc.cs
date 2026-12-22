// Informations ajoutees au mail (nom du PC, adresse IP, session, code AnyDesk) et reglages gardes pour la prochaine demande.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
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

        // Adresse IPv4 sur le reseau local : celle de la carte reliee a la box. Cable et Wi-Fi en meme temps : les deux
        public static string Ip()
        {
            try
            {
                var cartes = NetworkInterface.GetAllNetworkInterfaces().Where(c => c.OperationalStatus == OperationalStatus.Up && c.NetworkInterfaceType != NetworkInterfaceType.Loopback && c.NetworkInterfaceType != NetworkInterfaceType.Tunnel).Select(c => c.GetIPProperties()).ToList();
                var reliees = cartes.Where(c => c.GatewayAddresses.Any(p => p.Address != null && p.Address.AddressFamily == AddressFamily.InterNetwork && !p.Address.Equals(IPAddress.Any))).ToList();
                var ips = (reliees.Count > 0 ? reliees : cartes).SelectMany(c => c.UnicastAddresses).Select(a => a.Address)
                    .Where(a => a.AddressFamily == AddressFamily.InterNetwork && !a.ToString().StartsWith("169.254.")).Select(a => a.ToString()).Distinct().ToArray();      // 169.254 : aucune adresse recue de la box
                return ips.Length > 0 ? string.Join(", ", ips) : "pas de réseau";
            }
            catch { return "non trouvée"; }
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

    // Reglages : aide.ini a cote du logiciel (type de client et adresses, ecrits par l'installateur), puis celui de l'utilisateur (nom, telephone, messagerie)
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
                    { int i = l.IndexOf('='); if (i > 0 && !l.StartsWith("#") && (f != Fichier || !Destination.Contains(l.Substring(0, i).Trim().ToUpperInvariant()))) v[l.Substring(0, i).Trim()] = l.Substring(i + 1).Trim(); }
                }
                catch { }
        }
        // Seul l'installateur decide ou partent les demandes : ces lignes ne comptent pas dans le fichier de l'utilisateur
        static readonly string[] Destination = { "PROFIL", "MAIL_CONTRAT", "MAIL_PRO" };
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
