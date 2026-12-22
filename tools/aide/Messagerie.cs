// Messageries : lesquelles sont sur ce PC, avec quelle adresse, laquelle proposer, et ouverture d'un nouveau message deja rempli.
// La recherche des adresses est dans Comptes.cs.
using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Mcie
{
    class Demande
    {
        public string Entreprise, Nom, Contact, Categorie, Description;
        public string Question = "", Reponse = "";           // petite question selon la categorie ; reponse vide si le client n'a rien mis
        public string A, NomPc, Ip, Session, AnyDesk; public int NbCaptures;
        public List<string> Captures = new List<string>();   // fichiers image

        // Objet voulu par MCIE : telephone / nom / categorie, en majuscules sans accents (ex. 06 38 81 73 66 / PHILIPPE / TELEPHONIE)
        public string Objet { get { return Telephone(Contact) + " / " + Majuscules(Nom) + " / " + Majuscules(Categorie.Replace(" / ", "-")); } }
        // 0638817366, 06.38.81.73.66 ou +33 6 38 81 73 66 -> 06 38 81 73 66 ; autre chose (adresse mail, poste interne) reste tel quel
        public static string Telephone(string t)
        {
            var c = Regex.Replace(t, @"[\s.\-/()]", ""); var m = Regex.Match(c, @"^(?:0|(?:\+|00)33(?:0)?)([1-9]\d{8})$");
            return m.Success ? Regex.Replace("0" + m.Groups[1].Value, @"(?<=^(\d\d)+)(?=\d)", " ") : t;
        }
        static string Majuscules(string t)
        {
            var s = new StringBuilder();
            foreach (var c in t.Replace("œ", "oe").Replace("Œ", "OE").Normalize(NormalizationForm.FormD)) if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) s.Append(c);
            return s.ToString().Normalize(NormalizationForm.FormC).ToUpperInvariant();
        }
        // Le probleme, dit comme le client le dirait
        static readonly Dictionary<string, string> phrases = new Dictionary<string, string>
        {
            { "Problème mail", "J'ai un problème avec mes mails." }, { "Outlook", "J'ai un problème avec Outlook." }, { "Problème performance", "Mon ordinateur est lent ou se bloque." },
            { "Problème réseau", "J'ai un problème de réseau ou d'Internet." }, { "Problème serveur / NAS", "J'ai un problème d'accès au serveur ou au NAS." }, { "Logiciel bloqué", "J'ai un logiciel qui se bloque." },
            { "Écran", "J'ai un problème d'écran." }, { "Imprimante", "J'ai un problème d'imprimante." }, { "Son / micro", "J'ai un problème de son ou de micro." }, { "Téléphonie", "J'ai un problème de téléphonie." }
        };
        public string Corps
        {
            get
            {
                string p; if (!phrases.TryGetValue(Categorie, out p)) p = "J'ai besoin de votre aide sur mon ordinateur.";
                var l = new List<string> { "Bonjour,", "", p };
                if (Reponse != "") l.Add(Question + " : " + Reponse);
                if (Description != "") { l.Add(""); l.Add(Description.Replace("\r\n", "\n").Replace("\n", "\r\n")); }
                if (NbCaptures > 0) { l.Add(""); l.Add(NbCaptures == 1 ? "Je vous joins une capture d'écran." : "Je vous joins " + NbCaptures + " captures d'écran."); }
                var tel = Telephone(Contact);
                l.AddRange(new[] { "", (Regex.IsMatch(tel, @"^[\d+]") ? "Vous pouvez me joindre au " : "Vous pouvez me joindre ici : ") + tel + ".", "", "Merci d'avance,", "", Nom, Entreprise, "", "",
                    "Informations techniques :", "Nom NetBIOS : " + NomPc, "Adresse IP : " + Ip, "Code AnyDesk : " + AnyDesk, "Session Windows : " + Session, "" });
                return string.Join("\r\n", l.ToArray());
            }
        }
    }

    class Messagerie
    {
        public string Id, Nom, Chemin;       // Chemin : programme a lancer, null s'il n'est pas sur ce PC
        public bool ParDefaut, Configuree, Nouvel;
        public string Adresse = "";          // adresse trouvee sur ce PC (ou nom du compte pour Outlook Web) ; vide si on ne la connait pas
        public bool Prete { get { return Presente && Adresse != ""; } }
        public bool SansCompte { get { return Presente && !Web && !Configuree && Adresse == ""; } }      // logiciel installe, mais aucun compte mail dedans
        public bool AVerifier { get { return Presente && Web && Adresse == ""; } }                       // on ne sait pas encore si le client est connecte
        public bool Web { get { return Id == "gmail" || Id == "outlookweb"; } }
        public bool Presente { get { return Chemin != null; } }

        // ------------------------------------------------------------------ Detection
        public static List<Messagerie> Detecter()
        {
            var chrome = Programme("chrome.exe", @"Google\Chrome\Application\chrome.exe");
            var defaut = Lire(Registry.CurrentUser, @"Software\Microsoft\Windows\Shell\Associations\UrlAssociations\mailto\UserChoice", "ProgId");
            if (defaut == "") defaut = Lire(Registry.LocalMachine, @"SOFTWARE\Clients\Mail", "");
            var profils = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            var l = new List<Messagerie>
            {
                new Messagerie { Id = "gmail", Nom = "Gmail", Chemin = chrome },
                new Messagerie { Id = "outlookweb", Nom = "Outlook Web", Chemin = chrome },
                new Messagerie { Id = "outlook", Nom = "Outlook", Chemin = Programme("OUTLOOK.EXE", @"Microsoft Office\root\Office16\OUTLOOK.EXE", @"Microsoft Office\Office16\OUTLOOK.EXE", @"Microsoft Office\Office15\OUTLOOK.EXE"),
                                 Configuree = new[] { "16.0", "15.0" }.Any(v => Lire(Registry.CurrentUser, @"Software\Microsoft\Office\" + v + @"\Outlook", "DefaultProfile") != "") },
                new Messagerie { Id = "emclient", Nom = "eM Client", Chemin = Programme("MailClient.exe", @"eM Client\MailClient.exe"), Configuree = Directory.Exists(Path.Combine(profils, "eM Client")) },
                new Messagerie { Id = "thunderbird", Nom = "Thunderbird", Chemin = Programme("thunderbird.exe", @"Mozilla Thunderbird\thunderbird.exe"), Configuree = File.Exists(Path.Combine(Path.Combine(profils, "Thunderbird"), "profiles.ini")) }
            };
            // Nouvel Outlook (Windows 11) quand Outlook d'Office n'est pas installe
            var olk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Microsoft\WindowsApps\olk.exe");
            if (l[2].Chemin == null && File.Exists(olk)) { l[2].Chemin = olk; l[2].Nouvel = l[2].Configuree = true; }
            // Verifications sans PC Windows : MCIE_AIDE_TEST = « messageries presentes|messagerie par defaut », ex. outlook,gmail|Outlook
            var test = Environment.GetEnvironmentVariable("MCIE_AIDE_TEST");
            if (!string.IsNullOrEmpty(test))
            {
                var t = test.Split('|'); defaut = t[1];
                foreach (var m in l) { m.Chemin = t[0].Split(',').Contains(m.Id) ? m.Id + ".exe" : null; m.Configuree = m.Presente && !m.Web && !("," + Environment.GetEnvironmentVariable("MCIE_AIDE_ADRESSES") + ",").Contains("," + m.Id + "=,"); }
            }
            foreach (var m in l.Where(x => x.Presente)) m.Adresse = Comptes.Adresse(m.Id);
            Func<string, bool> est = s => defaut.IndexOf(s, StringComparison.OrdinalIgnoreCase) >= 0;
            var d = est("Outlook") ? "outlook" : est("Thunderbird") ? "thunderbird" : est("eM") && est("Client") ? "emclient" : est("Chrome") ? "gmail" : "";
            foreach (var m in l) m.ParDefaut = m.Presente && m.Id == d;
            return l;
        }
        // Celle a proposer : le choix deja fait, sinon une messagerie dont l'adresse est trouvee (celle par defaut de Windows d'abord),
        // sinon un logiciel configure. Rien si aucun mail n'est trouve : le client choisit.
        public static Messagerie Proposer(List<Messagerie> l, string choix)
        {
            return l.FirstOrDefault(m => m.Id == choix && m.Presente && !m.SansCompte) ?? l.FirstOrDefault(m => m.ParDefaut && m.Prete)
                ?? l.FirstOrDefault(m => m.Prete && !m.Web) ?? l.FirstOrDefault(m => m.Prete) ?? l.FirstOrDefault(m => m.ParDefaut && m.Configuree) ?? l.FirstOrDefault(m => m.Presente && m.Configuree);
        }
        // Ouvre la messagerie elle-meme : pour ajouter un compte dans le logiciel, ou pour verifier la connexion dans Chrome
        public void OuvrirAccueil(bool comptePerso)
        {
            Lancer(Chemin, Id == "gmail" ? "\"https://mail.google.com/mail/\"" : Id == "outlookweb" ? "\"" + (comptePerso ? "https://outlook.live.com/mail/0/" : "https://outlook.office.com/mail/") + "\"" : "");
        }
        static string Lire(RegistryKey racine, string cle, string nom)
        {
            try { using (var k = racine.OpenSubKey(cle)) return k == null ? "" : k.GetValue(nom) as string ?? ""; } catch { return ""; }
        }
        static string Programme(string exe, params string[] sousDossiers)
        {
            foreach (var racine in new[] { Registry.CurrentUser, Registry.LocalMachine })
                foreach (var base_ in new[] { @"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\", @"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\" })
                { var c = Lire(racine, base_ + exe, "").Trim('"'); try { if (c != "" && File.Exists(c)) return c; } catch { } }
            foreach (var p in new[] { "ProgramW6432", "ProgramFiles", "ProgramFiles(x86)", "LOCALAPPDATA" }.Select(Environment.GetEnvironmentVariable).Where(p => !string.IsNullOrEmpty(p)))
                foreach (var s in sousDossiers) { var c = Path.Combine(p, s); if (File.Exists(c)) return c; }
            return null;
        }

        // ------------------------------------------------------------------ Ouverture du message (fil a part, appartement STA pour Outlook)
        public void Ouvrir(Demande d, bool comptePerso)
        {
            mailOuvert = null;
            if (!Presente) throw new Exception(Web ? "Google Chrome n'est pas installé sur ce PC." : Nom + " n'est pas installé sur ce PC.");
            try { AllowSetForegroundWindow(-1); } catch { }      // la fenetre du mail a le droit de passer devant
            if (Id == "gmail") Lancer(Chemin, "\"" + LienGmail(d, Adresse) + "\"");
            else if (Id == "outlookweb") Lancer(Chemin, "\"" + LienOutlookWeb(d, comptePerso) + "\"");
            else if (Id == "thunderbird") Lancer(Chemin, "-compose \"" + ArgumentThunderbird(d) + "\"");
            else if (Id == "emclient") Lancer(Chemin, "/open \"" + EcrireEml(d) + "\"");
            else OuvrirOutlook(d);
        }
        static void Lancer(string exe, string arguments)
        {
            var journal = Environment.GetEnvironmentVariable("MCIE_AIDE_JOURNAL");   // verification : note la commande au lieu de la lancer
            if (!string.IsNullOrEmpty(journal)) { File.AppendAllText(journal, exe + " " + arguments + "\n"); return; }
            using (Process.Start(new ProcessStartInfo(exe, arguments) { UseShellExecute = false })) { }
        }

        static string Code(string s) { return Uri.EscapeDataString(s).Replace("'", "%27").Replace("(", "%28").Replace(")", "%29").Replace("!", "%21").Replace("*", "%2A"); }
        // authuser : le bon compte si plusieurs comptes Google sont connectes dans Chrome
        public static string LienGmail(Demande d, string adresse)
        {
            return "https://mail.google.com/mail/?" + (adresse.Contains("@") ? "authuser=" + Code(adresse) + "&" : "") + "view=cm&fs=1&tf=1&to=" + Code(d.A) + "&su=" + Code(d.Objet) + "&body=" + Code(d.Corps);
        }
        public static string LienOutlookWeb(Demande d, bool perso)
        {
            return (perso ? "https://outlook.live.com/mail/0/deeplink/compose?to=" : "https://outlook.office.com/mail/deeplink/compose?to=") + Code(d.A) + "&subject=" + Code(d.Objet) + "&body=" + Code(d.Corps);
        }
        // Thunderbird decode lui-meme les %xx des valeurs sans guillemets
        public static string ArgumentThunderbird(Demande d)
        {
            var a = "to=" + d.A + ",subject=" + Code(d.Objet) + ",format=text,body=" + Code(d.Corps);
            if (d.Captures.Count > 0) a += ",attachment='" + string.Join(",", d.Captures.Select(c => new Uri(c).AbsoluteUri.Replace("'", "%27").Replace(",", "%2C")).ToArray()) + "'";
            return a;
        }
        // eM Client ouvre un fichier .eml « non envoye » (X-Unsent) comme un nouveau message modifiable, pieces jointes comprises
        public static string EcrireEml(Demande d)
        {
            const string sep = "----=_MCIE_AIDE_1";
            var s = new StringBuilder();
            s.Append("X-Unsent: 1\r\nMIME-Version: 1.0\r\nTo: " + d.A + "\r\nSubject: " + EnTete(d.Objet) + "\r\nContent-Type: multipart/mixed; boundary=\"" + sep + "\"\r\n\r\n");
            s.Append("--" + sep + "\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n" + Base64(Encoding.UTF8.GetBytes(d.Corps)) + "\r\n");
            foreach (var c in d.Captures)
            {
                var nom = Path.GetFileName(c);
                s.Append("--" + sep + "\r\nContent-Type: image/" + (nom.EndsWith(".png") ? "png" : "jpeg") + "; name=\"" + nom + "\"\r\nContent-Transfer-Encoding: base64\r\nContent-Disposition: attachment; filename=\"" + nom + "\"\r\n\r\n" + Base64(File.ReadAllBytes(c)) + "\r\n");
            }
            s.Append("--" + sep + "--\r\n");
            var f = Path.Combine(Captures.NouveauDossier(), "mail.eml");
            File.WriteAllText(f, s.ToString(), new ASCIIEncoding());
            return f;
        }
        static string Base64(byte[] b) { return Convert.ToBase64String(b, Base64FormattingOptions.InsertLineBreaks); }
        // Objet avec accents : morceaux « =?utf-8?B?...?= » de 75 caracteres au plus, sans couper une lettre
        static string EnTete(string t)
        {
            var mots = new List<string>(); var m = new StringBuilder();
            for (int i = 0; i < t.Length; i++)
            {
                var c = char.IsHighSurrogate(t[i]) && i + 1 < t.Length ? t.Substring(i++, 2) : t[i].ToString();
                if (Encoding.UTF8.GetByteCount(m + c) > 42) { mots.Add(m.ToString()); m.Length = 0; }
                m.Append(c);
            }
            mots.Add(m.ToString());
            return string.Join("\r\n ", mots.Select(x => "=?utf-8?B?" + Convert.ToBase64String(Encoding.UTF8.GetBytes(x)) + "?=").ToArray());
        }

        void OuvrirOutlook(Demande d)
        {
            if (!string.IsNullOrEmpty(Environment.GetEnvironmentVariable("MCIE_AIDE_JOURNAL"))) { Lancer(Chemin, "COM " + d.A + " | " + d.Objet + " | " + d.Captures.Count + " capture(s)"); return; }
            var lien = Code(d.A).Replace("%40", "@") + "?subject=" + Code(d.Objet) + "&body=" + Code(d.Corps);
            if (Nouvel) { using (Process.Start(new ProcessStartInfo("mailto:" + lien) { UseShellExecute = true })) { } SansPieces = true; return; }   // il n'accepte pas de pieces jointes ainsi
            try
            {
                var type = Type.GetTypeFromProgID("Outlook.Application", true);
                var app = Activator.CreateInstance(type);
                var mail = Appel(app, "CreateItem", BindingFlags.InvokeMethod, 0);
                Appel(mail, "To", BindingFlags.SetProperty, d.A);
                Appel(mail, "Subject", BindingFlags.SetProperty, d.Objet);
                Appel(mail, "Body", BindingFlags.SetProperty, d.Corps);
                var pieces = Appel(mail, "Attachments", BindingFlags.GetProperty);
                foreach (var c in d.Captures) Appel(pieces, "Add", BindingFlags.InvokeMethod, c);
                Appel(mail, "Display", BindingFlags.InvokeMethod, false);
                mailOuvert = mail;
                try { Appel(Appel(mail, "GetInspector", BindingFlags.GetProperty), "Activate", BindingFlags.InvokeMethod); } catch { }
            }
            catch (Exception)
            {
                // Outlook ne repond pas a la commande directe : ouverture par sa ligne de commande (sans les captures)
                Lancer(Chemin, "/c ipm.note /m \"" + lien + "\"");
                SansPieces = true;
            }
        }
        // Outlook : attend que le client clique sur Envoyer. Le mail quitte alors le brouillon, et Outlook repond « element deplace ou supprime ».
        // Faux si on ne peut pas savoir (autre messagerie, Outlook ferme, une demi-heure passee) : le client confirme lui-meme.
        object mailOuvert;
        public bool AttendreEnvoi()
        {
            if (Environment.GetEnvironmentVariable("MCIE_AIDE_ENVOYE") == Id) { Thread.Sleep(3000); return true; }      // verification sans Outlook
            var mail = mailOuvert; if (mail == null) return false;
            for (int i = 0; i < 1800 && mail == mailOuvert; i++)
            {
                Thread.Sleep(1000);
                try { if ((bool)Appel(mail, "Sent", BindingFlags.GetProperty)) return true; }
                catch (Exception x)
                {
                    var com = (x.InnerException ?? x) as COMException;
                    if (com != null && (com.ErrorCode == unchecked((int)0x8001010A) || com.ErrorCode == unchecked((int)0x80010001))) continue;       // Outlook occupe : on redemande
                    return com != null && com.ErrorCode == unchecked((int)0x8004010A);              // deplace : envoye
                }
            }
            return false;
        }
        public bool SansPieces;       // le mail est ouvert mais les captures n'ont pas pu etre jointes
        static object Appel(object o, string nom, BindingFlags genre, params object[] args) { return o.GetType().InvokeMember(nom, genre, null, o, args); }
        [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int processus);
    }
}
