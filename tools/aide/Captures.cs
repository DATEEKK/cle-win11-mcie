// Captures d'ecran : prises seulement quand le client clique sur le bouton, choisies a la souris, gardees dans le dossier temporaire.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Windows.Forms;

namespace Mcie
{
    static class Captures
    {
        public const int Max = 5;
        static string Racine { get { return Path.Combine(Path.GetTempPath(), "MCIE-Aide"); } }
        public static string NouveauDossier()
        {
            var d = Path.Combine(Racine, DateTime.Now.ToString("yyyyMMdd-HHmmss-fff")); Directory.CreateDirectory(d); return d;
        }
        // Les anciennes demandes (plus de 7 jours) ne servent plus
        public static void Nettoyer()
        {
            try { foreach (var d in Directory.GetDirectories(Racine)) if (Directory.GetCreationTime(d) < DateTime.Now.AddDays(-7)) Directory.Delete(d, true); } catch { }
        }

        // Copie independante, ramenee a une taille raisonnable pour un mail
        public static Bitmap Preparer(Image i)
        {
            double k = Math.Min(1, Math.Min(2560.0 / i.Width, 2560.0 / i.Height));
            var b = new Bitmap(Math.Max(1, (int)(i.Width * k)), Math.Max(1, (int)(i.Height * k)), PixelFormat.Format24bppRgb);
            using (var g = Graphics.FromImage(b)) { g.Clear(Color.White); g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.DrawImage(i, new Rectangle(0, 0, b.Width, b.Height)); }
            return b;
        }
        // PNG (texte bien net), ou JPEG si l'image est trop lourde
        public static List<string> Enregistrer(IList<Bitmap> images)
        {
            var l = new List<string>(); if (images.Count == 0) return l;
            var d = NouveauDossier();
            for (int i = 0; i < images.Count; i++)
            {
                var f = Path.Combine(d, "capture-" + (i + 1) + ".png");
                images[i].Save(f, ImageFormat.Png);
                if (new FileInfo(f).Length > 2000000)
                {
                    File.Delete(f); f = Path.ChangeExtension(f, ".jpg");
                    using (var p = new EncoderParameters(1)) { p.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 85L); images[i].Save(f, ImageCodecInfo.GetImageEncoders().First(c => c.MimeType == "image/jpeg"), p); }
                }
                l.Add(f);
            }
            return l;
        }
        // Pour Ctrl+V dans un mail sur Internet : une seule image, les captures l'une sous l'autre
        public static bool Copier(IList<Bitmap> images)
        {
            const int marge = 16;
            using (var b = new Bitmap(images.Max(i => i.Width), images.Sum(i => i.Height) + marge * (images.Count - 1), PixelFormat.Format24bppRgb))
            {
                using (var g = Graphics.FromImage(b)) { g.Clear(Color.White); int y = 0; foreach (var i in images) { g.DrawImage(i, new Rectangle(0, y, i.Width, i.Height)); y += i.Height + marge; } }
                try { Clipboard.SetDataObject(new DataObject(DataFormats.Bitmap, b), true, 5, 100); return true; } catch { return false; }
            }
        }
        public static readonly string[] Extensions = { ".png", ".jpg", ".jpeg", ".bmp", ".gif" };
        public static Bitmap Lire(string fichier)
        {
            try { if (!Extensions.Contains(Path.GetExtension(fichier).ToLowerInvariant())) return null; using (var m = new MemoryStream(File.ReadAllBytes(fichier))) using (var i = Image.FromStream(m)) return Preparer(i); }
            catch { return null; }
        }
    }

    // Ecran fige et assombri : on entoure la zone a montrer, ou un simple clic prend l'ecran sous la souris
    class ChoixZone : Form
    {
        readonly Bitmap ecran, sombre; Point debut; Rectangle zone; bool glisse; readonly float e;
        public Bitmap Resultat;
        public ChoixZone(float echelle)
        {
            e = echelle;
            var tout = SystemInformation.VirtualScreen;
            ecran = new Bitmap(tout.Width, tout.Height, PixelFormat.Format32bppPArgb);
            using (var g = Graphics.FromImage(ecran)) g.CopyFromScreen(tout.Location, Point.Empty, tout.Size);
            sombre = new Bitmap(ecran);
            using (var g = Graphics.FromImage(sombre)) using (var b = new SolidBrush(Color.FromArgb(120, 6, 10, 28))) g.FillRectangle(b, 0, 0, sombre.Width, sombre.Height);
            FormBorderStyle = FormBorderStyle.None; StartPosition = FormStartPosition.Manual; ShowInTaskbar = false; TopMost = true; AutoScaleMode = AutoScaleMode.None;
            Bounds = tout; Cursor = Cursors.Cross; KeyPreview = true; Text = "Capture d'écran";
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Opaque, true);
        }
        protected override void OnShown(EventArgs a) { base.OnShown(a); Bounds = SystemInformation.VirtualScreen; Activate(); }
        protected override void OnKeyDown(KeyEventArgs a) { base.OnKeyDown(a); if (a.KeyCode == Keys.Escape) Close(); }
        protected override void OnMouseDown(MouseEventArgs a) { base.OnMouseDown(a); if (a.Button == MouseButtons.Right) { Close(); return; } debut = a.Location; zone = Rectangle.Empty; glisse = true; Invalidate(); }
        protected override void OnMouseMove(MouseEventArgs a)
        {
            base.OnMouseMove(a); if (!glisse) return;
            var avant = zone;
            zone = Rectangle.FromLTRB(Math.Min(debut.X, a.X), Math.Min(debut.Y, a.Y), Math.Max(debut.X, a.X), Math.Max(debut.Y, a.Y));
            var refaire = avant.IsEmpty ? zone : Rectangle.Union(avant, zone); refaire.Inflate(6, 6); Invalidate(refaire);
        }
        protected override void OnMouseUp(MouseEventArgs a)
        {
            base.OnMouseUp(a); if (!glisse) return; glisse = false;
            if (zone.Width < 12 || zone.Height < 12) { zone = Screen.FromPoint(PointToScreen(a.Location)).Bounds; zone.Offset(-Left, -Top); }
            zone.Intersect(new Rectangle(Point.Empty, ecran.Size));
            if (zone.Width > 0 && zone.Height > 0) using (var c = ecran.Clone(zone, PixelFormat.Format24bppRgb)) Resultat = Captures.Preparer(c);
            Close();
        }
        protected override void OnPaint(PaintEventArgs a)
        {
            var g = a.Graphics;
            g.DrawImage(sombre, a.ClipRectangle, a.ClipRectangle, GraphicsUnit.Pixel);
            if (glisse && !zone.IsEmpty)
            {
                g.DrawImage(ecran, zone, zone, GraphicsUnit.Pixel);
                using (var s = new Pen(Teintes.Bleu, 2 * e)) g.DrawRectangle(s, zone);
                return;
            }
            // consigne en haut de l'ecran principal
            var p = Screen.PrimaryScreen.Bounds; p.Offset(-Left, -Top);
            float w = 640 * e, h = 76 * e; var r = new RectangleF(p.X + (p.Width - w) / 2, p.Y + 40 * e, w, h);
            g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
            using (var f = Verre.Forme(r, h / 2)) using (var b = new SolidBrush(Color.FromArgb(236, 24, 34, 72))) g.FillPath(b, f);
            using (var c = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            using (var gras = new Font("Segoe UI Semibold", 17 * e, GraphicsUnit.Pixel)) using (var fin = new Font("Segoe UI", 13.5f * e, GraphicsUnit.Pixel)) using (var clair = new SolidBrush(Teintes.Second))
            {
                g.DrawString("Entourez avec la souris ce que vous voulez montrer", gras, Brushes.White, new RectangleF(r.X, r.Y + 8 * e, w, 32 * e), c);
                g.DrawString("Un simple clic prend tout l'écran. Échap pour annuler.", fin, clair, new RectangleF(r.X, r.Y + 38 * e, w, 26 * e), c);
            }
        }
        protected override void Dispose(bool d) { if (d) { ecran.Dispose(); sombre.Dispose(); } base.Dispose(d); }
    }
}
