// Ecran plein ecran affiche pendant PostInstall.ps1 (installation du bureau), dans le meme style que le logiciel MCIE-CLE.
// Compile sur le PC par Progression.ps1 avec Verre.cs (C# 5). Lit :
//   Logs\progression.txt : "pourcentage|cible de l'etape|texte|mode" (mode : vide, cable, redemarrage, powershell, office, transfert ou reglage), ecrit par Set-McieProgression
//   Logs\etapes.txt : une etape par ligne, "pourcentage de debut|nom|reporte" (reporte : vide ou 1), ecrit par Set-McieEtapes
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace Mcie
{
    public class Progression : Form
    {
        readonly string dossier; readonly int pidSuivi;
        readonly Image logo;
        readonly System.Windows.Forms.Timer minuteur = new System.Windows.Forms.Timer { Interval = 30 };
        readonly Stopwatch temps = Stopwatch.StartNew();
        double affiche, pct, cible;
        string texte = "Préparation", mode = "", listeLue = null;
        int[] debuts = { 0, 4, 12, 40, 45, 88, 93 };
        string[] noms = { "Réglages de Windows", "Applications", "Office", "Bureau et Internet", "Mises à jour Windows", "Bitdefender", "Vérification finale" };
        bool[] reportes = new bool[7];
        double depuis, lu = -1, fin = double.MaxValue;   // en secondes depuis l'ouverture : l'horloge du PC change quand Internet arrive
        double texteDepuis; int minutesVues = -1;   // chrono d'une mise a jour longue (meme texte depuis plus d'une minute)
        bool interrompu;
        float survolBouton, appuiBouton; bool survol, appui;
        bool passe;   // bouton « Passer » du bandeau Microsoft 365 deja clique
        static readonly int monPid = Process.GetCurrentProcess().Id;
        IntPtr cedeA;   // fenetre de connexion a qui le bandeau laisse la place (FenetreSurLeBandeau)

        Verre verre; float e = 1; Size taillePrete;
        RectangleF carte, etapes, bouton, zoneBarre, zoneRoue, zoneAnneaux, boutonBandeau;
        readonly List<Form> autresEcrans = new List<Form>();   // ecrans secondaires : simple fond sombre, le PC reste entierement couvert

        public Progression(string dossier, string logoPng, int pid)
        {
            this.dossier = dossier; pidSuivi = pid;
            try { logo = Image.FromFile(logoPng); } catch { }
            Couvrir(this, Screen.PrimaryScreen);
            AutoScaleMode = AutoScaleMode.None;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.Opaque, true);
            Lire();
            minuteur.Tick += delegate { Avancer(); };
            minuteur.Start();
        }
        // Un second ecran peut apparaitre ou changer de resolution pendant l'installation (cable branche, pilote graphique installe)
        void CouvrirAutres()
        {
            int i = 0;
            foreach (Screen s in Screen.AllScreens)
            {
                if (s.Primary || s.Bounds.IntersectsWith(Screen.PrimaryScreen.Bounds)) continue;    // un ecran duplique cacherait la page
                if (i == autresEcrans.Count)
                {
                    var f = new Form(); Couvrir(f, s);
                    f.FormClosing += (o, a) => { if (a.CloseReason == CloseReason.UserClosing && fin == double.MaxValue) a.Cancel = true; };
                    autresEcrans.Add(f); if (!Bandeau) try { f.Show(this); } catch { }
                }
                else if (autresEcrans[i].Bounds != s.Bounds) autresEcrans[i].Bounds = s.Bounds;
                i++;
            }
            while (autresEcrans.Count > i) { var f = autresEcrans[autresEcrans.Count - 1]; autresEcrans.RemoveAt(autresEcrans.Count - 1); f.Dispose(); }
        }
        static void Couvrir(Form f, Screen s)
        {
            f.FormBorderStyle = FormBorderStyle.None; f.StartPosition = FormStartPosition.Manual; f.Bounds = s.Bounds;
            f.TopMost = true; f.ShowInTaskbar = false; f.BackColor = Color.FromArgb(12, 14, 36); f.Cursor = Cursors.WaitCursor;
        }

        protected override void OnShown(EventArgs a)
        {
            base.OnShown(a);
            CouvrirAutres();
            Activate();
        }
        protected override void OnFormClosing(FormClosingEventArgs a) { if (a.CloseReason == CloseReason.UserClosing && fin == double.MaxValue) a.Cancel = true; base.OnFormClosing(a); }

        // Pendant que le technicien utilise la fenetre PowerShell, se connecte a Microsoft 365 dans Word, ou qu'une fenetre de Windows se regle toute
        // seule (Interface.ps1) : simple bandeau en bas de l'ecran, le bureau est libre. Microsoft 365 : plus large, avec un bouton « Passer »
        bool Bandeau { get { return (mode == "powershell" || mode == "reglage" || mode == "office") && fin == double.MaxValue; } }
        static Rectangle Place(bool bandeau, bool large)
        {
            if (!bandeau) return Screen.PrimaryScreen.Bounds;
            var z = Screen.PrimaryScreen.WorkingArea; float k = Math.Max(1, Screen.PrimaryScreen.Bounds.Height / 1080f); int w = (int)Math.Min(z.Width, (large ? 940 : 700) * k), h = (int)(88 * k);
            return new Rectangle(z.X + (z.Width - w) / 2, z.Bottom - h - (int)(20 * k), w, h);
        }
        void DessinerBandeau(Graphics g)
        {
            float l = ClientSize.Width / e;
            verre.Plaque(g, new RectangleF(0, 0, l, 88), 0, Color.Transparent, 104, false);
            var rond = new RectangleF(24, 22, 44, 44); using (var b = new SolidBrush(Teintes.Bleu)) g.FillEllipse(b, rond); verre.Bord(g, rond, 22, 0.8f);
            if (mode == "office") Verre.Symbole(g, "office", new RectangleF(34, 32, 24, 24), Color.White, 2.4f);
            else { Verre.Symbole(g, "fleche", new RectangleF(32, 33, 18, 22), Color.White, 3f); using (var s = new Pen(Color.White, 3f)) g.DrawLine(s, 47, 53, 57, 53); }
            float lt = l - 100;
            if (mode == "office")
            {
                boutonBandeau = new RectangleF(l - 154, 21, 130, 46); lt = boutonBandeau.X - 104;
                verre.Bouton(g, boutonBandeau, "Passer", "clair", survolBouton, appuiBouton, !passe, false, 15);
            }
            var police = verre.Police("gras", 18);   // petit ecran (bandeau Microsoft 365 moins large que prevu) : texte plus petit plutot que coupe
            if (mode == "office" && verre.Mesure(g, texte, police, 5000).Width > lt) police = verre.Police("gras", 15);
            verre.Texte(g, texte, police, Color.White, new RectangleF(88, 17, lt, 28), -1, 0);
            verre.Texte(g, mode == "reglage" ? "L'installation continue toute seule ensuite." : mode == "office" ? "L'installation reprendra toute seule ensuite, ou avec le bouton « Passer »." : "L'installation se terminera ensuite et le rapport s'ouvrira.", verre.Police("normal", 14), Teintes.Second, new RectangleF(88, 45, lt, 24), -1, 0);
        }

        // ------------------------------------------------------------------ Souris (bouton « Continuer sans Internet », bouton « Passer » du bandeau Microsoft 365)
        bool SurBouton(Point p) { return mode == "cable" ? bouton.Contains(p.X / e, p.Y / e) : mode == "office" && Bandeau && !passe && boutonBandeau.Contains(p.X / e, p.Y / e); }
        protected override void OnMouseMove(MouseEventArgs a)
        {
            base.OnMouseMove(a);
            survol = SurBouton(a.Location);
            var c = survol ? Cursors.Hand : mode == "cable" || Bandeau ? Cursors.Default : Cursors.WaitCursor;
            if (Cursor != c) Cursor = c;
        }
        protected override void OnMouseDown(MouseEventArgs a) { base.OnMouseDown(a); appui = a.Button == MouseButtons.Left && SurBouton(a.Location); }
        protected override void OnMouseUp(MouseEventArgs a)
        {
            base.OnMouseUp(a);
            if (appui && SurBouton(a.Location) && mode == "office")
            {   // PostInstall voit ce fichier, ferme Word et continue sans compte Microsoft 365
                try { File.WriteAllText(Path.Combine(dossier, "office365-passer.txt"), DateTime.Now.ToString()); } catch { }
                passe = true; survol = false; Cursor = Cursors.Default; Invalidate();
            }
            else if (appui && SurBouton(a.Location))
            {   // PostInstall voit ce fichier et passe la suite
                try { File.WriteAllText(Path.Combine(dossier, "sans-reseau.txt"), DateTime.Now.ToString()); } catch { }
                texte = "Suite de l'installation"; mode = ""; Cursor = Cursors.WaitCursor; Invalidate();
            }
            appui = false;
        }

        // ------------------------------------------------------------------ Suivi
        static string Contenu(string f)
        {
            try { using (var fs = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) using (var sr = new StreamReader(fs, Encoding.UTF8)) return sr.ReadToEnd().Trim(); }
            catch { return null; }
        }
        // Renvoie vrai si l'affichage change
        bool Lire()
        {
            bool change = false;
            var liste = Contenu(Path.Combine(dossier, "etapes.txt"));
            if (!string.IsNullOrEmpty(liste) && liste != listeLue)
            {
                var d = new List<int>(); var n = new List<string>(); var r = new List<bool>();
                foreach (var l in liste.Split('\n'))
                {
                    var c = l.Trim().Split('|'); int x;
                    if (c.Length < 2 || !int.TryParse(c[0], out x)) continue;
                    d.Add(x); n.Add(c[1]); r.Add(c.Length > 2 && c[2] == "1");
                }
                if (d.Count > 0) { debuts = d.ToArray(); noms = n.ToArray(); reportes = r.ToArray(); listeLue = liste; change = true; }
            }
            var t = Contenu(Path.Combine(dossier, "progression.txt"));
            var p = t == null ? new string[0] : t.Split('|');
            double a, b;
            if (p.Length < 3 || !double.TryParse(p[0], NumberStyles.Float, CultureInfo.InvariantCulture, out a) || !double.TryParse(p[1], NumberStyles.Float, CultureInfo.InvariantCulture, out b)) return change;
            b = Math.Max(a, b); var m = p.Length > 3 ? p[3] : "";
            if (a != pct || b != cible) depuis = temps.Elapsed.TotalSeconds;
            if (p[2] != texte) texteDepuis = temps.Elapsed.TotalSeconds;
            if (a != pct || p[2] != texte || m != mode) change = true;
            pct = a; cible = b; texte = p[2]; mode = m;
            if (mode != "office") passe = false;
            return change;
        }

        void Avancer()
        {
            double t = temps.Elapsed.TotalSeconds; bool tout = false;
            if (fin == double.MaxValue && t - lu > 0.5)
            {
                lu = t; tout = Lire(); ResterDevant();
                if (pct >= 100) { fin = t + 2.6; tout = true; }
                else if (pidSuivi > 0 && mode != "redemarrage" && !Vivant(pidSuivi)) { interrompu = true; mode = ""; fin = t + 12; tout = true; }
            }
            int mn = Chrono(t); if (mn != minutesVues) { minutesVues = mn; tout = true; }
            // avance doucement vers la fin de l'etape (longues etapes : Office), sans jamais l'atteindre
            double objectif = pct >= 100 ? 100 : pct + (cible - pct) * (1 - Math.Exp(-(t - depuis) / 180.0));
            affiche = Math.Max(affiche, affiche + (objectif - affiche) * 0.06);
            survolBouton += ((survol ? 1 : 0) - survolBouton) * 0.25f; appuiBouton += ((appui ? 1 : 0) - appuiBouton) * 0.4f;
            if (t > fin) { Opacity -= 0.06; if (Opacity <= 0.05) { minuteur.Stop(); Close(); return; } }
            if (tout) Invalidate();
            else if (Bandeau) { if (mode == "office" && (Math.Abs(survolBouton - (survol ? 1 : 0)) > 0.01f || Math.Abs(appuiBouton - (appui ? 1 : 0)) > 0.01f)) Invalidate(Px(Verre.Reduit(boutonBandeau, -10))); return; }
            else if (mode == "cable") { Invalidate(Px(zoneAnneaux)); Invalidate(Px(Verre.Reduit(bouton, -10))); Invalidate(Px(zoneRoue)); }
            else if (fin == double.MaxValue) { Invalidate(Px(zoneBarre)); Invalidate(Px(zoneRoue)); }
        }
        // Minutes passees sur la meme mise a jour (installation ou telechargement), -1 avant la premiere minute ou pour une autre etape.
        // Windows ne dit pas ou il en est pendant l'installation d'une mise a jour : sans cela, l'ecran semble bloque (outil KB890830 sur un Acer).
        int Chrono(double t)
        {
            if (mode != "" || !(texte.StartsWith("Installation des mises à jour") || texte.StartsWith("Téléchargement des mises à jour"))) return -1;
            int mn = (int)((t - texteDepuis) / 60);
            return mn >= 1 ? mn : -1;
        }
        static bool Vivant(int pid) { try { using (var p = Process.GetProcessById(pid)) return !p.HasExited; } catch (ArgumentException) { return false; } catch { return true; } }

        // Lance par Start-Process -WindowStyle Hidden : Windows peut cacher la premiere fenetre affichee, elle est donc remontree.
        // Toujours en plein ecran et devant : jamais reduite (Win+D), recalee si la resolution change (pilote graphique des mises a jour),
        // et remise au premier plan quand l'explorateur redemarre.
        void ResterDevant()
        {
            if (!IsHandleCreated) return;
            try
            {
                // Transfert de donnees : l'utilitaire dit lui-meme que l'installation l'attend. Cette page se cache, rien ne couvre ses boutons
                if (mode == "transfert" && fin == double.MaxValue) { foreach (Form f in autresEcrans) if (f.Visible) f.Visible = false; if (IsWindowVisible(Handle)) ShowWindow(Handle, 0); return; }
                if (WindowState != FormWindowState.Normal) WindowState = FormWindowState.Normal;
                var place = Place(Bandeau, mode == "office");
                if (Bounds != place) { Bounds = place; Invalidate(); }
                CouvrirAutres();
                foreach (Form f in autresEcrans) if (f.Visible == Bandeau) f.Visible = !Bandeau;
                if (!IsWindowVisible(Handle)) { ShowWindow(Handle, 5); SetForegroundWindow(Handle); }
                var devant = mode == "office" && Bandeau ? FenetreSurLeBandeau() : IntPtr.Zero;
                if (devant == IntPtr.Zero) { SetWindowPos(Handle, new IntPtr(-1), 0, 0, 0, 0, 0x0013); cedeA = IntPtr.Zero; }
                else if (devant != cedeA) { SetWindowPos(Handle, new IntPtr(-2), 0, 0, 0, 0, 0x0013); SetWindowPos(Handle, devant, 0, 0, 0, 0, 0x0013); cedeA = devant; }
                if (!Bandeau) FermerMenuDemarrer();
                foreach (Form f in autresEcrans) if (f.IsHandleCreated && f.Visible) { if (f.WindowState != FormWindowState.Normal) f.WindowState = FormWindowState.Normal; SetWindowPos(f.Handle, new IntPtr(-1), 0, 0, 0, 0, 0x0013); }
            }
            catch { }
        }

        // Connexion a Microsoft 365 : la fenetre active d'un autre programme qui chevauche le bandeau sans pouvoir le couvrir entierement (fenetre de
        // connexion de Word ou de Windows, sur un petit ecran) passe devant lui, pour ne jamais en cacher les boutons. Une fenetre plus large (Word,
        // le bureau) reste derriere : le bouton « Passer » reste visible.
        IntPtr FenetreSurLeBandeau()
        {
            var h = GetForegroundWindow(); if (h == IntPtr.Zero || h == Handle || !IsWindowVisible(h)) return IntPtr.Zero;
            uint pid; GetWindowThreadProcessId(h, out pid); if (pid == 0 || pid == monPid) return IntPtr.Zero;
            Rect r; if (!GetWindowRect(h, out r)) return IntPtr.Zero;
            var f = Rectangle.FromLTRB(r.Gauche, r.Haut, r.Droite, r.Bas);
            return f.Width < Bounds.Width && f.IntersectsWith(Bounds) ? h : IntPtr.Zero;
        }
        [StructLayout(LayoutKind.Sequential)] struct Rect { public int Gauche, Haut, Droite, Bas; }
        [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Rect r);

        // Windows ouvre tout seul le menu Demarrer a la premiere ouverture de session, par-dessus cette page (vu apres une mise a niveau) :
        // la touche Echap le referme. Rien n'est envoye a une autre fenetre.
        static void FermerMenuDemarrer()
        {
            uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); if (pid == 0) return;
            string nom; using (var p = Process.GetProcessById((int)pid)) nom = p.ProcessName;
            if (nom != "StartMenuExperienceHost" && nom != "SearchHost") return;
            keybd_event(27, 0, 0, UIntPtr.Zero); keybd_event(27, 0, 2, UIntPtr.Zero);
        }

        // ------------------------------------------------------------------ Dessin
        Rectangle Px(RectangleF r) { return Rectangle.FromLTRB((int)Math.Floor(r.Left * e) - 1, (int)Math.Floor(r.Top * e) - 1, (int)Math.Ceiling(r.Right * e) + 1, (int)Math.Ceiling(r.Bottom * e) + 1); }

        // Tout est agrandi selon la taille de l'ecran, quelle que soit sa resolution
        void Preparer()
        {
            if (verre != null && taillePrete == ClientSize) return;
            if (verre != null) verre.Dispose();
            taillePrete = ClientSize;
            if (Bandeau) { e = ClientSize.Height / 88f; verre = new Verre(e, (int)Math.Ceiling(ClientSize.Width / e), 88); return; }
            e = Math.Min(ClientSize.Width / 1180f, ClientSize.Height / 780f);
            float l = ClientSize.Width / e, h = ClientSize.Height / e, x = (l - 924) / 2, y = (h - 610) / 2;
            verre = new Verre(e, (int)Math.Ceiling(l), (int)Math.Ceiling(h));
            carte = new RectangleF(x, y + 98, 606, 512); etapes = new RectangleF(x + 624, y + 98, 300, 512);
            zoneBarre = new RectangleF(carte.X + 26, carte.Y + 58, carte.Width - 52, 182);
            zoneAnneaux = new RectangleF(carte.X + carte.Width / 2 - 112, carte.Y + 26, 224, 224);
            bouton = new RectangleF(carte.X + (carte.Width - 270) / 2, carte.Bottom - 92, 270, 46);
        }

        protected override void OnPaint(PaintEventArgs a)
        {
            if (ClientSize.Width < 200 || ClientSize.Height < (Bandeau ? 40 : 150) || (Bandeau && ClientSize.Height > ClientSize.Width / 4)) return;
            Preparer();
            var g = a.Graphics; double t = temps.Elapsed.TotalSeconds;
            g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBilinear; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.ScaleTransform(e, e);
            verre.Fond(g, new RectangleF(a.ClipRectangle.X / e, a.ClipRectangle.Y / e, a.ClipRectangle.Width / e, a.ClipRectangle.Height / e));
            if (Bandeau) { DessinerBandeau(g); return; }
            if (logo != null) g.DrawImage(logo, new RectangleF(carte.X - 2, carte.Y - 98, 76f * logo.Width / logo.Height, 76));
            verre.Plaque(g, carte, 32, Color.Transparent, 104, true);

            bool fini = pct >= 100; int actuelle = 0;
            for (int i = 0; i < debuts.Length; i++) if (pct >= debuts[i]) actuelle = i;
            var etats = new int[noms.Length]; var titres = (string[])noms.Clone();
            for (int i = 0; i < noms.Length; i++)
            {
                etats[i] = fini || i < actuelle ? 2 : i > actuelle ? 0 : interrompu ? 3 : 1;
                if (reportes[i]) { etats[i] = 4; titres[i] = noms[i].Replace(" Windows", "") + " (plus tard)"; }
            }
            zoneRoue = verre.Etapes(g, etapes, titres, etats, t);

            if (fini || interrompu) DessinerFin(g, fini);
            else if (mode == "cable") DessinerCable(g, t);
            else DessinerAvancement(g, t);
        }

        void DessinerAvancement(Graphics g, double t)
        {
            float x = carte.X + 36, w = carte.Width - 72;
            verre.Texte(g, "Préparation de votre PC", verre.Police("gras", 17), Teintes.Second, new RectangleF(x, carte.Y + 32, w, 26));
            var nombre = ((int)affiche).ToString(); var grand = verre.Police("fin", 118);
            verre.Texte(g, nombre, grand, Color.White, new RectangleF(x - 6, carte.Y + 54, 300, 170));
            verre.Texte(g, "%", verre.Police("fin", 44), Teintes.Second, new RectangleF(x + verre.Mesure(g, nombre, grand, 400).Width + 4, carte.Y + 84, 80, 60));
            verre.Barre(g, new RectangleF(x, carte.Y + 212, w, 22), (float)(affiche / 100), t);

            // "Installation des mises a jour (3/12) : nom de la mise a jour" : le nom va sur la ligne du dessous
            string titre = texte, detail = ""; int i = texte.IndexOf(" : ");
            if (i > 0) { titre = texte.Substring(0, i); detail = texte.Substring(i + 3); }
            var gras = verre.Police("gras", 20);
            verre.Texte(g, titre, gras, Teintes.Texte, new RectangleF(x, carte.Y + 262, w, 56), -1, -1, true);
            float bas = carte.Y + 270 + Math.Min(56, verre.Mesure(g, titre, gras, w).Height);
            verre.Texte(g, mode == "redemarrage" && detail == "" ? "L'installation reprendra toute seule." : detail, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x, bas, w, 42), -1, -1, true);
            if (minutesVues >= 1) verre.Texte(g, "En cours depuis " + minutesVues + " min : certaines mises à jour sont longues, c'est normal.", verre.Police("normal", 13), Teintes.Tiers, new RectangleF(x, bas + 46, w, 22));
            if (pct < 88) verre.Texte(g, "Le PC peut redémarrer tout seul plusieurs fois pendant les mises à jour.", verre.Police("normal", 13), Teintes.Tiers, new RectangleF(x, carte.Bottom - 104, w, 22));
            verre.Texte(g, "Ne pas éteindre l'ordinateur.", verre.Police("normal", 13), Teintes.Orange, new RectangleF(x, carte.Bottom - 78, w, 22));
        }

        // Pause : aucun cable Ethernet branche. Anneaux de lumiere, consigne et bouton pour continuer sans Internet.
        void DessinerCable(Graphics g, double t)
        {
            float cx = carte.X + carte.Width / 2, cy = carte.Y + 138;
            for (int i = 0; i < 3; i++)
            {
                double ph = (t / 2.6 + i / 3.0) % 1.0; float r = (float)(40 + ph * 66);
                using (var s = new Pen(Color.FromArgb((int)(150 * (1 - ph)), 120, 190, 255), 2f)) g.DrawEllipse(s, cx - r, cy - r, 2 * r, 2 * r);
            }
            var rond = new RectangleF(cx - 40, cy - 40, 80, 80);
            using (var b = new SolidBrush(Teintes.A(210, Teintes.Bleu))) g.FillEllipse(b, rond);
            verre.Bord(g, rond, 40, 0.9f);
            Verre.Symbole(g, "reseau", Verre.Reduit(rond, 23), Color.White, 2.6f);
            float x = carte.X + 56, w = carte.Width - 112;
            verre.Texte(g, "Branchez un câble Ethernet", verre.Police("gras", 28), Color.White, new RectangleF(carte.X, carte.Y + 262, carte.Width, 40), 0);
            verre.Texte(g, texte, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x, carte.Y + 310, w, 64), 0, -1, true);
            verre.Bouton(g, bouton, "Continuer sans Internet", "verre", survolBouton, appuiBouton, true, false, 15);
        }

        void DessinerFin(Graphics g, bool ok)
        {
            float x = carte.X + 56, w = carte.Width - 112, cx = carte.X + carte.Width / 2;
            var rond = new RectangleF(cx - 56, carte.Y + 110, 112, 112); var teinte = ok ? Teintes.Vert : Teintes.Rouge;
            using (var b = new SolidBrush(Teintes.A(50, teinte))) g.FillEllipse(b, rond);
            using (var b = new SolidBrush(teinte)) g.FillEllipse(b, Verre.Reduit(rond, 12));
            verre.Bord(g, Verre.Reduit(rond, 12), 60, 0.9f);
            Verre.Symbole(g, ok ? "ok" : "attention", Verre.Reduit(rond, 34), Color.White, 5f);
            verre.Texte(g, ok ? "Votre PC est prêt" : "L'installation s'est arrêtée", verre.Police("gras", 30), Color.White, new RectangleF(carte.X, carte.Y + 250, carte.Width, 44), 0);
            verre.Texte(g, ok ? "Le rapport de vérification va s'ouvrir." : "Elle n'est pas terminée. \nLe détail est dans C:\\MCIE\\Logs\\postinstall.log", verre.Police("normal", 15), Teintes.Second, new RectangleF(x, carte.Y + 302, w, 64), 0, -1, true);
        }

        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll")] static extern void keybd_event(byte touche, byte code, uint options, UIntPtr info);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr apres, int x, int y, int cx, int cy, uint flags);
        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint etat);
        public static void Lancer(string dossier, string logoPng, int pid)
        {
            Ecrans.Net();
            try { SetThreadExecutionState(0x80000003); } catch { }   // ni mise en veille ni ecran eteint tant que la page est affichee
            Application.EnableVisualStyles();
            Application.Run(new Progression(dossier, logoPng, pid));
        }
    }
}
