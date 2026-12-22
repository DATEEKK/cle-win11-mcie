// Socle des fenetres « Liquid Glass » de MCIE : dessin, souris, clavier, animations, champs de saisie, feuilles et listes.
// Utilise par le logiciel MCIE-CLE (tools\app\Fenetre.cs) et par l'outil d'aide des PC clients (tools\aide\Aide.cs).
// Chaque dessin redeclare ses zones cliquables (Bouton, Interrupteur...) : les seuls controles Windows sont les champs de texte.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Globalization;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace Mcie
{
    abstract class FenetreVerre : Form
    {
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);
        [DllImport("user32.dll")] static extern bool ReleaseCapture();
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);

        protected readonly int L, H;                   // taille en unites logiques
        protected float e = 1f;                        // echelle du dessin : celle de l'ecran, plus grande si la fenetre est agrandie
        Size taille; int ox, oy;                       // taille dessinee et place de la page dedans (centree), en pixels
        float LC { get { return taille.Width / e; } }  // largeur et hauteur de toute la fenetre, en unites logiques
        float HC { get { return taille.Height / e; } }
        protected Verre verre;
        protected Image logo;
        protected class Zone { public string Id; public RectangleF R; public Action Clic; }
        protected List<Zone> zones = new List<Zone>();
        readonly Dictionary<string, Ressort> ressorts = new Dictionary<string, Ressort>();
        protected string survol = "", appui = "", focus = "";
        RectangleF clip;
        readonly System.Windows.Forms.Timer horloge = new System.Windows.Forms.Timer();
        protected readonly Stopwatch chrono = Stopwatch.StartNew();
        double dernierTic;

        protected string page = "accueil"; protected string[] ordre = { "accueil" };
        Bitmap coucheAvant, coucheApres;               // changement de page
        readonly Ressort passage = new Ressort(1, 130, 23);
        int sens = 1;

        protected class Feuille { public float Largeur, Hauteur; public Action<Graphics, RectangleF> Dessin; public Action Entree, Echap; public Action<int> Molette = null; }   // Molette : pixels a descendre
        protected Feuille feuille; protected bool feuilleFermee;   // fenetre de dialogue en verre, au-dessus de la page floutee
        readonly Ressort ouverture = new Ressort(0, 210, 25);
        Bitmap pageNette, pageFloue;

        protected abstract void Page(Graphics g);
        protected virtual bool Vivre(bool tout) { return false; }          // animation permanente de la page (barre, roue) ; vrai tant qu'elle dure
        protected virtual bool FondMobile { get { return true; } }         // le fond suit un peu la souris
        protected virtual bool Touche(Keys k) { return false; }            // raccourcis propres a la fenetre
        protected bool EnTransition { get { return feuille != null || coucheAvant != null; } }

        protected FenetreVerre(int largeur, int hauteur, string titre)
        {
            L = largeur; H = hauteur; clip = new RectangleF(0, 0, L, H);
            Text = titre;
            using (var g = CreateGraphics()) e = g.DpiX / 96f;
            var test = Environment.GetEnvironmentVariable("MCIE_ECHELLE_TEST"); if (!string.IsNullOrEmpty(test)) e = float.Parse(test, CultureInfo.InvariantCulture);
            echelleEcran = e;
            // petit ecran avec une grande echelle : la fenetre est reduite pour tenir entierement
            var ecran = Screen.PrimaryScreen.WorkingArea;
            e = Math.Min(e, Math.Min(ecran.Width / (L + 10f), ecran.Height / (H + 10f)));
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = taille = new Size(P(L), P(H)); MinimumSize = new Size(P(L * .6), P(H * .6));
            BackColor = Color.FromArgb(14, 18, 42);
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
            try { Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("logo.png")) if (s != null) logo = Image.FromStream(s);
            verre = new Verre(e, L, H);
            Controls.Add(ancre);
            horloge.Interval = 15; horloge.Tick += delegate { Tic(); };
        }

        // ------------------------------------------------------------------ Resolution et echelle de l'ecran
        // La fenetre garde la meme taille apparente en passant d'un ecran a l'autre, et reste entiere si la resolution baisse.
        float echelleEcran;     // echelle Windows de l'ecran ou est la fenetre
        void Echelle(float nouvelle, Rectangle voulu)
        {
            if (nouvelle < 0.5f || nouvelle > 8) return;
            echelleEcran = nouvelle; var z = Screen.FromRectangle(voulu).WorkingArea;
            float mini = Math.Min(nouvelle, Math.Min(z.Width / (L + 10f), z.Height / (H + 10f))) * .6f;
            MinimumSize = new Size((int)(L * mini), (int)(H * mini));
            if (WindowState != FormWindowState.Normal) return;
            Bounds = enDeplacement ? voulu : Tenir(voulu, z);       // pendant un deplacement a la souris, la place est celle de Windows
        }
        static Rectangle Tenir(Rectangle r, Rectangle z)
        {
            float k = Math.Min(1, Math.Min(z.Width / (float)r.Width, z.Height / (float)r.Height));
            int w = (int)(r.Width * k), h = (int)(r.Height * k);
            return new Rectangle(Math.Max(z.Left, Math.Min(r.X, z.Right - w)), Math.Max(z.Top, Math.Min(r.Y, z.Bottom - h)), w, h);
        }
        void ResolutionChangee(object o, EventArgs a) { try { if (IsHandleCreated) BeginInvoke((Action)Recaler); } catch { } }
        void Recaler()
        {
            if (IsDisposed || WindowState == FormWindowState.Minimized) return;
            if (WindowState == FormWindowState.Maximized) { WindowState = FormWindowState.Normal; Echelle(echelleEcran, Bounds); ZoneAgrandie(); WindowState = FormWindowState.Maximized; return; }
            var z = Screen.FromHandle(Handle).WorkingArea; if (z.Width < 100 || z.Height < 100) return;
            Echelle(echelleEcran, Bounds); ZoneAgrandie();
        }
        protected override void OnFormClosed(FormClosedEventArgs a) { Microsoft.Win32.SystemEvents.DisplaySettingsChanged -= ResolutionChangee; base.OnFormClosed(a); }

        protected int P(double v) { return (int)Math.Round(v * e); }
        protected Rectangle Px(RectangleF r) { return Rectangle.FromLTRB(ox + (int)Math.Floor(r.Left * e) - 1, oy + (int)Math.Floor(r.Top * e) - 1, ox + (int)Math.Ceiling(r.Right * e) + 1, oy + (int)Math.Ceiling(r.Bottom * e) + 1); }

        protected override CreateParams CreateParams
        {
            get { var c = base.CreateParams; c.Style |= 0x20000 | 0x10000 | 0x80000; c.ClassStyle |= 0x20000; return c; }   // reductible et agrandissable depuis la barre des taches, ombre portee
        }
        protected override void OnHandleCreated(EventArgs a)
        {
            base.OnHandleCreated(a);
            int v = 1, rond = 2, bord = 0x5A4638;
            try { DwmSetWindowAttribute(Handle, 20, ref v, 4); DwmSetWindowAttribute(Handle, 33, ref rond, 4); DwmSetWindowAttribute(Handle, 34, ref bord, 4); } catch { }   // Windows 11 : coins arrondis
        }

        // ------------------------------------------------------------------ Animations
        protected Ressort R(string id, double depart = 0, double raideur = 320, double frein = 27)
        {
            Ressort r;
            if (!ressorts.TryGetValue(id, out r)) ressorts[id] = r = new Ressort(depart, raideur, frein);
            return r;
        }
        protected double Vers(string id, double cible, double raideur = 320, double frein = 27)
        {
            var r = R(id, cible, raideur, frein);
            if (r.Cible != cible) { r.Cible = cible; Animer(); }
            return r.X;
        }
        protected void Animer() { if (!horloge.Enabled && WindowState != FormWindowState.Minimized) { dernierTic = chrono.Elapsed.TotalSeconds; horloge.Start(); } }

        void Tic()
        {
            double t = chrono.Elapsed.TotalSeconds, dt = Math.Min(0.04, t - dernierTic); dernierTic = t;
            bool tout = false, local = false;
            foreach (var r in ressorts) if (r.Value.Bouge || r.Value.X != r.Value.Cible)
            {
                r.Value.Avancer(dt);
                var zone = r.Key.Substring(r.Key.IndexOf(':') + 1);
                if (zone != "" && Rafraichir(zone)) local = true; else tout = true;   // bouton anime : seule sa zone est redessinee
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

            bool vit = Vivre(tout || local);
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
        protected static void Liberer(ref Bitmap b) { if (b != null) { b.Dispose(); b = null; } }

        float cibleX, cibleY;

        // ------------------------------------------------------------------ Dessin
        void Regler(Graphics g)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBilinear; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.TranslateTransform(ox, oy); g.ScaleTransform(e, e);
        }
        protected override void OnPaint(PaintEventArgs a)
        {
            if (ClientSize.Width <= 1 || verre == null) return;   // fenetre reduite
            var g = a.Graphics;
            if (apercu != null) { g.InterpolationMode = InterpolationMode.Bilinear; g.DrawImage(apercu, new Rectangle(Point.Empty, ClientSize)); return; }   // bord de la fenetre en train d'etre tire
            clip = new RectangleF((a.ClipRectangle.X - ox) / e - 1, (a.ClipRectangle.Y - oy) / e - 1, a.ClipRectangle.Width / e + 2, a.ClipRectangle.Height / e + 2);
            zones = new List<Zone>(); dessines.Clear(); horsEcran = liste != null;
            Regler(g);
            Peindre(g);
            Commandes(g);
            horsEcran = false;
            if (ChampsAPlacer()) Ici(PlacerChamps);
        }
        void Peindre(Graphics g)
        {
            if (feuille != null && pageFloue != null)
            {
                float t = (float)Math.Max(0, Math.Min(1, ouverture.X));
                Poser(g, pageNette, 1, 0);
                Poser(g, pageFloue, t, 0);
                using (var b = new SolidBrush(Color.FromArgb((int)(90 * t), 4, 6, 18))) g.FillRectangle(b, -ox / e, -oy / e, LC, HC);
                var r = new RectangleF((L - feuille.Largeur) / 2, (H - feuille.Hauteur) / 2 + 6, feuille.Largeur, feuille.Hauteur);
                zones.Clear();
                float z = 0.90f + 0.10f * (float)ouverture.X;
                using (var couche = z > 0.999f && z < 1.001f ? null : new Bitmap(taille.Width, taille.Height, PixelFormat.Format32bppPArgb))
                {
                    if (couche == null) DessinerFeuille(g, r);
                    else
                    {
                        horsEcran = true;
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
            if (liste != null) DessinerListe(g);
        }
        void DessinerFeuille(Graphics g, RectangleF r)
        {
            verre.Plaque(g, r, 30, Teintes.A(26, Color.White), 128, true);
            feuille.Dessin(g, r);
        }
        void Poser(Graphics g, Bitmap b, float alpha, float dx)
        {
            if (b == null || alpha <= 0.004f) return;
            float x = dx - ox / e, y = -oy / e;
            var dest = new PointF[] { new PointF(x, y), new PointF(x + LC, y), new PointF(x, y + HC) };
            var src = new RectangleF(0, 0, b.Width, b.Height);
            // pose directement en pixels de l'ecran : meme taille et meme nettete quelle que soit l'echelle
            using (var m = g.Transform)
            {
                m.TransformPoints(dest); g.ResetTransform();
                if (alpha >= 0.996f) g.DrawImage(b, new RectangleF(dest[0].X, dest[0].Y, dest[1].X - dest[0].X, dest[2].Y - dest[0].Y), src, GraphicsUnit.Pixel);
                else using (var ia = new ImageAttributes()) { ia.SetColorMatrix(new ColorMatrix { Matrix33 = alpha }); g.DrawImage(b, dest, src, GraphicsUnit.Pixel, ia); }
                g.Transform = m;
            }
        }
        Bitmap Couche(bool avecFond)
        {
            var b = new Bitmap(taille.Width, taille.Height, PixelFormat.Format32bppPArgb);
            var z = zones; var c = clip; bool h = horsEcran; horsEcran = true; zones = new List<Zone>(); clip = new RectangleF(-ox / e, -oy / e, LC, HC);
            using (var g = Graphics.FromImage(b)) { Regler(g); if (avecFond) verre.Fond(g, clip); Page(g); }
            zones = z; clip = c; horsEcran = h;
            return b;
        }
        protected bool Vu(RectangleF r) { return clip.IntersectsWith(new RectangleF(r.X - 28, r.Y - 28, r.Width + 56, r.Height + 66)); }

        protected void Aller(string p)
        {
            if (p == page) return;
            Liberer(ref coucheAvant); Liberer(ref coucheApres);
            sens = Array.IndexOf(ordre, p) > Array.IndexOf(ordre, page) ? 1 : -1;
            if (feuille != null) { Fermer(); page = p; Invalidate(); if (pageNette != null) { Liberer(ref pageNette); Liberer(ref pageFloue); pageNette = Couche(true); pageFloue = Verre.Flouter(pageNette, P(15), 1f, 0f); } return; }
            coucheAvant = Couche(false); page = p; survol = focus = ""; coucheApres = Couche(false);
            passage.X = 0; passage.V = 0; passage.Cible = 1; Animer(); Invalidate();
        }

        protected void Ouvrir(Feuille f)
        {
            Liberer(ref coucheAvant); Liberer(ref coucheApres); passage.X = passage.Cible = 1;
            if (feuille == null || pageFloue == null) { survol = ""; pageNette = Couche(true); pageFloue = Verre.Flouter(pageNette, P(15), 1f, 0f); ouverture.X = 0; }
            feuille = f; feuilleFermee = false; focus = ""; liste = null; CacherChamps();
            ouverture.V = 0; ouverture.Cible = 1; Animer(); Invalidate();
        }
        protected void Fermer() { if (feuille == null || feuilleFermee) return; CacherChamps(); feuilleFermee = true; ouverture.Cible = 0; Animer(); Invalidate(); }
        protected void Echapper() { if (liste != null) { liste = null; Invalidate(); return; } if (feuille == null || feuilleFermee) return; var a = feuille.Echap; Fermer(); if (a != null) a(); }

        // Message en verre, a la place des boites de dialogue Windows. echapFerme : Echap ferme seulement, sans l'action du second bouton
        protected void Message(string titre, string texte, string principal, Action ok, string second = null, Action non = null, string style = "accent", bool echapFerme = false)
        {
            float haut;
            using (var g = CreateGraphics()) { Regler(g); haut = verre.Mesure(g, texte, verre.Police("normal", 14), 400).Height; }
            Action valider = () => { Fermer(); if (ok != null) ok(); };
            Ouvrir(new Feuille
            {
                Largeur = 460, Hauteur = 150 + Math.Min(320, haut + 6), Entree = valider, Echap = echapFerme ? null : second == null ? ok : non,
                Dessin = (g, r) =>
                {
                    verre.Texte(g, titre, verre.Police("gras", 19), Teintes.Texte, new RectangleF(r.X + 30, r.Y + 26, r.Width - 60, 28));
                    verre.Texte(g, texte, verre.Police("normal", 14), Teintes.Second, new RectangleF(r.X + 30, r.Y + 62, 400, r.Height - 134), -1, -1, true);
                    float x = r.Right - 30 - 180;
                    Bouton(g, "msg-ok", new RectangleF(second == null ? r.X + 30 : x, r.Bottom - 64, second == null ? r.Width - 60 : 180, 40), principal, style, valider);
                    if (second != null) Bouton(g, "msg-non", new RectangleF(x - 192, r.Bottom - 64, 180, 40), second, "verre", () => { Fermer(); if (non != null) non(); });
                }
            });
        }
        // Question posee depuis un autre fil : attend la reponse
        protected bool Demander(string titre, string texte, string oui, string non)
        {
            var fini = new ManualResetEvent(false); bool rep = false;
            BeginInvoke((Action)(() => Message(titre, texte, oui, () => { rep = true; fini.Set(); }, non, () => fini.Set())));
            fini.WaitOne();
            return rep;
        }

        // ------------------------------------------------------------------ Elements
        protected void Bouton(Graphics g, string id, RectangleF r, string texte, string style, Action clic, bool actif = true, float taille = 14)
        {
            if (actif) zones.Add(new Zone { Id = id, R = r, Clic = clic });
            float s = (float)Vers("s:" + id, actif && survol == id ? 1 : 0, 260, 30), a = (float)Vers("a:" + id, actif && appui == id && survol == id ? 1 : 0, 520, 30);
            if (!Vu(r)) return;
            verre.Bouton(g, r, texte, style, s, a, actif, focus == id, taille);
        }

        // Lien discret, sans cadre
        protected void Lien(Graphics g, string id, RectangleF r, string texte, Color c, Action clic, int h = -1, float taille = 12)
        {
            zones.Add(new Zone { Id = id, R = r, Clic = clic });
            float s = (float)Vers("s:" + id, survol == id || focus == id ? 1 : 0, 260, 30);
            if (Vu(r)) verre.Texte(g, texte, verre.Police("normal", taille), Color.FromArgb(c.R + (int)((255 - c.R) * s * .8f) & 255, c.G + (int)((255 - c.G) * s * .8f) & 255, c.B + (int)((255 - c.B) * s * .8f) & 255), r, h, 0);
        }

        // Interrupteur facon iOS
        protected void Interrupteur(Graphics g, string id, RectangleF zone, float x, float y, bool actif, bool verrouille, Action clic)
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
        protected void Segments(Graphics g, string id, RectangleF r, string[] noms, int choix, Action<int> clic)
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
        Zone Sous(Point p) { var q = new PointF((p.X - ox) / e, (p.Y - oy) / e); return zones.LastOrDefault(z => z.R.Contains(q)); }
        protected override void OnMouseMove(MouseEventArgs a)
        {
            base.OnMouseMove(a);
            cibleX = ((float)a.X / taille.Width - 0.5f) * 20; cibleY = ((float)a.Y / taille.Height - 0.5f) * 14;
            if (feuille != null || !FondMobile) { cibleX = verre.DecalX; cibleY = verre.DecalY; }
            var z = Sous(a.Location); var id = z == null ? "" : z.Id;
            if (id != survol) { if (!Rafraichir(survol) | !Rafraichir(id)) Invalidate(); survol = id; Cursor = z == null ? Cursors.Default : Cursors.Hand; }
            Animer();
        }
        protected override void OnMouseWheel(MouseEventArgs a) { base.OnMouseWheel(a); if (feuille != null && !feuilleFermee && feuille.Molette != null) feuille.Molette(-a.Delta * 2 / 3); }
        protected override void OnMouseLeave(EventArgs a) { base.OnMouseLeave(a); if (survol != "") { if (!Rafraichir(survol)) Invalidate(); survol = ""; } }
        protected override void OnMouseDown(MouseEventArgs a)
        {
            base.OnMouseDown(a);
            if (a.Button != MouseButtons.Left) return;
            var z = Sous(a.Location);
            if (focus != "") { focus = ""; Invalidate(); }
            LacherChamp();
            if (z != null) { appui = z.Id; Invalidate(); return; }
            if ((a.Y - oy) / e >= 118) return;
            if (a.Clicks == 2) Basculer();                    // double-clic en haut : agrandir, comme sur Windows
            else { try { ReleaseCapture(); SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); } catch { } }   // deplacer la fenetre par le haut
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
            if (Touche(k)) return true;
            if (feuille != null && !feuilleFermee && feuille.Molette != null && liste == null)
            {
                int d = k == Keys.Down ? 60 : k == Keys.Up ? -60 : k == Keys.PageDown ? 300 : k == Keys.PageUp ? -300 : k == Keys.End ? 100000 : k == Keys.Home ? -100000 : 0;
                if (d != 0) { feuille.Molette(d); return true; }
            }
            if (liste != null && (k == Keys.Down || k == Keys.Up))
            {
                int n = liste.Choix.Length, i = focus.StartsWith("choix-") ? int.Parse(focus.Substring(6)) : k == Keys.Down ? -1 : n;
                focus = "choix-" + (i + (k == Keys.Down ? 1 : -1) + n) % n; Invalidate(); return true;
            }
            var actif = champs.FirstOrDefault(c => c.Value.Focused).Key;
            bool tab = k == Keys.Tab || k == (Keys.Tab | Keys.Shift);
            if (actif != null && !tab) return base.ProcessCmdKey(ref m, k);
            if (k == Keys.Escape && (feuille != null || liste != null)) { Echapper(); return true; }
            if (tab && zones.Count > 0) { Avancer(actif, k == Keys.Tab ? 1 : -1); return true; }
            if (k == Keys.Enter || k == Keys.Space)
            {
                var z = zones.FirstOrDefault(x => x.Id == focus);
                if (z != null && z.Clic != null) { z.Clic(); return true; }
                if (k == Keys.Enter && feuille != null && !feuilleFermee && feuille.Entree != null) { feuille.Entree(); return true; }
            }
            return base.ProcessCmdKey(ref m, k);
        }
        // ------------------------------------------------------------------ Reduire, agrandir, fermer : comme sur Windows, en haut a droite
        void Commandes(Graphics g)
        {
            bool grand = WindowState == FormWindowState.Maximized;
            var l = new[] { new { Id = "reduire", A = (Action)(() => WindowState = FormWindowState.Minimized) }, new { Id = "agrandir", A = (Action)Basculer }, new { Id = "fermer", A = (Action)Close } };
            for (int i = 0; i < 3; i++)
            {
                var id = l[i].Id; var r = new RectangleF((taille.Width - ox) / e - 46 * (3 - i), -oy / e, 46, 34);
                zones.Add(new Zone { Id = id, R = r, Clic = l[i].A });
                float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id ? 1 : 0, 420, 40)));
                if (!Vu(r)) continue;
                var f = new RectangleF(r.X + 3, r.Y + 4, r.Width - 6, r.Height - 6);
                using (var p = Verre.Forme(f, 9))
                {
                    if (s > 0.01f) { using (var b = new SolidBrush(id == "fermer" ? Color.FromArgb((int)(235 * s), 226, 48, 52) : Color.FromArgb((int)(46 * s), 255, 255, 255))) g.FillPath(b, p); verre.Bord(g, f, 9, 0.5f * s); }
                    if (focus == id) using (var t = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t, p);
                }
                float x = f.X + f.Width / 2, y = f.Y + f.Height / 2;
                using (var t = new Pen(Color.FromArgb(235, 255, 255, 255), 1.3f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
                {
                    if (id == "reduire") g.DrawLine(t, x - 5, y, x + 5, y);
                    else if (id == "fermer") { g.DrawLine(t, x - 4.8f, y - 4.8f, x + 4.8f, y + 4.8f); g.DrawLine(t, x + 4.8f, y - 4.8f, x - 4.8f, y + 4.8f); }
                    else if (!grand) using (var c = Verre.Forme(new RectangleF(x - 5, y - 5, 10, 10), 2)) g.DrawPath(t, c);
                    else { using (var c = Verre.Forme(new RectangleF(x - 5.5f, y - 2.5f, 8, 8), 2)) g.DrawPath(t, c); g.DrawLines(t, new[] { new PointF(x - 2.5f, y - 5.5f), new PointF(x + 5.5f, y - 5.5f), new PointF(x + 5.5f, y + 2.5f) }); }
                }
            }
        }
        protected void Basculer() { ZoneAgrandie(); WindowState = WindowState == FormWindowState.Maximized ? FormWindowState.Normal : FormWindowState.Maximized; }
        // Agrandie, la fenetre laisse la barre des taches visible
        void ZoneAgrandie() { if (!IsHandleCreated) return; var s = Screen.FromHandle(Handle); MaximizedBounds = new Rectangle(s.WorkingArea.X - s.Bounds.X, s.WorkingArea.Y - s.Bounds.Y, s.WorkingArea.Width, s.WorkingArea.Height); }
        protected override void OnMove(EventArgs a) { base.OnMove(a); if (WindowState == FormWindowState.Normal) ZoneAgrandie(); }
        // CreateGraphics (constructeur) cree la fenetre avant que StartPosition soit connu : Windows la posait en cascade, et elle depassait des petits ecrans
        protected override void OnLoad(EventArgs a)
        {
            base.OnLoad(a);
            if (StartPosition != FormStartPosition.CenterScreen || WindowState != FormWindowState.Normal) return;
            var z = Screen.FromPoint(Cursor.Position).WorkingArea;
            Location = new Point(z.X + Math.Max(0, (z.Width - Width) / 2), z.Y + Math.Max(0, (z.Height - Height) / 2));
        }
        protected override void OnShown(EventArgs a)
        {
            base.OnShown(a);
            // ouverte sur un second ecran d'une autre echelle que l'ecran principal
            float s = Ecrans.Echelle(Handle); var z = Screen.FromHandle(Handle).WorkingArea;
            if (s > 0 && Math.Abs(s - echelleEcran) > 0.01f && string.IsNullOrEmpty(Environment.GetEnvironmentVariable("MCIE_ECHELLE_TEST")))
            {
                float k = Math.Min(s, Math.Min(z.Width / (L + 10f), z.Height / (H + 10f))); int w = (int)(L * k), h = (int)(H * k);
                Echelle(s, new Rectangle(z.X + (z.Width - w) / 2, z.Y + (z.Height - h) / 2, w, h));
            }
            ZoneAgrandie();
            Microsoft.Win32.SystemEvents.DisplaySettingsChanged += ResolutionChangee;
        }

        // La page garde ses proportions et remplit la fenetre au mieux. Pendant que le bord est tire, une image de la fenetre est etiree ;
        // tout est redessine net une fois la souris relachee.
        bool enDeplacement; Bitmap apercu;
        protected override void OnResize(EventArgs a)
        {
            base.OnResize(a);
            if (verre == null || WindowState == FormWindowState.Minimized || ClientSize.Width <= 1) return;
            if (ClientSize == taille) { Animer(); return; }
            if (!enDeplacement) { Adapter(); return; }
            if (apercu == null) { apercu = new Bitmap(taille.Width, taille.Height, PixelFormat.Format32bppPArgb); horsEcran = true; clip = new RectangleF(-ox / e, -oy / e, LC, HC); using (var g = Graphics.FromImage(apercu)) { Regler(g); Peindre(g); Commandes(g); } horsEcran = false; CacherChamps(); }
            Invalidate();
        }
        void Adapter()
        {
            Liberer(ref apercu);
            if (ClientSize != taille)
            {
                taille = ClientSize; float avant = e, dx = verre.DecalX, dy = verre.DecalY;
                e = Math.Min(taille.Width / (float)L, taille.Height / (float)H);
                ox = (int)Math.Round((taille.Width - L * e) / 2); oy = (int)Math.Round((taille.Height - H * e) / 2);
                verre.Dispose(); verre = new Verre(e, (int)Math.Ceiling(LC), (int)Math.Ceiling(HC)) { OX = ox, OY = oy, DecalX = dx, DecalY = dy };
                if (e != avant) foreach (var c in champs.Values) { var f = c.Font; c.Font = new Font("Segoe UI", 15f * e, GraphicsUnit.Pixel); f.Dispose(); }
                Liberer(ref coucheAvant); Liberer(ref coucheApres); passage.X = passage.Cible = 1; passage.V = 0;
                if (feuille != null) { Liberer(ref pageNette); Liberer(ref pageFloue); pageNette = Couche(true); pageFloue = Verre.Flouter(pageNette, P(15), 1f, 0f); }
                Arrondir();
            }
            Animer(); Invalidate();
        }
        void Arrondir() { try { int rond = WindowState == FormWindowState.Maximized ? 1 : 2; DwmSetWindowAttribute(Handle, 33, ref rond, 4); } catch { } }
        protected override void WndProc(ref System.Windows.Forms.Message m)
        {
            if (m.Msg == 0x231) enDeplacement = true;
            base.WndProc(ref m);
            if (m.Msg == 0x2E0 && verre != null)        // passee sur un ecran d'une autre echelle, ou echelle changee dans Windows
            {
                var r = new int[4]; Marshal.Copy(m.LParam, r, 0, 4);
                Echelle((m.WParam.ToInt64() & 0xFFFF) / 96f, Rectangle.FromLTRB(r[0], r[1], r[2], r[3])); m.Result = IntPtr.Zero;
            }
            if (m.Msg == 0x232) { enDeplacement = false; if (verre != null && WindowState != FormWindowState.Minimized) Adapter(); }
            if (m.Msg == 0x84 && m.Result == (IntPtr)1 && WindowState == FormWindowState.Normal)      // bords et coins : la fenetre se redimensionne
            {
                long k = m.LParam.ToInt64(); var p = PointToClient(new Point((short)(k & 0xFFFF), (short)((k >> 16) & 0xFFFF))); int b = Math.Max(5, P(5));
                bool g = p.X < b, d = p.X >= ClientSize.Width - b, h = p.Y < b, s = p.Y >= ClientSize.Height - b;
                int z = h ? (g ? 13 : d ? 14 : 12) : s ? (g ? 16 : d ? 17 : 15) : g ? 10 : d ? 11 : 0;
                if (z != 0) m.Result = (IntPtr)z;
            }
        }

        // Logo
        protected void Cadre(Graphics g)
        {
            if (logo != null && Vu(new RectangleF(24, 38, 156, 66))) g.DrawImage(logo, new RectangleF(24, 38, 66f * logo.Width / logo.Height, 66));
        }

        protected void Badge(Graphics g, string t, Color c, float droite, float y)
        {
            var f = verre.Police("gras", 12); float w = verre.Mesure(g, t, f, 300).Width + 22;
            var r = new RectangleF(droite - w, y, w, 24);
            using (var p = Verre.Forme(r, 12)) using (var b = new SolidBrush(Teintes.A(44, c))) g.FillPath(b, p);
            verre.Texte(g, t, f, c, new RectangleF(r.X, r.Y - 1, r.Width, r.Height), 0, 0);
        }

        // ------------------------------------------------------------------ Champs de texte
        // Vrais champs Windows (copier-coller, accents, lecteurs d'ecran), poses sur un cadre en verre. Pendant une animation
        // ou sous une feuille, ils sont caches et leur texte est dessine a la place.
        static readonly Color FondChamp = Color.FromArgb(24, 32, 62);
        readonly Dictionary<string, TextBox> champs = new Dictionary<string, TextBox>();
        readonly Dictionary<string, RectangleF> dessines = new Dictionary<string, RectangleF>();
        bool horsEcran; string champVoulu = "";

        protected TextBox NouveauChamp(string id, int max, bool lignes = false, bool secret = false, string exemple = "")
        {
            var c = new TextBox { BorderStyle = BorderStyle.None, BackColor = FondChamp, ForeColor = Color.White, Visible = false, MaxLength = max, Multiline = lignes,
                                  UseSystemPasswordChar = secret, Font = new Font("Segoe UI", 15f * e, GraphicsUnit.Pixel) };
            c.KeyDown += (s, k) =>
            {
                if (k.KeyCode == Keys.Enter && !lignes)
                {
                    k.SuppressKeyPress = true;
                    if (feuille != null && feuille.Entree != null) feuille.Entree(); else Avancer(id, 1);
                }
                if (k.KeyCode == Keys.Escape) { k.SuppressKeyPress = true; Echapper(); }
            };
            c.GotFocus += delegate { focus = ""; Invalidate(); }; c.LostFocus += delegate { Invalidate(); };
            c.TextChanged += delegate { if (!c.Visible) Invalidate(); };
            if (exemple != "") c.HandleCreated += delegate { try { SendMessageTexte(c.Handle, 0x1501, (IntPtr)1, exemple); } catch { } };   // exemple en gris tant que c'est vide
            champs[id] = c; Controls.Add(c);
            return c;
        }
        [DllImport("user32.dll", EntryPoint = "SendMessageW", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTexte(IntPtr h, int msg, IntPtr w, string l);
        protected TextBox LireChamp(string id) { return champs[id]; }
        protected void ChampActif(string id) { champVoulu = id; Invalidate(); }

        protected void Champ(Graphics g, string id, RectangleF r, bool erreur = false)
        {
            var c = champs[id]; var texte = c.UseSystemPasswordChar ? new string('•', c.TextLength) : c.Text;
            zones.Add(new Zone { Id = "champ:" + id, R = r, Clic = () => ChampActif(id) });
            float marge = 15, haut = c.Multiline ? 11 : (r.Height - c.PreferredHeight / e) / 2;
            var dedans = new RectangleF(r.X + marge, r.Y + haut, r.Width - 2 * marge, c.Multiline ? r.Height - 2 * haut : c.PreferredHeight / e);
            if (!horsEcran) dessines[id] = dedans;
            if (!Vu(r)) return;
            using (var p = Verre.Forme(r, 15))
            {
                using (var b = new SolidBrush(FondChamp)) g.FillPath(b, p);
                verre.Bord(g, r, 15, 0.5f);
                if (erreur || c.Focused) using (var s = new Pen(erreur ? Teintes.Rouge : Color.FromArgb(220, 90, 170, 255), 1.8f)) g.DrawPath(s, p);
            }
            if (!c.Visible || horsEcran) verre.Texte(g, texte, verre.Police("normal", 15), Color.White, dedans, -1, -1, c.Multiline);
        }
        Rectangle Place(TextBox c, RectangleF r) { return new Rectangle(ox + P(r.X), oy + P(r.Y), P(r.Width), c.Multiline ? P(r.Height) : c.PreferredHeight); }
        bool ChampsAPlacer()
        {
            if (champVoulu != "") return true;
            foreach (var c in champs) { RectangleF r; bool la = dessines.TryGetValue(c.Key, out r); if (la != c.Value.Visible || (la && c.Value.Bounds != Place(c.Value, r))) return true; }
            return false;
        }
        void PlacerChamps()
        {
            foreach (var c in champs)
            {
                RectangleF r; bool la = dessines.TryGetValue(c.Key, out r);
                if (la) { var place = Place(c.Value, r); if (c.Value.Bounds != place) c.Value.Bounds = place; }
                if (c.Value.Visible != la) c.Value.Visible = la;
            }
            TextBox v;
            if (champVoulu != "" && champs.TryGetValue(champVoulu, out v) && v.Visible) { champVoulu = ""; v.Focus(); v.SelectionStart = v.TextLength; }
        }
        // Recoit le clavier quand aucun champ n'est choisi (invisible, hors de la fenetre)
        class Ancre : Control { public Ancre() { SetStyle(ControlStyles.Selectable, true); SetBounds(-9, -9, 1, 1); } }
        readonly Ancre ancre = new Ancre();
        void LacherChamp() { ancre.Select(); }
        void CacherChamps() { foreach (var c in champs.Values) if (c.Visible) c.Visible = false; }

        // Touche Tab : element suivant ou precedent, champs compris
        void Avancer(string champ, int pas)
        {
            if (zones.Count == 0) return;
            var ici = champ != null ? "champ:" + champ : focus; int i = zones.FindIndex(z => z.Id == ici), n = zones.Count;
            var id = zones[((i < 0 ? (pas > 0 ? -1 : 0) : i) + pas + n) % n].Id;
            if (id.StartsWith("champ:")) { focus = ""; ChampActif(id.Substring(6)); return; }
            LacherChamp(); focus = id; Invalidate();
        }

        // ------------------------------------------------------------------ Liste deroulante
        class Liste { public string Id; public RectangleF R; public string[] Choix; public int Index; public Action<int> Clic; }
        Liste liste; protected bool ListeOuverte { get { return liste != null; } }
        protected void Deroulant(Graphics g, string id, RectangleF r, string invite, string[] choix, int index, Action<int> clic, bool erreur = false)
        {
            zones.Add(new Zone { Id = id, R = r, Clic = () => { LacherChamp(); liste = new Liste { Id = id, R = r, Choix = choix, Index = index, Clic = clic }; focus = index >= 0 ? "choix-" + index : ""; R("liste:").X = 0; Vers("liste:", 1); Invalidate(); } });
            if (!Vu(r)) return;
            bool cadre = focus == id || (liste != null && liste.Id == id);
            using (var p = Verre.Forme(r, 15))
            {
                using (var b = new SolidBrush(FondChamp)) g.FillPath(b, p);
                verre.Bord(g, r, 15, 0.5f);
                if (erreur || cadre) using (var s = new Pen(erreur ? Teintes.Rouge : Color.FromArgb(220, 90, 170, 255), 1.8f)) g.DrawPath(s, p);
            }
            verre.Texte(g, index >= 0 ? choix[index] : invite, verre.Police("normal", 15), index >= 0 ? Color.White : Teintes.Tiers, new RectangleF(r.X + 15, r.Y - 1, r.Width - 60, r.Height), -1, 0);
            using (var s = new Pen(Teintes.Second, 2) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
            { float x = r.Right - 24, y = r.Y + r.Height / 2; g.DrawLines(s, new[] { new PointF(x - 5, y - 2.5f), new PointF(x, y + 2.5f), new PointF(x + 5, y - 2.5f) }); }
        }
        void DessinerListe(Graphics g)
        {
            var l = liste; float h = l.Choix.Length > 8 ? 36 : 40;
            zones.Clear();
            zones.Add(new Zone { Id = "liste-fond", R = new RectangleF(-ox / e, -oy / e, LC, HC), Clic = () => { liste = null; Invalidate(); } });
            float t = (float)Math.Max(0, Math.Min(1, Vers("liste:", 1)));
            var r = new RectangleF(l.R.X, l.R.Bottom + 6, l.R.Width, l.Choix.Length * h + 16);
            if (r.Bottom > H - 12) r.Y = l.R.Y - 6 - r.Height >= 12 ? l.R.Y - 6 - r.Height : H - 12 - r.Height;
            var m = g.Transform; g.TranslateTransform(0, -8 * (1 - t));
            verre.Plaque(g, r, 18, Teintes.A(26, Color.White), 205, true);
            for (int i = 0; i < l.Choix.Length; i++)
            {
                int n = i; var id = "choix-" + i; var c = new RectangleF(r.X + 8, r.Y + 8 + i * h, r.Width - 16, h);
                zones.Add(new Zone { Id = id, R = c, Clic = () => { liste = null; focus = l.Id; l.Clic(n); Invalidate(); } });
                float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id || focus == id ? 1 : 0, 260, 30)));
                if (s > 0.01f) using (var p = Verre.Forme(c, 12)) using (var b = new SolidBrush(Color.FromArgb((int)(210 * s), 40, 130, 255))) g.FillPath(b, p);
                verre.Texte(g, l.Choix[i], verre.Police(i == l.Index ? "gras" : "normal", 15), Color.White, new RectangleF(c.X + 12, c.Y - 1, c.Width - 50, c.Height), -1, 0);
                if (i == l.Index) Verre.Symbole(g, "ok", new RectangleF(c.Right - 30, c.Y + h / 2 - 8, 16, 16), Color.White, 2);
            }
            g.Transform = m; m.Dispose();
        }

        protected void Fil(Action a) { new Thread(() => { try { a(); } catch { } }) { IsBackground = true }.Start(); }
        protected void Ici(Action a) { try { BeginInvoke(a); } catch (InvalidOperationException) { } }   // fenetre deja fermee
    }
}
