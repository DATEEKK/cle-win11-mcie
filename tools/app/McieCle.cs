// MCIE-CLE.exe : verifie la configuration GitHub et la cle USB, lance la creation de la cle,
// et affiche les mises a jour majeures de Windows 11.
// Compile avec le compilateur C# fourni avec Windows (.NET Framework 4) : voir tools\app\CONSTRUIRE-APPLI.bat.
// Installe par appli\MCIE-CLE-Setup.exe ; la copie GitHub (depot) est cherchee ou telechargee au premier lancement.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("MCIE - Cle Windows 11 Pro")]
[assembly: AssemblyProduct("Micro Concept Informatique")]
[assembly: AssemblyVersion("1.10.0.0")]

namespace Mcie
{
    static class Couleurs
    {
        public static readonly Color FondHaut = Color.FromArgb(22, 38, 68);
        public static readonly Color FondBas = Color.FromArgb(7, 11, 21);
        public static readonly Color Carte = Color.FromArgb(20, 31, 52);
        public static readonly Color Bord = Color.FromArgb(46, 64, 96);
        public static readonly Color Texte = Color.FromArgb(240, 244, 250);
        public static readonly Color Gris = Color.FromArgb(148, 162, 186);
        public static readonly Color Accent = Color.FromArgb(92, 168, 255);
        public static readonly Color Vert = Color.FromArgb(110, 214, 140);
        public static readonly Color Orange = Color.FromArgb(242, 176, 72);
        public static readonly Color Rouge = Color.FromArgb(255, 110, 100);
    }

