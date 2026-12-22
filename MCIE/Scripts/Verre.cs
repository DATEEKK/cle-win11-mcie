// Dessin « Liquid Glass » : fond colore, version floue vue a travers le verre, reflets, ombres, animations a ressort.
// Utilise par le logiciel MCIE-CLE (tools\app\Fenetre.cs) et par l'ecran d'installation du PC (Progression.cs) : C# 5.
// Tout est dessine en unites logiques (96 ppp) : la fenetre applique l'echelle de l'ecran.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;

namespace Mcie
{
    static class Teintes
    {
        public static readonly Color Texte = Color.FromArgb(248, 250, 255);
        public static readonly Color Second = Color.FromArgb(196, 206, 226);
        public static readonly Color Tiers = Color.FromArgb(150, 162, 188);
        public static readonly Color Bleu = Color.FromArgb(64, 156, 255);
        public static readonly Color Vert = Color.FromArgb(62, 214, 110);
        public static readonly Color Orange = Color.FromArgb(255, 176, 64);
        public static readonly Color Rouge = Color.FromArgb(255, 92, 84);
        public static Color A(int alpha, Color c) { return Color.FromArgb(Math.Max(0, Math.Min(255, alpha)), c); }
    }

    // Chaque ecran a sa resolution et son echelle (100 %, 150 %...). Sans ces appels, Windows agrandit une image de la fenetre : elle est floue.
    static class Ecrans
    {
        [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr contexte);
        [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
        // A appeler avant d'ouvrir la premiere fenetre. La seconde ligne n'existe que depuis Windows 10 : dessin net aussi sur un second ecran d'une autre echelle
        public static void Net() { try { SetProcessDPIAware(); } catch { } try { SetThreadDpiAwarenessContext(new IntPtr(-4)); } catch { } }
        // Echelle de l'ecran ou se trouve la fenetre (1 = 100 %), 0 si elle est inconnue
        public static float Echelle(IntPtr h) { try { return GetDpiForWindow(h) / 96f; } catch { return 0; } }
    }

    // Animation a ressort : rejoint sa cible avec un leger rebond, comme sur iOS
    class Ressort
    {
        public double X, V, Cible; readonly double raideur, frein;
        public Ressort(double depart, double raideur, double frein) { X = Cible = depart; this.raideur = raideur; this.frein = frein; }
        public bool Bouge { get { return Math.Abs(Cible - X) > 0.002 || Math.Abs(V) > 0.02; } }
        public void Avancer(double dt)
        {
            if (!Bouge) { X = Cible; V = 0; return; }
            for (int i = 0; i < 4; i++) { double h = dt / 4; V += ((Cible - X) * raideur - V * frein) * h; X += V * h; }
        }
    }

    class Verre : IDisposable
    {
        readonly float e;           // echelle de l'ecran (1 = 96 ppp)
        public readonly int Marge = 18;   // le fond deborde pour pouvoir glisser avec la souris
        Bitmap fond, flou;
        public float DecalX, DecalY;      // glissement du fond, en unites logiques
        public int OX, OY;                // place de la page dans la fenetre, en pixels (fenetre agrandie : la page est centree)
        readonly Dictionary<string, Bitmap> ombres = new Dictionary<string, Bitmap>();
        readonly Dictionary<string, Font> polices = new Dictionary<string, Font>();

        public Verre(float echelle, int largeur, int hauteur)
        {
            e = echelle;
            fond = DessinerFond(P(largeur + 2 * Marge), P(hauteur + 2 * Marge));
            flou = Flouter(fond, P(16), 1.12f, 0.03f);
        }
        int P(double v) { return Math.Max(1, (int)Math.Round(v * e)); }
        public void Dispose()
        {
            fond.Dispose(); flou.Dispose();
            foreach (var b in ombres.Values) b.Dispose();
            foreach (var b in plaques.Values) b.Dispose();
            foreach (var f in polices.Values) f.Dispose();
        }

        public Font Police(string style, float taille)
        {
            var cle = style + taille;
            Font f;
            if (!polices.TryGetValue(cle, out f))
            {
                var nom = style == "gras" ? "Segoe UI Semibold" : style == "fin" ? "Segoe UI Light" : "Segoe UI";
                polices[cle] = f = new Font(nom, taille, FontStyle.Regular, GraphicsUnit.Pixel);
            }
            return f;
        }

