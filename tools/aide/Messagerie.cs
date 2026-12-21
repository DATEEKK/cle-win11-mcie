// Messageries : lesquelles sont sur ce PC, laquelle proposer, et ouverture d'un nouveau message deja rempli.
// Seule la presence des logiciels est regardee : aucun compte, mot de passe ou mail n'est lu.
using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace Mcie
{
    class Demande
    {
        public string Entreprise, Nom, Contact, Categorie, Description;
        public string A, NomPc, Session, AnyDesk;
        public List<string> Captures = new List<string>();   // fichiers image

        public string Objet { get { return "[" + Categorie + "] Demande d'aide - " + Entreprise + " - " + Nom; } }
        public string Corps
        {
            get
            {
                const string trait = "----------------------------------------";
                return string.Join("\r\n", new[]
                {
                    "Bonjour,", "", "Voici une demande d'aide.", "",
                    "Entreprise : " + Entreprise, "Nom : " + Nom, "Contact : " + Contact, "Catégorie : " + Categorie, "",
                    "Description du problème :", Description == "" ? "(non précisée)" : Description.Replace("\r\n", "\n").Replace("\n", "\r\n"), "",
                    trait, "Informations techniques", "Nom NetBIOS : " + NomPc, "Code AnyDesk : " + AnyDesk, "Session Windows : " + Session, trait
                });
            }
        }
    }

    class Messagerie
    {
        public string Id, Nom, Chemin;       // Chemin : programme a lancer, null s'il n'est pas sur ce PC
        public bool ParDefaut, Configuree, Nouvel;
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
                foreach (var m in l) { m.Chemin = t[0].Split(',').Contains(m.Id) ? m.Id + ".exe" : null; m.Configuree = m.Presente && !m.Web; }
            }
            Func<string, bool> est = s => defaut.IndexOf(s, StringComparison.OrdinalIgnoreCase) >= 0;
            var d = est("Outlook") ? "outlook" : est("Thunderbird") ? "thunderbird" : est("eM") && est("Client") ? "emclient" : est("Chrome") ? "gmail" : "";
            foreach (var m in l) m.ParDefaut = m.Presente && m.Id == d;
            return l;
        }
        // Celle a proposer : par defaut de Windows, sinon un logiciel de mail deja configure. Rien si on ne peut pas savoir : le client choisit.
        public static Messagerie Proposer(List<Messagerie> l)
        {
            return l.FirstOrDefault(m => m.ParDefaut && (m.Web || m.Configuree)) ?? l.FirstOrDefault(m => m.Presente && m.Configuree);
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
            if (!Presente) throw new Exception(Web ? "Google Chrome n'est pas installé sur ce PC." : Nom + " n'est pas installé sur ce PC.");
            try { AllowSetForegroundWindow(-1); } catch { }      // la fenetre du mail a le droit de passer devant
            if (Id == "gmail") Lancer(Chemin, "\"" + LienGmail(d) + "\"");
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
        public static string LienGmail(Demande d)
        {
            return "https://mail.google.com/mail/?view=cm&fs=1&tf=1&to=" + Code(d.A) + "&su=" + Code(d.Objet) + "&body=" + Code(d.Corps);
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
            var f = Path.Combine(Captures.NouveauDossier(), "demande-aide.eml");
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
                try { Appel(Appel(mail, "GetInspector", BindingFlags.GetProperty), "Activate", BindingFlags.InvokeMethod); } catch { }
            }
            catch (Exception)
            {
                // Outlook ne repond pas a la commande directe : ouverture par sa ligne de commande (sans les captures)
                Lancer(Chemin, "/c ipm.note /m \"" + lien + "\"");
                SansPieces = true;
            }
        }
        public bool SansPieces;       // le mail est ouvert mais les captures n'ont pas pu etre jointes
        static object Appel(object o, string nom, BindingFlags genre, params object[] args) { return o.GetType().InvokeMember(nom, genre, null, o, args); }
        [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int processus);
    }
}