    // ------------------------------------------------------------------ Boutons arrondis
    class Pilule : Control
    {
        public bool Plein;
        bool survol;
        public Pilule(string texte, bool plein)
        {
            Text = texte; Plein = plein;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.SupportsTransparentBackColor, true);
            Cursor = Cursors.Hand;
            BackColor = Color.Transparent;
        }
        protected override void OnMouseEnter(EventArgs e) { survol = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { survol = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            if (ClientSize.Width <= 1 || ClientSize.Height <= 1) return;   // fenetre reduite : rien a dessiner
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            var r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (var p = Dessin.Arrondi(r, Height / 2))
            {
                Color texte;
                if (!Enabled) { using (var b = new SolidBrush(Color.FromArgb(40, 255, 255, 255))) g.FillPath(b, p); texte = Couleurs.Gris; }
                else if (Plein)
                {
                    // blanc legerement chrome : degrade vertical et reflet en haut
                    using (var b = new LinearGradientBrush(new Rectangle(0, 0, Width, Height), survol ? Color.FromArgb(235, 244, 255) : Color.White, survol ? Color.FromArgb(196, 214, 240) : Color.FromArgb(212, 222, 238), 90f)) g.FillPath(b, p);
                    texte = Color.FromArgb(12, 20, 36);
                }
                else
                {
                    Dessin.Verre(g, Width, Height, Height / 2f, Color.FromArgb(survol ? 50 : 28, 220, 235, 255), Color.FromArgb(survol ? 24 : 10, 200, 220, 255));
                    texte = Couleurs.Texte;
                }
                if (Enabled && Plein)
                {
                    // reflet brillant sur la moitie haute du bouton blanc
                    using (var b = new LinearGradientBrush(new Rectangle(0, 0, Width, Height / 2 + 1), Color.FromArgb(120, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), 90f))
                    { g.SetClip(p); g.FillRectangle(b, 0, 0, Width, Height / 2); g.ResetClip(); }
                    Dessin.BordChrome(g, p, new Rectangle(0, 0, Width, Height), 140);
                }
                TextRenderer.DrawText(g, Text, Font, r, texte, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
            }
        }
    }

    static class Dessin
    {
        public static GraphicsPath Arrondi(RectangleF r, float rayon)
        {
            var p = new GraphicsPath();
            float d = Math.Min(rayon * 2, Math.Min(r.Width, r.Height));
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        // Effet "verre liquide" : voile translucide, reflet bombe en haut, liseres lumineux en haut et en bas
        public static void Verre(Graphics g, int w, int h, float rayon, Color c1, Color c2)
        {
            if (w < 4 || h < 4) return;
            var r = new RectangleF(0.5f, 0.5f, w - 1.5f, h - 1.5f);
            using (var p = Arrondi(r, rayon))
            {
                using (var b = new LinearGradientBrush(new Rectangle(0, 0, w, h), c1, c2, 70f)) g.FillPath(b, p);
                g.SetClip(p);
                // reflet bombe : grande ellipse claire qui deborde en haut
                using (var e = new GraphicsPath())
                {
                    e.AddEllipse(-w * 0.25f, -h * 0.85f, w * 1.5f, h * 1.3f);
                    using (var b = new PathGradientBrush(e) { CenterColor = Color.FromArgb(0, 255, 255, 255), SurroundColors = new[] { Color.FromArgb(0, 255, 255, 255) } })
                    {
                        b.CenterColor = Color.FromArgb(34, 255, 255, 255);
                        b.FocusScales = new PointF(0.7f, 0.55f);
                        g.FillPath(b, e);
                    }
                }
                // lueur interne en bas (lumiere qui traverse le verre)
                var bas = new Rectangle(0, h - Math.Max(4, h / 3), w, Math.Max(4, h / 3));
                using (var b = new LinearGradientBrush(new Rectangle(bas.X, bas.Y - 1, bas.Width, bas.Height + 2), Color.FromArgb(0, 255, 255, 255), Color.FromArgb(22, 200, 225, 255), 90f)) g.FillRectangle(b, bas);
                g.ResetClip();
            }
            // lisere speculaire : trait fin tres clair en haut, qui s'efface vers le bas
            var ri = new RectangleF(1.5f, 1.5f, w - 3.5f, h - 3.5f);
            using (var p = Arrondi(ri, Math.Max(1, rayon - 1)))
            using (var b = new LinearGradientBrush(new Rectangle(0, 0, w, h), Color.Black, Color.Black, 90f))
            {
                b.InterpolationColors = new ColorBlend
                {
                    Colors = new[] { Color.FromArgb(150, 255, 255, 255), Color.FromArgb(25, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), Color.FromArgb(45, 210, 230, 255) },
                    Positions = new[] { 0f, 0.22f, 0.6f, 1f }
                };
                using (var pen = new Pen(b, 1.3f)) g.DrawPath(pen, p);
            }
            using (var p = Arrondi(r, rayon)) BordChrome(g, p, new Rectangle(0, 0, w, h), 90);
        }

        // Bord "chrome" : clair en haut a gauche, presque invisible au milieu, un peu clair en bas a droite
        public static void BordChrome(Graphics g, GraphicsPath p, Rectangle r, int force)
        {
            if (r.Width < 2 || r.Height < 2) return;
            using (var b = new LinearGradientBrush(r, Color.Black, Color.Black, 60f))
            {
                b.InterpolationColors = new ColorBlend
                {
                    Colors = new[] { Color.FromArgb(force, 255, 255, 255), Color.FromArgb(force / 5, 200, 220, 255), Color.FromArgb(force / 6, 200, 220, 255), Color.FromArgb(force * 2 / 3, 210, 230, 255) },
                    Positions = new[] { 0f, 0.35f, 0.7f, 1f }
                };
                using (var pen = new Pen(b, 1.2f)) g.DrawPath(pen, p);
            }
        }
    }

    // ------------------------------------------------------------------ Carte (panneau arrondi)
    class Carte : Panel
    {
        public Color Teinte = Color.Empty;   // couleur de la carte (sinon verre neutre)
        public Carte()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            if (ClientSize.Width <= 1 || ClientSize.Height <= 1) return;   // fenetre reduite : rien a dessiner
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            var c1 = Teinte.IsEmpty ? Color.FromArgb(26, 200, 220, 255) : Color.FromArgb(120, Teinte);
            var c2 = Teinte.IsEmpty ? Color.FromArgb(8, 160, 190, 255) : Color.FromArgb(40, Teinte);
            Dessin.Verre(g, Width, Height, 20, c1, c2);
            base.OnPaint(e);
        }
    }

    // ------------------------------------------------------------------ Carte d'etat (GitHub, cle USB)
    class CarteEtat : Carte
    {
        public readonly Label Titre = new Label(), Valeur = new Label(), Detail = new Label();
        public readonly Pilule Action;
        public CarteEtat(string titre, Font petit, Font grand, Pilule action)
        {
            foreach (var l in new[] { Titre, Valeur, Detail }) { l.BackColor = Color.Transparent; l.AutoSize = false; Controls.Add(l); }
            Titre.Text = titre; Titre.Font = petit; Titre.ForeColor = Couleurs.Gris;
            Valeur.Font = grand; Valeur.ForeColor = Couleurs.Texte; Valeur.Text = "...";
            Detail.Font = petit; Detail.ForeColor = Couleurs.Gris;
            Action = action;
            if (action != null) { action.Visible = false; Controls.Add(action); }
        }
        public void Placer(Func<int, int> s)
        {
            Titre.SetBounds(s(18), s(14), Width - s(36), s(20));
            Valeur.SetBounds(s(18), s(36), Width - s(36), s(34));
            Detail.SetBounds(s(18), s(72), Width - s(36), Height - s(80));
            if (Action != null)
            {
                Valeur.Width = Width - s(36) - s(128);
                Action.SetBounds(Width - s(18) - s(120), s(38), s(120), s(30));
                Action.BringToFront();
            }
        }
        public void Etat(string valeur, Color c, string detail)
        {
            Valeur.Text = valeur; Valeur.ForeColor = c; Detail.Text = detail;
        }
    }

    // ------------------------------------------------------------------ Donnees
    class VersionWindows
    {
        public string Nom;      // 26H2
        public DateTime Sortie;
        public int Build;       // 26300
    }

    static class Outils
    {
        public static string Repo;   // copie GitHub (depot) utilisee, null si introuvable
        public const string UrlDepot = "https://github.com/DATEEKK/cle-win11-mcie.git";
        const string UrlBrut = "https://raw.githubusercontent.com/DATEEKK/cle-win11-mcie/main/appli/";

        // Derniere version du logiciel publiee sur GitHub (appli/version.txt), null si injoignable
        public static Version VersionLogicielEnLigne()
        {
            try
            {
                ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
                using (var w = new WebClient())
                {
                    w.Headers[HttpRequestHeader.UserAgent] = "MCIE-CLE";
                    w.Headers[HttpRequestHeader.CacheControl] = "no-cache";
                    return new Version(w.DownloadString(UrlBrut + "version.txt").Trim());
                }
            }
            catch { return null; }
        }

        // ---- Token GitHub de l'utilisateur : lit le depot prive de l'entreprise (mot de passe MCIE07, Bitdefender, AnyDesk).
        // Meme fichier et meme format que CREER-CLE (ConvertFrom-SecureString) : chiffre pour la session Windows de l'utilisateur.
        const string UrlPrive = "https://api.github.com/repos/DATEEKK/cle-win11-mcie-prive/contents/config-prive.ini";
        static string FichierToken { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MCIE", "token-github.txt"); } }

        public static string LireToken()
        {
            try
            {
                var hexa = File.ReadAllText(FichierToken).Trim();
                var octets = Enumerable.Range(0, hexa.Length / 2).Select(i => Convert.ToByte(hexa.Substring(2 * i, 2), 16)).ToArray();
                return Encoding.Unicode.GetString(ProtectedData.Unprotect(octets, null, DataProtectionScope.CurrentUser));
            }
            catch { return ""; }
        }

        public static void EnregistrerToken(string token)
        {
            var octets = ProtectedData.Protect(Encoding.Unicode.GetBytes(token), null, DataProtectionScope.CurrentUser);
            Directory.CreateDirectory(Path.GetDirectoryName(FichierToken));
            File.WriteAllText(FichierToken, string.Concat(octets.Select(o => o.ToString("x2"))), Encoding.ASCII);
        }

        // 200 : bon ; 401 : refuse ; 403 / 404 : pas d'acces au depot prive ; 0 : GitHub ne repond pas
        public static int TesterToken(string token)
        {
            try
            {
                ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
                var test = Environment.GetEnvironmentVariable("MCIE_TOKEN_TEST");
                var q = (HttpWebRequest)WebRequest.Create(string.IsNullOrEmpty(test) ? UrlPrive : test);
                q.UserAgent = "MCIE-CLE"; q.Accept = "application/vnd.github+json"; q.Timeout = 20000;
                q.Headers[HttpRequestHeader.Authorization] = "Bearer " + token;
                using (var rep = (HttpWebResponse)q.GetResponse()) return (int)rep.StatusCode;
            }
            catch (WebException e) { var rep = e.Response as HttpWebResponse; return rep == null ? 0 : (int)rep.StatusCode; }
            catch { return 0; }
        }

        public static string TelechargerInstallateur()
        {
            var f = Path.Combine(Path.GetTempPath(), "MCIE-CLE-Setup.exe");
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            using (var w = new WebClient()) { w.Headers[HttpRequestHeader.UserAgent] = "MCIE-CLE"; w.DownloadFile(UrlBrut + "MCIE-CLE-Setup.exe", f); }
            return f;
        }
        static string Reglages { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"MCIE\MCIE-CLE.ini"); } }
        public static string DossierParDefaut { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "MCIE-CLE"); } }

        public static bool EstDepot(string d)
        {
            return !string.IsNullOrEmpty(d) && File.Exists(Path.Combine(d, "CREER-CLE.bat")) && Directory.Exists(Path.Combine(d, ".git"));
        }

        // Ordre : dossier de l'exe (copie portable), reglage enregistre, emplacements connus
        public static string TrouverDepot()
        {
            var exe = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            var candidats = new List<string> { exe, Path.GetDirectoryName(exe) };
            try { foreach (var l in File.ReadAllLines(Reglages)) if (l.StartsWith("depot=")) candidats.Add(l.Substring(6).Trim()); } catch { }
            var docs = new[] { Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Documents") };
            candidats.Add(DossierParDefaut);
            foreach (var d in docs)
            {
                if (string.IsNullOrEmpty(d)) continue;
                candidats.Add(Path.Combine(d, "cle-win11-mcie-git"));
                candidats.Add(Path.Combine(d, @"WIN11\cle-win11-mcie"));
                candidats.Add(Path.Combine(d, "cle-win11-mcie"));
            }
            foreach (var c in candidats) if (EstDepot(c)) return c;
            return null;
        }

        public static void Enregistrer(string depot)
        {
            try { Directory.CreateDirectory(Path.GetDirectoryName(Reglages)); File.WriteAllText(Reglages, "depot=" + depot + "\r\n"); } catch { }
            Repo = depot;
        }
        public const string PageVersions = "https://learn.microsoft.com/fr-fr/windows/release-health/windows11-release-information";
        const string PageVersionsEn = "https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information";

        // git sans aucune fenetre ni demande de connexion
        public static string Git(string args, int delaiMs, out int code)
        {
            return Git(args, delaiMs, out code, Repo, false);
        }

        // interactif : autorise la fenetre de connexion GitHub (premier telechargement)
        public static string Git(string args, int delaiMs, out int code, string dossier, bool interactif)
        {
            code = -1;
            try
            {
                var psi = new ProcessStartInfo("git", (interactif ? "" : "-c credential.interactive=never ") + args)
                {
                    WorkingDirectory = dossier, UseShellExecute = false, CreateNoWindow = true,
                    RedirectStandardOutput = true, RedirectStandardError = true,
                    StandardOutputEncoding = Encoding.UTF8
                };
                psi.EnvironmentVariables["GIT_TERMINAL_PROMPT"] = "0";
                if (!interactif) psi.EnvironmentVariables["GCM_INTERACTIVE"] = "never";
                using (var p = Process.Start(psi))
                {
                    var sortie = p.StandardOutput.ReadToEndAsync();
                    var erreur = p.StandardError.ReadToEndAsync();
                    if (!p.WaitForExit(delaiMs)) { try { p.Kill(); } catch { } return "delai depasse"; }
                    code = p.ExitCode;
                    return (sortie.Result + erreur.Result).Trim();
                }
            }
            catch (System.ComponentModel.Win32Exception) { code = -2; return "Git n'est pas installé sur ce PC."; }
            catch (Exception e) { return e.Message; }
        }

        // Version de l'outil presente dans le depot (appli\MCIE-CLE.exe), null si absente
        public static Version VersionOutilDepot(out string chemin)
        {
            chemin = Repo == null ? null : Path.Combine(Repo, @"appli\MCIE-CLE.exe");
            try { return chemin != null && File.Exists(chemin) ? AssemblyName.GetAssemblyName(chemin).Version : null; } catch { return null; }
        }

        public static string Git(string args)
        {
            int code; var r = Git(args, 30000, out code);
            return code == 0 ? r : null;
        }

        public static List<VersionWindows> VersionsMicrosoft()
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            string html;
            using (var w = new WebClient())
            {
                w.Headers[HttpRequestHeader.UserAgent] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) MCIE-CLE/1.0";
                w.Encoding = Encoding.UTF8;
                var test = Environment.GetEnvironmentVariable("MCIE_PAGE_TEST");
                html = string.IsNullOrEmpty(test) ? w.DownloadString(PageVersionsEn) : File.ReadAllText(test);
            }
            var texte = WebUtility.HtmlDecode(Regex.Replace(html, "<[^>]+>", " "));
            var builds = new Dictionary<string, int>();
            foreach (Match m in Regex.Matches(texte, @"Version\s+(\d{2}H\d)\s*\(OS build (\d{5})\)"))
                if (!builds.ContainsKey(m.Groups[1].Value)) builds[m.Groups[1].Value] = int.Parse(m.Groups[2].Value);

            var liste = new List<VersionWindows>();
            foreach (Match tr in Regex.Matches(html, "<tr[^>]*>(.*?)</tr>", RegexOptions.Singleline | RegexOptions.IgnoreCase))
            {
                var cellules = Regex.Matches(tr.Groups[1].Value, "<t[dh][^>]*>(.*?)</t[dh]>", RegexOptions.Singleline | RegexOptions.IgnoreCase)
                    .Cast<Match>().Select(c => WebUtility.HtmlDecode(Regex.Replace(c.Groups[1].Value, "<[^>]+>", "")).Trim()).ToList();
                if (cellules.Count < 3 || !Regex.IsMatch(cellules[0], @"^\d{2}H\d$")) continue;
                DateTime d;
                var date = cellules.FirstOrDefault(c => DateTime.TryParseExact(c, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d));
                if (date == null || liste.Any(v => v.Nom == cellules[0])) continue;
                int b; builds.TryGetValue(cellules[0], out b);
                liste.Add(new VersionWindows { Nom = cellules[0], Sortie = DateTime.ParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture), Build = b });
            }
            return liste.OrderByDescending(v => v.Sortie).ToList();
        }

        // Cle MCIE branchee : lecteur qui contient MCIE\version.txt
        public static string TrouverCle(out string version)
        {
            version = null;
            foreach (var d in DriveInfo.GetDrives())
            {
                try
                {
                    if (!d.IsReady || d.DriveType == DriveType.CDRom) continue;
                    var f = Path.Combine(d.RootDirectory.FullName, @"MCIE\version.txt");
                    if (File.Exists(f)) { version = File.ReadAllText(f).Trim(); return d.Name.TrimEnd('\\'); }
                }
                catch { }
            }
            return null;
        }

        public static int BuildDe(string texte)
        {
            if (texte == null) return 0;
            var m = Regex.Match(texte, @"\b(2\d{4})\.\d+");
            return m.Success ? int.Parse(m.Groups[1].Value) : 0;
        }

        public static void Ouvrir(string url)
        {
            try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
        }
    }

    // ------------------------------------------------------------------ Fenetre principale
    class Principale : Form
    {
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);

        float echelle = 1f;
        int S(int v) { return (int)Math.Round(v * echelle); }

        Font fPetit, fNormal, fGras, fGrand, fTitre, fSection;
        Image logo;
        Carte cartePro, carteFamille, carteMaj;
        CarteEtat carteGit, carteCle;
        Pilule btnCreerPro, btnCreerFamille, btnVerifier, btnMajGit, btnMajLogiciel, btnToken;
        Label lblMajTitre, lblMajLien, lblMajEtat, lblPied;
        Panel lignesMaj;
        List<VersionWindows> versions;
        int buildCle;

        public Principale()
        {
            Text = "MCIE - Clé Windows 11 Pro";
            using (var g = CreateGraphics()) echelle = g.DpiX / 96f;
            ClientSize = new Size(S(940), S(660));
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Couleurs.FondBas;
            DoubleBuffered = true;
            try { Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }

            var famille = "Segoe UI";
            fPetit = new Font(famille, 9f);
            fNormal = new Font(famille, 10f);
            fGras = new Font("Segoe UI Semibold", 10f);
            fGrand = new Font("Segoe UI Semibold", 17f);
            fSection = new Font("Segoe UI Semibold", 12f);
            fTitre = new Font("Segoe UI Light", 26f);

            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("logo.png"))
                if (s != null) logo = Image.FromStream(s);

            // ---- Deux cartes cote a cote : Pro (rouge, avec compte de secours) et Famille (bleu, sans)
            cartePro = CarteEdition("Pro", "Avec le compte de secours MCIE07", Color.FromArgb(235, 40, 55), out btnCreerPro);
            carteFamille = CarteEdition("Famille", "Sans compte de secours", Color.FromArgb(40, 120, 255), out btnCreerFamille);
            cartePro.SetBounds(S(24), S(112), S(272), S(236));
            carteFamille.SetBounds(S(312), S(112), S(272), S(236));
            btnVerifier = new Pilule("Vérifier", false) { Font = fPetit };
            btnVerifier.Click += delegate { Actualiser(); };

            // ---- Cartes d'etat
            btnMajGit = new Pilule("Mettre à jour", true) { Font = fPetit };
            btnMajGit.Click += delegate { MettreAJourGit(); };
            carteGit = new CarteEtat("CONFIGURATION (GITHUB)", fPetit, fGrand, btnMajGit);
            carteGit.SetBounds(S(600), S(112), S(316), S(112));
            carteCle = new CarteEtat("CLÉ USB", fPetit, fGrand, btnVerifier);
            carteCle.SetBounds(S(600), S(236), S(316), S(112));
            carteGit.Placer(S); carteCle.Placer(S);
            // bouton "Verifier" toujours visible, en haut a droite de la carte de la cle
            btnVerifier.SetBounds(carteCle.Width - S(18) - S(96), S(10), S(96), S(26));
            carteCle.Valeur.Width = carteCle.Width - S(36);
            btnVerifier.Visible = true;

            // ---- Mises a jour majeures de Windows
            carteMaj = new Carte();
            carteMaj.SetBounds(S(24), S(364), S(892), S(252));
            lblMajTitre = Etiquette("Mises à jour majeures de Windows 11", fSection, Couleurs.Texte);
            lblMajLien = Etiquette("Toutes les versions  ›", fGras, Couleurs.Accent);
            lblMajLien.Cursor = Cursors.Hand; lblMajLien.TextAlign = ContentAlignment.MiddleRight;
            lblMajLien.Click += delegate { Outils.Ouvrir(Outils.PageVersions); };
            lblMajEtat = Etiquette("Recherche chez Microsoft…", fNormal, Couleurs.Gris);
            lignesMaj = new Panel { BackColor = Color.Transparent };
            carteMaj.Controls.AddRange(new Control[] { lblMajTitre, lblMajLien, lblMajEtat, lignesMaj });
            lblMajTitre.SetBounds(S(24), S(18), S(500), S(26));
            lblMajLien.SetBounds(S(620), S(18), S(248), S(26));
            lblMajEtat.SetBounds(S(24), S(50), S(840), S(22));
            lignesMaj.SetBounds(S(16), S(78), S(860), S(164));

            lblPied = Etiquette("", fPetit, Couleurs.Gris);
            lblPied.SetBounds(S(24), S(626), S(892), S(22));
            lblPied.Cursor = Cursors.Hand;
            lblPied.Click += delegate { ChoisirDepot(); };

            // ---- Mise a jour du logiciel (visible seulement si une version plus recente est sur GitHub)
            btnMajLogiciel = new Pilule("Mettre à jour le logiciel", true) { Font = fPetit, Visible = false };
            btnMajLogiciel.SetBounds(S(916) - S(390), S(72), S(200), S(28));
            btnMajLogiciel.Click += delegate { MettreAJourLogiciel(); };

            // ---- Token GitHub de l'utilisateur
            btnToken = new Pilule("Token GitHub", false) { Font = fPetit };
            btnToken.SetBounds(S(916) - S(180), S(72), S(180), S(28));
            btnToken.Click += delegate { DemanderToken(false); };

            Controls.AddRange(new Control[] { cartePro, carteFamille, carteGit, carteCle, carteMaj, lblPied, btnMajLogiciel, btnToken });
            Outils.Repo = Outils.TrouverDepot();
            Load += delegate { Actualiser(); ChargerVersions(); VerifierLogiciel(); VerifierToken(); };
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            int oui = 1;   // barre de titre sombre (Windows 11)
            try { DwmSetWindowAttribute(Handle, 20, ref oui, 4); } catch { }
        }

        Label Etiquette(string t, Font f, Color c)
        {
            return new Label { Text = t, Font = f, ForeColor = c, BackColor = Color.Transparent, AutoSize = false };
        }

        Bitmap fondCache;

        // Fond calcule une seule fois : degrade bleu nuit et halos colores flous, vus a travers les cartes en verre
        Bitmap DessinerFond(Size taille)
        {
            var bmp = new Bitmap(taille.Width, taille.Height);
            using (var g = Graphics.FromImage(bmp))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                var r = new Rectangle(Point.Empty, taille);
                using (var b = new LinearGradientBrush(r, Couleurs.FondHaut, Couleurs.FondBas, 70f)) g.FillRectangle(b, r);
                Halo(g, new Rectangle(S(260), S(-140), S(560), S(400)), Color.FromArgb(95, 60, 130, 255));
                Halo(g, new Rectangle(S(-160), S(300), S(520), S(420)), Color.FromArgb(70, 40, 190, 230));
                Halo(g, new Rectangle(S(620), S(260), S(480), S(420)), Color.FromArgb(60, 120, 90, 255));
                // ombres douces sous les cartes en verre
                foreach (Control c in Controls)
                {
                    if (!(c is Carte)) continue;
                    for (int i = 10; i >= 1; i--)
                    {
                        var rr = new RectangleF(c.Left - i + S(2), c.Top - i + S(8), c.Width + 2 * i - S(4), c.Height + 2 * i - S(4));
                        using (var p = Dessin.Arrondi(rr, S(20) + i))
                        using (var b = new SolidBrush(Color.FromArgb(7, 0, 0, 10))) g.FillPath(b, p);
                    }
                }
            }
            return bmp;
        }

        static void Halo(Graphics g, Rectangle r, Color c)
        {
            using (var p = new GraphicsPath())
            {
                p.AddEllipse(r);
                using (var b = new PathGradientBrush(p) { CenterColor = c, SurroundColors = new[] { Color.FromArgb(0, c) } }) g.FillPath(b, p);
            }
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            if (ClientSize.Width <= 1 || ClientSize.Height <= 1) return;   // fenetre reduite : rien a dessiner
            var g = e.Graphics;
            if (fondCache == null || fondCache.Size != ClientSize) { if (fondCache != null) fondCache.Dispose(); fondCache = DessinerFond(ClientSize); }
            g.DrawImageUnscaled(fondCache, 0, 0);
            if (logo != null)
            {
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                int h = S(78), w = logo.Width * h / logo.Height;
                g.DrawImage(logo, S(24), S(18), w, h);
            }
        }

        // ------------------------------------------------------------------ Etat GitHub + cle USB
        void Actualiser()
        {
            btnVerifier.Enabled = false;
            carteGit.Etat("...", Couleurs.Texte, "Vérification sur GitHub…");
            carteCle.Etat("...", Couleurs.Texte, "Recherche de la clé…");
            btnMajGit.Visible = false;
            new Thread(() =>
            {
                string gitValeur, gitDetail; Color gitCouleur; bool retard = false;
                string head = null;
                if (!Outils.EstDepot(Outils.Repo)) Outils.Repo = Outils.TrouverDepot();
                if (Outils.Repo == null)
                {
                    retard = true; gitValeur = "À télécharger"; gitCouleur = Couleurs.Orange;
                    gitDetail = "Première utilisation : cliquez sur « Télécharger » pour récupérer la configuration.";
                }
                else
                {
                    head = Outils.Git("rev-parse --short HEAD");
                    int code;
                    Outils.Git("fetch --quiet origin main", 30000, out code);
                    var derriere = code == 0 ? Outils.Git("rev-list --count HEAD..origin/main") : null;
                    var date = Outils.Git("log -1 --format=%cd --date=format:%d/%m/%Y HEAD");
                    if (code != 0) { gitValeur = "Hors ligne"; gitCouleur = Couleurs.Orange; gitDetail = "GitHub ne répond pas. Configuration locale du " + date + "."; }
                    else if (derriere == "0") { gitValeur = "À jour"; gitCouleur = Couleurs.Vert; gitDetail = "Dernière modification le " + date + " (" + head + ")."; }
                    else { retard = true; gitValeur = derriere + " nouveauté(s)"; gitCouleur = Couleurs.Orange; gitDetail = "Cliquez sur « Mettre à jour » avant de créer la clé."; }
                    string cheminOutil;
                    var vDepot = Outils.VersionOutilDepot(out cheminOutil);
                    if (!retard && vDepot != null && vDepot > Assembly.GetExecutingAssembly().GetName().Version && !MemeFichier(cheminOutil))
                    { retard = true; gitDetail = "Nouvelle version de cet outil disponible (" + vDepot.ToString(2) + ")."; }
                }

                string cleValeur, cleDetail; Color cleCouleur; string version;
                var lecteur = Outils.TrouverCle(out version);
                buildCle = Outils.BuildDe(version);
                if (lecteur == null) { cleValeur = "Aucune clé"; cleCouleur = Couleurs.Gris; cleDetail = "Branchez une clé MCIE pour la vérifier."; }
                else
                {
                    var mDate = Regex.Match(version, @"le (\d{2}/\d{2}/\d{4})");
                    var mCommit = Regex.Match(version, @"commit ([0-9a-f]{7,})");
                    var creee = mDate.Success ? mDate.Groups[1].Value : "?";
                    string nb = null;
                    if (mCommit.Success && head != null) nb = mCommit.Groups[1].Value.StartsWith(head) || head.StartsWith(mCommit.Groups[1].Value) ? "0" : Outils.Git("rev-list --count " + mCommit.Groups[1].Value + "..HEAD");
                    if (nb == "0") { cleValeur = "À jour (" + lecteur + ")"; cleCouleur = Couleurs.Vert; cleDetail = "Créée le " + creee + " avec la dernière configuration."; }
                    else if (nb != null) { cleValeur = "À refaire (" + lecteur + ")"; cleCouleur = Couleurs.Orange; cleDetail = "Créée le " + creee + ", " + nb + " modification(s) de configuration depuis."; }
                    else { cleValeur = "Ancienne (" + lecteur + ")"; cleCouleur = Couleurs.Orange; cleDetail = "Créée le " + creee + ". À refaire avec la dernière configuration."; }
                }
                var mEdition = version == null ? Match.Empty : Regex.Match(version, @"Edition : (\w+)");
                if (lecteur != null) cleDetail = "Windows 11 " + (mEdition.Success ? mEdition.Groups[1].Value : "Pro") + ". " + cleDetail;
                BeginInvoke((Action)(() =>
                {
                    carteGit.Etat(gitValeur, gitCouleur, gitDetail);
                    btnMajGit.Text = Outils.Repo == null ? "Télécharger" : "Mettre à jour";
                    btnMajGit.Visible = retard;
                    carteCle.Etat(cleValeur, cleCouleur, cleDetail);
                    btnVerifier.Enabled = true;
                    lblPied.Text = Outils.Repo == null ? "Configuration : pas encore téléchargée" : "Configuration : " + Outils.Repo + "   (changer)";
                    lblPied.Text += "      ·      Version " + Assembly.GetExecutingAssembly().GetName().Version.ToString(3);
                    AfficherVersions();
                }));
            }) { IsBackground = true }.Start();
        }

        static bool MemeFichier(string chemin)
        {
            try { return string.Equals(Path.GetFullPath(chemin), Path.GetFullPath(Assembly.GetExecutingAssembly().Location), StringComparison.OrdinalIgnoreCase); } catch { return false; }
        }

        // Premier lancement : telecharge la configuration (git clone), la fenetre de connexion GitHub peut s'ouvrir
        void TelechargerDepot()
        {
            var cible = Outils.DossierParDefaut;
            if (MessageBox.Show(this, "La configuration va être téléchargée depuis GitHub dans :\n" + cible + "\n\nSi une fenêtre de connexion GitHub s'ouvre, connectez-vous avec le compte qui a accès au dépôt.", Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Information) != DialogResult.OK) return;
            btnMajGit.Enabled = false;
            carteGit.Etat("Téléchargement…", Couleurs.Texte, "Récupération de la configuration sur GitHub.");
            new Thread(() =>
            {
                int code; string sortie;
                if (Directory.Exists(cible) && Directory.EnumerateFileSystemEntries(cible).Any()) { code = -1; sortie = "Le dossier " + cible + " existe déjà et n'est pas vide."; }
                else sortie = Outils.Git("clone " + Outils.UrlDepot + " \"" + cible + "\"", 900000, out code, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), true);
                BeginInvoke((Action)(() =>
                {
                    btnMajGit.Enabled = true;
                    if (code == 0 && Outils.EstDepot(cible)) { Outils.Enregistrer(cible); Actualiser(); return; }
                    if (code == -2 && MessageBox.Show(this, "Git n'est pas installé sur ce PC. Il est nécessaire pour récupérer la configuration.\n\nOuvrir la page de téléchargement de Git ?", Text, MessageBoxButtons.YesNo, MessageBoxIcon.Warning) == DialogResult.Yes)
                        Outils.Ouvrir("https://git-scm.com/download/win");
                    carteGit.Etat("Échec", Couleurs.Rouge, sortie.Length > 140 ? sortie.Substring(0, 140) : sortie);
                }));
            }) { IsBackground = true }.Start();
        }

        void ChoisirDepot()
        {
            using (var dlg = new FolderBrowserDialog { Description = "Choisissez le dossier de la configuration (celui qui contient CREER-CLE.bat)." })
            {
                if (Outils.Repo != null) dlg.SelectedPath = Outils.Repo;
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                if (!Outils.EstDepot(dlg.SelectedPath)) { MessageBox.Show(this, "Ce dossier ne contient pas la configuration MCIE (CREER-CLE.bat et la copie GitHub).", Text, MessageBoxButtons.OK, MessageBoxIcon.Warning); return; }
                Outils.Enregistrer(dlg.SelectedPath);
                Actualiser();
            }
        }

        // git pull, puis remplacement de cet outil si le depot en contient une version plus recente.
        // Un exe en cours ne peut pas etre ecrase mais peut etre renomme : l'ancien devient .old.exe et sera supprime au prochain lancement.
        void MettreAJourGit()
        {
            if (Outils.Repo == null) { TelechargerDepot(); return; }
            btnMajGit.Enabled = false;
            carteGit.Etat("Mise à jour…", Couleurs.Texte, "Récupération de la configuration sur GitHub.");
            new Thread(() =>
            {
                var exe = Assembly.GetExecutingAssembly().Location;
                var ancien = Path.ChangeExtension(exe, ".old.exe");
                string cheminOutil; Outils.VersionOutilDepot(out cheminOutil);
                bool dansDepot = MemeFichier(cheminOutil);
                bool renomme = false;
                if (dansDepot) try { if (File.Exists(ancien)) File.Delete(ancien); File.Move(exe, ancien); renomme = true; } catch { }
                int code;
                var sortie = Outils.Git("pull --ff-only origin main", 120000, out code);
                // Historique GitHub reecrit (copie locale divergente) : proposer de repartir de GitHub
                bool diverge = false;
                if (code != 0) { int cf; Outils.Git("fetch --quiet origin main", 60000, out cf); var avance = cf == 0 ? Outils.Git("rev-list --count origin/main..HEAD") : null; diverge = avance != null && avance != "0"; }
                if (diverge)
                {
                    bool ok = (bool)Invoke((Func<bool>)(() => MessageBox.Show(this, "La configuration sur GitHub a été réorganisée et ne correspond plus à la copie de ce PC.\n\nRemplacer la copie de ce PC par celle de GitHub ?\n(Les téléchargements en cache et le fichier config-prive.ini sont gardés.)", Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes));
                    if (ok) sortie = Outils.Git("reset --hard origin/main", 120000, out code);
                }
                bool nouvelExe = false;
                if (renomme)
                {
                    if (File.Exists(exe)) nouvelExe = true;
                    else { int c2; Outils.Git("checkout -- appli/MCIE-CLE.exe", 30000, out c2); if (!File.Exists(exe)) try { File.Move(ancien, exe); } catch { } }
                }
                else if (code == 0)
                {
                    var vDepot = Outils.VersionOutilDepot(out cheminOutil);
                    if (vDepot != null && vDepot > Assembly.GetExecutingAssembly().GetName().Version)
                        try { if (File.Exists(ancien)) File.Delete(ancien); File.Move(exe, ancien); File.Copy(cheminOutil, exe); nouvelExe = true; }
                        catch { if (!File.Exists(exe) && File.Exists(ancien)) try { File.Move(ancien, exe); } catch { } }
                }
                BeginInvoke((Action)(() =>
                {
                    btnMajGit.Enabled = true;
                    if (code != 0) { carteGit.Etat("Échec", Couleurs.Rouge, sortie.Length > 140 ? sortie.Substring(0, 140) : sortie); return; }
                    if (nouvelExe && MessageBox.Show(this, "Une nouvelle version de cet outil a été installée. La lancer maintenant ?", Text, MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
                    {
                        Process.Start(exe); Close(); return;
                    }
                    Actualiser();
                }));
            }) { IsBackground = true }.Start();
        }

        Carte CarteEdition(string edition, string detail, Color teinte, out Pilule bouton)
        {
            var c = new Carte { Teinte = teinte };
            var haut = Etiquette("WINDOWS 11", fPetit, Color.FromArgb(220, 230, 245));
            var titre = Etiquette(edition, fTitre, Couleurs.Texte);
            var sous = Etiquette(detail, fPetit, Color.FromArgb(200, 212, 230));
            bouton = new Pilule("Créer la clé", true) { Font = fGras };
            haut.SetBounds(S(24), S(24), S(230), S(20));
            titre.SetBounds(S(20), S(44), S(240), S(56));
            sous.SetBounds(S(24), S(104), S(230), S(40));
            bouton.SetBounds(S(24), S(176), S(224), S(38));
            bouton.Click += delegate { CreerCle(edition); };
            c.Controls.AddRange(new Control[] { haut, titre, sous, bouton });
            return c;
        }

        void CreerCle(string edition)
        {
            string bat;
            if (Outils.Repo == null) { MessageBox.Show(this, "Téléchargez d'abord la configuration (bouton « Télécharger »).", Text, MessageBoxButtons.OK, MessageBoxIcon.Information); return; }
            bat = Path.Combine(Outils.Repo, "CREER-CLE.bat");
            if (!File.Exists(bat)) { MessageBox.Show(this, "CREER-CLE.bat introuvable dans " + Outils.Repo, Text, MessageBoxButtons.OK, MessageBoxIcon.Error); return; }
            if ((Outils.LireToken() == "" || tokenRefuse) && !DemanderToken(true)) return;
            bool complete;
            if (!DemanderCreation(edition, out complete)) return;
            string args = "-Edition " + edition + (complete ? " -Reconstruire -OfficeNeuf" : "");
            try { Process.Start(new ProcessStartInfo(bat, args) { UseShellExecute = true, WorkingDirectory = Outils.Repo }); }
            catch (Exception e) { MessageBox.Show(this, e.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error); }
        }

        bool tokenRefuse;

        void EtatToken(string token, int code)
        {
            tokenRefuse = token != "" && (code == 401 || code == 403 || code == 404);
            btnToken.Text = token == "" ? "Ajouter le token GitHub" : tokenRefuse ? "Token refusé : changer" : code == 200 ? "Token GitHub : OK" : "Token GitHub enregistré";
        }

        void VerifierToken()
        {
            new Thread(() =>
            {
                var token = Outils.LireToken();
                int code = token == "" ? 0 : Outils.TesterToken(token);
                BeginInvoke((Action)(() => EtatToken(token, code)));
            }) { IsBackground = true }.Start();
        }

        // Fenetre pour coller le token, verifie sur GitHub avant d'etre enregistre.
        // creation : ouverte par « Créer la clé », avec le bouton « Continuer sans ». Rend false si annule.
        bool DemanderToken(bool creation)
        {
            using (var f = new Form())
            {
                f.Text = "Token GitHub MCIE";
                f.FormBorderStyle = FormBorderStyle.FixedDialog; f.MaximizeBox = false; f.MinimizeBox = false;
                f.StartPosition = FormStartPosition.CenterParent; f.ShowInTaskbar = false;
                f.BackColor = Color.FromArgb(14, 24, 44); f.ForeColor = Color.White; f.Font = new Font("Segoe UI", 10f);
                f.AutoScaleMode = AutoScaleMode.Dpi; f.ClientSize = new Size(520, 236);
                var texte = new Label { AutoSize = false, Location = new Point(20, 16), Size = new Size(480, 64),
                    Text = "Collez le token donné par MCIE (il commence par github_pat_).\nIl sert à récupérer le mot de passe MCIE07, Bitdefender et AnyDesk. À faire une seule fois sur ce PC." };
                var saisie = new TextBox { Location = new Point(20, 90), Size = new Size(480, 28), UseSystemPasswordChar = true };
                var etat = new Label { AutoSize = false, Location = new Point(20, 126), Size = new Size(480, 44), ForeColor = Color.FromArgb(255, 205, 120) };
                var ok = new Button { Text = "Enregistrer", Location = new Point(270, 186), Size = new Size(130, 34), FlatStyle = FlatStyle.Flat, BackColor = Color.FromArgb(40, 110, 220) };
                var annuler = new Button { Text = "Annuler", DialogResult = DialogResult.Cancel, Location = new Point(410, 186), Size = new Size(90, 34), FlatStyle = FlatStyle.Flat };
                var sans = new Button { Text = "Continuer sans", DialogResult = DialogResult.Ignore, Location = new Point(20, 186), Size = new Size(140, 34), FlatStyle = FlatStyle.Flat, Visible = creation };
                try { var copie = Clipboard.GetText().Trim(); if (Regex.IsMatch(copie, @"^(github_pat_|ghp_)\w+$")) { saisie.Text = copie; etat.Text = "Token repris de ce que vous avez copié : cliquez sur « Enregistrer »."; } } catch { }
                if (etat.Text == "" && tokenRefuse) etat.Text = "Le token enregistré n'est plus accepté par GitHub (expiré ou supprimé).";
                ok.Click += delegate
                {
                    var token = saisie.Text.Trim();
                    if (token == "") { etat.Text = "Collez d'abord le token."; return; }
                    ok.Enabled = saisie.Enabled = false; etat.Text = "Vérification sur GitHub…";
                    new Thread(() =>
                    {
                        int code = Outils.TesterToken(token);
                        try
                        {
                            f.BeginInvoke((Action)(() =>
                            {
                                ok.Enabled = saisie.Enabled = true;
                                if (code == 200)
                                {
                                    try { Outils.EnregistrerToken(token); } catch (Exception e) { etat.Text = "Enregistrement impossible : " + e.Message; return; }
                                    EtatToken(token, code); f.DialogResult = DialogResult.OK; return;
                                }
                                etat.Text = code == 401 ? "Token refusé par GitHub : mal copié, expiré ou supprimé."
                                    : code == 403 || code == 404 ? "Ce token n'a pas accès au dépôt privé cle-win11-mcie-prive, ou config-prive.ini n'y est pas."
                                    : "GitHub ne répond pas. Vérifiez la connexion Internet et réessayez.";
                            }));
                        }
                        catch (InvalidOperationException) { }   // fenetre fermee pendant la verification
                    }) { IsBackground = true }.Start();
                };
                f.Controls.AddRange(new Control[] { texte, saisie, etat, ok, annuler, sans });
                f.AcceptButton = ok; f.CancelButton = annuler;
                var rep = f.ShowDialog(this);
                return rep == DialogResult.OK || rep == DialogResult.Ignore;
            }
        }

        // Fenetre de confirmation avec le choix « Reconstruction complète » (vide le cache Windows et Office)
        bool DemanderCreation(string edition, out bool complete)
        {
            complete = false;
            using (var f = new Form())
            {
                f.Text = "Créer la clé Windows 11 " + edition;
                f.FormBorderStyle = FormBorderStyle.FixedDialog; f.MaximizeBox = false; f.MinimizeBox = false;
                f.StartPosition = FormStartPosition.CenterParent; f.ShowInTaskbar = false;
                f.BackColor = Color.FromArgb(14, 24, 44); f.ForeColor = Color.White; f.Font = new Font("Segoe UI", 10f);
                f.AutoScaleMode = AutoScaleMode.Dpi; f.ClientSize = new Size(520, 270);
                var texte = new Label { AutoSize = false, Location = new Point(20, 18), Size = new Size(480, 120),
                    Text = "Création d'une clé Windows 11 " + edition + (edition == "Famille" ? " (sans le compte de secours MCIE07)" : "") + ". Elle va s'ouvrir dans une fenêtre noire.\n\nBranchez la clé USB (32 Go conseillés) : elle sera entièrement effacée.\nUne fois terminé, cliquez sur « Vérifier »." };
                var coche = new CheckBox { AutoSize = false, Location = new Point(20, 142), Size = new Size(480, 64), ForeColor = Color.FromArgb(255, 205, 120),
                    Text = "Reconstruction complète : refait Windows et Office depuis zéro, sans rien reprendre du cache (plus long). À cocher si une clé pose problème." };
                var ok = new Button { Text = "Créer la clé", DialogResult = DialogResult.OK, Location = new Point(270, 222), Size = new Size(130, 34), FlatStyle = FlatStyle.Flat, BackColor = Color.FromArgb(40, 110, 220) };
                var annuler = new Button { Text = "Annuler", DialogResult = DialogResult.Cancel, Location = new Point(410, 222), Size = new Size(90, 34), FlatStyle = FlatStyle.Flat };
                f.Controls.AddRange(new Control[] { texte, coche, ok, annuler });
                f.AcceptButton = ok; f.CancelButton = annuler;
                if (f.ShowDialog(this) != DialogResult.OK) return false;
                complete = coche.Checked;
                return true;
            }
        }

        // ------------------------------------------------------------------ Versions Windows
        Version versionEnLigne;

        void VerifierLogiciel()
        {
            new Thread(() =>
            {
                var v = Outils.VersionLogicielEnLigne();
                BeginInvoke((Action)(() =>
                {
                    versionEnLigne = v;
                    if (v != null && v > Assembly.GetExecutingAssembly().GetName().Version)
                    {
                        btnMajLogiciel.Text = "Mettre à jour le logiciel (" + v.ToString(3) + ")";
                        btnMajLogiciel.Visible = true;
                    }
                }));
            }) { IsBackground = true }.Start();
        }

        // Telecharge l'installateur depuis GitHub et le lance en mode silencieux : il ferme l'outil, le remplace et le relance
        void MettreAJourLogiciel()
        {
            if (MessageBox.Show(this, "La version " + versionEnLigne.ToString(3) + " du logiciel va être téléchargée et installée.\nLe logiciel va se fermer puis se rouvrir tout seul.", Text, MessageBoxButtons.OKCancel, MessageBoxIcon.Information) != DialogResult.OK) return;
            btnMajLogiciel.Enabled = false;
            btnMajLogiciel.Text = "Téléchargement…";
            new Thread(() =>
            {
                string f = null, erreur = null;
                try { f = Outils.TelechargerInstallateur(); } catch (Exception e) { erreur = e.Message; }
                BeginInvoke((Action)(() =>
                {
                    if (f == null)
                    {
                        btnMajLogiciel.Enabled = true; btnMajLogiciel.Text = "Mettre à jour le logiciel (" + versionEnLigne.ToString(3) + ")";
                        MessageBox.Show(this, "Téléchargement impossible : " + erreur, Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                        return;
                    }
                    try { Process.Start(f, "/S"); Close(); }
                    catch (Exception e) { btnMajLogiciel.Enabled = true; MessageBox.Show(this, e.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Warning); }
                }));
            }) { IsBackground = true }.Start();
        }

        void ChargerVersions()
        {
            new Thread(() =>
            {
                List<VersionWindows> v = null; string erreur = null;
                try { v = Outils.VersionsMicrosoft(); } catch (Exception e) { erreur = e.Message; }
                BeginInvoke((Action)(() =>
                {
                    versions = v;
                    if (v == null || v.Count == 0) lblMajEtat.Text = "Impossible de joindre Microsoft" + (erreur != null ? " (" + erreur + ")" : "") + ".";
                    AfficherVersions();
                }));
            }) { IsBackground = true }.Start();
        }

        void AfficherVersions()
        {
            if (versions == null || versions.Count == 0) return;
            lignesMaj.SuspendLayout();
            lignesMaj.Controls.Clear();
            var fr = new CultureInfo("fr-FR");
            // Versions "H1" recentes : reservees aux nouveaux PC, pas proposees aux PC existants
            var derniere = versions.FirstOrDefault(x => x.Nom.EndsWith("H2")) ?? versions[0];
            if (buildCle == 0) lblMajEtat.Text = "Dernière version : " + derniere.Nom + ", sortie le " + derniere.Sortie.ToString("d MMMM yyyy", fr) + ".";
            else if (derniere.Build > buildCle) { lblMajEtat.Text = "Nouvelle version majeure disponible : " + derniere.Nom + ". La clé branchée contient une version plus ancienne : refaites-la."; lblMajEtat.ForeColor = Couleurs.Orange; }
            else { lblMajEtat.Text = "La clé branchée contient la dernière version majeure (" + derniere.Nom + ")."; lblMajEtat.ForeColor = Couleurs.Vert; }

            int y = 0;
            foreach (var v in versions.Take(3))
            {
                var ligne = new Panel { BackColor = Color.Transparent };
                ligne.SetBounds(0, y, lignesMaj.Width, S(48));
                var nom = Etiquette("Windows 11 " + v.Nom, fGras, Couleurs.Texte); nom.SetBounds(S(8), S(12), S(220), S(24));
                var date = Etiquette("Sortie le " + v.Sortie.ToString("d MMMM yyyy", fr), fNormal, Couleurs.Gris); date.SetBounds(S(230), S(12), S(220), S(24));
                string badge; Color cb;
                if (buildCle != 0 && v.Build == buildCle) { badge = "Sur la clé"; cb = Couleurs.Vert; }
                else if (v.Nom.EndsWith("H1")) { badge = "Nouveaux PC seulement"; cb = Couleurs.Gris; }
                else if (v == derniere) { badge = "Dernière version"; cb = Couleurs.Accent; }
                else { badge = ""; cb = Couleurs.Gris; }
                var etat = Etiquette(badge, fGras, cb); etat.SetBounds(S(460), S(12), S(220), S(24));
                var lien = Etiquette("Infos  ›", fGras, Couleurs.Accent); lien.SetBounds(S(700), S(12), S(140), S(24));
                foreach (var l in new[] { nom, date, etat }) l.TextAlign = ContentAlignment.MiddleLeft;
                lien.TextAlign = ContentAlignment.MiddleRight; lien.Cursor = Cursors.Hand;
                lien.Click += delegate { Outils.Ouvrir(Outils.PageVersions); };
                ligne.Controls.AddRange(new Control[] { nom, date, etat, lien });
                ligne.Paint += (s, e) => { using (var pen = new Pen(Color.FromArgb(22, 255, 255, 255))) e.Graphics.DrawLine(pen, S(8), 0, ligne.Width - S(8), 0); };
                lignesMaj.Controls.Add(ligne);
                y += S(52);
            }
            lignesMaj.ResumeLayout();
        }

        [STAThread]
        static void Main()
        {
            try { SetProcessDPIAware(); } catch { }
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
            Application.Run(new Principale());
        }
        [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    }
}
