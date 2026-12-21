# Ecran de progression plein ecran (verre et chrome, comme le logiciel MCIE-CLE), affiche pendant PostInstall.ps1.
# Lit C:\MCIE\Logs\progression.txt ("pourcentage|cible de l'etape|texte"), ecrit par Set-McieProgression.
# Se ferme a 100 % ou si PostInstall.ps1 s'arrete.
param([int]$ParentPid = 0)   # pas $Pid : variable automatique de PowerShell, en lecture seule (le script plantait)
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Text;
using System.Diagnostics;
using System.Windows.Forms;

public class McieProgression : Form
{
    readonly string fichier; readonly int pidSuivi;
    readonly Image icone;
    readonly Timer minuteur = new Timer { Interval = 30 };
    double affiche = 0, pct = 0, cible = 0; string texte = "Préparation…", mode = "";
    RectangleF bouton = RectangleF.Empty; bool survol;
    public static string FichierSansReseau = @"C:\MCIE\Logs\sans-reseau.txt";
    DateTime depuis = DateTime.Now, lu = DateTime.MinValue, fin = DateTime.MaxValue;
    float reflet = 0;
    Bitmap fond;
    Form[] autresEcrans = new Form[0];   // ecrans secondaires : simple fond sombre, le PC reste entierement couvert

    public McieProgression(string fichier, string iconePng, int pid)
    {
        this.fichier = fichier; pidSuivi = pid;
        try { icone = Image.FromFile(iconePng); } catch { }
        FormBorderStyle = FormBorderStyle.None; StartPosition = FormStartPosition.Manual; Bounds = Screen.PrimaryScreen.Bounds;
        TopMost = true; ShowInTaskbar = false; BackColor = Color.FromArgb(7, 11, 21); Cursor = Cursors.WaitCursor;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        Screen[] ecrans = Screen.AllScreens;
        var liste = new System.Collections.Generic.List<Form>();
        foreach (Screen e in ecrans)
        {
            if (e.Primary) continue;
            var f = new Form { FormBorderStyle = FormBorderStyle.None, StartPosition = FormStartPosition.Manual, Bounds = e.Bounds,
                               TopMost = true, ShowInTaskbar = false, BackColor = Color.FromArgb(7, 11, 21), Cursor = Cursors.WaitCursor };
            f.FormClosing += (s, a) => { if (a.CloseReason == CloseReason.UserClosing && fin == DateTime.MaxValue) a.Cancel = true; };
            liste.Add(f);
        }
        autresEcrans = liste.ToArray();
        minuteur.Tick += delegate { Avancer(); };
        minuteur.Start();
    }

    protected override void OnMouseMove(MouseEventArgs e) { bool s = mode == "cable" && bouton.Contains(e.Location); if (s != survol) { survol = s; Cursor = s ? Cursors.Hand : (mode == "cable" ? Cursors.Default : Cursors.WaitCursor); } base.OnMouseMove(e); }
    protected override void OnMouseClick(MouseEventArgs e)
    {
        // "Continuer sans Internet" : PostInstall voit ce fichier et passe la suite
        if (mode == "cable" && bouton.Contains(e.Location)) { try { File.WriteAllText(FichierSansReseau, DateTime.Now.ToString()); } catch { } texte = "Suite de l'installation…"; mode = ""; }
        base.OnMouseClick(e);
    }

    protected override void OnShown(EventArgs e)
    {
        base.OnShown(e);
        foreach (Form f in autresEcrans) { try { f.Show(this); } catch { } }
        Activate();
    }

    protected override void OnFormClosing(FormClosingEventArgs e) { if (e.CloseReason == CloseReason.UserClosing && fin == DateTime.MaxValue) e.Cancel = true; base.OnFormClosing(e); }

