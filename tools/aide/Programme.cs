// MCIE-Aide.exe : demande d'aide des clients (support ticket) et guide d'aide rapide en images. Un formulaire court, puis un mail deja rempli s'ouvre dans la messagerie du client.
// Rien n'est envoye par ce logiciel : c'est toujours le client qui clique sur Envoyer dans sa messagerie.
// Il ne demande pas de droits administrateur et n'ouvre aucune connexion Internet lui-meme. Deux lancements sans fenetre :
//   « MCIE-Aide.exe /barre » : l'icone a cote de l'heure (Barre.cs), a l'ouverture de session. Elle ne fait qu'attendre un clic ;
//   « MCIE-Aide.exe /maj » : la tache planifiee de mise a jour (MiseAJour.cs), qui s'arrete des qu'elle a fini.
// « /ticket » et « /guide » ouvrent directement la page.
// Fichiers : Programme.cs (demarrage), Aide.cs (fenetre et formulaire), Accueil.cs (accueil et
// contact), Guide.cs et Illustrations.cs (fiches de depannage en images, sans aucune action sur le PC), Messagerie.cs (mail pre-rempli), Comptes.cs (adresse trouvee), Captures.cs (captures
// d'ecran), Barre.cs (icone a cote de l'heure), InfosPc.cs (nom du PC, session, AnyDesk, reglages), tools\app\Socle.cs et MCIE\Scripts\Verre.cs (dessin).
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
[assembly: AssemblyVersion("1.7.0.0")]
[assembly: AssemblyFileVersion("1.7.0.0")]

namespace Mcie
{
    static class Programme
    {
        const string Titre = "Aide MCIE";
        static readonly string[] Pages = { "", "/ticket", "/guide" };
        public static readonly uint MessagePage = Message("MCIE-Aide-Page");       // demande a la fenetre deja ouverte de montrer une page
        static uint Message(string nom) { try { return RegisterWindowMessage(nom); } catch { return 0; } }

        [STAThread]
        static int Main(string[] args)
        {
            if (args.Length > 0 && args[0].Equals("/maj", StringComparison.OrdinalIgnoreCase)) return MiseAJour.Executer();
            if (args.Length > 0 && args[0].Equals("/barre", StringComparison.OrdinalIgnoreCase)) return Barre.Executer(args.Length > 1);
            int voulue = Math.Max(0, Array.IndexOf(Pages, args.Length > 0 ? args[0].ToLowerInvariant() : ""));
            bool premier;
            using (var seul = new Mutex(true, "Local\\MCIE-Aide", out premier))
            {
                // deja ouvert (double-clic repete sur l'icone) : la fenetre existante revient devant
                if (!premier) { try { var h = FindWindow(null, Titre); if (h != IntPtr.Zero) { if (IsIconic(h)) ShowWindow(h, 9); SetForegroundWindow(h); if (voulue > 0 && MessagePage != 0) PostMessage(h, MessagePage, (IntPtr)voulue, IntPtr.Zero); } } catch { } return 0; }
                Ecrans.Net();
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += (o, ev) =>
                {
                    try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "MCIE-Aide-erreurs.txt"), DateTime.Now + " " + ev.Exception + "\r\n"); } catch { }
                };
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new Aide(Titre, voulue));
                return 0;
            }
        }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string classe, string titre);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern uint RegisterWindowMessage(string nom);
        [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint message, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int etat);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    }
}
