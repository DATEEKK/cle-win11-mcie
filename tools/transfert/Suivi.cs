// La mise a jour des outils telecharges dans GLPI (onglet « Outils MCIE »). A chaque ouverture, l'outil demande a GLPI son programme du jour
// et se remplace lui-meme sur la cle USB. Sans effet quand il ne vient pas de GLPI (cle d'installation, fichier construit a la main).
// Le meme fichier sert aux deux outils : outil/ (Relier un PC a GLPI) le reprend d'ici. En face : src/Copies.php et src/Outil.php du plugin GLPI.
// C# 5, comme le reste de cet outil.
using System;
using System.IO;
using System.Linq;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

namespace Mcie
{
    /// <summary>GLPI ne connait plus cette copie : coupee par quelqu'un, oubliee depuis six mois, ou au nom d'une personne partie.</summary>
    public sealed class CopieCoupee : Exception
    {
        public CopieCoupee() : base("GLPI ne reconnaît plus cette copie de l'outil. Téléchargez-la à nouveau dans GLPI, menu « Outils MCIE ».") { }
    }

    /// <summary>Ce que GLPI a ajoute a la fin du programme : [installeur, ou rien][JSON][taille de l'installeur][taille du JSON][MARQUE].</summary>
    public sealed class Suivi
    {
        const string Marque = "MCIEOUT1";

        public sealed class Origine { public string Serveur { get; set; } public string Copie { get; set; } public string Secret { get; set; } }
        public sealed class Version { public string Empreinte { get; set; } public long Taille { get; set; } }
        public sealed class Etat { public Version Programme { get; set; } }

        public string Fichier { get; private set; }
        public string Json { get; private set; }
        public long TailleInstalleur { get; private set; }
        Origine origine;
        long programme;     // taille, et donc debut de l'installeur

        /// <summary>Rien si ce fichier ne vient pas de GLPI.</summary>
        public static Suivi Lire(string fichier)
        {
            using (var f = File.Open(fichier, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete))
            using (var l = new BinaryReader(f))
            {
                if (f.Length < 24) return null;
                f.Seek(-24, SeekOrigin.End);
                long installeur = l.ReadInt64(), json = l.ReadInt64();
                if (Encoding.ASCII.GetString(l.ReadBytes(8)) != Marque || installeur < 0 || json <= 0 || json > 1 << 20 || installeur + json + 24 >= f.Length) return null;
                f.Seek(-24 - json, SeekOrigin.End);
                var s = new Suivi { Fichier = fichier, TailleInstalleur = installeur, programme = f.Length - 24 - json - installeur, Json = Encoding.UTF8.GetString(l.ReadBytes((int)json)) };
                s.origine = Traduire<Origine>(s.Json);
                return s;
            }
        }

        public static T Traduire<T>(string json) { return new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.Deserialize<T>(json); }

        // ------------------------------------------------------------ GLPI

        /// <summary>Toujours en HTTPS : en clair, quelqu'un du meme Wi-Fi lirait la liste des clients, ou reposerait la question a son compte. Sauf sur ce PC lui-meme (essais).</summary>
        public static string Proteger(string serveur)
        {
            var u = new Uri(serveur);
            return u.Scheme == "http" && !u.IsLoopback ? "https" + serveur.Substring(4) : serveur;
        }

        /// <summary>Pose une question a GLPI. Le secret ne circule pas : il signe la question, et la reponse doit etre signee avec lui aussi.</summary>
        /// <param name="quoi">« etat » ou « programme »</param>
        public byte[] Demander(string quoi, int delai)
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            var alea = new byte[16];
            using (var g = RandomNumberGenerator.Create()) g.GetBytes(alea);
            string a = Hexa(alea);
            var r = (HttpWebRequest)WebRequest.Create(Proteger(origine.Serveur) + "plugins/mcie/OutilMcie/Suivi/" + quoi);
            r.Timeout = r.ReadWriteTimeout = delai;
            r.UserAgent = "Outil-MCIE";
            r.Headers["X-Mcie-Copie"] = origine.Copie;
            r.Headers["X-Mcie-Alea"] = a;
            r.Headers["X-Mcie-Preuve"] = Signer("question", quoi, a);
            try
            {
                using (var reponse = r.GetResponse())
                using (var m = new MemoryStream())
                {
                    reponse.GetResponseStream().CopyTo(m);
                    var corps = m.ToArray();
                    if (reponse.Headers["X-Mcie-Preuve"] != Signer("reponse", quoi, a, Empreinte(new MemoryStream(corps)))) throw new InvalidDataException("Ce qui a répondu n'est pas GLPI.");
                    return corps;
                }
            }
            catch (WebException x)
            {
                var refus = x.Response as HttpWebResponse;
                if (refus != null && refus.StatusCode == HttpStatusCode.Forbidden)
                    using (var l = new StreamReader(refus.GetResponseStream()))
                        if (l.ReadToEnd().Contains("\"refus\"")) throw new CopieCoupee();
                throw;
            }
        }