        // ------------------------------------------------------------------ Formes
        public static GraphicsPath Forme(RectangleF r, float rayon)
        {
            var p = new GraphicsPath();
            rayon = Math.Min(rayon, Math.Min(r.Width, r.Height) / 2f);
            if (rayon < 0.5f) { p.AddRectangle(r); return p; }
            if (rayon >= Math.Min(r.Width, r.Height) / 2f - 0.6f)
            {   // capsule ou cercle
                float d = 2 * rayon;
                p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
                p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            }
            else
            {   // coins "continus" facon Apple : la courbe commence plus tot que l'arc de cercle
                float a = Math.Min(rayon * 1.28f, Math.Min(r.Width, r.Height) / 2f), c = a * 0.32f;
                p.AddBezier(r.X, r.Y + a, r.X, r.Y + c, r.X + c, r.Y, r.X + a, r.Y);
                p.AddBezier(r.Right - a, r.Y, r.Right - c, r.Y, r.Right, r.Y + c, r.Right, r.Y + a);
                p.AddBezier(r.Right, r.Bottom - a, r.Right, r.Bottom - c, r.Right - c, r.Bottom, r.Right - a, r.Bottom);
                p.AddBezier(r.X + a, r.Bottom, r.X + c, r.Bottom, r.X, r.Bottom - c, r.X, r.Bottom - a);
            }
            p.CloseFigure();
            return p;
        }
        public static RectangleF Reduit(RectangleF r, float d) { return new RectangleF(r.X + d, r.Y + d, r.Width - 2 * d, r.Height - 2 * d); }

        // ------------------------------------------------------------------ Fond
        static Bitmap DessinerFond(int w, int h)
        {
            var b = new Bitmap(w, h, PixelFormat.Format32bppPArgb);
            using (var g = Graphics.FromImage(b))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                using (var d = new LinearGradientBrush(new Rectangle(0, 0, w, h), Color.FromArgb(28, 44, 96), Color.FromArgb(10, 10, 30), 62f)) g.FillRectangle(d, 0, 0, w, h);
                Halo(g, w * 0.16f, h * 0.20f, w * 0.46f, Color.FromArgb(200, 36, 110, 255));
                Halo(g, w * 0.86f, h * 0.06f, w * 0.42f, Color.FromArgb(170, 120, 70, 255));
                Halo(g, w * 0.98f, h * 0.78f, w * 0.44f, Color.FromArgb(150, 0, 190, 220));
                Halo(g, w * 0.36f, h * 1.02f, w * 0.44f, Color.FromArgb(150, 214, 60, 160));
                // rubans de lumiere : ce sont eux que le verre floute
                Ruban(g, w, h, 0.10f, 0.34f, 0.12f, Color.FromArgb(120, 130, 200, 255), Color.FromArgb(10, 90, 90, 255));
                Ruban(g, w, h, 0.44f, -0.26f, 0.16f, Color.FromArgb(26, 255, 120, 200), Color.FromArgb(120, 170, 120, 255));
                Ruban(g, w, h, 0.80f, 0.22f, 0.12f, Color.FromArgb(110, 40, 210, 230), Color.FromArgb(10, 60, 120, 255));
            }
            return b;
        }
        static void Halo(Graphics g, float x, float y, float r, Color c)
        {
            using (var p = new GraphicsPath())
            {
                p.AddEllipse(x - r, y - r, 2 * r, 2 * r);
                using (var b = new PathGradientBrush(p) { CenterColor = c, SurroundColors = new[] { Color.FromArgb(0, c) } })
                {
                    b.Blend = new Blend { Factors = new[] { 0f, 0.12f, 0.45f, 0.82f, 1f }, Positions = new[] { 0f, 0.25f, 0.5f, 0.78f, 1f } };
                    g.FillPath(b, p);
                }
            }
        }
        static void Ruban(Graphics g, int w, int h, float y, float pente, float epaisseur, Color c1, Color c2)
        {
            using (var p = new GraphicsPath())
            {
                float a = h * y, k = h * pente, ep = h * epaisseur;
                p.AddBezier(-10, a, w * 0.32f, a + k * 1.5f, w * 0.62f, a - k, w + 10, a + k * 0.4f);
                p.AddBezier(w + 10, a + k * 0.4f + ep * 0.5f, w * 0.64f, a - k + ep * 1.9f, w * 0.30f, a + k * 1.5f + ep * 0.9f, -10, a + ep * 1.5f);
                p.CloseFigure();
                using (var b = new LinearGradientBrush(new Rectangle(-10, 0, w + 20, h), c1, c2, 0f)) g.FillPath(b, p);
            }
        }

