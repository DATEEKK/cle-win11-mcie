// Fenetre du logiciel : socle (dessin, souris, clavier, animations, feuilles) puis pages (Accueil, Fichiers du PC, Progression).
// Chaque dessin redeclare ses zones cliquables (Bouton, Interrupteur...) : pas de controles Windows, sauf le champ du token.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace Mcie
{
    [ComImport, Guid("EA1AFB91-9E28-4B86-90E9-9E9F8A5EEFAF"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IBarreDesTaches
    {
        void HrInit(); void AddTab(IntPtr h); void DeleteTab(IntPtr h); void ActivateTab(IntPtr h); void SetActiveAlt(IntPtr h); void MarkFullscreenWindow(IntPtr h, bool f);
        void SetProgressValue(IntPtr h, ulong fait, ulong total); void SetProgressState(IntPtr h, int etat);
    }

    class Fenetre : Form
    {
        const int L = 980, H = 680;
        static readonly CultureInfo fr = CultureInfo.GetCultureInfo("fr-FR");
        static readonly Version version = Assembly.GetExecutingAssembly().GetName().Version;

        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);
        [DllImport("user32.dll")] static extern bool ReleaseCapture();
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern bool FlashWindow(IntPtr h, bool f);
        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint etat);

        // ================================================================== Socle
        float e = 1f;
        Verre verre;
        Image logo;
        class Zone { public string Id; public RectangleF R; public Action Clic; }
        List<Zone> zones = new List<Zone>();
        readonly Dictionary<string, Ressort> ressorts = new Dictionary<string, Ressort>();
        string survol = "", appui = "", focus = "";
        RectangleF clip = new RectangleF(0, 0, L, H);
        readonly System.Windows.Forms.Timer horloge = new System.Windows.Forms.Timer();
        readonly Stopwatch chrono = Stopwatch.StartNew();
        double dernierTic;

        string page = "accueil";
        Bitmap coucheAvant, coucheApres;               // changement de page
        readonly Ressort passage = new Ressort(1, 130, 23);
        int sens = 1;

        class Feuille { public float Largeur, Hauteur; public Action<Graphics, RectangleF> Dessin; public Action Entree, Echap; }
        Feuille feuille; bool feuilleFermee;           // fenetre de dialogue en verre, au-dessus de la page floutee
        readonly Ressort ouverture = new Ressort(0, 210, 25);
        Bitmap pageNette, pageFloue;

        TextBox champToken;

        public Fenetre()
        {
            Text = "MCIE - Clé Windows 11";
            using (var g = CreateGraphics()) e = g.DpiX / 96f;
            var test = Environment.GetEnvironmentVariable("MCIE_ECHELLE_TEST"); if (!string.IsNullOrEmpty(test)) e = float.Parse(test, CultureInfo.InvariantCulture);
            // petit ecran avec une grande echelle : la fenetre est reduite pour tenir entierement
            var ecran = Screen.PrimaryScreen.WorkingArea;
            e = Math.Min(e, Math.Min(ecran.Width / (L + 10f), ecran.Height / (H + 10f)));
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.None; MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(P(L), P(H));
            BackColor = Color.FromArgb(14, 18, 42);
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
            try { Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("logo.png")) if (s != null) logo = Image.FromStream(s);
            verre = new Verre(e, L, H);

            champToken = new TextBox { BorderStyle = BorderStyle.None, UseSystemPasswordChar = true, BackColor = Color.FromArgb(24, 32, 62), ForeColor = Color.White, Visible = false, Font = new Font("Segoe UI", 15f * e, GraphicsUnit.Pixel) };
            champToken.KeyDown += (s, k) =>
            {
                if (k.KeyCode == Keys.Enter && feuille != null && feuille.Entree != null) { k.SuppressKeyPress = true; feuille.Entree(); }
                if (k.KeyCode == Keys.Escape) { k.SuppressKeyPress = true; Echapper(); }
            };
            Controls.Add(champToken);

            horloge.Interval = 15; horloge.Tick += delegate { Tic(); };
            Outils.Repo = Outils.TrouverDepot();
            Load += delegate
            {
                creation = Creation.Reprendre();
                if (creation != null) { page = "progression"; SuivreCreation(); }
                Actualiser(); ChargerVersions(); VerifierLogiciel(); VerifierToken(); MesurerFichiers();
            };
        }

        int P(double v) { return (int)Math.Round(v * e); }
        Rectangle Px(RectangleF r) { return Rectangle.FromLTRB((int)Math.Floor(r.Left * e) - 1, (int)Math.Floor(r.Top * e) - 1, (int)Math.Ceiling(r.Right * e) + 1, (int)Math.Ceiling(r.Bottom * e) + 1); }

        protected override CreateParams CreateParams
        {
            get { var c = base.CreateParams; c.Style |= 0x20000 | 0x80000; c.ClassStyle |= 0x20000; return c; }   // reductible depuis la barre des taches, ombre portee
        }
        protected override void OnHandleCreated(EventArgs a)
        {
            base.OnHandleCreated(a);
            int v = 1, rond = 2, bord = 0x5A4638;
            try { DwmSetWindowAttribute(Handle, 20, ref v, 4); DwmSetWindowAttribute(Handle, 33, ref rond, 4); DwmSetWindowAttribute(Handle, 34, ref bord, 4); } catch { }   // Windows 11 : coins arrondis
        }

        // ------------------------------------------------------------------ Animations
        Ressort R(string id, double depart = 0, double raideur = 320, double frein = 27)
        {
            Ressort r;
            if (!ressorts.TryGetValue(id, out r)) ressorts[id] = r = new Ressort(depart, raideur, frein);
            return r;
        }
        double Vers(string id, double cible, double raideur = 320, double frein = 27)
        {
            var r = R(id, cible, raideur, frein);
            if (r.Cible != cible) { r.Cible = cible; Animer(); }
            return r.X;
        }
        void Animer() { if (!horloge.Enabled && WindowState != FormWindowState.Minimized) { dernierTic = chrono.Elapsed.TotalSeconds; horloge.Start(); } }

        void Tic()
        {
            double t = chrono.Elapsed.TotalSeconds, dt = Math.Min(0.04, t - dernierTic); dernierTic = t;
            bool tout = false;
            bool local = false;
            foreach (var r in ressorts) if (r.Value.Bouge || r.Value.X != r.Value.Cible)
            {
                r.Value.Avancer(dt);
                if (Rafraichir(r.Key.Substring(r.Key.IndexOf(':') + 1))) local = true; else tout = true;   // bouton anime : seule sa zone est redessinee
            }
            if (passage.Bouge || passage.X != passage.Cible) { passage.Avancer(dt); tout = true; if (!passage.Bouge) { passage.X = passage.Cible; Liberer(ref coucheAvant); Liberer(ref coucheApres); } }
            if (feuille != null && (ouverture.Bouge || ouverture.X != ouverture.Cible))
            {
                ouverture.Avancer(dt); tout = true;
                if (feuilleFermee && ouverture.X < 0.02) { feuille = null; ouverture.X = ouverture.Cible = ouverture.V = 0; Liberer(ref pageNette); Liberer(ref pageFloue); }
            }
            // le fond glisse un peu avec la souris, avec du retard : effet de profondeur
            float dx = cibleX - verre.DecalX, dy = cibleY - verre.DecalY;
            if (Math.Abs(dx) > 0.3f || Math.Abs(dy) > 0.3f) { verre.DecalX += dx * 0.09f; verre.DecalY += dy * 0.09f; tout = true; }

            bool vit = page == "progression" && creation != null && creation.Etat == "encours" && feuille == null && coucheAvant == null;
            if (vit)
            {
                double but = creation.PctAffiche();
                if (but > pctVu) pctVu = Math.Min(but, pctVu + Math.Max(0.01, (but - pctVu) * 0.06));
                if (!tout) { Invalidate(Px(zoneBarre)); Invalidate(Px(zoneRoue)); }
            }
            horloge.Interval = vit && !tout && !local ? 40 : 15;
            if (tout) Invalidate();
            else if (!vit && !local) horloge.Stop();
        }
        bool Rafraichir(string zone)
        {
            if (zone == "") return true;
            var z = zones.FirstOrDefault(x => x.Id == zone);
            if (z == null) return false;
            Invalidate(Px(Verre.Reduit(z.R, -16)));
            return true;
        }
        static void Liberer(ref Bitmap b) { if (b != null) { b.Dispose(); b = null; } }

        float cibleX, cibleY;

        // ------------------------------------------------------------------ Dessin
        void Regler(Graphics g)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBilinear; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.ScaleTransform(e, e);
        }
        protected override void OnPaint(PaintEventArgs a)
        {
            if (ClientSize.Width <= 1 || verre == null) return;   // fenetre reduite
            var g = a.Graphics;
            clip = new RectangleF(a.ClipRectangle.X / e - 1, a.ClipRectangle.Y / e - 1, a.ClipRectangle.Width / e + 2, a.ClipRectangle.Height / e + 2);
            zones = new List<Zone>();
            Regler(g);
            if (feuille != null && pageFloue != null)
            {
                float t = (float)Math.Max(0, Math.Min(1, ouverture.X));
                Poser(g, pageNette, 1, 0);
                Poser(g, pageFloue, t, 0);
                using (var b = new SolidBrush(Color.FromArgb((int)(90 * t), 4, 6, 18))) g.FillRectangle(b, 0, 0, L, H);
                var r = new RectangleF((L - feuille.Largeur) / 2, (H - feuille.Hauteur) / 2 + 6, feuille.Largeur, feuille.Hauteur);
                zones.Clear();
                float z = 0.90f + 0.10f * (float)ouverture.X;
                using (var couche = z > 0.999f && z < 1.001f ? null : new Bitmap(ClientSize.Width, ClientSize.Height, PixelFormat.Format32bppPArgb))
                {
                    if (couche == null) DessinerFeuille(g, r);
                    else
                    {
                        using (var q = Graphics.FromImage(couche)) { Regler(q); DessinerFeuille(q, r); }
                        var m = g.Transform;
                        g.TranslateTransform(L / 2f, H / 2f); g.ScaleTransform(z, z); g.TranslateTransform(-L / 2f, -H / 2f);
                        Poser(g, couche, t, 0);
                        g.Transform = m; m.Dispose();
                    }
                }
                if (feuilleFermee) zones.Clear();
                return;
            }
            verre.Fond(g, clip);
            if (coucheAvant != null && coucheApres != null)
            {
                float t = (float)Math.Max(0, Math.Min(1, passage.X));
                Poser(g, coucheAvant, Math.Max(0, 1 - 1.8f * t), -sens * 46 * (float)passage.X);
                Poser(g, coucheApres, t, sens * 46 * (1 - (float)passage.X));
                return;
            }
            Page(g);
        }
        void DessinerFeuille(Graphics g, RectangleF r)
        {
            verre.Plaque(g, r, 30, Teintes.A(26, Color.White), 128, true);
            feuille.Dessin(g, r);
        }
        void Poser(Graphics g, Bitmap b, float alpha, float dx)
        {
            if (b == null || alpha <= 0.004f) return;
            var dest = new PointF[] { new PointF(dx, 0), new PointF(dx + L, 0), new PointF(dx, H) };
            var src = new RectangleF(0, 0, b.Width, b.Height);
            if (alpha >= 0.996f) { g.DrawImage(b, new RectangleF(dx, 0, L, H), src, GraphicsUnit.Pixel); return; }
            using (var ia = new ImageAttributes()) { ia.SetColorMatrix(new ColorMatrix { Matrix33 = alpha }); g.DrawImage(b, dest, src, GraphicsUnit.Pixel, ia); }
        }
        Bitmap Couche(bool avecFond)
        {
            var b = new Bitmap(ClientSize.Width, ClientSize.Height, PixelFormat.Format32bppPArgb);
            var z = zones; var c = clip; zones = new List<Zone>(); clip = new RectangleF(0, 0, L, H);
            using (var g = Graphics.FromImage(b)) { Regler(g); if (avecFond) verre.Fond(g, clip); Page(g); }
            zones = z; clip = c;
            return b;
        }
        bool Vu(RectangleF r) { return clip.IntersectsWith(new RectangleF(r.X - 28, r.Y - 28, r.Width + 56, r.Height + 66)); }

        void Aller(string p)
        {
            if (p == page) return;
            Liberer(ref coucheAvant); Liberer(ref coucheApres);
            var ordre = new[] { "accueil", "fichiers", "progression" };
            sens = Array.IndexOf(ordre, p) > Array.IndexOf(ordre, page) ? 1 : -1;
            if (feuille != null) { Fermer(); page = p; Invalidate(); if (pageNette != null) { Liberer(ref pageNette); Liberer(ref pageFloue); pageNette = Couche(true); pageFloue = Verre.Flouter(pageNette, P(15), 1f, 0f); } return; }
            coucheAvant = Couche(false); page = p; survol = focus = ""; coucheApres = Couche(false);
            passage.X = 0; passage.V = 0; passage.Cible = 1; Animer(); Invalidate();
        }

        void Ouvrir(Feuille f)
        {
            Liberer(ref coucheAvant); Liberer(ref coucheApres); passage.X = passage.Cible = 1;
            if (feuille == null || pageFloue == null) { survol = ""; pageNette = Couche(true); pageFloue = Verre.Flouter(pageNette, P(15), 1f, 0f); ouverture.X = 0; }
            feuille = f; feuilleFermee = false; focus = ""; champToken.Visible = false;
            ouverture.V = 0; ouverture.Cible = 1; Animer(); Invalidate();
        }
        void Fermer() { if (feuille == null || feuilleFermee) return; champToken.Visible = false; feuilleFermee = true; ouverture.Cible = 0; Animer(); Invalidate(); }
        void Echapper() { if (feuille == null || feuilleFermee) return; var a = feuille.Echap; Fermer(); if (a != null) a(); }

        // Message en verre, a la place des boites de dialogue Windows
        void Message(string titre, string texte, string principal, Action ok, string second = null, Action non = null, string style = "accent")
        {
            float haut;
            using (var g = CreateGraphics()) { Regler(g); haut = verre.Mesure(g, texte, verre.Police("normal", 14), 400).Height; }
            Action valider = () => { Fermer(); if (ok != null) ok(); };
            Ouvrir(new Feuille
            {
                Largeur = 460, Hauteur = 150 + Math.Min(320, haut + 6), Entree = valider, Echap = second == null ? ok : non,
                Dessin = (g, r) =>
                {
                    verre.Texte(g, titre, verre.Police("gras", 19), Teintes.Texte, new RectangleF(r.X + 30, r.Y + 26, r.Width - 60, 28));
                    verre.Texte(g, texte, verre.Police("normal", 14), Teintes.Second, new RectangleF(r.X + 30, r.Y + 62, 400, r.Height - 134), -1, -1, true);
                    float x = r.Right - 30 - 180;
                    Bouton(g, "msg-ok", new RectangleF(second == null ? r.X + 30 : x, r.Bottom - 64, second == null ? r.Width - 60 : 180, 40), principal, style, valider);
                    if (second != null) Bouton(g, "msg-non", new RectangleF(x - 192, r.Bottom - 64, 180, 40), second, "verre", Echapper);
                }
            });
        }
        // Question posee depuis un autre fil : attend la reponse
        bool Demander(string titre, string texte, string oui, string non)
        {
            var fini = new ManualResetEvent(false); bool rep = false;
            BeginInvoke((Action)(() => Message(titre, texte, oui, () => { rep = true; fini.Set(); }, non, () => fini.Set())));
            fini.WaitOne();
            return rep;
        }

        // ------------------------------------------------------------------ Elements
        void Bouton(Graphics g, string id, RectangleF r, string texte, string style, Action clic, bool actif = true, float taille = 14)
        {
            if (actif) zones.Add(new Zone { Id = id, R = r, Clic = clic });
            float s = (float)Vers("s:" + id, actif && survol == id ? 1 : 0, 260, 30), a = (float)Vers("a:" + id, actif && appui == id && survol == id ? 1 : 0, 520, 30);
            if (!Vu(r)) return;
            var m = g.Transform;
            float z = 1 + 0.018f * s - 0.05f * a, cx = r.X + r.Width / 2, cy = r.Y + r.Height / 2;
            g.TranslateTransform(cx, cy); g.ScaleTransform(z, z); g.TranslateTransform(-cx, -cy);
            var encre = Teintes.Texte;
            using (var p = Verre.Forme(r, r.Height / 2))
            {
                if (!actif) { using (var b = new SolidBrush(Color.FromArgb(26, 255, 255, 255))) g.FillPath(b, p); encre = Teintes.Tiers; Verre.Symbole(g, "", r, encre); }
                else if (style == "clair")
                {
                    using (var b = new LinearGradientBrush(Verre.Reduit(r, -1), Color.FromArgb(252, 253, 255), Color.FromArgb(214 + (int)(24 * s), 224 + (int)(18 * s), 243), 90f)) g.FillPath(b, p);
                    encre = Color.FromArgb(16, 24, 48);
                }
                else if (style == "accent" || style == "rouge")
                {
                    var c = style == "accent" ? Color.FromArgb(24, 124, 255) : Color.FromArgb(236, 58, 62);
                    using (var b = new LinearGradientBrush(Verre.Reduit(r, -1), ControlPaint.Light(c, 0.35f + 0.2f * s), c, 90f)) g.FillPath(b, p);
                    using (var b = new LinearGradientBrush(new RectangleF(r.X, r.Y - 1, r.Width, r.Height / 2 + 5), Color.FromArgb(70, 255, 255, 255), Color.FromArgb(4, 255, 255, 255), 90f))
                    using (var h = Verre.Forme(new RectangleF(r.X + 3, r.Y + 1.5f, r.Width - 6, r.Height / 2), r.Height / 4)) g.FillPath(b, h);
                    verre.Bord(g, r, r.Height / 2, 0.7f);
                }
                else
                {
                    using (var b = new SolidBrush(Color.FromArgb((int)(30 + 30 * s), 255, 255, 255))) g.FillPath(b, p);
                    verre.Bord(g, r, r.Height / 2, 0.62f + 0.2f * s);
                }
                if (focus == id) using (var s2 = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) using (var h = Verre.Forme(Verre.Reduit(r, -3), r.Height / 2 + 3)) g.DrawPath(s2, h);
            }
            verre.Texte(g, texte, verre.Police("gras", taille), encre, new RectangleF(r.X + 8, r.Y - 1, r.Width - 16, r.Height), 0, 0);
            g.Transform = m; m.Dispose();
        }

        // Lien discret, sans cadre
        void Lien(Graphics g, string id, RectangleF r, string texte, Color c, Action clic, int h = -1, float taille = 12)
        {
            zones.Add(new Zone { Id = id, R = r, Clic = clic });
            float s = (float)Vers("s:" + id, survol == id || focus == id ? 1 : 0, 260, 30);
            if (Vu(r)) verre.Texte(g, texte, verre.Police("normal", taille), Color.FromArgb(c.R + (int)((255 - c.R) * s * .8f) & 255, c.G + (int)((255 - c.G) * s * .8f) & 255, c.B + (int)((255 - c.B) * s * .8f) & 255), r, h, 0);
        }

        // Interrupteur facon iOS
        void Interrupteur(Graphics g, string id, RectangleF zone, float x, float y, bool actif, bool verrouille, Action clic)
        {
            if (!verrouille) zones.Add(new Zone { Id = id, R = zone, Clic = clic });
            float t = (float)Vers("i:" + id, actif ? 1 : 0, 300, 24), a = (float)Vers("a:" + id, appui == id ? 1 : 0, 520, 34), u = Math.Max(0, Math.Min(1, t));
            var r = new RectangleF(x, y, 50, 30);
            using (var p = Verre.Forme(r, 15))
            using (var b = new SolidBrush(Color.FromArgb((int)(46 + 209 * u), (int)(255 - 203 * u), (int)(255 - 56 * u), (int)(255 - 166 * u)))) g.FillPath(b, p);
            verre.Bord(g, r, 15, 0.45f);
            float l = 24 + 5 * a, bx = x + 3 + (50 - 6 - l) * t;
            using (var b = new SolidBrush(Color.FromArgb(50, 0, 0, 0))) g.FillEllipse(b, bx, y + 5, l, 24);
            using (var p = Verre.Forme(new RectangleF(bx, y + 3, l, 24), 12)) using (var b = new SolidBrush(verrouille ? Color.FromArgb(215, 225, 240) : Color.White)) g.FillPath(b, p);
            if (focus == id) using (var s2 = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) using (var h = Verre.Forme(Verre.Reduit(r, -3), 18)) g.DrawPath(s2, h);
        }

        // Choix entre plusieurs options : la pastille de verre glisse de l'une a l'autre
        void Segments(Graphics g, string id, RectangleF r, string[] noms, int choix, Action<int> clic)
        {
            float w = (r.Width - 8) / noms.Length, x = (float)Vers("g:" + id, choix, 240, 23);
            if (Vu(r))
            {
                using (var p = Verre.Forme(r, r.Height / 2)) using (var b = new SolidBrush(Color.FromArgb(70, 6, 10, 28))) g.FillPath(b, p);
                verre.Bord(g, r, r.Height / 2, 0.4f);
                var c = new RectangleF(r.X + 4 + w * x, r.Y + 4, w, r.Height - 8);
                using (var p = Verre.Forme(c, c.Height / 2)) using (var b = new LinearGradientBrush(Verre.Reduit(c, -1), Color.FromArgb(96, 255, 255, 255), Color.FromArgb(54, 255, 255, 255), 90f)) g.FillPath(b, p);
                verre.Bord(g, c, c.Height / 2, 0.75f);
            }
            for (int i = 0; i < noms.Length; i++)
            {
                int n = i; var z = new RectangleF(r.X + 4 + w * i, r.Y + 2, w, r.Height - 4);
                zones.Add(new Zone { Id = id + i, R = z, Clic = () => clic(n) });
                float s = (float)Vers("s:" + id + i, survol == id + i || focus == id + i ? 1 : 0, 260, 30);
                if (Vu(r)) verre.Texte(g, noms[i], verre.Police("gras", 13), i == choix ? Teintes.Texte : Color.FromArgb(170 + (int)(70 * Math.Max(0, Math.Min(1, s))), 225, 232, 250), new RectangleF(z.X, z.Y - 1, z.Width, z.Height), 0, 0);
            }
        }

        // ------------------------------------------------------------------ Souris et clavier
        Zone Sous(Point p) { var q = new PointF(p.X / e, p.Y / e); return zones.LastOrDefault(z => z.R.Contains(q)); }
        protected override void OnMouseMove(MouseEventArgs a)
        {
            base.OnMouseMove(a);
            cibleX = (a.X / e / L - 0.5f) * 20; cibleY = (a.Y / e / H - 0.5f) * 14;
            if (feuille != null || page == "progression") { cibleX = verre.DecalX; cibleY = verre.DecalY; }
            var z = Sous(a.Location); var id = z == null ? "" : z.Id;
            if (id != survol) { if (!Rafraichir(survol) | !Rafraichir(id)) Invalidate(); survol = id; Cursor = z == null ? Cursors.Default : Cursors.Hand; }
            Animer();
        }
        protected override void OnMouseLeave(EventArgs a) { base.OnMouseLeave(a); if (survol != "") { if (!Rafraichir(survol)) Invalidate(); survol = ""; } }
        protected override void OnMouseDown(MouseEventArgs a)
        {
            base.OnMouseDown(a);
            if (a.Button != MouseButtons.Left) return;
            var z = Sous(a.Location);
            if (focus != "") { focus = ""; Invalidate(); }
            if (z != null) { appui = z.Id; Invalidate(); return; }
            if (a.Y / e < 118) { try { ReleaseCapture(); SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); } catch { } }   // deplacer la fenetre par le haut
        }
        protected override void OnMouseUp(MouseEventArgs a)
        {
            base.OnMouseUp(a);
            var id = appui; appui = ""; Invalidate();
            if (a.Button != MouseButtons.Left || id == "") return;
            var z = Sous(a.Location);
            if (z != null && z.Id == id && z.Clic != null) z.Clic();
        }
        protected override bool ProcessCmdKey(ref System.Windows.Forms.Message m, Keys k)
        {
            if (champToken.Focused && k != Keys.Tab) return base.ProcessCmdKey(ref m, k);
            if (k == Keys.Escape && feuille != null) { Echapper(); return true; }
            if ((k == Keys.Tab || k == (Keys.Tab | Keys.Shift)) && zones.Count > 0)
            {
                int i = zones.FindIndex(z => z.Id == focus), n = zones.Count;
                focus = zones[((i < 0 ? (k == Keys.Tab ? -1 : 0) : i) + (k == Keys.Tab ? 1 : -1) + n) % n].Id;
                if (champToken.Focused) ActiveControl = null;
                Invalidate(); return true;
            }
            if (k == Keys.Enter || k == Keys.Space)
            {
                var z = zones.FirstOrDefault(x => x.Id == focus);
                if (z != null && z.Clic != null) { z.Clic(); return true; }
                if (k == Keys.Enter && feuille != null && !feuilleFermee && feuille.Entree != null) { feuille.Entree(); return true; }
            }
            return base.ProcessCmdKey(ref m, k);
        }
        System.Windows.Forms.Timer branchement;
        protected override void WndProc(ref System.Windows.Forms.Message m)
        {
            base.WndProc(ref m);
            if (m.Msg == 0x219 && verre != null)   // cle branchee ou retiree : une seule verification une fois Windows pret
            {
                if (branchement == null) { branchement = new System.Windows.Forms.Timer { Interval = 1500 }; branchement.Tick += delegate { branchement.Stop(); ChercherDisques(); if (page == "accueil") Actualiser(); }; }
                branchement.Stop(); branchement.Start();
            }
        }
        protected override void OnResize(EventArgs a) { base.OnResize(a); if (WindowState != FormWindowState.Minimized) Animer(); }
        protected override void OnFormClosing(FormClosingEventArgs a)
        {
            if (a.CloseReason == CloseReason.UserClosing && creation != null && creation.Etat == "encours" && !fermetureVoulue)
            {
                a.Cancel = true;
                Message("La création est en cours", "Si vous fermez le logiciel, la création continue en arrière-plan. Rouvrez-le pour retrouver l'avancement. Ne retirez pas la clé USB.",
                    "Rester", null, "Fermer quand même", () => { fermetureVoulue = true; Close(); });
                return;
            }
            base.OnFormClosing(a);
        }
        bool fermetureVoulue;

        void Fil(Action a) { new Thread(() => { try { a(); } catch { } }) { IsBackground = true }.Start(); }
        void Ici(Action a) { try { BeginInvoke(a); } catch (InvalidOperationException) { } }   // fenetre deja fermee

        // ================================================================== Pages
        void Page(Graphics g)
        {
            EnTete(g);
            if (page == "accueil") PageAccueil(g);
            else if (page == "fichiers") PageFichiers(g);
            else PageProgression(g);
        }

        void EnTete(Graphics g)
        {
            // pastilles facon macOS
            var ronds = new[] { new { Id = "fermer", X = 28f, C = Color.FromArgb(255, 95, 87), S = "croix", A = (Action)Close }, new { Id = "reduire", X = 50f, C = Color.FromArgb(254, 188, 46), S = "moins", A = (Action)(() => WindowState = FormWindowState.Minimized) } };
            foreach (var o in ronds)
            {
                var r = new RectangleF(o.X, 20, 13, 13);
                zones.Add(new Zone { Id = o.Id, R = Verre.Reduit(r, -4), Clic = o.A });
                using (var b = new SolidBrush(o.C)) g.FillEllipse(b, r);
                if (survol == "fermer" || survol == "reduire" || focus == o.Id) Verre.Symbole(g, o.S, Verre.Reduit(r, 2.4f), Color.FromArgb(170, 40, 10, 0), 1.5f);
            }
            if (logo != null && Vu(new RectangleF(28, 44, 150, 66))) g.DrawImage(logo, new RectangleF(24, 44, 66f * logo.Width / logo.Height, 66));
            if (page == "progression") return;
            Segments(g, "nav", new RectangleF(L / 2f - 160, 56, 320, 40), new[] { "Clé USB", "Fichiers du PC" }, page == "accueil" ? 0 : 1, i => { if (i == 1) MesurerFichiers(); Aller(i == 0 ? "accueil" : "fichiers"); });
            var t = new RectangleF(L - 28 - 176, 56, 176, 40);
            Bouton(g, "token", t, "", "verre", () => FeuilleToken(null));
            using (var b = new SolidBrush(tokenCouleur)) g.FillEllipse(b, t.X + 18, t.Y + 16, 8, 8);
            verre.Texte(g, tokenTexte, verre.Police("gras", 13), Teintes.Texte, new RectangleF(t.X + 34, t.Y - 1, t.Width - 44, t.Height), -1, 0);
        }

        // ------------------------------------------------------------------ Accueil
        string gitValeur = "Vérification…", gitDetail = "", cleValeur = "Recherche…", cleDetail = "", versionsEtat = "Recherche chez Microsoft…";
        Color gitCouleur = Teintes.Tiers, cleCouleur = Teintes.Tiers, versionsCouleur = Teintes.Second;
        bool gitAction, gitOccupe;
        List<VersionWindows> versions; int buildCle;
        Version versionEnLigne; bool majEnCours;

        void PageAccueil(Graphics g)
        {
            CarteEdition(g, "Pro", "Avec le compte de secours MCIE07", new RectangleF(28, 126, 294, 258), Color.FromArgb(215, 236, 24, 36));
            CarteEdition(g, "Famille", "Sans compte de secours", new RectangleF(340, 126, 294, 258), Color.FromArgb(185, 16, 104, 255));
            CarteEtat(g, "Configuration", gitValeur, gitCouleur, gitDetail, new RectangleF(652, 126, 300, 121), gitAction && !gitOccupe ? (Outils.Repo == null ? "Télécharger" : "Mettre à jour") : null, "git", MettreAJourGit);
            CarteEtat(g, "Clé USB", cleValeur, cleCouleur, cleDetail, new RectangleF(652, 263, 300, 121), "Vérifier", "verifier", Actualiser);

            var r = new RectangleF(28, 402, 924, 216);
            if (Vu(r))
            {
                verre.Plaque(g, r, 28, Color.Transparent, 104, true);
                verre.Texte(g, "Versions de Windows 11", verre.Police("gras", 17), Teintes.Texte, new RectangleF(r.X + 26, r.Y + 20, 300, 24));
                verre.Texte(g, versionsEtat, verre.Police("normal", 13), versionsCouleur, new RectangleF(r.X + 26, r.Y + 46, 740, 20));
                if (versions != null)
                {
                    var derniere = versions.FirstOrDefault(x => x.Nom.EndsWith("H2")) ?? versions[0];
                    float y = r.Y + 76;
                    foreach (var v in versions.Take(3))
                    {
                        using (var s = new Pen(Color.FromArgb(26, 255, 255, 255))) g.DrawLine(s, r.X + 26, y, r.Right - 26, y);
                        verre.Texte(g, "Windows 11 " + v.Nom, verre.Police("gras", 14), Teintes.Texte, new RectangleF(r.X + 26, y, 200, 42), -1, 0);
                        verre.Texte(g, v.Sortie.ToString("d MMMM yyyy", fr), verre.Police("normal", 13), Teintes.Second, new RectangleF(r.X + 240, y, 220, 42), -1, 0);
                        string badge = null; var c = Teintes.Tiers;
                        if (buildCle != 0 && v.Build == buildCle) { badge = "Sur la clé"; c = Teintes.Vert; }
                        else if (v.Nom.EndsWith("H1")) badge = "Nouveaux PC seulement";
                        else if (v == derniere) { badge = "Dernière version"; c = Teintes.Bleu; }
                        if (badge != null) Badge(g, badge, c, r.Right - 26, y + 9);
                        y += 43;
                    }
                }
            }
            Lien(g, "versions", new RectangleF(r.Right - 176, r.Y + 20, 150, 24), "Toutes les versions  ›", Teintes.Bleu, () => Outils.Ouvrir(Outils.PageVersions), 1, 13);

            Lien(g, "dossier", new RectangleF(30, 634, 560, 24), Outils.Repo == null ? "Configuration pas encore téléchargée" : "Dossier : " + Outils.Repo, Teintes.Tiers, ChoisirDepot);
            if (versionEnLigne != null && versionEnLigne > version) Bouton(g, "logiciel", new RectangleF(L - 28 - 250, 630, 250, 34), majEnCours ? "Téléchargement…" : "Mettre à jour le logiciel (" + versionEnLigne.ToString(3) + ")", "accent", MettreAJourLogiciel, !majEnCours, 13);
            else verre.Texte(g, "Version " + version.ToString(3), verre.Police("normal", 12), Teintes.Tiers, new RectangleF(L - 230, 634, 200, 24), 1, 0);
        }

        void Badge(Graphics g, string t, Color c, float droite, float y)
        {
            var f = verre.Police("gras", 12); float w = verre.Mesure(g, t, f, 300).Width + 22;
            var r = new RectangleF(droite - w, y, w, 24);
            using (var p = Verre.Forme(r, 12)) using (var b = new SolidBrush(Teintes.A(44, c))) g.FillPath(b, p);
            verre.Texte(g, t, f, c, new RectangleF(r.X, r.Y - 1, r.Width, r.Height), 0, 0);
        }

        void CarteEdition(Graphics g, string edition, string detail, RectangleF r, Color teinte)
        {
            if (Vu(r))
            {
                verre.Plaque(g, r, 30, teinte, 40, true);
                var rond = new RectangleF(r.X + 24, r.Y + 24, 44, 44);
                using (var p = Verre.Forme(rond, 22)) using (var b = new SolidBrush(Color.FromArgb(44, 255, 255, 255))) g.FillPath(b, p);
                verre.Bord(g, rond, 22, 0.7f);
                Verre.Symbole(g, "windows", Verre.Reduit(rond, 13), Color.White);
                verre.Texte(g, "Windows 11", verre.Police("normal", 14), Color.FromArgb(225, 255, 255, 255), new RectangleF(r.X + 26, r.Y + 84, 200, 20));
                verre.Texte(g, edition, verre.Police("gras", 38), Color.White, new RectangleF(r.X + 24, r.Y + 98, r.Width - 40, 52));
                verre.Texte(g, detail, verre.Police("normal", 13), Color.FromArgb(220, 255, 255, 255), new RectangleF(r.X + 26, r.Y + 154, r.Width - 44, 20));
            }
            Bouton(g, "creer-" + edition, new RectangleF(r.X + 20, r.Bottom - 64, r.Width - 40, 44), "Créer la clé", "clair", () => CreerCle(edition), true, 15);
        }

        void CarteEtat(Graphics g, string titre, string valeur, Color c, string detail, RectangleF r, string bouton, string id, Action clic)
        {
            if (Vu(r))
            {
                verre.Plaque(g, r, 26, Color.Transparent, 104, true);
                verre.Texte(g, titre, verre.Police("normal", 13), Teintes.Second, new RectangleF(r.X + 22, r.Y + 17, 150, 20));
                using (var b = new SolidBrush(Teintes.A(60, c))) g.FillEllipse(b, r.X + 21, r.Y + 45, 16, 16);
                using (var b = new SolidBrush(c)) g.FillEllipse(b, r.X + 25, r.Y + 49, 8, 8);
                verre.Texte(g, valeur, verre.Police("gras", 18), Teintes.Texte, new RectangleF(r.X + 44, r.Y + 40, r.Width - 60, 26), -1, 0);
                verre.Texte(g, detail, verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(r.X + 22, r.Y + 73, r.Width - 40, 36), -1, -1, true);
            }
            if (bouton != null) Bouton(g, id, new RectangleF(r.Right - 16 - 112, r.Y + 12, 112, 28), bouton, bouton == "Vérifier" ? "verre" : "accent", clic, true, 12.5f);
        }

        // ------------------------------------------------------------------ Fichiers du PC
        List<FichierPc> fichiers = new List<FichierPc>();
        readonly HashSet<string> coches = new HashSet<string>();
        string editionFichiers = "Pro";

        void PageFichiers(Graphics g)
        {
            var r = new RectangleF(28, 126, 924, 442);
            if (Vu(r))
            {
                verre.Plaque(g, r, 30, Color.Transparent, 104, true);
                verre.Texte(g, "Fichiers gardés sur ce PC", verre.Police("gras", 19), Teintes.Texte, new RectangleF(r.X + 28, r.Y + 22, 500, 28));
                verre.Texte(g, fichiers.Count == 0 ? "Recherche des fichiers…" : (fichiers.All(f => f.Present) ? "Tout est déjà sur ce PC" : fichiers.Count(f => f.Present) + " sur " + fichiers.Count + " déjà sur ce PC") + " (" + Outils.Go(fichiers.Sum(f => (double)f.Taille)) + "). Cochez ceux à refaire ou à télécharger.", verre.Police("normal", 13), Teintes.Second, new RectangleF(r.X + 28, r.Y + 51, 560, 20));
            }
            Segments(g, "edition", new RectangleF(r.Right - 28 - 210, r.Y + 26, 210, 38), new[] { "Pro", "Famille" }, editionFichiers == "Pro" ? 0 : 1, i => { editionFichiers = i == 0 ? "Pro" : "Famille"; MesurerFichiers(); Invalidate(); });
            float y = r.Y + 86;
            foreach (var f in fichiers)
            {
                var id = f.Id; bool force = id == "image" && coches.Contains("windows"), oui = force || coches.Contains(id);
                var ligne = new RectangleF(r.X + 14, y, r.Width - 28, 69);
                float s = (float)Math.Max(0, Math.Min(1, Vers("s:f-" + id, survol == "f-" + id && !force ? 1 : 0, 260, 30)));
                if (s > 0.01f) using (var p = Verre.Forme(ligne, 18)) using (var b = new SolidBrush(Color.FromArgb((int)(20 * s), 255, 255, 255))) g.FillPath(b, p);
                using (var t = new Pen(Color.FromArgb(24, 255, 255, 255))) g.DrawLine(t, r.X + 28, y, r.Right - 28, y);
                var rond = new RectangleF(r.X + 28, y + 14, 42, 42);
                using (var p = Verre.Forme(rond, 13)) using (var b = new SolidBrush(Color.FromArgb(34, 255, 255, 255))) g.FillPath(b, p);
                Verre.Symbole(g, id, Verre.Reduit(rond, 11.5f), Color.White, 1.6f);
                verre.Texte(g, f.Nom, verre.Police("gras", 15), Teintes.Texte, new RectangleF(r.X + 86, y + 14, 330, 22));
                verre.Texte(g, f.Detail, verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(r.X + 86, y + 37, 380, 20));
                Badge(g, f.Etat, f.Present ? Teintes.Vert : Teintes.Orange, r.X + 86 + verre.Mesure(g, f.Nom, verre.Police("gras", 15), 400).Width + 14 + verre.Mesure(g, f.Etat, verre.Police("gras", 12), 300).Width + 22, y + 12);
                bool la = f.Taille > 0;
                if (la) verre.Texte(g, Outils.Go(f.Taille), verre.Police("gras", 14), Teintes.Texte, new RectangleF(r.Right - 330, y + 14, 220, 22), 1);
                if (la) verre.Texte(g, "Du " + f.Date.ToString("d MMMM yyyy", fr), verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(r.Right - 330, y + 37, 220, 20), 1);
                Interrupteur(g, "f-" + id, ligne, r.Right - 78, y + 20, oui, force, () => { if (!coches.Remove(id)) coches.Add(id); Invalidate(); });
                y += 70;
            }
            bool tous = fichiers.Count > 0 && fichiers.All(f => coches.Contains(f.Id));
            verre.Texte(g, coches.Count == 0 ? "Rien n'est effacé avant que la nouvelle version soit complète." : "Les anciens fichiers restent en place jusqu'à la fin.", verre.Police("normal", 13), Teintes.Tiers, new RectangleF(32, 592, 460, 40), -1, 0);
            Bouton(g, "tous", new RectangleF(L - 28 - 220 - 12 - 170, 592, 170, 42), tous ? "Tout décocher" : "Tout cocher", "verre", () => { if (tous) coches.Clear(); else foreach (var f in fichiers) coches.Add(f.Id); Invalidate(); });
            Bouton(g, "rafraichir", new RectangleF(L - 28 - 220, 592, 220, 42), coches.Count == 0 ? "Rafraîchir" : "Rafraîchir (" + (coches.Count + (coches.Contains("windows") && !coches.Contains("image") ? 1 : 0)) + ")", "accent", RafraichirFichiers, coches.Count > 0, 15);
        }

        void MesurerFichiers()
        {
            var ed = editionFichiers;
            Fil(() => { var l = Outils.Fichiers(ed); Ici(() => { if (ed == editionFichiers) { fichiers = l; Invalidate(); } }); });
            if (fichiers.Count == 0) fichiers = new List<FichierPc>();
        }

        void RafraichirFichiers()
        {
            if (Outils.Repo == null) { SansDepot(); return; }
            Demarrer(new Creation { Titre = "Fichiers du PC", Preparation = true }, "-Preparer -Edition " + editionFichiers + " -Rafraichir " + string.Join(",", coches.ToArray()));
        }

        // ------------------------------------------------------------------ Creation d'une cle
        List<DisqueUsb> disques; int choixDisque = -1; bool deZero;

        void SansDepot() { Message("Configuration à télécharger", "La configuration MCIE n'est pas encore sur ce PC. Le logiciel va la récupérer sur GitHub.", "Télécharger", TelechargerDepot, "Annuler"); }

        void CreerCle(string edition)
        {
            if (Outils.Repo == null) { SansDepot(); return; }
            if (Outils.LireToken() == "" || tokenRefuse) { FeuilleToken(() => FeuilleCreation(edition)); return; }
            FeuilleCreation(edition);
        }

        void ChercherDisques()
        {
            Fil(() =>
            {
                var l = Outils.Disques();
                Ici(() =>
                {
                    disques = l;
                    // choix automatique seulement s'il n'y a aucun doute : une seule cle, de taille normale
                    if (!l.Any(d => d.Numero == choixDisque)) choixDisque = l.Count == 1 && l[0].Taille < 260e9 ? l[0].Numero : -1;
                    Invalidate();
                });
            });
        }

        void FeuilleCreation(string edition)
        {
            disques = null; choixDisque = -1; deZero = false; ChercherDisques();
            Action lancer = () =>
            {
                var d = disques == null ? null : disques.FirstOrDefault(x => x.Numero == choixDisque);
                if (d == null) return;
                Demarrer(new Creation { Titre = "Clé Windows 11 " + edition }, "-Edition " + edition + " -DiskNumber " + d.Numero + " -TailleDisque " + d.Taille + (deZero ? " -Rafraichir windows,image,logiciels,pilotes,office" : ""));
            };
            Ouvrir(new Feuille
            {
                Largeur = 560, Hauteur = 470,
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60;
                    verre.Texte(g, "Créer une clé Windows 11 " + edition, verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 26, w, 30));
                    verre.Texte(g, "Choisissez la clé USB (32 Go conseillés).", verre.Police("normal", 14), Teintes.Second, new RectangleF(x, r.Y + 58, w, 22));
                    float y = r.Y + 94;
                    if (disques == null || disques.Count == 0)
                    {
                        var b0 = new RectangleF(x, y, w, 126);
                        using (var p = Verre.Forme(b0, 20)) using (var b = new SolidBrush(Color.FromArgb(56, 6, 10, 28))) g.FillPath(b, p);
                        Verre.Symbole(g, "cle", new RectangleF(b0.X + w / 2 - 17, b0.Y + 20, 34, 34), Teintes.Second, 1.8f);
                        verre.Texte(g, disques == null ? "Recherche des clés USB…" : "Branchez une clé USB : elle apparaîtra ici toute seule.", verre.Police("normal", 14), Teintes.Second, new RectangleF(b0.X, b0.Y + 68, w, 30), 0, 0);
                    }
                    else foreach (var d in disques.Take(3))
                    {
                        var dd = d; bool oui = d.Numero == choixDisque; var id = "d-" + d.Numero;
                        var c = new RectangleF(x, y, w, 58);
                        zones.Add(new Zone { Id = id, R = c, Clic = () => { choixDisque = dd.Numero; Invalidate(); } });
                        float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id || focus == id ? 1 : 0, 260, 30))), k = (float)Math.Max(0, Math.Min(1, Vers("k:" + id, oui ? 1 : 0, 300, 28)));
                        using (var p = Verre.Forme(c, 18))
                        {
                            using (var b = new SolidBrush(Color.FromArgb((int)(24 + 18 * s), 255, 255, 255))) g.FillPath(b, p);
                            using (var b = new SolidBrush(Color.FromArgb((int)(80 * k), 40, 130, 255))) g.FillPath(b, p);
                        }
                        verre.Bord(g, c, 18, 0.35f + 0.4f * k);
                        Verre.Symbole(g, "cle", new RectangleF(c.X + 18, c.Y + 16, 26, 26), Color.White, 1.6f);
                        bool gros = d.Taille >= 260e9;
                        verre.Texte(g, d.Nom, verre.Police("gras", 15), Teintes.Texte, new RectangleF(c.X + 58, c.Y + 9, w - 120, 22));
                        verre.Texte(g, Outils.Go(d.Taille) + (d.Lettres != "" ? "  ·  " + d.Lettres : "") + (d.Etiquette != "" ? "  ·  " + d.Etiquette : "") + (gros ? "  ·  gros disque, vérifiez bien" : ""), verre.Police("normal", 12.5f), gros ? Teintes.Orange : Teintes.Second, new RectangleF(c.X + 58, c.Y + 31, w - 120, 20));
                        var rond = new RectangleF(c.Right - 40, c.Y + 18, 22, 22);
                        using (var b = new SolidBrush(Color.FromArgb((int)(255 * k), 40, 130, 255))) g.FillEllipse(b, rond);
                        using (var t = new Pen(Color.FromArgb(150, 255, 255, 255), 1.4f)) g.DrawEllipse(t, rond);
                        if (k > 0.5f) Verre.Symbole(g, "ok", Verre.Reduit(rond, 4), Color.White, 2);
                        y += 64;
                    }
                    y = r.Y + 298;
                    using (var t = new Pen(Color.FromArgb(28, 255, 255, 255))) g.DrawLine(t, x, y, x + w, y);
                    verre.Texte(g, "Repartir de zéro", verre.Police("gras", 14.5f), Teintes.Texte, new RectangleF(x, y + 12, 300, 22));
                    verre.Texte(g, "Retélécharge Windows, Office, logiciels et pilotes. Plus long.", verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(x, y + 34, 430, 20));
                    Interrupteur(g, "zero", new RectangleF(x, y + 6, w, 52), x + w - 50, y + 18, deZero, false, () => { deZero = !deZero; Invalidate(); });
                    var ch = disques == null ? null : disques.FirstOrDefault(q => q.Numero == choixDisque);
                    verre.Texte(g, ch != null ? "Tout le contenu de « " + ch.Nom + " » sera effacé." : "", verre.Police("normal", 13), Teintes.Orange, new RectangleF(x, r.Bottom - 104, w, 22), 0, 0);
                    Bouton(g, "annuler", new RectangleF(x, r.Bottom - 72, 160, 44), "Annuler", "verre", Echapper, true, 15);
                    Bouton(g, "effacer", new RectangleF(x + 172, r.Bottom - 72, w - 172, 44), "Effacer et créer la clé", "rouge", lancer, ch != null, 15);
                }
            });
        }

        // ------------------------------------------------------------------ Progression
        Creation creation; double pctVu;
        RectangleF zoneBarre = new RectangleF(60, 200, 540, 220), zoneRoue;
        IBarreDesTaches barreTaches;

        void Demarrer(Creation c, string arguments)
        {
            creation = c; pctVu = 0;
            SuivreCreation();
            Aller("progression");
            creation.Lancer(arguments);
        }
        void SuivreCreation()
        {
            var c = creation; pctVu = c.Pct;
            try { SetThreadExecutionState(0x80000001); } catch { }   // pas de mise en veille pendant la creation
            c.Change += () => Ici(() =>
            {
                if (c != creation) return;
                bool fin = c.Etat != "encours";
                if (fin)
                {
                    try { SetThreadExecutionState(0x80000000); } catch { }
                    if (c.Etat == "fini") pctVu = 100;
                    if (ActiveForm == null) try { FlashWindow(Handle, true); } catch { }
                    coches.Clear(); MesurerFichiers(); Actualiser();
                }
                Text = fin ? "MCIE - Clé Windows 11" : (int)pctVu + " % - MCIE";
                BarreTaches(fin ? (c.Etat == "erreur" ? 4 : 0) : 2, pctVu);
                Animer(); Invalidate();
            });
            Animer();
        }
        void BarreTaches(int etat, double pct)
        {
            if (Environment.OSVersion.Platform != PlatformID.Win32NT) return;
            try
            {
                if (barreTaches == null) { barreTaches = (IBarreDesTaches)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("56FDF344-FD6D-11d0-958A-006097C9A090"))); barreTaches.HrInit(); }
                barreTaches.SetProgressState(Handle, etat); if (etat != 0) barreTaches.SetProgressValue(Handle, (ulong)Math.Max(1, pct), 100);
            }
            catch { }
        }

        void PageProgression(Graphics g)
        {
            var c = creation; if (c == null) return;
            var r = new RectangleF(28, 126, 606, 524); var d = new RectangleF(652, 126, 300, 524);
            bool cours = c.Etat == "encours"; float x = r.X + 36, w = r.Width - 72;
            verre.Plaque(g, r, 32, Color.Transparent, 104, true);
            verre.Texte(g, c.Titre, verre.Police("gras", 17), Teintes.Second, new RectangleF(x, r.Y + 32, w, 26));

            if (cours)
            {
                verre.Texte(g, ((int)pctVu).ToString(), verre.Police("fin", 118), Color.White, new RectangleF(x - 6, r.Y + 54, 300, 170));
                float lp = verre.Mesure(g, ((int)pctVu).ToString(), verre.Police("fin", 118), 400).Width;
                verre.Texte(g, "%", verre.Police("fin", 44), Teintes.Second, new RectangleF(x + lp + 4, r.Y + 84, 80, 60));
                Barre(g, new RectangleF(x, r.Y + 212, w, 22), (float)(pctVu / 100));
                zoneBarre = new RectangleF(x - 10, r.Y + 58, w + 20, 192);
                verre.Texte(g, c.AnnulationDemandee ? "Arrêt en cours" : c.Etape, verre.Police("gras", 20), Teintes.Texte, new RectangleF(x, r.Y + 262, w, 56), -1, -1, true);
                float bas = r.Y + 270 + Math.Min(56, verre.Mesure(g, c.AnnulationDemandee ? "Arrêt en cours" : c.Etape, verre.Police("gras", 20), w).Height);
                verre.Texte(g, c.AnnulationDemandee ? "Il se fait dès que l'étape en cours le permet." : c.Detail != "" ? c.Detail : "En cours…", verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x, bas, w, 24));
                var duree = DateTime.Now - c.Debut;
                verre.Texte(g, "En cours depuis " + (duree.TotalMinutes < 1 ? "moins d'une minute" : duree.TotalHours < 1 ? (int)duree.TotalMinutes + " min" : (int)duree.TotalHours + " h " + duree.Minutes.ToString("00")) + ". Vous pouvez réduire la fenêtre et continuer à travailler.", verre.Police("normal", 13), Teintes.Tiers, new RectangleF(x, r.Y + 372, w, 40), -1, -1, true);
                if (!c.Preparation) verre.Texte(g, "Ne retirez pas la clé USB.", verre.Police("normal", 13), Teintes.Orange, new RectangleF(x, r.Bottom - 70, 300, 44), -1, 0);
                Bouton(g, "arreter", new RectangleF(r.Right - 36 - 130, r.Bottom - 72, 130, 42), "Annuler", "verre", () =>
                    Message(c.CleVide ? "Arrêter la création ?" : "Annuler ?", c.CleVide ? "La clé est déjà en partie écrite : elle ne sera pas utilisable et il faudra la refaire." : "Ce qui est déjà téléchargé et terminé est gardé pour la prochaine fois.",
                        "Continuer", null, "Tout arrêter", () => c.Annuler()), !c.AnnulationDemandee);
            }
            else
            {
                bool ok = c.Etat == "fini", stop = c.Etat == "annule";
                var teinte = ok ? Teintes.Vert : stop ? Teintes.Orange : Teintes.Rouge;
                float z = (float)Vers("fin", 1, 170, 14); if (R("fin").X >= 1 && !R("fin").Bouge && finVue != c) { finVue = c; R("fin").X = 0.2; Animer(); }
                float t = 84 * z; var rond = new RectangleF(x + 42 - t / 2, r.Y + 118 - t / 2, t, t);
                using (var b = new SolidBrush(Teintes.A(50, teinte))) g.FillEllipse(b, rond);
                if (rond.Width > 30) { using (var b = new SolidBrush(teinte)) g.FillEllipse(b, Verre.Reduit(rond, 9)); verre.Bord(g, Verre.Reduit(rond, 9), 60, 0.9f); Verre.Symbole(g, ok ? "ok" : stop ? "moins" : "attention", Verre.Reduit(rond, 25), Color.White, 4.2f); }
                string titre = ok ? (c.Preparation ? "Les fichiers sont à jour" : "La clé est prête") : stop ? "Arrêté" : "Un problème est survenu";
                string texte = ok ? (c.Detail != "" ? c.Detail + ". " : "") + (c.Preparation ? "Les prochaines clés les utiliseront." : "Vous pouvez la retirer et installer un PC.")
                    : (stop ? "" : c.Message + "\n") + (c.CleVide ? "La clé USB a été effacée : refaites-la avant de l'utiliser." : c.Preparation ? "Les anciens fichiers sont toujours là." : "La clé USB n'a pas été modifiée.");
                verre.Texte(g, titre, verre.Police("gras", 28), Color.White, new RectangleF(x, r.Y + 176, w, 40));
                verre.Texte(g, texte, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x, r.Y + 220, w, 84), -1, -1, true);
                if (c.Avertissements.Count > 0)
                {
                    verre.Texte(g, "À savoir", verre.Police("gras", 14), Teintes.Orange, new RectangleF(x, r.Y + 306, w, 22));
                    float y = r.Y + 330; int n = 0;
                    foreach (var a in c.Avertissements)
                    {
                        float h = Math.Min(36, verre.Mesure(g, a, verre.Police("normal", 12.5f), w - 16).Height + 2);
                        if (y + h > r.Bottom - 104) { verre.Texte(g, "Et " + (c.Avertissements.Count - n) + " autre(s), dans le journal.", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x + 14, y, w, 20)); break; }
                        using (var b = new SolidBrush(Teintes.Orange)) g.FillEllipse(b, x + 1, y + 6, 5, 5);
                        verre.Texte(g, a, verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(x + 14, y, w - 14, h), -1, -1, true);
                        y += h + 5; n++;
                    }
                }
                Bouton(g, "termine", new RectangleF(r.Right - 36 - 170, r.Bottom - 72, 170, 44), ok ? "Terminé" : "Retour", "accent", () => { BarreTaches(0, 0); Aller(c.Preparation ? "fichiers" : "accueil"); }, true, 15);
                if (c.Journal != "" && File.Exists(c.Journal)) Bouton(g, "journal", new RectangleF(r.Right - 36 - 170 - 12 - 160, r.Bottom - 72, 160, 44), "Voir le journal", "verre", () => Outils.Ouvrir(c.Journal), true, 14);
            }

            // ---- liste des etapes
            verre.Plaque(g, d, 32, Color.Transparent, 104, true);
            verre.Texte(g, "Étapes", verre.Police("gras", 17), Teintes.Texte, new RectangleF(d.X + 28, d.Y + 30, 200, 26));
            float yy = d.Y + 76; int rang = c.Rang(c.Phase);
            var plan = new List<string> { "recherche" }; plan.AddRange(c.Plan);
            zoneRoue = RectangleF.Empty;
            for (int i = 0; i < plan.Count; i++)
            {
                int ra = c.Rang(plan[i]); bool fait = c.Etat == "fini" || ra < rang, actuel = !fait && ra == rang;
                var o = new RectangleF(d.X + 28, yy, 24, 24);
                if (i < plan.Count - 1) using (var s = new Pen(Color.FromArgb(fait ? 90 : 34, 255, 255, 255), 1.6f)) g.DrawLine(s, o.X + 12, o.Bottom + 5, o.X + 12, o.Bottom + 25);
                if (fait) { using (var b = new SolidBrush(Teintes.Vert)) g.FillEllipse(b, o); Verre.Symbole(g, "ok", Verre.Reduit(o, 5), Color.White, 2.2f); }
                else if (actuel && cours)
                {
                    zoneRoue = Verre.Reduit(o, -4);
                    using (var s = new Pen(Color.FromArgb(50, 255, 255, 255), 3)) g.DrawEllipse(s, Verre.Reduit(o, 2));
                    using (var s = new Pen(Teintes.Bleu, 3) { StartCap = LineCap.Round, EndCap = LineCap.Round }) g.DrawArc(s, Verre.Reduit(o, 2), (float)(chrono.Elapsed.TotalSeconds * 300 % 360), 100);
                }
                else if (actuel) { using (var b = new SolidBrush(c.Etat == "annule" ? Teintes.Orange : Teintes.Rouge)) g.FillEllipse(b, o); Verre.Symbole(g, c.Etat == "annule" ? "moins" : "attention", Verre.Reduit(o, 5), Color.White, 2.2f); }
                else using (var s = new Pen(Color.FromArgb(80, 255, 255, 255), 1.6f)) g.DrawEllipse(s, Verre.Reduit(o, 3));
                verre.Texte(g, plan[i] == "recherche" ? "Préparation" : Creation.NomPhase(plan[i], actuel), verre.Police(actuel ? "gras" : "normal", 14.5f), fait || actuel ? Teintes.Texte : Teintes.Tiers, new RectangleF(d.X + 64, yy - 1, d.Width - 84, 26), -1, 0);
                yy += 54;
            }
        }
        Creation finVue;

        // Tube de verre rempli d'un liquide lumineux, avec un reflet qui le parcourt
        void Barre(Graphics g, RectangleF r, float f)
        {
            using (var p = Verre.Forme(r, r.Height / 2)) using (var b = new SolidBrush(Color.FromArgb(96, 4, 8, 24))) g.FillPath(b, p);
            float w = Math.Max(r.Height - 6, (r.Width - 6) * Math.Max(0, Math.Min(1, f)));
            var q = new RectangleF(r.X + 3, r.Y + 3, w, r.Height - 6);
            using (var p = Verre.Forme(q, q.Height / 2))
            {
                using (var b = new LinearGradientBrush(new RectangleF(r.X, r.Y, r.Width, r.Height), Color.FromArgb(70, 120, 255), Color.FromArgb(60, 226, 240), 0f)) g.FillPath(b, p);
                var avant = g.Save(); g.SetClip(p, CombineMode.Intersect);
                float t = (float)(chrono.Elapsed.TotalSeconds * 0.42 % 1), cx = q.X - 90 + (q.Width + 180) * t;
                using (var b = new LinearGradientBrush(new RectangleF(cx - 81, q.Y, 162, q.Height), Color.White, Color.White, 0f))
                {
                    b.InterpolationColors = new ColorBlend { Colors = new[] { Color.FromArgb(0, 255, 255, 255), Color.FromArgb(150, 255, 255, 255), Color.FromArgb(0, 255, 255, 255) }, Positions = new[] { 0f, .5f, 1f } };
                    g.FillRectangle(b, cx - 80, q.Y, 160, q.Height);
                }
                g.Restore(avant);
                using (var b = new LinearGradientBrush(new RectangleF(q.X, q.Y - 1, q.Width, q.Height / 2 + 2), Color.FromArgb(150, 255, 255, 255), Color.FromArgb(10, 255, 255, 255), 90f))
                using (var h = Verre.Forme(new RectangleF(q.X + 5, q.Y + 1.5f, Math.Max(4, q.Width - 10), q.Height * 0.36f), q.Height / 5)) g.FillPath(b, h);
            }
            verre.Bord(g, r, r.Height / 2, 0.6f);
        }

        // ================================================================== Token GitHub
        string tokenTexte = "Token GitHub"; Color tokenCouleur = Teintes.Tiers; bool tokenRefuse;

        void EtatToken(string token, int code)
        {
            tokenRefuse = token != "" && (code == 401 || code == 403 || code == 404);
            tokenTexte = token == "" ? "Ajouter le token" : tokenRefuse ? "Token refusé" : code == 200 ? "Token GitHub OK" : "Token enregistré";
            tokenCouleur = token == "" ? Teintes.Orange : tokenRefuse ? Teintes.Rouge : code == 200 ? Teintes.Vert : Teintes.Tiers;
            Invalidate();
        }
        void VerifierToken() { Fil(() => { var token = Outils.LireToken(); int code = token == "" ? 0 : Outils.TesterToken(token); Ici(() => EtatToken(token, code)); }); }

        // suite : ouverte par « Créer la clé », avec « Continuer sans »
        void FeuilleToken(Action suite)
        {
            string etat = ""; var couleur = Teintes.Orange; bool occupe = false; Feuille f = null;
            champToken.Text = "";
            try { var copie = Clipboard.GetText().Trim(); if (Regex.IsMatch(copie, @"^(github_pat_|ghp_)\w+$")) { champToken.Text = copie; etat = "Token repris de ce que vous avez copié."; couleur = Teintes.Vert; } } catch { }
            if (etat == "" && tokenRefuse) etat = "Le token enregistré n'est plus accepté par GitHub (expiré ou supprimé).";
            Action valider = () =>
            {
                var token = champToken.Text.Trim();
                if (occupe) return;
                if (token == "") { etat = "Collez d'abord le token."; couleur = Teintes.Orange; Invalidate(); return; }
                occupe = true; etat = "Vérification sur GitHub…"; couleur = Teintes.Second; Invalidate();
                Fil(() =>
                {
                    int code = Outils.TesterToken(token);
                    Ici(() =>
                    {
                        if (feuille != f || feuilleFermee) return;
                        occupe = false; couleur = Teintes.Rouge;
                        if (code == 200)
                        {
                            try { Outils.EnregistrerToken(token); } catch (Exception x) { etat = "Enregistrement impossible : " + x.Message; Invalidate(); return; }
                            EtatToken(token, code); champToken.Text = "";
                            if (suite != null) suite(); else Fermer();
                            return;
                        }
                        etat = code == 401 ? "Token refusé par GitHub : mal copié, expiré ou supprimé."
                            : code == 403 || code == 404 ? "Ce token n'a pas accès au dépôt privé cle-win11-mcie-prive, ou config-prive.ini n'y est pas."
                            : "GitHub ne répond pas. Vérifiez la connexion Internet et réessayez.";
                        Invalidate();
                    });
                });
            };
            f = new Feuille
            {
                Largeur = 520, Hauteur = 306, Entree = valider,
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60;
                    verre.Texte(g, "Token GitHub", verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 26, w, 30));
                    verre.Texte(g, "Collez le token donné par MCIE. Il sert à récupérer le mot de passe MCIE07, Bitdefender et AnyDesk. À faire une seule fois sur ce PC.", verre.Police("normal", 14), Teintes.Second, new RectangleF(x, r.Y + 60, w, 42), -1, -1, true);
                    var c = new RectangleF(x, r.Y + 116, w, 46);
                    using (var p = Verre.Forme(c, 15)) using (var b = new SolidBrush(champToken.BackColor)) g.FillPath(b, p);
                    verre.Bord(g, c, 15, 0.5f);
                    verre.Texte(g, etat, verre.Police("normal", 13), couleur, new RectangleF(x, r.Y + 172, w, 40), -1, -1, true);
                    Bouton(g, "t-annuler", new RectangleF(x, r.Bottom - 70, 150, 42), suite != null ? "Continuer sans" : "Annuler", "verre", () => { if (suite != null) suite(); else Echapper(); });
                    Bouton(g, "t-ok", new RectangleF(x + 162, r.Bottom - 70, w - 162, 42), "Enregistrer", "accent", valider, !occupe, 15);
                    if (!champToken.Visible && !feuilleFermee && ouverture.X > 0.97)
                    {
                        champToken.SetBounds(P(c.X + 16), P(c.Y + c.Height / 2) - champToken.PreferredHeight / 2, P(c.Width - 32), champToken.PreferredHeight);
                        Ici(() => { if (feuille == f && !feuilleFermee) { champToken.Visible = true; champToken.Focus(); } });
                    }
                }
            };
            Ouvrir(f);
        }

        // ================================================================== Configuration GitHub et cle branchee
        void Actualiser()
        {
            if (gitOccupe) return;
            gitValeur = "Vérification…"; gitCouleur = Teintes.Tiers; gitDetail = ""; gitAction = false;
            cleValeur = "Recherche…"; cleCouleur = Teintes.Tiers; cleDetail = ""; Invalidate();
            Fil(() =>
            {
                string gv, gd; Color gc; bool retard = false; string head = null;
                if (!Outils.EstDepot(Outils.Repo)) Outils.Repo = Outils.TrouverDepot();
                if (Outils.Repo == null) { retard = true; gv = "À télécharger"; gc = Teintes.Orange; gd = "Première utilisation : récupérez la configuration MCIE."; }
                else
                {
                    head = Outils.Git("rev-parse --short HEAD");
                    int code; Outils.Git("fetch --quiet origin main", 30000, out code);
                    var derriere = code == 0 ? Outils.Git("rev-list --count HEAD..origin/main") : null;
                    var date = Outils.Git("log -1 --format=%cd --date=format:%d/%m/%Y HEAD");
                    if (code != 0) { gv = "Hors ligne"; gc = Teintes.Orange; gd = "GitHub ne répond pas. Version de ce PC : " + date + "."; }
                    else if (derriere == "0") { gv = "À jour"; gc = Teintes.Vert; gd = "Dernière modification le " + date + "."; }
                    else { retard = true; gv = derriere + (derriere == "1" ? " nouveauté" : " nouveautés"); gc = Teintes.Orange; gd = "Elles seront prises à la prochaine création."; }
                }
                string cv, cd, v; Color cc;
                var lecteur = Outils.TrouverCle(out v); int build = Outils.BuildDe(v);
                if (lecteur == null) { cv = "Aucune clé MCIE"; cc = Teintes.Tiers; cd = "Branchez une clé pour la vérifier."; }
                else
                {
                    var mDate = Regex.Match(v, @"le (\d{2}/\d{2}/\d{4})"); var mCommit = Regex.Match(v, @"commit ([0-9a-f]{7,})"); var mEdition = Regex.Match(v, @"Edition : (\w+)");
                    string nb = null;
                    if (mCommit.Success && head != null) nb = mCommit.Groups[1].Value.StartsWith(head) || head.StartsWith(mCommit.Groups[1].Value) ? "0" : Outils.Git("rev-list --count " + mCommit.Groups[1].Value + "..HEAD");
                    cv = (nb == "0" ? "À jour" : "À refaire") + "  ·  " + lecteur; cc = nb == "0" ? Teintes.Vert : Teintes.Orange;
                    cd = "Windows 11 " + (mEdition.Success ? mEdition.Groups[1].Value : "Pro") + ", créée le " + (mDate.Success ? mDate.Groups[1].Value : "?") + (nb == "0" ? "." : nb != null ? ". " + nb + " modification(s) depuis." : ".");
                }
                Ici(() => { if (!gitOccupe) { gitValeur = gv; gitCouleur = gc; gitDetail = gd; gitAction = retard; } cleValeur = cv; cleCouleur = cc; cleDetail = cd; buildCle = build; EtatVersions(); Invalidate(); });
            });
        }

        void Occupe(string valeur, string detail) { gitOccupe = true; gitValeur = valeur; gitCouleur = Teintes.Bleu; gitDetail = detail; Invalidate(); }
        void EchecGit(string sortie) { gitOccupe = false; gitAction = true; gitValeur = "Échec"; gitCouleur = Teintes.Rouge; gitDetail = sortie.Length > 110 ? sortie.Substring(0, 110) + "…" : sortie; Invalidate(); }

        // Premier lancement : telecharge la configuration (git clone)
        void TelechargerDepot()
        {
            var cible = Outils.DossierParDefaut;
            Occupe("Téléchargement…", "Récupération de la configuration sur GitHub.");
            Fil(() =>
            {
                int code; string sortie;
                if (Directory.Exists(cible) && Directory.EnumerateFileSystemEntries(cible).Any()) { code = -1; sortie = "Le dossier " + cible + " existe déjà et n'est pas vide."; }
                else sortie = Outils.Git("clone " + Outils.UrlDepot + " \"" + cible + "\"", 900000, out code, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), true);
                Ici(() =>
                {
                    if (code == 0 && Outils.EstDepot(cible)) { Outils.Enregistrer(cible); gitOccupe = false; Actualiser(); MesurerFichiers(); return; }
                    EchecGit(sortie);
                    if (code == -2) Message("Git est nécessaire", "Git n'est pas installé sur ce PC. Il sert à récupérer la configuration MCIE. Installez-le, puis rouvrez ce logiciel.", "Télécharger Git", () => Outils.Ouvrir("https://git-scm.com/download/win"), "Plus tard");
                });
            });
        }

        void ChoisirDepot()
        {
            if (creation != null && creation.Etat == "encours") return;
            using (var dlg = new FolderBrowserDialog { Description = "Choisissez le dossier de la configuration (celui qui contient CREER-CLE.bat)." })
            {
                if (Outils.Repo != null) dlg.SelectedPath = Outils.Repo;
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                if (!Outils.EstDepot(dlg.SelectedPath)) { Message("Dossier incorrect", "Ce dossier ne contient pas la configuration MCIE (CREER-CLE.bat et la copie GitHub).", "OK", null); return; }
                Outils.Enregistrer(dlg.SelectedPath); Actualiser(); MesurerFichiers();
            }
        }

        // git pull. Si cet outil est lance depuis le depot lui-meme, Windows empeche d'ecraser l'exe ouvert : il est renomme avant.
        void MettreAJourGit()
        {
            if (Outils.Repo == null) { TelechargerDepot(); return; }
            Occupe("Mise à jour…", "Récupération de la configuration sur GitHub.");
            Fil(() =>
            {
                var exe = Assembly.GetExecutingAssembly().Location; var ancien = Path.ChangeExtension(exe, ".old.exe");
                string outil; Outils.VersionOutilDepot(out outil);
                bool renomme = false;
                if (MemeFichier(outil)) try { if (File.Exists(ancien)) File.Delete(ancien); File.Move(exe, ancien); renomme = true; } catch { }
                int code; var sortie = Outils.Git("pull --ff-only origin main", 120000, out code);
                if (code != 0)
                {   // historique GitHub reecrit (copie locale divergente) : proposer de repartir de GitHub
                    int cf; Outils.Git("fetch --quiet origin main", 60000, out cf);
                    var avance = cf == 0 ? Outils.Git("rev-list --count origin/main..HEAD") : null;
                    if (avance != null && avance != "0" && Demander("Remplacer la configuration ?", "La configuration sur GitHub a été réorganisée et ne correspond plus à celle de ce PC. La remplacer par celle de GitHub ? Les fichiers déjà téléchargés sont gardés.", "Remplacer", "Annuler"))
                        sortie = Outils.Git("reset --hard origin/main", 120000, out code);
                }
                if (renomme && !File.Exists(exe)) { int c2; Outils.Git("checkout -- appli/MCIE-CLE.exe", 30000, out c2); if (!File.Exists(exe)) try { File.Move(ancien, exe); } catch { } }
                Ici(() => { if (code != 0) { EchecGit(sortie); return; } gitOccupe = false; Actualiser(); VerifierLogiciel(); });
            });
        }
        static bool MemeFichier(string chemin)
        {
            try { return string.Equals(Path.GetFullPath(chemin), Path.GetFullPath(Assembly.GetExecutingAssembly().Location), StringComparison.OrdinalIgnoreCase); } catch { return false; }
        }

        // ================================================================== Mise a jour du logiciel, versions de Windows
        void VerifierLogiciel() { Fil(() => { var v = Outils.VersionLogicielEnLigne(); Ici(() => { versionEnLigne = v; Invalidate(); }); }); }

        // Telecharge l'installateur depuis GitHub et le lance en mode silencieux : il ferme l'outil, le remplace et le relance
        void MettreAJourLogiciel()
        {
            majEnCours = true; Invalidate();
            Fil(() =>
            {
                string f = null, erreur = null;
                try { f = Outils.TelechargerInstallateur(); } catch (Exception x) { erreur = x.Message; }
                Ici(() =>
                {
                    if (erreur == null) try { Process.Start(f, "/S"); Close(); return; } catch (Exception x) { erreur = x.Message; }
                    majEnCours = false; Message("Mise à jour impossible", erreur, "OK", null);
                });
            });
        }

        void ChargerVersions()
        {
            Fil(() =>
            {
                List<VersionWindows> v = null;
                try { v = Outils.VersionsMicrosoft(); } catch { }
                Ici(() => { versions = v != null && v.Count > 0 ? v : null; EtatVersions(); Invalidate(); });
            });
            versionsEtat = "Recherche chez Microsoft…";
        }
        void EtatVersions()
        {
            versionsCouleur = Teintes.Second;
            if (versions == null) { versionsEtat = "Les versions s'affichent quand Microsoft répond."; return; }
            var d = versions.FirstOrDefault(x => x.Nom.EndsWith("H2")) ?? versions[0];   // les versions « H1 » recentes sont reservees aux nouveaux PC
            if (buildCle == 0) versionsEtat = "La plus récente est la " + d.Nom + ", sortie le " + d.Sortie.ToString("d MMMM yyyy", fr) + ".";
            else if (d.Build > buildCle) { versionsEtat = "La " + d.Nom + " est disponible. La clé branchée contient une version plus ancienne : refaites-la."; versionsCouleur = Teintes.Orange; }
            else { versionsEtat = "La clé branchée contient la dernière version (" + d.Nom + ")."; versionsCouleur = Teintes.Vert; }
        }
    }
}
