// Mise a jour automatique de l'Aide MCIE. Lancee sans fenetre par la tache planifiee « MCIE\Mise a jour Aide MCIE » (MCIE-Aide.exe /maj), que l'installateur cree.
// 1. lit MCIE/Aide/maj.txt sur le depot GitHub public : version, commit, empreinte SHA-256 de l'installateur, signature ;
// 2. n'accepte que ce que MCIE a signe (la cle privee n'est jamais dans le depot) et qu'une version plus recente que celle du PC ;
// 3. telecharge l'installateur de ce commit, verifie son empreinte, puis le lance sans fenetre : il garde le choix Pro ou Contrat.
// Rien n'est envoye. Chaque passage utile est note dans maj.log, a cote du logiciel. Publication : tools/app/publier-aide.sh.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Mcie
{
    static class MiseAJour
    {
        static string Depot = "https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/";
        const string CleMcie = "<RSAKeyValue><Modulus>8oO5NZe3n+ROULE9z7zSrTRWVCVuRklNmKtfXBQmcjBwIGMqNGqfPnoxYccUQ4/gDu41ELwbZvwQkhKSOV1zu75BwJPnIEbKzmjHxgLFy1wTBsnoZjkz7mlo1mtx0GCNNCZGXbVD0ZfGGE6GDw3ENtipTB8Avo7phL0R7XDRv73L/LxoFQjun4YMwaBS5TZADhL9zbgK00xTnvqErQy0erEhgerZpkShLOARs1L81RShdXcfGTq+BbixWGPYOIso56jmE45TJ91UeAF3jSDMDeawU7cuw24kewp9oAMo1dpby7TeLcTCLeBbDDvimIBFGW/9GnqruK3laTcP5aQtYbmYdhSNYZqtChMltH3nPpJBRIscn2EsCxGYdzQRhDTc6waMYe+ml7okLHWU6T4sSqaWUTeCX2TKPF9olwDMBpzF+RXAE/1iweRIrAFX8knjB58YoYj5PbBpRdIrHthkgdCyjnDKDBlsVgwbHN1P8BlVNR1LG1+0CWgNHO2XGvAf</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>";
        const int TailleMax = 60 * 1024 * 1024;
        static string dossier = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
        static Version installee = Assembly.GetExecutingAssembly().GetName().Version;
        static Func<string, int> lancer = Lancer;

        // 0 : a jour ou mis a jour, 1 : a refaire au prochain passage
        public static int Executer()
        {
            string recu = Path.Combine(dossier, "maj");
            try
            {
                Menage(recu);
                ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072;        // TLS 1.2
                string fiche;
                try { fiche = Encoding.UTF8.GetString(Lire(Depot + "main/MCIE/Aide/maj.txt", 16 * 1024)); }
                catch (WebException) { return 1; }                                         // pas d'Internet : on reessaiera, sans remplir le journal
                var v = new Dictionary<string, string>();
                foreach (var l in fiche.Split('\n')) { int i = l.IndexOf('='); if (i > 0) v[l.Substring(0, i).Trim()] = l.Substring(i + 1).Trim(); }
                string version = Valeur(v, "version", @"^\d+\.\d+\.\d+$"), commit = Valeur(v, "commit", "^[0-9a-f]{40}$"), empreinte = Valeur(v, "sha256", "^[0-9a-f]{64}$");
                if (!Signee(version, commit, empreinte, Valeur(v, "signature", "^[A-Za-z0-9+/=]{100,}$"))) throw new Exception("fiche de version non signee par MCIE, refusee");
                if (new Version(version + ".0") <= installee) return 0;

                Noter("version " + version + " disponible (ici " + installee.ToString(3) + ")");
                var contenu = Lire(Depot + commit + "/MCIE/Aide/MCIE-Aide-Setup.exe", TailleMax);
                using (var sha = SHA256.Create())
                    if (BitConverter.ToString(sha.ComputeHash(contenu)).Replace("-", "").ToLowerInvariant() != empreinte) throw new Exception("installateur recu different de celui de MCIE, refuse");
                Directory.CreateDirectory(recu);                                           // sous Program Files : un utilisateur sans droits ne peut pas y toucher
                var setup = Path.Combine(recu, "MCIE-Aide-Setup.exe");
                File.WriteAllBytes(setup, contenu);
                int code = lancer(setup);
                if (code != 0) throw new Exception("l'installateur a rendu le code " + code);
                Noter("version " + version + " installee");
                return 0;
            }
            catch (Exception x) { Noter("echec : " + x.Message); return 1; }
            finally { Menage(recu); }
        }

        static int Lancer(string setup)
        {
            using (var p = Process.Start(new ProcessStartInfo(setup, "/S") { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Path.GetTempPath() }))
                return p.WaitForExit(5 * 60 * 1000) ? p.ExitCode : -1;
        }

        static string Valeur(Dictionary<string, string> v, string nom, string forme)
        {
            string s; if (!v.TryGetValue(nom, out s) || !Regex.IsMatch(s, forme)) throw new Exception("fiche de version illisible (" + nom + ")");
            return s;
        }

        static bool Signee(string version, string commit, string empreinte, string signature)
        {
            using (var rsa = new RSACryptoServiceProvider())
            {
                rsa.PersistKeyInCsp = false; rsa.FromXmlString(CleMcie);
                try { return rsa.VerifyData(Encoding.ASCII.GetBytes("MCIE-Aide\n" + version + "\n" + commit + "\n" + empreinte + "\n"), "SHA256", Convert.FromBase64String(signature)); }
                catch (FormatException) { return false; }
                catch (CryptographicException) { return false; }
            }
        }

        static byte[] Lire(string adresse, int max)
        {
            var q = (HttpWebRequest)WebRequest.Create(adresse);
            q.Timeout = q.ReadWriteTimeout = 30000; q.UserAgent = "MCIE-Aide/" + installee.ToString(3); q.CachePolicy = new System.Net.Cache.RequestCachePolicy(System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
            using (var r = q.GetResponse()) using (var s = r.GetResponseStream()) using (var m = new MemoryStream())
            {
                var b = new byte[64 * 1024]; int n;
                while ((n = s.Read(b, 0, b.Length)) > 0) { m.Write(b, 0, n); if (m.Length > max) throw new Exception("fichier trop gros"); }
                return m.ToArray();
            }
        }

        // Anciennes versions laissees par l'installateur quand le logiciel etait ouvert, et installateur deja utilise
        static void Menage(string recu)
        {
            try { foreach (var f in Directory.GetFiles(dossier, "ancien-*.exe")) try { File.Delete(f); } catch { } } catch { }
            try { if (Directory.Exists(recu)) Directory.Delete(recu, true); } catch { }
        }

        static void Noter(string texte)
        {
            try
            {
                var f = Path.Combine(dossier, "maj.log");
                var l = (File.Exists(f) ? File.ReadAllLines(f, Encoding.UTF8) : new string[0]).ToList();
                l.Add(DateTime.Now.ToString("yyyy-MM-dd HH:mm") + "  " + texte);
                File.WriteAllLines(f, l.Skip(Math.Max(0, l.Count - 200)).ToArray(), new UTF8Encoding(false));
            }
            catch { }
        }
    }
}
