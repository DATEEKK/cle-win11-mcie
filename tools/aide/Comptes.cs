// Quelle adresse mail est deja en place sur ce PC ? Permet de confirmer au client que sa messagerie est prete.
//   Outlook      : adresses du profil par defaut, dans les reglages d'Office de l'utilisateur (registre)
//   Thunderbird  : adresses d'expedition, dans ses reglages (prefs.js)
//   Gmail, Outlook Web : Google Chrome affiche l'adresse (ou le nom du compte) dans le titre de sa fenetre. Seul ce titre est lu :
//                  aucun fichier de Chrome n'est ouvert. L'adresse est retenue pour les fois suivantes.
// Aucun mot de passe, cookie ou contenu de mail n'est lu.
using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace Mcie
{
    static class Comptes
    {
        const string Mail = @"[A-Za-z0-9._%+'-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+";

        public static string Adresse(string id)
        {
            var test = Environment.GetEnvironmentVariable("MCIE_AIDE_ADRESSES");      // verification sans PC Windows : outlook=jean@exemple.fr,gmail=...
            if (test != null && (id == "outlook" || id == "thunderbird")) return test.Split(',').Where(t => t.StartsWith(id + "=")).Select(t => t.Substring(id.Length + 1)).FirstOrDefault() ?? "";
            try
            {
                if (id == "outlook") return Outlook().FirstOrDefault() ?? "";
                if (id == "thunderbird") return Thunderbird(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Thunderbird")).FirstOrDefault() ?? "";
                if (id == "gmail" || id == "outlookweb") { var a = DansChrome(id); if (a != "") Retenir(id, a); return a != "" ? a : Reglages.Lire("ADRESSE_" + id.ToUpperInvariant()); }
            }
            catch { }
            return "";
        }
        public static void Retenir(string id, string adresse) { if (Reglages.Lire("ADRESSE_" + id.ToUpperInvariant()) != adresse) Reglages.Ecrire("ADRESSE_" + id.ToUpperInvariant(), adresse); }

        public static List<string> Outlook()
        {
            var l = new List<string>();
            foreach (var version in new[] { "16.0", "15.0" })
                using (var outlook = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Office\" + version + @"\Outlook"))
                {
                    var profil = outlook == null ? null : outlook.GetValue("DefaultProfile") as string;
                    if (string.IsNullOrEmpty(profil)) continue;
                    // cle fixe d'Outlook qui contient les comptes du profil (un par sous-cle : 00000001, 00000002...)
                    using (var comptes = outlook.OpenSubKey(@"Profiles\" + profil + @"\9375CFF0413111d3B88A00104B2A6676"))
                        if (comptes != null) foreach (var n in comptes.GetSubKeyNames().OrderBy(x => x, StringComparer.Ordinal))
                            using (var c = comptes.OpenSubKey(n))
                                foreach (var valeur in new[] { "Email", "Account Name" })
                                {
                                    var v = c.GetValue(valeur); var octets = v as byte[];
                                    var t = (octets != null ? Encoding.Unicode.GetString(octets) : v as string ?? "").Trim('\0', ' ');
                                    if (Regex.IsMatch(t, "^" + Mail + "$") && !l.Contains(t, StringComparer.OrdinalIgnoreCase)) l.Add(t);
                                }
                    if (l.Count > 0) break;
                }
            return l;
        }

        public static List<string> Thunderbird(string dossier)
        {
            var l = new List<string>(); var ini = Path.Combine(dossier, "profiles.ini");
            if (!File.Exists(ini)) return l;
            foreach (Match p in Regex.Matches(File.ReadAllText(ini), @"(?m)^Path=(.+?)\r?$"))
            {
                var prefs = Path.Combine(Path.Combine(dossier, p.Groups[1].Value.Replace('/', Path.DirectorySeparatorChar)), "prefs.js");
                if (!File.Exists(prefs)) continue;
                string texte; using (var f = new StreamReader(new FileStream(prefs, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))) texte = f.ReadToEnd();
                foreach (Match m in Regex.Matches(texte, @"user_pref\(""mail\.identity\.[^""]+\.useremail"",\s*""(" + Mail + @")""\)")) if (!l.Contains(m.Groups[1].Value)) l.Add(m.Groups[1].Value);
            }
            return l;
        }

        // « Boite de reception (3) - jean@gmail.com - Gmail - Google Chrome » ; avec une adresse d'entreprise, « Messagerie Dupont » remplace « Gmail »
        public static string DansTitre(string id, string titre)
        {
            const string fin = @"\s[-\u2013\u2014]\sGoogle Chrome\b", t = @"\s[-\u2013\u2014]\s";
            var m = id == "gmail" ? Regex.Match(titre, @"(?:^|\s)(" + Mail + ")" + t + @"(?:Gmail|Messagerie\s.+|.+\sMail)" + fin)
                                  : Regex.Match(titre, @"^(?:\(\d+\)\s*)?(?:Courrier|Mail|E-mail|Email)" + t + "(.+?)" + t + "Outlook" + fin);
            return m.Success ? m.Groups[1].Value.Trim() : "";
        }
        public static string DansChrome(string id) { return TitresChrome().Select(t => DansTitre(id, t)).FirstOrDefault(a => a != "") ?? ""; }

        static List<string> TitresChrome()
        {
            var test = Environment.GetEnvironmentVariable("MCIE_AIDE_TITRES");        // verification : fichier avec un titre de fenetre par ligne
            if (test != null) return File.Exists(test) ? File.ReadAllLines(test).ToList() : new List<string>();
            var l = new List<string>();
            EnumWindows((h, x) =>
            {
                var s = new StringBuilder(512);
                if (IsWindowVisible(h) && GetClassName(h, s, 512) > 0 && s.ToString().StartsWith("Chrome_WidgetWin")) { s.Length = 0; if (GetWindowText(h, s, 512) > 0) l.Add(s.ToString()); }
                return true;
            }, IntPtr.Zero);
            return l;
        }
        delegate bool Fenetre(IntPtr h, IntPtr x);
        [DllImport("user32.dll")] static extern bool EnumWindows(Fenetre f, IntPtr x);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    }
}