        // Flou : reduction, trois passes de moyenne glissante, agrandissement. eclat / leger : le verre eclaircit un peu ce qui est derriere
        public static Bitmap Flouter(Bitmap src, int rayon, float eclat, float leger)
        {
            int k = Math.Max(2, rayon / 4), w = Math.Max(2, src.Width / k), h = Math.Max(2, src.Height / k), r = Math.Max(1, rayon / k);
            using (var petit = new Bitmap(w, h, PixelFormat.Format32bppPArgb))
            {
                using (var g = Graphics.FromImage(petit)) { g.InterpolationMode = InterpolationMode.HighQualityBilinear; g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.DrawImage(src, new Rectangle(0, 0, w, h)); }
                var d = petit.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadWrite, PixelFormat.Format32bppPArgb);
                var px = new byte[d.Stride * h]; Marshal.Copy(d.Scan0, px, 0, px.Length);
                var tmp = new byte[px.Length];
                for (int n = 0; n < 3; n++) { Passe(px, tmp, w, h, d.Stride, 4, r); Passe(tmp, px, h, w, 4, d.Stride, r); }
                Marshal.Copy(px, 0, d.Scan0, px.Length); petit.UnlockBits(d);
                var res = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppPArgb);
                using (var g = Graphics.FromImage(res))
                using (var ia = new ImageAttributes())
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    ia.SetWrapMode(WrapMode.TileFlipXY);
                    ia.SetColorMatrix(new ColorMatrix(new[] { new[] { eclat, 0, 0, 0, 0f }, new[] { 0, eclat, 0, 0, 0f }, new[] { 0, 0, eclat, 0, 0f }, new[] { 0, 0, 0, 1f, 0 }, new[] { leger, leger, leger, 0, 1f } }));
                    g.DrawImage(petit, new Rectangle(0, 0, res.Width, res.Height), 0, 0, w, h, GraphicsUnit.Pixel, ia);
                }
                return res;
            }
        }
        // Moyenne glissante le long d'un axe (pas = octets entre deux points de l'axe, ligne = octets entre deux lignes)
        static void Passe(byte[] a, byte[] b, int n, int lignes, int ligne, int pas, int r)
        {
            for (int l = 0; l < lignes; l++)
                for (int c = 0; c < 4; c++)
                {
                    int o = l * ligne + c, somme = 0, t = 2 * r + 1;
                    for (int i = -r; i <= r; i++) somme += a[o + Math.Max(0, Math.Min(n - 1, i)) * pas];
                    for (int i = 0; i < n; i++)
                    {
                        b[o + i * pas] = (byte)(somme / t);
                        somme += a[o + Math.Min(n - 1, i + r + 1) * pas] - a[o + Math.Max(0, i - r) * pas];
                    }
                }
        }

        // Fond de la fenetre (au pixel pres, sans agrandissement)
        public void Fond(Graphics g, RectangleF zone)
        {
            var m = g.Transform; g.ResetTransform();
            var im = g.InterpolationMode; g.InterpolationMode = InterpolationMode.NearestNeighbor;
            int x = (int)Math.Floor(zone.X * e) - 1, y = (int)Math.Floor(zone.Y * e) - 1, w = P(zone.Width) + 3, h = P(zone.Height) + 3;
            int dx = (int)Math.Round((Marge + DecalX) * e), dy = (int)Math.Round((Marge + DecalY) * e);
            g.DrawImage(fond, new Rectangle(x + OX, y + OY, w, h), new Rectangle(x + OX + dx, y + OY + dy, w, h), GraphicsUnit.Pixel);
            g.InterpolationMode = im; g.Transform = m; m.Dispose();
        }

        // ------------------------------------------------------------------ Plaque de verre
        // teinte : couleur du verre (transparente = neutre). fonce : opacite du voile sombre qui garde le texte lisible
        // Chaque plaque est gardee en image : sans cela, chaque mouvement de souris recalculerait tout le verre
        public void Plaque(Graphics g, RectangleF r, float rayon, Color teinte, int fonce, bool ombre)
        {
            if (r.Width < 2 || r.Height < 2) return;
            const int m = 36;
            var cle = r + "/" + rayon + "/" + teinte.ToArgb() + "/" + fonce + ombre;
            int x = (int)Math.Floor((r.X - m) * e), y = (int)Math.Floor((r.Y - m) * e);
            Bitmap b;
            if (!plaques.TryGetValue(cle, out b))
            {
                if (plaques.Count > 24) { foreach (var o in plaques.Values) o.Dispose(); plaques.Clear(); }
                b = new Bitmap(P(r.Width + 2 * m) + 2, P(r.Height + 2 * m) + 2, PixelFormat.Format32bppPArgb);
                using (var q = Graphics.FromImage(b))
                {
                    q.SmoothingMode = SmoothingMode.AntiAlias; q.InterpolationMode = InterpolationMode.HighQualityBilinear; q.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    q.TranslateTransform(-x, -y); q.ScaleTransform(e, e);
                    DessinerPlaque(q, r, rayon, teinte, fonce, ombre);
                }
                plaques[cle] = b;
            }
            var t = g.Transform; var im = g.InterpolationMode; var pm = g.PixelOffsetMode;
            g.ResetTransform(); g.InterpolationMode = InterpolationMode.NearestNeighbor; g.PixelOffsetMode = PixelOffsetMode.Half;
            g.DrawImage(b, new Rectangle(x + OX, y + OY, b.Width, b.Height), 0, 0, b.Width, b.Height, GraphicsUnit.Pixel);
            g.InterpolationMode = im; g.PixelOffsetMode = pm; g.Transform = t; t.Dispose();
        }
        readonly Dictionary<string, Bitmap> plaques = new Dictionary<string, Bitmap>();

        void DessinerPlaque(Graphics g, RectangleF r, float rayon, Color teinte, int fonce, bool ombre)
        {
            if (ombre) Ombre(g, r, rayon);
            using (var p = Forme(r, rayon))
            {
                using (var b = new TextureBrush(flou, WrapMode.TileFlipXY))
                {
                    // le verre agit comme une loupe : ce qui est derriere est legerement grossi vers son centre
                    const float loupe = 1.06f;
                    float cx = r.X + r.Width / 2, cy = r.Y + r.Height / 2;
                    b.TranslateTransform(cx, cy); b.ScaleTransform(loupe / e, loupe / e);
                    b.TranslateTransform(-(cx + Marge) * e - OX, -(cy + Marge) * e - OY);
                    g.FillPath(b, p);
                }
                if (fonce > 0) using (var b = new SolidBrush(Color.FromArgb(fonce, 9, 14, 32))) g.FillPath(b, p);
                if (teinte.A > 0)
                    using (var b = new LinearGradientBrush(Reduit(r, -1), teinte, Teintes.A(teinte.A * 45 / 100, teinte), 65f)) g.FillPath(b, p);
                // lumiere douce qui tombe du haut
                using (var b = new LinearGradientBrush(Reduit(r, -1), Color.White, Color.White, 90f))
                {
                    b.InterpolationColors = new ColorBlend { Colors = new[] { Color.FromArgb(44, 255, 255, 255), Color.FromArgb(10, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), Color.FromArgb(14, 255, 255, 255) }, Positions = new[] { 0f, 0.28f, 0.7f, 1f } };
                    g.FillPath(b, p);
                }
            }
            Bord(g, r, rayon, 1f);
        }

        // Tranche du verre : reflet vif en haut a gauche et en bas a droite, presque rien entre les deux, puis un halo interieur
        public void Bord(Graphics g, RectangleF r, float rayon, float force)
        {
            for (int i = 1; i <= 3; i++)
                using (var p = Forme(Reduit(r, 0.6f + i), Math.Max(1, rayon - i)))
                using (var s = new Pen(Color.FromArgb((int)(force * (22 - 6 * i)), 255, 255, 255), 1.6f)) g.DrawPath(s, p);
            using (var p = Forme(Reduit(r, 0.6f), Math.Max(1, rayon - 0.6f)))
            using (var b = new LinearGradientBrush(Reduit(r, -1), Color.White, Color.White, 52f))
            {
                b.InterpolationColors = new ColorBlend
                {
                    Colors = new[] { Color.FromArgb((int)(210 * force), 255, 255, 255), Color.FromArgb((int)(70 * force), 235, 242, 255), Color.FromArgb((int)(30 * force), 220, 232, 255), Color.FromArgb((int)(54 * force), 225, 236, 255), Color.FromArgb((int)(150 * force), 255, 255, 255) },
                    Positions = new[] { 0f, 0.22f, 0.5f, 0.8f, 1f }
                };
                using (var s = new Pen(b, 1.15f)) g.DrawPath(s, p);
            }
        }

        void Ombre(Graphics g, RectangleF r, float rayon)
        {
            const int m = 26;
            var cle = (int)r.Width + "x" + (int)r.Height + "r" + (int)rayon;
            Bitmap o;
            if (!ombres.TryGetValue(cle, out o))
            {
                if (ombres.Count > 60) { foreach (var x in ombres.Values) x.Dispose(); ombres.Clear(); }
                using (var net = new Bitmap(P(r.Width + 2 * m), P(r.Height + 2 * m), PixelFormat.Format32bppPArgb))
                {
                    using (var q = Graphics.FromImage(net))
                    {
                        q.SmoothingMode = SmoothingMode.AntiAlias; q.ScaleTransform(e, e);
                        using (var p = Forme(new RectangleF(m + 2, m + 2, r.Width - 4, r.Height - 4), rayon)) using (var b = new SolidBrush(Color.FromArgb(120, 2, 4, 16))) q.FillPath(b, p);
                    }
                    o = Flouter(net, P(11), 1f, 0f);
                }
                ombres[cle] = o;
            }
            g.DrawImage(o, new RectangleF(r.X - m, r.Y - m + 9, r.Width + 2 * m, r.Height + 2 * m));
        }

        // ------------------------------------------------------------------ Bouton, barre, liste d'etapes
        // s : survol (0 a 1), a : appui (0 a 1), cadre : bouton choisi au clavier
        public void Bouton(Graphics g, RectangleF r, string texte, string style, float s, float a, bool actif, bool cadre, float taille)
        {
            var m = g.Transform;
            float z = 1 + 0.018f * s - 0.05f * a, cx = r.X + r.Width / 2, cy = r.Y + r.Height / 2;
            g.TranslateTransform(cx, cy); g.ScaleTransform(z, z); g.TranslateTransform(-cx, -cy);
            var encre = Teintes.Texte;
            using (var p = Forme(r, r.Height / 2))
            {
                if (!actif) { using (var b = new SolidBrush(Color.FromArgb(26, 255, 255, 255))) g.FillPath(b, p); encre = Teintes.Tiers; }
                else if (style == "clair")
                {
                    using (var b = new LinearGradientBrush(Reduit(r, -1), Color.FromArgb(252, 253, 255), Color.FromArgb(214 + (int)(24 * s), 224 + (int)(18 * s), 243), 90f)) g.FillPath(b, p);
                    encre = Color.FromArgb(16, 24, 48);
                }
                else if (style == "accent" || style == "rouge")
                {
                    var c = style == "accent" ? Color.FromArgb(24, 124, 255) : Color.FromArgb(236, 58, 62);
                    using (var b = new LinearGradientBrush(Reduit(r, -1), System.Windows.Forms.ControlPaint.Light(c, 0.35f + 0.2f * s), c, 90f)) g.FillPath(b, p);
                    using (var b = new LinearGradientBrush(new RectangleF(r.X, r.Y - 1, r.Width, r.Height / 2 + 5), Color.FromArgb(70, 255, 255, 255), Color.FromArgb(4, 255, 255, 255), 90f))
                    using (var h = Forme(new RectangleF(r.X + 3, r.Y + 1.5f, r.Width - 6, r.Height / 2), r.Height / 4)) g.FillPath(b, h);
                    Bord(g, r, r.Height / 2, 0.7f);
                }
                else
                {
                    using (var b = new SolidBrush(Color.FromArgb((int)(30 + 30 * s), 255, 255, 255))) g.FillPath(b, p);
                    Bord(g, r, r.Height / 2, 0.62f + 0.2f * s);
                }
                if (cadre) using (var s2 = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) using (var h = Forme(Reduit(r, -3), r.Height / 2 + 3)) g.DrawPath(s2, h);
            }
            Texte(g, texte, Police("gras", taille), encre, new RectangleF(r.X + 8, r.Y - 1, r.Width - 16, r.Height), 0, 0);
            g.Transform = m; m.Dispose();
        }

        // Tube de verre rempli d'un liquide lumineux, avec un reflet qui le parcourt
        public void Barre(Graphics g, RectangleF r, float f, double temps)
        {
            using (var p = Forme(r, r.Height / 2)) using (var b = new SolidBrush(Color.FromArgb(96, 4, 8, 24))) g.FillPath(b, p);
            float w = Math.Max(r.Height - 6, (r.Width - 6) * Math.Max(0, Math.Min(1, f)));
            var q = new RectangleF(r.X + 3, r.Y + 3, w, r.Height - 6);
            using (var p = Forme(q, q.Height / 2))
            {
                using (var b = new LinearGradientBrush(new RectangleF(r.X, r.Y, r.Width, r.Height), Color.FromArgb(70, 120, 255), Color.FromArgb(60, 226, 240), 0f)) g.FillPath(b, p);
                var avant = g.Save(); g.SetClip(p, CombineMode.Intersect);
                float t = (float)(temps * 0.42 % 1), cx = q.X - 90 + (q.Width + 180) * t;
                using (var b = new LinearGradientBrush(new RectangleF(cx - 81, q.Y, 162, q.Height), Color.White, Color.White, 0f))
                {
                    b.InterpolationColors = new ColorBlend { Colors = new[] { Color.FromArgb(0, 255, 255, 255), Color.FromArgb(150, 255, 255, 255), Color.FromArgb(0, 255, 255, 255) }, Positions = new[] { 0f, .5f, 1f } };
                    g.FillRectangle(b, cx - 80, q.Y, 160, q.Height);
                }
                g.Restore(avant);
                using (var b = new LinearGradientBrush(new RectangleF(q.X, q.Y - 1, q.Width, q.Height / 2 + 2), Color.FromArgb(150, 255, 255, 255), Color.FromArgb(10, 255, 255, 255), 90f))
                using (var h = Forme(new RectangleF(q.X + 5, q.Y + 1.5f, Math.Max(4, q.Width - 10), q.Height * 0.36f), q.Height / 5)) g.FillPath(b, h);
            }
            Bord(g, r, r.Height / 2, 0.6f);
        }

        // Liste des etapes. etats : 0 a venir, 1 en cours, 2 fait, 3 erreur, 4 arrete ou reporte. Renvoie la zone de la roue qui tourne.
        public RectangleF Etapes(Graphics g, RectangleF d, string[] noms, int[] etats, double temps)
        {
            Plaque(g, d, 32, Color.Transparent, 104, true);
            Texte(g, "Étapes", Police("gras", 17), Teintes.Texte, new RectangleF(d.X + 28, d.Y + 30, 200, 26));
            var roue = RectangleF.Empty; float y = d.Y + 76;
            for (int i = 0; i < noms.Length; i++, y += 54)
            {
                var o = new RectangleF(d.X + 28, y, 24, 24); int t = etats[i];
                if (i < noms.Length - 1) using (var s = new Pen(Color.FromArgb(t == 2 ? 90 : 34, 255, 255, 255), 1.6f)) g.DrawLine(s, o.X + 12, o.Bottom + 5, o.X + 12, o.Bottom + 25);
                if (t == 0) using (var s = new Pen(Color.FromArgb(80, 255, 255, 255), 1.6f)) g.DrawEllipse(s, Reduit(o, 3));
                else if (t == 1)
                {
                    roue = Reduit(o, -4);
                    using (var s = new Pen(Color.FromArgb(50, 255, 255, 255), 3)) g.DrawEllipse(s, Reduit(o, 2));
                    using (var s = new Pen(Teintes.Bleu, 3) { StartCap = LineCap.Round, EndCap = LineCap.Round }) g.DrawArc(s, Reduit(o, 2), (float)(temps * 300 % 360), 100);
                }
                else
                {
                    using (var b = new SolidBrush(t == 2 ? Teintes.Vert : t == 3 ? Teintes.Rouge : Teintes.Orange)) g.FillEllipse(b, o);
                    Symbole(g, t == 2 ? "ok" : t == 3 ? "attention" : "moins", Reduit(o, 5), Color.White, 2.2f);
                }
                Texte(g, noms[i], Police(t == 0 || t == 2 ? "normal" : "gras", 14.5f), t == 0 ? Teintes.Tiers : Teintes.Texte, new RectangleF(d.X + 64, y - 1, d.Width - 84, 26), -1, 0);
            }
            return roue;
        }

        // ------------------------------------------------------------------ Texte
        static readonly StringFormat baseTexte = new StringFormat(StringFormat.GenericTypographic) { FormatFlags = StringFormatFlags.LineLimit, Trimming = StringTrimming.EllipsisCharacter };
        public void Texte(Graphics g, string t, Font f, Color c, RectangleF r, int h = -1, int v = -1, bool lignes = false)
        {
            if (string.IsNullOrEmpty(t)) return;
            using (var s = (StringFormat)baseTexte.Clone())
            using (var b = new SolidBrush(c))
            {
                if (!lignes) s.FormatFlags = StringFormatFlags.NoWrap;
                s.Alignment = h < 0 ? StringAlignment.Near : h == 0 ? StringAlignment.Center : StringAlignment.Far;
                s.LineAlignment = v < 0 ? StringAlignment.Near : v == 0 ? StringAlignment.Center : StringAlignment.Far;
                g.DrawString(t, f, b, r, s);
            }
        }
        public SizeF Mesure(Graphics g, string t, Font f, float largeur)
        {
            using (var s = (StringFormat)baseTexte.Clone()) return g.MeasureString(t, f, new SizeF(largeur, 2000), s);
        }

        // ------------------------------------------------------------------ Petits symboles (traces, pas de police d'icones)
        public static void Symbole(Graphics g, string id, RectangleF r, Color c, float trait = 1.8f)
        {
            float x = r.X, y = r.Y, w = r.Width, h = r.Height;
            Func<float, float, PointF> pt = (a, b) => new PointF(x + a * w, y + b * h);
            using (var s = new Pen(c, trait) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
            using (var b = new SolidBrush(c))
                switch (id)
                {
                    case "ok": g.DrawLines(s, new[] { pt(.18f, .54f), pt(.41f, .76f), pt(.83f, .27f) }); break;
                    case "croix": g.DrawLine(s, pt(.22f, .22f), pt(.78f, .78f)); g.DrawLine(s, pt(.78f, .22f), pt(.22f, .78f)); break;
                    case "moins": g.DrawLine(s, pt(.18f, .5f), pt(.82f, .5f)); break;
                    case "attention": g.DrawLine(s, pt(.5f, .16f), pt(.5f, .6f)); g.FillEllipse(b, x + w * .5f - trait * .75f, y + h * .82f - trait * .75f, trait * 1.5f, trait * 1.5f); break;
                    case "bas": g.DrawLine(s, pt(.5f, .08f), pt(.5f, .72f)); g.DrawLines(s, new[] { pt(.22f, .46f), pt(.5f, .74f), pt(.78f, .46f) }); g.DrawLine(s, pt(.18f, .96f), pt(.82f, .96f)); break;
                    case "fleche": g.DrawLines(s, new[] { pt(.36f, .2f), pt(.66f, .5f), pt(.36f, .8f) }); break;
                    case "horloge": g.DrawEllipse(s, x + w * .06f, y + h * .06f, w * .88f, h * .88f); g.DrawLines(s, new[] { pt(.5f, .24f), pt(.5f, .52f), pt(.69f, .63f) }); break;
                    case "mail":
                        using (var p = Forme(new RectangleF(x + w * .04f, y + h * .16f, w * .92f, h * .68f), w * .14f)) g.DrawPath(s, p);
                        g.DrawLines(s, new[] { pt(.1f, .28f), pt(.5f, .58f), pt(.9f, .28f) }); break;
                    case "photo":
                        using (var p = Forme(new RectangleF(x + w * .04f, y + h * .24f, w * .92f, h * .64f), w * .16f)) g.DrawPath(s, p);
                        g.DrawLines(s, new[] { pt(.32f, .24f), pt(.39f, .1f), pt(.61f, .1f), pt(.68f, .24f) }); g.DrawEllipse(s, x + w * .34f, y + h * .4f, w * .32f, h * .32f); break;
                    case "pc":
                        using (var p = Forme(new RectangleF(x + w * .04f, y + h * .1f, w * .92f, h * .6f), w * .12f)) g.DrawPath(s, p);
                        g.DrawLine(s, pt(.5f, .7f), pt(.5f, .9f)); g.DrawLine(s, pt(.3f, .92f), pt(.7f, .92f)); break;
                    case "windows":
                        for (int i = 0; i < 4; i++) using (var p = Forme(new RectangleF(x + (i % 2) * w * .53f, y + (i / 2) * h * .53f, w * .47f, h * .47f), w * .07f)) g.FillPath(b, p);
                        break;
                    case "cle":   // cle USB
                        using (var p = Forme(new RectangleF(x + w * .24f, y + h * .34f, w * .52f, h * .62f), w * .13f)) g.DrawPath(s, p);
                        g.DrawLines(s, new[] { pt(.34f, .34f), pt(.34f, .06f), pt(.66f, .06f), pt(.66f, .34f) });
                        g.DrawLine(s, pt(.45f, .17f), pt(.45f, .2f)); g.DrawLine(s, pt(.55f, .17f), pt(.55f, .2f));
                        break;
                    case "reseau":   // prise Ethernet
                        using (var p = Forme(new RectangleF(x + w * .06f, y + h * .1f, w * .88f, h * .8f), w * .12f)) g.DrawPath(s, p);
                        g.DrawLines(s, new[] { pt(.24f, .9f), pt(.24f, .64f), pt(.38f, .64f), pt(.38f, .5f), pt(.62f, .5f), pt(.62f, .64f), pt(.76f, .64f), pt(.76f, .9f) });
                        foreach (var k in new[] { .3f, .43f, .57f, .7f }) g.DrawLine(s, pt(k, .1f), pt(k, .26f));
                        break;
                    case "image":   // piles
                        g.DrawLines(s, new[] { pt(.08f, .34f), pt(.5f, .12f), pt(.92f, .34f), pt(.5f, .56f), pt(.08f, .34f) });
                        g.DrawLines(s, new[] { pt(.08f, .54f), pt(.5f, .76f), pt(.92f, .54f) }); g.DrawLines(s, new[] { pt(.08f, .72f), pt(.5f, .94f), pt(.92f, .72f) });
                        break;
                    case "office":   // document
                        g.DrawLines(s, new[] { pt(.62f, .06f), pt(.18f, .06f), pt(.18f, .94f), pt(.82f, .94f), pt(.82f, .27f), pt(.62f, .06f), pt(.62f, .27f), pt(.82f, .27f) });
                        g.DrawLine(s, pt(.35f, .5f), pt(.65f, .5f)); g.DrawLine(s, pt(.35f, .7f), pt(.65f, .7f));
                        break;
                    case "logiciels":
                        for (int i = 0; i < 4; i++) using (var p = Forme(new RectangleF(x + (.06f + (i % 2) * .5f) * w, y + (.06f + (i / 2) * .5f) * h, w * .38f, h * .38f), w * .1f)) g.DrawPath(s, p);
                        break;
                    case "pilotes":   // puce
                        using (var p = Forme(new RectangleF(x + w * .22f, y + h * .22f, w * .56f, h * .56f), w * .08f)) g.DrawPath(s, p);
                        foreach (var k in new[] { .38f, .62f }) { g.DrawLine(s, pt(k, .04f), pt(k, .22f)); g.DrawLine(s, pt(k, .78f), pt(k, .96f)); g.DrawLine(s, pt(.04f, k), pt(.22f, k)); g.DrawLine(s, pt(.78f, k), pt(.96f, k)); }
                        break;
                }
        }
    }
}
