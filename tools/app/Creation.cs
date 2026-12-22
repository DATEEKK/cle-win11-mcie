// Lance tools\Creer-Cle.ps1 sans fenetre (droits administrateur demandes par Windows) et lit son avancement (suivi.txt).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;

namespace Mcie
{
    class Creation
    {
        // Etat affiche par la page de progression
        public string Etat = "encours";          // encours, fini, erreur, annule
        public string Phase = "recherche", Etape = "Préparation", Detail = "", Message = "", Journal = "";
        public string[] Plan = new string[0];
        public double Pct, Cible;                // debut et fin de l'etape en cours
        public bool CleVide, AnnulationDemandee, Preparation;   // Preparation : fichiers du PC seulement, sans cle
        public bool MiseANiveau;                                 // cle de mise a niveau : sans demarrage ni pilotes
        public string Titre = "";
        public DateTime Debut = DateTime.Now;
        public List<string> Avertissements = new List<string>();
        public event Action Change;

        Process processus; int pid;
        string cleEtape = ""; DateTime debutEtape = DateTime.Now;

        static string Dossier { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MCIE", "suivi"); } }
        static string Chemin(string f) { return Path.Combine(Dossier, f); }

        static readonly string[] Ordre = { "recherche", "windows", "image", "logiciels", "pilotes", "office", "cle" };
        public static string NomPhase(string id, bool enCours)
        {
            switch (id)
            {
                case "windows": return "Téléchargement de Windows";
                case "image": return "Préparation de Windows";
                case "logiciels": return "Logiciels";
                case "pilotes": return "Pilotes";
                case "office": return "Office";
                case "cle": return "Copie sur la clé";
                default: return enCours ? "Préparation" : id;
            }
        }
        public int Rang(string id) { return Array.IndexOf(Ordre, id); }

        // Avancement affiche : au rythme du fichier en cours d'ecriture s'il est connu, sinon il glisse doucement vers la fin de l'etape
        string fichier = ""; double octets;
        public double PctAffiche()
        {
            if (Etat == "fini") return 100;
            double f;
            if (fichier != "" && octets > 0) f = Math.Min(0.97, TailleFichier(fichier) / octets);
            else f = 0.9 * (1 - Math.Exp(-(DateTime.Now - debutEtape).TotalSeconds / 90.0));
            return Pct + (Cible - Pct) * f;
        }
        static double TailleFichier(string f) { try { return new FileInfo(f).Length; } catch { return 0; } }

        // Demarre. arguments : options de Creer-Cle.ps1 sans -Suivi. Leve une exception avec un message clair si c'est impossible.
        public void Lancer(string arguments)
        {
            Debut = DateTime.Now;
            Prevenir("Mise à jour de la configuration MCIE");
            var t = new Thread(() =>
            {
                try
                {
                    int code; Outils.Git("pull --ff-only origin main", 90000, out code);   // sans Internet : configuration deja presente
                    var script = Path.Combine(Outils.Repo, "tools", "Creer-Cle.ps1");
                    if (!File.Exists(script) || !File.ReadAllText(script).Contains(MiseANiveau ? "[switch]$MiseANiveau" : "[string]$Suivi"))
                        throw new Exception("La configuration de ce PC est trop ancienne. Cliquez sur « Mettre à jour » dans la carte Configuration, puis recommencez.");
                    if (Directory.Exists(Dossier)) foreach (var f in Directory.GetFiles(Dossier)) File.Delete(f);
                    Directory.CreateDirectory(Dossier);
                    if (AnnulationDemandee) { Finir("annule", "ANNULE"); return; }
                    Prevenir("Autorisation de Windows : répondez « Oui » à la fenêtre qui s'ouvre");
                    var test = Environment.GetEnvironmentVariable("MCIE_LANCE_TEST");
                    var psi = string.IsNullOrEmpty(test)
                        ? new ProcessStartInfo("powershell.exe", "-NoProfile -ExecutionPolicy RemoteSigned -File \"" + script + "\" " + arguments + " -Suivi \"" + Dossier + "\"") { Verb = "runas" }
                        : new ProcessStartInfo(test, "\"" + Dossier + "\" " + arguments);
                    psi.UseShellExecute = string.IsNullOrEmpty(test); psi.WindowStyle = ProcessWindowStyle.Hidden; psi.WorkingDirectory = Outils.Repo;
                    processus = Process.Start(psi);
                    Prevenir("Préparation");
                    Suivre();
                }
                catch (System.ComponentModel.Win32Exception e) { Finir("erreur", e.NativeErrorCode == 1223 ? "Windows a besoin de votre autorisation pour écrire sur la clé. Recommencez et répondez « Oui »." : e.Message); }
                catch (Exception e) { Finir("erreur", e.Message); }
            });
            t.IsBackground = true; t.Start();
        }

        // Une creation lancee avant (logiciel ferme entre-temps) tourne-t-elle encore ? Si oui, on reprend son affichage.
        public static Creation Reprendre()
        {
            try
            {
                var c = new Creation();
                if (!c.Lire() || c.Etat != "encours" || !Vivant(c.pid)) return null;
                c.Debut = File.GetCreationTime(Chemin("suivi.txt"));
                c.Preparation = !c.Plan.Contains("cle");
                c.MiseANiveau = !c.Preparation && !c.Plan.Contains("pilotes");
                c.Titre = c.Preparation ? "Fichiers du PC" : c.MiseANiveau ? "Clé de mise à niveau" : "Clé Windows 11";
                var t = new Thread(c.Suivre); t.IsBackground = true; t.Start();
                return c;
            }
            catch { return null; }
        }
        static bool Vivant(int id)
        {
            try { return id > 0 && Process.GetProcessById(id).ProcessName.StartsWith("powershell", StringComparison.OrdinalIgnoreCase); } catch { return false; }
        }

        void Suivre()
        {
            int morts = 0;
            while (true)
            {
                Lire();
                if (Etat != "encours") { Finir(Etat, Message); return; }
                bool vivant;
                try { vivant = processus != null ? !processus.HasExited : Vivant(pid); } catch { vivant = pid == 0 || Vivant(pid); }
                if (!vivant && ++morts > 4) { Finir("erreur", "La création s'est arrêtée de façon inattendue."); return; }
                if (Change != null) Change();
                Thread.Sleep(400);
            }
        }

        bool Lire()
        {
            string[] lignes;
            try { using (var f = new FileStream(Chemin("suivi.txt"), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) using (var r = new StreamReader(f, Encoding.UTF8)) lignes = r.ReadToEnd().Split('\n'); }
            catch { return false; }
            var v = new Dictionary<string, string>();
            foreach (var l in lignes) { int i = l.IndexOf('='); if (i > 0) v[l.Substring(0, i).Trim('\uFEFF')] = l.Substring(i + 1).Trim(); }
            if (!v.ContainsKey("FIN")) return false;   // en cours d'ecriture
            Func<string, string> t = k => v.ContainsKey(k) ? v[k] : "";
            Func<string, double> n = k => { double d; return double.TryParse(t(k), NumberStyles.Float, CultureInfo.InvariantCulture, out d) ? d : 0; };
            Phase = t("PHASE"); Etape = t("ETAPE"); Detail = t("DETAIL"); Journal = t("JOURNAL"); CleVide = t("CLEVIDE") == "1";
            Plan = t("PLAN").Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries);
            Pct = Math.Max(0, n("PCT")); Cible = Math.Max(Pct, n("CIBLE")); fichier = t("FICHIER"); octets = n("OCTETS"); pid = (int)n("PID");
            if (cleEtape != Phase + Etape) { cleEtape = Phase + Etape; debutEtape = DateTime.Now; }
            if (Detail == "" && fichier != "") { var o = TailleFichier(fichier); if (o > 5e6) Detail = Outils.Go(o) + (octets > 0 ? " écrits" : " reçus"); }
            try { if (File.Exists(Chemin("avertissements.txt"))) Avertissements = File.ReadAllLines(Chemin("avertissements.txt"), Encoding.UTF8).Select(l => l.Trim('\uFEFF', ' ')).Where(l => l != "").Distinct().ToList(); } catch { }
            Message = t("MESSAGE"); Etat = t("ETAT");
            return true;
        }

        void Prevenir(string etape) { Etape = etape; Detail = ""; if (Change != null) Change(); }
        void Finir(string etat, string message) { Etat = etat; Message = message; if (Change != null) Change(); }

        // Le script s'arrete proprement des qu'il le peut (certaines etapes de Windows ne peuvent pas etre coupees au milieu)
        public void Annuler()
        {
            AnnulationDemandee = true;
            try { Directory.CreateDirectory(Dossier); File.WriteAllText(Chemin("annuler.txt"), ""); } catch { }
            if (Change != null) Change();
        }
    }
}