        string Signer(params string[] morceaux)
        {
            using (var h = new HMACSHA256(Encoding.UTF8.GetBytes(origine.Secret))) return Hexa(h.ComputeHash(Encoding.UTF8.GetBytes(string.Join("\n", morceaux))));
        }

        static string Hexa(byte[] octets) { return string.Concat(octets.Select(o => o.ToString("x2"))); }

        public static string Empreinte(Stream flux) { using (var h = SHA256.Create()) return Hexa(h.ComputeHash(flux)); }

        // ------------------------------------------------------------ La cle USB

        byte[] Programme()
        {
            using (var f = File.Open(Fichier, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete))
            using (var l = new BinaryReader(f)) return l.ReadBytes((int)programme);
        }

        /// <summary>Remplace le programme de cette copie par celui du jour, s'il a change.</summary>
        /// <returns>vrai : relancer l'outil</returns>
        public bool Renouveler(Version duJour, int delai)
        {
            if (string.Equals(duJour.Empreinte, Empreinte(new MemoryStream(Programme())), StringComparison.OrdinalIgnoreCase)) return false;
            var neuf = Demander("programme", delai);
            // Exactement celui que « etat » vient d'annoncer, et un programme Windows : sinon cette copie reste telle quelle
            if (neuf.Length < 4096 || neuf[0] != 'M' || neuf[1] != 'Z' || !string.Equals(duJour.Empreinte, Empreinte(new MemoryStream(neuf)), StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("Le programme reçu n'est pas celui que GLPI annonce.");
            Refaire(neuf, null, Json);
            return true;
        }

        public void LireInstalleur(Stream vers)
        {
            using (var f = File.Open(Fichier, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete))
            {
                f.Seek(programme, SeekOrigin.Begin);
                var morceau = new byte[1 << 20];
                for (long reste = TailleInstalleur; reste > 0;)
                {
                    int n = f.Read(morceau, 0, (int)Math.Min(morceau.Length, reste));
                    if (n == 0) throw new EndOfStreamException("La clé USB ne répond plus.");
                    vers.Write(morceau, 0, n);
                    reste -= n;
                }
            }
        }

        /// <summary>La version d'avant, le temps du remplacement. Elle reste un .exe : cle retiree au mauvais moment, elle s'ouvre d'un double clic.</summary>
        string Avant { get { return Path.ChangeExtension(Fichier, null) + " (avant).exe"; } }

        /// <summary>Reecrit cette copie a cote, puis prend sa place : un outil ouvert peut changer de nom, pas etre ecrase.</summary>
        /// <param name="neuf">nouveau programme, ou rien pour garder le sien</param>
        /// <param name="installeur">nouvel installeur, ou rien pour garder le sien</param>
        public void Refaire(byte[] neuf, string installeur, string json)
        {
            string prochain = Fichier + ".nouveau", ancien = Avant;
            try
            {
                using (var s = File.Create(prochain))
                {
                    var p = neuf ?? Programme();
                    s.Write(p, 0, p.Length);
                    if (installeur == null) LireInstalleur(s);
                    else using (var i = File.OpenRead(installeur)) i.CopyTo(s);
                    long taille = s.Length - p.Length;
                    var fin = Encoding.UTF8.GetBytes(json);
                    foreach (var o in new[] { fin, BitConverter.GetBytes(taille), BitConverter.GetBytes((long)fin.Length), Encoding.ASCII.GetBytes(Marque) }) s.Write(o, 0, o.Length);
                    s.Flush(true);      // la cle peut etre retiree aussitot
                }
                File.Delete(ancien);
                File.Move(Fichier, ancien);
                try { File.Move(prochain, Fichier); }
                catch { File.Move(ancien, Fichier); throw; }
                try { File.SetAttributes(ancien, FileAttributes.Hidden); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            }
            finally
            {
                try { File.Delete(prochain); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            }
            var f = Lire(Fichier);
            programme = f.programme; TailleInstalleur = f.TailleInstalleur; Json = f.Json;
        }

        /// <summary>Enleve la version d'avant : elle tournait encore quand la nouvelle a pris sa place. La 1.0.2 la nommait « .ancien ».</summary>
        public void Nettoyer()
        {
            Task.Run(() =>
            {
                foreach (var ancien in new[] { Avant, Fichier + ".ancien" })
                    for (int i = 0; i < 20 && File.Exists(ancien); i++)
                    {
                        try { File.SetAttributes(ancien, FileAttributes.Normal); File.Delete(ancien); }
                        catch (IOException) { Thread.Sleep(500); }
                        catch (UnauthorizedAccessException) { Thread.Sleep(500); }
                    }
            });
        }
    }
}