    void Lire()
    {
        try
        {
            using (var fs = new FileStream(fichier, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (var sr = new StreamReader(fs, Encoding.UTF8))
            {
                var p = sr.ReadToEnd().Trim().Split('|');
                if (p.Length >= 3)
                {
                    double a = double.Parse(p[0], System.Globalization.CultureInfo.InvariantCulture), c = double.Parse(p[1], System.Globalization.CultureInfo.InvariantCulture);
                    if (a != pct || c != cible) depuis = DateTime.Now;
                    pct = a; cible = Math.Max(a, c); texte = p[2];
                    mode = p.Length >= 4 ? p[3] : "";
                    Cursor = mode == "cable" ? Cursors.Default : Cursors.WaitCursor;
                }
            }
        }
        catch { }
    }

    void Avancer()
    {
        if ((DateTime.Now - lu).TotalMilliseconds > 500)
        {
            lu = DateTime.Now; Lire();
            // Lance par Start-Process -WindowStyle Hidden : Windows peut cacher la premiere fenetre affichee.
            // On la remontrait sinon jamais ; elle reste aussi au premier plan quand l'explorateur redemarre.
            if (IsHandleCreated)
            {
                try
                {
                    // Toujours en plein ecran : jamais reduite (Win+D), et recalee si la resolution change
                    // (pilote graphique installe par les mises a jour)
                    if (WindowState != FormWindowState.Normal) WindowState = FormWindowState.Normal;
                    if (Bounds != Screen.PrimaryScreen.Bounds) Bounds = Screen.PrimaryScreen.Bounds;
                    if (!IsWindowVisible(Handle)) { ShowWindow(Handle, 5); SetForegroundWindow(Handle); }
                    SetWindowPos(Handle, new IntPtr(-1), 0, 0, 0, 0, 0x0013);
                    foreach (Form f in autresEcrans) if (f.IsHandleCreated) { if (f.WindowState != FormWindowState.Normal) f.WindowState = FormWindowState.Normal; SetWindowPos(f.Handle, new IntPtr(-1), 0, 0, 0, 0, 0x0013); }
                }
                catch { }
            }
            if (pidSuivi > 0) { try { Process.GetProcessById(pidSuivi); } catch { if (fin == DateTime.MaxValue && mode != "redemarrage") { pct = cible = 100; texte = "Terminé"; } } }
        }
        // l'objectif avance doucement vers la cible de l'etape (longues etapes : Office), sans jamais l'atteindre
        double t = (DateTime.Now - depuis).TotalSeconds;
        double objectif = pct + (cible - pct) * (1 - Math.Exp(-t / 180.0));
        affiche += (objectif - affiche) * 0.06;
        if (pct >= 100) { affiche += (100 - affiche) * 0.15; if (fin == DateTime.MaxValue) fin = DateTime.Now.AddSeconds(2.5); }
        if (DateTime.Now > fin) { Opacity -= 0.06; if (Opacity <= 0.05) { minuteur.Stop(); Close(); } }
        reflet = (reflet + 0.008f) % 1.6f;
        Invalidate();
    }

    static GraphicsPath Arrondi(RectangleF r, float rayon)
    {
        var p = new GraphicsPath(); float d = Math.Min(rayon * 2, Math.Min(r.Width, r.Height));
        p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure(); return p;
    }

    static void Halo(Graphics g, RectangleF r, Color c)
    {
        using (var p = new GraphicsPath()) { p.AddEllipse(r); using (var b = new PathGradientBrush(p) { CenterColor = c, SurroundColors = new[] { Color.FromArgb(0, c) } }) g.FillPath(b, p); }
    }

    Bitmap Fond(Size s)
    {
        var bmp = new Bitmap(s.Width, s.Height);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            var r = new Rectangle(Point.Empty, s);
            using (var b = new LinearGradientBrush(r, Color.FromArgb(22, 38, 68), Color.FromArgb(7, 11, 21), 70f)) g.FillRectangle(b, r);
            Halo(g, new RectangleF(s.Width * 0.25f, -s.Height * 0.35f, s.Width * 0.55f, s.Height * 0.9f), Color.FromArgb(95, 60, 130, 255));
            Halo(g, new RectangleF(-s.Width * 0.15f, s.Height * 0.45f, s.Width * 0.5f, s.Height * 0.8f), Color.FromArgb(70, 40, 190, 230));
            Halo(g, new RectangleF(s.Width * 0.6f, s.Height * 0.4f, s.Width * 0.5f, s.Height * 0.8f), Color.FromArgb(60, 120, 90, 255));
        }
        return bmp;
    }

    static void Verre(Graphics g, RectangleF r, float rayon, int voile)
    {
        // ombre douce
        for (int i = 14; i >= 1; i--)
            using (var p = Arrondi(new RectangleF(r.X - i, r.Y - i + 10, r.Width + 2 * i, r.Height + 2 * i), rayon + i))
            using (var b = new SolidBrush(Color.FromArgb(6, 0, 0, 10))) g.FillPath(b, p);
        using (var p = Arrondi(r, rayon))
        {
            using (var b = new LinearGradientBrush(r, Color.FromArgb(voile, 200, 220, 255), Color.FromArgb(voile / 3, 160, 190, 255), 70f)) g.FillPath(b, p);
            g.SetClip(p);
            using (var e = new GraphicsPath())
            {
                e.AddEllipse(r.X - r.Width * 0.25f, r.Y - r.Height * 0.85f, r.Width * 1.5f, r.Height * 1.3f);
                using (var b = new PathGradientBrush(e) { CenterColor = Color.FromArgb(34, 255, 255, 255), SurroundColors = new[] { Color.FromArgb(0, 255, 255, 255) }, FocusScales = new PointF(0.7f, 0.55f) }) g.FillPath(b, e);
            }
            g.ResetClip();
        }
        using (var p = Arrondi(new RectangleF(r.X + 1, r.Y + 1, r.Width - 2, r.Height - 2), rayon - 1))
        using (var b = new LinearGradientBrush(r, Color.Black, Color.Black, 90f))
        {
            b.InterpolationColors = new ColorBlend { Colors = new[] { Color.FromArgb(160, 255, 255, 255), Color.FromArgb(25, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), Color.FromArgb(50, 210, 230, 255) }, Positions = new[] { 0f, 0.22f, 0.6f, 1f } };
            using (var pen = new Pen(b, 1.4f)) g.DrawPath(pen, p);
        }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        if (ClientSize.Width < 10 || ClientSize.Height < 10) return;
        var g = e.Graphics;
        if (fond == null || fond.Size != ClientSize) { if (fond != null) fond.Dispose(); fond = Fond(ClientSize); }
        g.DrawImageUnscaled(fond, 0, 0);
        g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        float k = g.DpiX / 96f;
        float w = 620 * k, h = 400 * k;
        var carte = new RectangleF((ClientSize.Width - w) / 2, (ClientSize.Height - h) / 2, w, h);
        Verre(g, carte, 28 * k, 34);
        if (icone != null) g.DrawImage(icone, carte.X + (w - 96 * k) / 2, carte.Y + 34 * k, 96 * k, 96 * k);
        if (mode == "cable") { DessinerCable(g, carte, k); return; }
        var centre = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        using (var f = new Font("Segoe UI Light", 22f)) using (var b = new SolidBrush(Color.FromArgb(240, 244, 250)))
            g.DrawString("Préparation de votre PC", f, b, new RectangleF(carte.X, carte.Y + 140 * k, w, 44 * k), centre);
        using (var f = new Font("Segoe UI Semibold", 40f)) using (var b = new LinearGradientBrush(new RectangleF(carte.X, carte.Y + 190 * k, w, 70 * k), Color.White, Color.FromArgb(170, 195, 230), 90f))
            g.DrawString(string.Format("{0:0} %", Math.Floor(affiche)), f, b, new RectangleF(carte.X, carte.Y + 188 * k, w, 72 * k), centre);
        // barre de progression en verre, remplissage chrome bleu avec un reflet qui glisse
        var piste = new RectangleF(carte.X + 56 * k, carte.Y + 276 * k, w - 112 * k, 14 * k);
        using (var p = Arrondi(piste, 7 * k)) using (var b = new SolidBrush(Color.FromArgb(40, 255, 255, 255))) g.FillPath(b, p);
        float lw = (float)(piste.Width * Math.Max(0.02, Math.Min(1, affiche / 100)));
        var plein = new RectangleF(piste.X, piste.Y, lw, piste.Height);
        using (var p = Arrondi(plein, 7 * k))
        {
            using (var b = new LinearGradientBrush(piste, Color.FromArgb(120, 190, 255), Color.FromArgb(70, 120, 255), 0f)) g.FillPath(b, p);
            using (var b = new LinearGradientBrush(new RectangleF(piste.X, piste.Y, piste.Width, piste.Height / 2 + 1), Color.FromArgb(150, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), 90f))
            { g.SetClip(p); g.FillRectangle(b, piste.X, piste.Y, piste.Width, piste.Height / 2); g.ResetClip(); }
            float x = piste.X + (reflet - 0.3f) * piste.Width;
            var zone = new RectangleF(x, piste.Y, piste.Width * 0.25f, piste.Height);
            using (var b = new LinearGradientBrush(new RectangleF(zone.X - 1, zone.Y, zone.Width + 2, zone.Height), Color.FromArgb(0, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), 0f))
            {
                b.InterpolationColors = new ColorBlend { Colors = new[] { Color.FromArgb(0, 255, 255, 255), Color.FromArgb(110, 255, 255, 255), Color.FromArgb(0, 255, 255, 255) }, Positions = new[] { 0f, 0.5f, 1f } };
                g.SetClip(p); g.FillRectangle(b, zone); g.ResetClip();
            }
        }
        using (var f = new Font("Segoe UI", 11f)) using (var b = new SolidBrush(Color.FromArgb(170, 185, 210)))
        {
            // Texte de l'etape sur deux lignes au plus (titres de mises a jour), coupe proprement sinon
            var deuxLignes = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Near, Trimming = StringTrimming.EllipsisWord };
            g.DrawString(texte, f, b, new RectangleF(carte.X + 28 * k, carte.Y + 296 * k, w - 56 * k, 46 * k), deuxLignes);
        }
        using (var f = new Font("Segoe UI", 9.5f)) using (var b = new SolidBrush(Color.FromArgb(120, 140, 170)))
            g.DrawString("Ne pas éteindre l'ordinateur  ·  Micro Concept Informatique", f, b, new RectangleF(carte.X, carte.Bottom - 44 * k, w, 30 * k), centre);
    }

