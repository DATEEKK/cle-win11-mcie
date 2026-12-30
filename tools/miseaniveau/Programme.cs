// MISE-A-NIVEAU-WIN11.exe : a la racine de la cle, lance par le technicien dans la session Windows 10 du client. Il pose les memes
// questions que l'ecran d'installation de la cle, puis passe le PC a Windows 11 en gardant fichiers, logiciels et reglages.
// Fichiers : Programme.cs (demarrage), Poste.cs (verification du PC et contenu de la cle, lecture seule), Fenetre.cs (pages),
// Migration.cs (copie et installateur de Microsoft), tools\app\Socle.cs et MCIE\Scripts\Verre.cs (dessin).
// La suite, une fois sous Windows 11 : MCIE\Scripts\MiseANiveau.ps1 puis PostInstall.ps1.
// Construit avec le logiciel MCIE-CLE : tools\app\CONSTRUIRE-APPLI.bat (C# 5, .NET Framework 4).
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Security.Principal;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("MCIE - Mise a niveau vers Windows 11")]
[assembly: AssemblyDescription("Passage d'un PC de Windows 10 a Windows 11 par Micro Concept Informatique")]
[assembly: AssemblyCompany("Micro Concept Informatique")]
[assembly: AssemblyProduct("Micro Concept Informatique")]
[assembly: AssemblyCopyright("Micro Concept Informatique")]
[assembly: AssemblyVersion("1.2.11.0")]
[assembly: AssemblyFileVersion("1.2.11.0")]

namespace Mcie
{
    static class Programme
    {
        [STAThread]
        static int Main(string[] args)
        {
            var moi = Assembly.GetExecutingAssembly().Location;
            bool suite = args.Length > 1 && args[0] == "/suite";
            // Droits administrateur : Windows pose sa question, puis le programme se relance
            if (Environment.OSVersion.Platform == PlatformID.Win32NT && !new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
            {
                try { Process.Start(new ProcessStartInfo(moi) { Verb = "runas", UseShellExecute = true, WorkingDirectory = Environment.SystemDirectory }); } catch { }   // « Non » : rien ne se passe
                return 0;
            }
            bool premier;
            using (var seul = new Mutex(true, "Global\\MCIE-MiseANiveau" + (suite ? "-Suite" : ""), out premier))
            {
                if (!premier) return 0;
                // Une migration est deja en route sur ce PC (fenetre reduite) : la cle ne doit pas tout recommencer par-dessus
                Mutex autre;
                if (!suite && Mutex.TryOpenExisting("Global\\MCIE-MiseANiveau-Suite", out autre)) { autre.Dispose(); MessageBox.Show("La mise à niveau de ce PC est déjà en cours : sa fenêtre est dans la barre des tâches.", "MCIE"); return 0; }
                Ecrans.Net();
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += (o, ev) => { try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "MCIE-MiseANiveau-erreurs.txt"), DateTime.Now + " " + ev.Exception + "\r\n"); } catch { } };
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new Fenetre(Path.GetDirectoryName(moi), suite ? args[1] : null));
                return 0;
            }
        }
    }
}
