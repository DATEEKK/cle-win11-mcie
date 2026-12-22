// Icone de l'Aide MCIE a cote de l'heure (« MCIE-Aide.exe /barre »), lancee a l'ouverture de session par la cle Run que l'installateur ecrit.
// Un clic ouvre l'Aide MCIE ; un clic droit propose le ticket, le guide et Quitter. Elle ne fait rien d'autre : ni reseau, ni lecture de fichiers.
// Toutes les 5 minutes, elle regarde si une mise a jour a remplace le logiciel, pour laisser la place a la nouvelle version, ou s'il a ete desinstalle.
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Mcie
{
    class Barre : ApplicationContext
    {
        const string Nom = "Local\\MCIE-Aide-barre";
        public const string Fenetre = "Aide MCIE - icone";      // titre de la fenetre invisible : l'installateur la ferme par ce nom
        static string exe = Assembly.GetExecutingAssembly().Location;
        static readonly Version version = Assembly.GetExecutingAssembly().GetName().Version;

        // suite : lancee par l'ancienne version, qui est en train de se fermer
        public static int Executer(bool suite)
        {
            using (var seule = new Mutex(false, Nom))
            {
                bool libre; try { libre = seule.WaitOne(suite ? 15000 : 0); } catch (AbandonedMutexException) { libre = true; }
                if (!libre) return 0;
                Ecrans.Net();
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += delegate { };
                Application.EnableVisualStyles();
                using (var b = new Barre()) Application.Run(b);
                seule.ReleaseMutex();
                return 0;
            }
        }

        // Le logiciel vient d'etre ouvert : l'icone aussi, si l'installateur l'a prevue et qu'elle n'est pas deja la
        public static void Assurer()
        {
            try
            {
                Mutex m; if (Mutex.TryOpenExisting(Nom, out m)) { m.Dispose(); return; }
                using (var moi = WindowsIdentity.GetCurrent()) if (new WindowsPrincipal(moi).IsInRole(WindowsBuiltInRole.Administrator)) return;    // jamais d'icone avec les droits administrateur
                using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64)) using (var k = b.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Run"))
                    if (k == null || k.GetValue("Aide MCIE") == null) return;
                Lancer("/barre");
            }
            catch { }
        }
        static void Lancer(string options)
        {
            try { using (Process.Start(new ProcessStartInfo(exe, options) { UseShellExecute = false, WorkingDirectory = Path.GetDirectoryName(exe) })) { } } catch { }
        }

        readonly NotifyIcon icone; readonly ContextMenuStrip menu; readonly System.Windows.Forms.Timer minuterie; readonly Ecoute ecoute;
        int tours, absences;

        Barre()
        {
            ecoute = new Ecoute(this);
            menu = new ContextMenuStrip { ShowImageMargin = false, Font = new Font("Segoe UI", 10f), Renderer = new Rendu() };
            Ligne("Ouvrir l'Aide MCIE", "", FontStyle.Bold); Ligne("Support ticket", "/ticket"); Ligne("Guide d'aide rapide", "/guide");
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(new ToolStripMenuItem("Quitter", null, delegate { ExitThread(); }) { ForeColor = Color.White, Padding = new Padding(4, 5, 4, 5) });
            icone = new NotifyIcon { Text = "Aide MCIE : un problème ? Cliquez ici", ContextMenuStrip = menu };
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("barre.ico")) icone.Icon = new Icon(s, SystemInformation.SmallIconSize);
            icone.MouseClick += (o, a) => { if (a.Button == MouseButtons.Left) Lancer(""); };
            icone.Visible = true;
            minuterie = new System.Windows.Forms.Timer { Interval = 10000 }; minuterie.Tick += delegate { Tour(); }; minuterie.Start();
        }
        void Ligne(string texte, string options, FontStyle style = FontStyle.Regular)
        {
            menu.Items.Add(new ToolStripMenuItem(texte, null, delegate { Lancer(options); }) { ForeColor = Color.White, Font = new Font("Segoe UI", 10f, style), Padding = new Padding(4, 5, 4, 5) });
        }

        void Tour()
        {
            if (tours == 0) RafraichirIcones();
            if (++tours <= 6) { if (MontrerIcone()) tours = 6; return; }       // premiere minute : Windows vient de creer la fiche de l'icone
            minuterie.Interval = 5 * 60 * 1000;
            try
            {
                absences = File.Exists(exe) ? 0 : absences + 1;
                if (absences >= 2) { ExitThread(); return; }                   // desinstalle (une seule absence : mise a jour en cours)
                if (absences == 0 && new Version(FileVersionInfo.GetVersionInfo(exe).FileVersion) != version) { Lancer("/barre /suite"); ExitThread(); }
            }
            catch { }
        }

        // Une fois par version : l'Explorateur garde l'image des icones en memoire et montrerait encore l'ancien logo sur le bureau et la barre des taches
        static void RafraichirIcones()
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(@"Software\MCIE\Aide"))
                {
                    if ("" + k.GetValue("Version") == version.ToString()) return;
                    k.SetValue("Version", version.ToString());
                }
                SHChangeNotify(0x08000000, 0, IntPtr.Zero, IntPtr.Zero);        // SHCNE_ASSOCCHANGED
            }
            catch { }
        }
        [DllImport("shell32.dll")] static extern void SHChangeNotify(int quoi, uint options, IntPtr a, IntPtr b);

        // Windows 11 range les nouvelles icones derriere la fleche. Celle-ci en sort une seule fois : si l'utilisateur la remet derriere, son choix reste.
        static bool MontrerIcone()
        {
            try
            {
                using (var k = Registry.CurrentUser.OpenSubKey(@"Control Panel\NotifyIconSettings"))
                {
                    if (k == null) return false;
                    bool vue = false;
                    foreach (var n in k.GetSubKeyNames()) using (var f = k.OpenSubKey(n, true))
                    {
                        if (f == null || !("" + f.GetValue("ExecutablePath")).EndsWith(@"\" + Path.GetFileName(exe), StringComparison.OrdinalIgnoreCase)) continue;
                        if (f.GetValue("IsPromoted") == null) f.SetValue("IsPromoted", 1, RegistryValueKind.DWord);
                        vue = true;
                    }
                    return vue;
                }
            }
            catch { return true; }
        }

        protected override void Dispose(bool tout)
        {
            if (tout) { minuterie.Dispose(); icone.Visible = false; icone.Dispose(); menu.Dispose(); ecoute.DestroyHandle(); }
            base.Dispose(tout);
        }

        // Fenetre invisible : recoit la demande de fermeture de l'installateur (mise a jour a la main, desinstallation)
        class Ecoute : NativeWindow
        {
            readonly Barre barre;
            public Ecoute(Barre b) { barre = b; CreateHandle(new CreateParams { Caption = Fenetre }); }
            protected override void WndProc(ref System.Windows.Forms.Message m) { if (m.Msg == 0x10) barre.ExitThread(); else base.WndProc(ref m); }
        }

        // Menu sombre, aux couleurs du logiciel
        class Rendu : ToolStripProfessionalRenderer { public Rendu() : base(new Couleurs()) { RoundedEdges = false; } }
        class Couleurs : ProfessionalColorTable
        {
            static readonly Color fond = Color.FromArgb(28, 32, 48), choix = Color.FromArgb(20, 104, 255), trait = Color.FromArgb(70, 78, 104);
            public override Color ToolStripDropDownBackground { get { return fond; } }
            public override Color ImageMarginGradientBegin { get { return fond; } }
            public override Color ImageMarginGradientMiddle { get { return fond; } }
            public override Color ImageMarginGradientEnd { get { return fond; } }
            public override Color MenuBorder { get { return trait; } }
            public override Color MenuItemBorder { get { return choix; } }
            public override Color MenuItemSelected { get { return choix; } }
            public override Color MenuItemSelectedGradientBegin { get { return choix; } }
            public override Color MenuItemSelectedGradientEnd { get { return choix; } }
            public override Color SeparatorDark { get { return trait; } }
            public override Color SeparatorLight { get { return fond; } }
        }
    }
}
