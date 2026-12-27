// MCIE-Transfert.exe : transfert des donnees d'un ancien disque (branche en USB) vers le profil d'un nouveau PC.
// Portable : lance a la main sur n'importe quel PC (a la racine de la cle, ou copie ailleurs). Il demande les droits administrateur pour lire
// les profils d'un autre PC. Pendant l'installation par la cle : PostInstall.ps1 le lance sur le bureau avant le rapport de fin, avec
//   /installation                le bouton « Ne pas faire de transfert » laisse l'installation continuer
//   /statut <fichier>            resultat pour le rapport (C:\MCIE\Logs\transfert.ini, lu par Verify.ps1)
//   /destination <profil>        profil du nouveau PC choisi d'office (C:\Users\<compte installe>)
//   /journal <dossier>           ou ecrire le journal detaille (sinon %LOCALAPPDATA%\MCIE\Transfert)
// Telecharge dans GLPI, il prend d'abord la version du jour (Suivi.cs), puis se relance avec /ajour.
// Fichiers : Programme.cs (demarrage), Fenetre.cs (pages), Analyse.cs (disques, profils, dossiers, Outlook, Chrome, Firefox),
// Copie.cs (copie et fusion), Fichiers.cs (acces aux fichiers), Suivi.cs (mise a jour depuis GLPI), tools\app\Socle.cs et MCIE\Scripts\Verre.cs (dessin).
// Construit par tools/app/construire.sh (C# 5, .NET Framework 4).
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Principal;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

[assembly: AssemblyTitle("MCIE - Transfert de données")]
[assembly: AssemblyDescription("Transfert des donnees d'un ancien disque vers un nouveau PC, par Micro Concept Informatique")]
[assembly: AssemblyCompany("Micro Concept Informatique")]
[assembly: AssemblyProduct("Micro Concept Informatique")]
[assembly: AssemblyCopyright("Micro Concept Informatique")]
[assembly: AssemblyVersion("1.0.3.0")]
[assembly: AssemblyFileVersion("1.0.3.0")]
// Gestion moderne des chemins de .NET 4.6.2 et plus (present sur tout Windows 10 et 11) : chemins de plus de 260 caracteres acceptes
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.6.2", FrameworkDisplayName = ".NET Framework 4.6.2")]

namespace Mcie
{
    class Options { public bool Installation, AJour; public string Statut, Destination, Journal; }

    static class Programme
    {
        static string Ligne(string[] args) { return string.Join(" ", args.Select(x => "\"" + x.TrimEnd('\\') + "\"")); }

        static Suivi Provenance(string moi)
        {
            try
            {
                var suivi = Suivi.Lire(moi);
                if (suivi != null) suivi.Nettoyer();
                return suivi;
            }
            catch { return null; }
        }

        /// <summary>Sans GLPI, sans Internet ou sur une cle protegee, l'outil s'ouvre tel quel : jamais plus de cinq secondes d'attente si rien ne repond.</summary>
        static bool MettreAJour(Suivi suivi)
        {
            try
            {
                if (!System.Net.NetworkInformation.NetworkInterface.GetIsNetworkAvailable()) return false;
                var etat = Task.Run(() => Suivi.Traduire<Suivi.Etat>(System.Text.Encoding.UTF8.GetString(suivi.Demander("etat", 4000))));
                return etat.Wait(5000) && suivi.Renouveler(etat.Result.Programme, 30000);
            }
            catch { return false; }
        }

        [STAThread]
        static int Main(string[] args)
        {
            var o = new Options();
            for (int i = 0; i < args.Length; i++)
            {
                var a = args[i].ToLowerInvariant(); string suite = i + 1 < args.Length ? args[i + 1] : null;
                if (a == "/installation") o.Installation = true;
                else if (a == "/ajour") o.AJour = true;
                else if (a == "/statut" && suite != null) { o.Statut = suite; i++; }
                else if (a == "/destination" && suite != null) { o.Destination = suite; i++; }
                else if (a == "/journal" && suite != null) { o.Journal = suite; i++; }
            }
            var moi = Assembly.GetExecutingAssembly().Location;
            // Avant tout le reste : la version du jour, si cette copie vient de GLPI et que le PC a Internet
            var suivi = o.Installation ? null : Provenance(moi);
            if (suivi != null && !o.AJour)
            {
                bool neuve = MettreAJour(suivi);
                args = args.Concat(new[] { "/ajour" }).ToArray();
                if (neuve) { Process.Start(new ProcessStartInfo(moi, Ligne(args)) { UseShellExecute = true, WorkingDirectory = Environment.SystemDirectory }); return 0; }
            }
            // Compte administrateur different de la session ouverte : le profil qui recoit reste celui de la session, pas celui de l'administrateur
            if (o.Destination == null && Fs.Windows) { var p = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile); if (p != "") args = args.Concat(new[] { "/destination", p }).ToArray(); }
            // Droits administrateur : Windows pose sa question, puis le programme se relance avec les memes options
            if (Fs.Windows && !new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
            {
                try
                {
                    var p = Process.Start(new ProcessStartInfo(moi, Ligne(args)) { Verb = "runas", UseShellExecute = true, WorkingDirectory = Environment.SystemDirectory });
                    if (o.Installation && p != null) p.WaitForExit();     // l'installation attend la fin du transfert
                }
                catch { if (o.Statut != null) Transfert.EcrireStatut(o.Statut, "IGNORE", "Droits administrateur refusés : transfert non fait", null, null, null, null); }
                return 0;
            }
            bool premier;
            using (var seul = new Mutex(true, "Global\\MCIE-Transfert", out premier))
            {
                if (!premier) { MessageBox.Show("Le transfert de données est déjà ouvert : sa fenêtre est dans la barre des tâches.", "MCIE"); return 0; }
                Fs.Privileges();
                Ecrans.Net();
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += (s, ev) => { try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "MCIE-Transfert-erreurs.txt"), DateTime.Now + " " + ev.Exception + "\r\n"); } catch { } };
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new Fenetre(o));
                return 0;
            }
        }
    }
}
