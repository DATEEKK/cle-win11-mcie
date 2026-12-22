// MCIE-Aide.exe : demande d'aide des clients (support ticket) et guide d'aide rapide en images. Un formulaire court, puis un mail deja rempli s'ouvre dans la messagerie du client.
// Rien n'est envoye par ce logiciel : c'est toujours le client qui clique sur Envoyer dans sa messagerie.
// Il ne tourne pas en arriere-plan, ne demande pas de droits administrateur et n'ouvre aucune connexion Internet lui-meme.
// Seule exception : « MCIE-Aide.exe /maj », lance par la tache planifiee de mise a jour (MiseAJour.cs), qui s'arrete des qu'il a fini.
// Fichiers : Programme.cs (demarrage), Aide.cs (fenetre et formulaire), Accueil.cs (accueil et
// contact), Guide.cs et Illustrations.cs (fiches de depannage en images, sans aucune action sur le PC), Messagerie.cs (mail pre-rempli), Comptes.cs (adresse trouvee), Captures.cs (captures
// d'ecran), InfosPc.cs (nom du PC, session, AnyDesk, reglages), tools\app\Socle.cs et MCIE\Scripts\Verre.cs (dessin).
// Construit avec le logiciel MCIE-CLE : tools\app\CONSTRUIRE-APPLI.bat (C# 5, .NET Framework 4).
using System;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Aide MCIE")]
[assembly: AssemblyDescription("Demande d'aide a Micro Concept Informatique")]
[assembly: AssemblyCompany("Micro Concept Informatique")]
[assembly: AssemblyProduct("Aide MCIE")]
[assembly: AssemblyCopyright("Micro Concept Informatique")]
[assembly: AssemblyVersion("1.3.0.0")]
[assembly: AssemblyFileVersion("1.3.0.0")]

namespace Mcie
{
    static class Programme
    {
        const string Titre = "Aide MCIE";

        [STAThread]
        static int Main(string[] args)
        {
            if (args.Length > 0 && args[0].Equals("/maj", StringComparison.OrdinalIgnoreCase)) return MiseAJour.Executer();
            bool premier;
            using (var seul = new Mutex(true, "Local\\MCIE-Aide", out premier))
            {
                // deja ouvert (double-clic repete sur l'icone) : la fenetre existante revient devant
                if (!premier) { try { var h = FindWindow(null, Titre); if (h != IntPtr.Zero) { ShowWindow(h, 9); SetForegroundWindow(h); } } catch { } return 0; }
                try { SetProcessDPIAware(); } catch { }
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += (o, ev) =>
                {
                    try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "MCIE-Aide-erreurs.txt"), DateTime.Now + " " + ev.Exception + "\r\n"); } catch { }
                };
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new Aide(Titre));
                return 0;
            }
        }
        [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string classe, string titre);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int etat);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    }
}
