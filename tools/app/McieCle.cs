// MCIE-CLE.exe : verifie la configuration GitHub et la cle USB, cree les cles (CREER-CLE tourne cache, son avancement
// s'affiche dans le logiciel), rafraichit les fichiers gardes sur le PC et affiche les versions de Windows 11.
// Fichiers : McieCle.cs (demarrage), Outils.cs (GitHub, disques, fichiers), Creation.cs (lancement et suivi de CREER-CLE),
// Fenetre.cs (pages), Historique.cs (cartes de l'accueil et historique), Socle.cs (fenetre « Liquid Glass », partagee avec tools\aide), MCIE\Scripts\Verre.cs (dessin « Liquid Glass », partage avec l'ecran d'installation du PC).
// Compile avec le compilateur C# fourni avec Windows (.NET Framework 4, donc C# 5) : voir tools\app\CONSTRUIRE-APPLI.bat.
// Installe par appli\MCIE-CLE-Setup.exe ; la copie GitHub (depot) est cherchee ou telechargee au premier lancement.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("MCIE - Cle Windows 11")]
[assembly: AssemblyProduct("Micro Concept Informatique")]
[assembly: AssemblyDescription("Creation des cles USB d'installation Windows 11 de Micro Concept Informatique")]
[assembly: AssemblyCompany("Micro Concept Informatique")]
[assembly: AssemblyCopyright("Micro Concept Informatique")]
[assembly: AssemblyVersion("2.11.0.0")]
[assembly: AssemblyFileVersion("2.11.0.0")]

namespace Mcie
{
    static class Programme
    {
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int etat);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);

        [STAThread]
        static void Main()
        {
            // Deja ouvert : la fenetre existante revient devant. Attente courte : l'installateur relance le logiciel juste apres l'avoir ferme
            bool premier;
            using (var seul = new Mutex(false, "Local\\MCIE-CLE"))
            {
                try { premier = seul.WaitOne(3000); } catch (AbandonedMutexException) { premier = true; }
                if (premier) { Ouvrir(); return; }
            }
            try
            {
                var moi = Process.GetCurrentProcess();
                foreach (var p in Process.GetProcessesByName(moi.ProcessName))
                    if (p.Id != moi.Id && p.SessionId == moi.SessionId && p.MainWindowHandle != IntPtr.Zero) { if (IsIconic(p.MainWindowHandle)) ShowWindow(p.MainWindowHandle, 9); SetForegroundWindow(p.MainWindowHandle); return; }
            }
            catch { }
            Ouvrir();      // aucune fenetre trouvee : ouvrir quand meme
        }

        static void Ouvrir()
        {
            Ecrans.Net();
            // Ancienne version laissee par une mise a jour
            try { var old = Path.ChangeExtension(Assembly.GetExecutingAssembly().Location, ".old.exe"); if (File.Exists(old)) File.Delete(old); } catch { }
            // Filet de securite : une erreur d'affichage ne doit pas faire planter l'outil, elle est notee dans un journal
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            Application.ThreadException += (o, ev) =>
            {
                try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "MCIE-CLE-erreurs.txt"), DateTime.Now + " " + ev.Exception + "\r\n"); } catch { }
            };
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new Fenetre());
        }
    }
}