    // Pause : aucun cable Ethernet branche. Anneau lumineux qui pulse, consigne et bouton pour continuer sans Internet.
    void DessinerCable(Graphics g, RectangleF carte, float k)
    {
        float w = carte.Width;
        var centre = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        double phase = (DateTime.Now - depuis).TotalSeconds % 2.0 / 2.0;
        var c = new PointF(carte.X + w / 2, carte.Y + 34 * k + 48 * k);
        for (int i = 0; i < 2; i++)
        {
            double ph = (phase + i * 0.5) % 1.0;
            float r = (float)(52 + ph * 46) * k;
            using (var pen = new Pen(Color.FromArgb((int)(150 * (1 - ph)), 120, 190, 255), 2.5f * k)) g.DrawEllipse(pen, c.X - r, c.Y - r, 2 * r, 2 * r);
        }
        using (var f = new Font("Segoe UI Light", 22f)) using (var b = new SolidBrush(Color.FromArgb(240, 244, 250)))
            g.DrawString("Branchez un câble Ethernet", f, b, new RectangleF(carte.X, carte.Y + 150 * k, w, 44 * k), centre);
        using (var f = new Font("Segoe UI", 11f)) using (var b = new SolidBrush(Color.FromArgb(185, 200, 222)))
            g.DrawString(texte, f, b, new RectangleF(carte.X + 40 * k, carte.Y + 198 * k, w - 80 * k, 70 * k), centre);
        bouton = new RectangleF(carte.X + (w - 260 * k) / 2, carte.Y + 290 * k, 260 * k, 42 * k);
        Verre(g, bouton, 21 * k, survol ? 60 : 30);
        using (var f = new Font("Segoe UI Semibold", 10.5f)) using (var b = new SolidBrush(Color.FromArgb(235, 242, 252)))
            g.DrawString("Continuer sans Internet", f, b, bouton, centre);
        using (var f = new Font("Segoe UI", 9.5f)) using (var b = new SolidBrush(Color.FromArgb(120, 140, 170)))
            g.DrawString("Micro Concept Informatique", f, b, new RectangleF(carte.X, carte.Bottom - 44 * k, w, 30 * k), centre);
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr apres, int x, int y, int cx, int cy, uint flags);
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint etat);
    public static void Lancer(string fichier, string iconePng, int pid)
    {
        try { SetProcessDPIAware(); } catch { }
        try { SetThreadExecutionState(0x80000003); } catch { }   // ni mise en veille ni ecran eteint tant que la page est affichee
        Application.EnableVisualStyles();
        Application.Run(new McieProgression(fichier, iconePng, pid));
    }
}

'@
[McieProgression]::Lancer('C:\MCIE\Logs\progression.txt', (Join-Path (Split-Path $PSScriptRoot -Parent) 'Assets\icone-mcie.png'), $ParentPid)
