// Pages du transfert de donnees : ancien profil et profil de ce PC, choix des dossiers et logiciels, copie, resultat.
// Meme dessin que les autres logiciels de MCIE (tools\app\Socle.cs, MCIE\Scripts\Verre.cs), boutons de fenetre de Windows en haut a droite.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Windows.Forms;

namespace Mcie
{
    class Fenetre : FenetreVerre
    {
        readonly Options o;
        readonly string systeme;
        List<Profil> profils; readonly List<string> illisibles = new List<string>(); bool recherche;
        int choisi = -1, defil;
        List<string> ici = new List<string>(); int dest;
        Profil ancien; List<Element> elements = new List<Element>();
        Conflit regle = Conflit.LesDeux;
        Transfert t; bool statutEcrit, fermetureVoulue;
        volatile bool arretMesure;
        readonly List<KeyValuePair<double, long>> mesures = new List<KeyValuePair<double, long>>();
        double vitesse;

        public Fenetre(Options options) : base(980, 680, "MCIE - Transfert de données")
        {
            o = options; ordre = new[] { "source", "choix", "copie", "fin" }; page = "source";
            var test = Environment.GetEnvironmentVariable("MCIE_TRANSFERT_SYSTEME");
            systeme = !string.IsNullOrEmpty(test) ? test : Fs.Windows ? Path.GetPathRoot(Environment.SystemDirectory) : "/";
            ici = Analyse.ProfilsIci(systeme);
            var voulu = o.Destination ?? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            if (!string.IsNullOrEmpty(voulu) && !ici.Any(x => x.Equals(voulu.TrimEnd('\\', '/'), StringComparison.OrdinalIgnoreCase)) && Directory.Exists(voulu)) ici.Insert(0, voulu.TrimEnd('\\', '/'));
            dest = Math.Max(0, ici.FindIndex(x => x.Equals((voulu ?? "").TrimEnd('\\', '/'), StringComparison.OrdinalIgnoreCase)));
        }
        string Cible { get { return dest < ici.Count ? ici[dest] : null; } }
        string Journal
        {
            get
            {
                var d = o.Journal ?? Path.Combine(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MCIE"), "Transfert");
                return Path.Combine(d, "transfert-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".log");
            }
        }

        protected override void OnShown(EventArgs a)
        {
            base.OnShown(a); Chercher();
            // Lance par l'installation depuis un script cache : Windows le laisserait derriere les autres fenetres
            if (o.Installation) { TopMost = true; Activate(); var h = new System.Windows.Forms.Timer { Interval = 800 }; h.Tick += delegate { h.Dispose(); TopMost = false; Activate(); }; h.Start(); }
        }
        // Un disque branche ou retire : la liste se refait toute seule
        protected override void WndProc(ref System.Windows.Forms.Message m)
        {
            base.WndProc(ref m);
            if (m.Msg == 0x0219 && ((int)m.WParam == 0x8000 || (int)m.WParam == 0x8004) && page == "source") { var h = new System.Windows.Forms.Timer { Interval = 1500 }; h.Tick += delegate { h.Dispose(); if (page == "source") Chercher(); }; h.Start(); }
        }
        void Chercher()
        {
            if (recherche) return; recherche = true; Invalidate();
            Fil(() =>
            {
                var l = new List<string>(); var p = Analyse.Profils(systeme, l).OrderByDescending(x => x.Usb).ThenByDescending(x => x.Utilise).ToList();
                Ici(() =>
                {
                    var avant = choisi >= 0 && profils != null && choisi < profils.Count ? profils[choisi].Dossier : null;
                    profils = p; illisibles.Clear(); illisibles.AddRange(l); recherche = false; defil = 0;
                    choisi = avant != null ? p.FindIndex(x => x.Dossier == avant) : p.Count == 1 ? 0 : -1;
                    Invalidate();
                });
            });
        }

        protected override bool FondMobile { get { return page != "copie"; } }
        protected override bool Vivre(bool tout)
        {
            bool vit = recherche || (page == "choix" && elements.Any(e => e.Present && !e.Mesure)) || (page == "copie" && t != null);
            if (!vit || WindowState == FormWindowState.Minimized) return false;
            if (page == "copie" && t != null)
            {
                double s = chrono.Elapsed.TotalSeconds;
                if (mesures.Count == 0 || s - mesures[mesures.Count - 1].Key >= 0.5) { mesures.Add(new KeyValuePair<double, long>(s, t.Fait)); if (mesures.Count > 20) mesures.RemoveAt(0); }
                if (mesures.Count > 2) { var a = mesures[0]; var b = mesures[mesures.Count - 1]; if (b.Key > a.Key) vitesse = (b.Value - a.Value) / (b.Key - a.Key); }
                if (t.Phase == "fin") { var x = t; t = null; Fini(x); return true; }
            }
            if (!tout) Invalidate();
            return true;
        }

        // ================================================================== Pages
        protected override void Page(Graphics g)
        {
            Cadre(g);
            if (page == "source") PageSource(g);
            else if (page == "choix") PageChoix(g);
            else if (page == "copie") PageCopie(g);
            else PageFin(g);
        }
        void EnTete(Graphics g, string titre, string detail, Action retour)
        {
            float x = 224;
            if (retour != null)
            {
                var r = new RectangleF(x, 49, 44, 44); Bouton(g, "retour", r, "", "verre", retour);
                if (Vu(r)) using (var s = new Pen(Color.White, 2.2f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round }) g.DrawLines(s, new[] { new PointF(r.X + 25, r.Y + 14), new PointF(r.X + 17, r.Y + 22), new PointF(r.X + 25, r.Y + 30) });
                x += 62;
            }
            verre.Texte(g, titre, verre.Police("gras", 27), Teintes.Texte, new RectangleF(x, 40, 900 - x, 36));
            verre.Texte(g, detail, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x + 1, 78, 940 - x, 24));
        }
        void Titre(Graphics g, string t, float x, float y, float w, string droite = null)
        {
            verre.Texte(g, t, verre.Police("gras", 16), Teintes.Texte, new RectangleF(x, y, w, 24), -1, 0);
            if (droite != null) verre.Texte(g, droite, verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x, y, w, 24), 1, 0);
        }
        // Case a cocher en verre : toute la tuile est cliquable
        void Case(Graphics g, string id, RectangleF r, string nom, string detail, bool coche, bool actif, Action clic, string note = null)
        {
            if (actif) zones.Add(new Zone { Id = id, R = r, Clic = clic });
            float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, actif && survol == id ? 1 : 0, 260, 30))), c = (float)Math.Max(0, Math.Min(1.15, Vers("c:" + id, coche ? 1 : 0, 300, 24)));
            if (!Vu(r)) return;
            using (var p = Verre.Forme(r, 16))
            {
                using (var b = new SolidBrush(Color.FromArgb((int)((actif ? 20 : 8) + 16 * s), 255, 255, 255))) g.FillPath(b, p);
                if (c > 0.01f) using (var b = new LinearGradientBrush(Verre.Reduit(r, -1), Color.FromArgb((int)(70 * Math.Min(1, c)), 64, 150, 255), Color.FromArgb((int)(26 * Math.Min(1, c)), 64, 150, 255), 0f)) g.FillPath(b, p);
                verre.Bord(g, r, 16, actif ? 0.5f + 0.2f * s : 0.25f);
                if (focus == id) using (var t2 = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t2, p);
            }
            var o2 = new RectangleF(r.X + 16, r.Y + (note != null ? 16 : (r.Height - 22) / 2), 22, 22);
            using (var p = Verre.Forme(o2, 7))
            {
                if (coche) using (var b = new LinearGradientBrush(Verre.Reduit(o2, -1), Color.FromArgb(110, 186, 255), Color.FromArgb(24, 124, 255), 90f)) g.FillPath(b, p);
                else using (var t2 = new Pen(Color.FromArgb(actif ? 150 : 60, 255, 255, 255), 1.6f)) g.DrawPath(t2, p);
            }
            if (coche) { var m = g.Transform; float z = Math.Min(1.15f, c), cx = o2.X + 11, cy = o2.Y + 11; g.TranslateTransform(cx, cy); g.ScaleTransform(z, z); g.TranslateTransform(-cx, -cy); Verre.Symbole(g, "ok", Verre.Reduit(o2, 4), Color.White, 2.4f); g.Transform = m; m.Dispose(); }
            float x = r.X + 50, w = r.Width - 62;
            if (note == null)
            {
                verre.Texte(g, nom, verre.Police("gras", 15), actif ? Teintes.Texte : Teintes.Tiers, new RectangleF(x, r.Y + r.Height / 2 - 21, w, 22), -1, 0);
                verre.Texte(g, detail, verre.Police("normal", 12.5f), actif ? Teintes.Second : Teintes.Tiers, new RectangleF(x, r.Y + r.Height / 2 + 1, w, 20), -1, 0);
            }
            else
            {
                verre.Texte(g, nom, verre.Police("gras", 15), actif ? Teintes.Texte : Teintes.Tiers, new RectangleF(x, r.Y + 14, w, 22), -1, 0);
                verre.Texte(g, detail, verre.Police("normal", 13), actif ? Teintes.Second : Teintes.Tiers, new RectangleF(x, r.Y + 36, w, 20), -1, 0);
                verre.Texte(g, note, verre.Police("normal", 12), Teintes.Tiers, new RectangleF(x, r.Y + 56, w, 32), -1, -1, true);
            }
        }
        void BoutonPasser(Graphics g, float largeur)
        {
            Bouton(g, "passer", new RectangleF(28, 606, largeur, 52), "Ne pas faire de transfert", "verre", Passer, true, 15);
        }

        // ------------------------------------------------------------------ 1. Ancien profil et profil de ce PC
        void PageSource(Graphics g)
        {
            EnTete(g, "Transfert de données", "Branchez l'ancien disque (boîtier ou adaptateur USB), puis choisissez le profil à récupérer.", null);
            var r = new RectangleF(28, 124, 560, 466);
            if (Vu(r)) verre.Plaque(g, r, 30, Color.Transparent, 104, true);
            Titre(g, "Ancien profil", r.X + 26, r.Y + 22, 300);
            Bouton(g, "chercher", new RectangleF(r.Right - 152, r.Y + 16, 128, 36), recherche ? "Recherche…" : "Rafraîchir", "verre", Chercher, !recherche, 13);
            float y = r.Y + 68; const int visibles = 5;
            if (profils == null || (recherche && profils.Count == 0))
                verre.Texte(g, "Recherche des disques branchés…", verre.Police("normal", 15), Teintes.Second, new RectangleF(r.X + 26, y + 10, r.Width - 52, 30));
            else if (profils.Count == 0)
            {
                var o2 = new RectangleF(r.X + r.Width / 2 - 34, y + 40, 68, 68);
                using (var b = new SolidBrush(Color.FromArgb(40, 255, 255, 255))) g.FillEllipse(b, o2);
                Verre.Symbole(g, "cle", Verre.Reduit(o2, 18), Color.White, 2.2f);
                verre.Texte(g, "Aucun ancien profil trouvé", verre.Police("gras", 18), Teintes.Texte, new RectangleF(r.X + 26, y + 124, r.Width - 52, 28), 0, 0);
                verre.Texte(g, "Branchez l'ancien disque : il apparaît ici tout seul. Un profil Windows est un dossier de « Users » sur ce disque.", verre.Police("normal", 14), Teintes.Second, new RectangleF(r.X + 60, y + 158, r.Width - 120, 60), 0, -1, true);
            }
            else
            {
                defil = Math.Max(0, Math.Min(defil, profils.Count - visibles));
                for (int i = defil; i < Math.Min(profils.Count, defil + visibles); i++, y += 70)
                {
                    int n = i; var p = profils[i]; var c = new RectangleF(r.X + 18, y, r.Width - 36, 62); var id = "profil-" + i;
                    zones.Add(new Zone { Id = id, R = c, Clic = () => { choisi = n; Invalidate(); } });
                    float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id ? 1 : 0, 260, 30)));
                    if (!Vu(c)) continue;
                    using (var f = Verre.Forme(c, 18))
                    {
                        if (choisi == i) using (var b = new LinearGradientBrush(Verre.Reduit(c, -1), Color.FromArgb(200, 64, 146, 255), Color.FromArgb(160, 30, 110, 240), 90f)) g.FillPath(b, f);
                        else using (var b = new SolidBrush(Color.FromArgb((int)(18 + 20 * s), 255, 255, 255))) g.FillPath(b, f);
                        verre.Bord(g, c, 18, 0.5f);
                        if (focus == id) using (var t2 = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t2, f);
                    }
                    var o2 = new RectangleF(c.X + 18, c.Y + 21, 20, 20);
                    if (choisi == i) { g.FillEllipse(Brushes.White, o2); using (var b = new SolidBrush(Color.FromArgb(30, 110, 240))) g.FillEllipse(b, Verre.Reduit(o2, 6)); }
                    else using (var t2 = new Pen(Color.FromArgb(110, 255, 255, 255), 1.6f)) g.DrawEllipse(t2, Verre.Reduit(o2, 1));
                    verre.Texte(g, p.Nom, verre.Police("gras", 16), Teintes.Texte, new RectangleF(c.X + 54, c.Y + 9, c.Width - 140, 24), -1, 0);
                    verre.Texte(g, p.Ligne, verre.Police("normal", 12.5f), choisi == i ? Color.FromArgb(230, 255, 255, 255) : Teintes.Second, new RectangleF(c.X + 54, c.Y + 33, c.Width - 70, 20), -1, 0);
                    if (p.Usb) Badge(g, "USB", choisi == i ? Color.White : Teintes.Bleu, c.Right - 16, c.Y + 12);
                }
                if (profils.Count > visibles) verre.Texte(g, (defil + 1) + "-" + Math.Min(profils.Count, defil + visibles) + " sur " + profils.Count + " (molette)", verre.Police("normal", 12), Teintes.Tiers, new RectangleF(r.X + 26, r.Bottom - 74, r.Width - 52, 18), 1, 0);
            }
            if (illisibles.Count > 0)
                verre.Texte(g, "Illisible : " + string.Join(", ", illisibles) + ". Chiffré par BitLocker ? Ouvrez-le d'abord dans l'Explorateur avec sa clé de récupération.", verre.Police("normal", 12), Teintes.Orange, new RectangleF(r.X + 26, r.Bottom - 74, r.Width - 52, 34), -1, -1, true);
            Lien(g, "dossier", new RectangleF(r.X + 26, r.Bottom - 38, r.Width - 52, 22), "Profil absent de la liste ? Choisir son dossier sur l'ancien disque…", Teintes.Second, ChoisirProfil);

            var d = new RectangleF(604, 124, 348, 466);
            if (Vu(d)) verre.Plaque(g, d, 30, Color.Transparent, 104, true);
            Titre(g, "Vers ce PC", d.X + 26, d.Y + 22, 300);
            verre.Texte(g, "Profil qui reçoit les données", verre.Police("gras", 13), Teintes.Second, new RectangleF(d.X + 28, d.Y + 62, 280, 20), -1, 0);
            if (ici.Count > 0) Deroulant(g, "dest", new RectangleF(d.X + 24, d.Y + 86, d.Width - 48, 44), "Choisir", ici.Select(x => Path.GetFileName(x)).ToArray(), dest, i => { dest = i; Invalidate(); });
            else verre.Texte(g, "Aucun profil sur ce PC", verre.Police("normal", 14), Teintes.Rouge, new RectangleF(d.X + 28, d.Y + 94, 290, 24), -1, 0);
            if (Cible != null)
            {
                long libre = Fs.Libre(Cible);
                verre.Texte(g, Cible + (libre >= 0 ? "  ·  " + Fs.Taille(libre) + " libres" : ""), verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(d.X + 28, d.Y + 138, d.Width - 56, 20), -1, 0);
            }
            float yl = d.Y + 186;
            foreach (var l in new[] { new[] { "ok", "Rien n'est écrit ni effacé sur l'ancien disque." }, new[] { "image", "Les dossiers sont fusionnés : ce qui est déjà sur ce PC reste." }, new[] { "mail", "Outlook, Chrome et Firefox sont proposés s'ils sont sur l'ancien disque." } })
            {
                var o2 = new RectangleF(d.X + 26, yl, 34, 34);
                using (var b = new SolidBrush(Color.FromArgb(34, 255, 255, 255))) g.FillEllipse(b, o2);
                Verre.Symbole(g, l[0], Verre.Reduit(o2, 10), Color.White, 1.8f);
                verre.Texte(g, l[1], verre.Police("normal", 13.5f), Teintes.Second, new RectangleF(d.X + 72, yl - 1, d.Width - 96, 40), -1, 0, true);
                yl += 58;
            }
            BoutonPasser(g, 280);
            Bouton(g, "continuer", new RectangleF(604, 606, 348, 52), "Continuer", "accent", Continuer, profils != null && choisi >= 0 && choisi < profils.Count && Cible != null, 17);
        }
        protected override void OnMouseWheel(MouseEventArgs a)
        {
            base.OnMouseWheel(a);
            if (page == "source" && feuille == null && profils != null && profils.Count > 5) { defil = Math.Max(0, Math.Min(profils.Count - 5, defil + (a.Delta > 0 ? -1 : 1))); Invalidate(); }
            if (page == "choix" && feuille == null) { var n = elements.Count(e => e.Perso); defilPerso = Math.Max(0, Math.Min(n - 3, defilPerso + (a.Delta > 0 ? -1 : 1))); Invalidate(); }
        }
        void ChoisirProfil()
        {
            using (var f = new FolderBrowserDialog { Description = "Dossier du profil sur l'ancien disque (par exemple E:\\Users\\Jean)", ShowNewFolderButton = false })
            {
                if (f.ShowDialog(this) != DialogResult.OK) return;
                var p = f.SelectedPath.TrimEnd('\\');
                if (p.Equals(Cible, StringComparison.OrdinalIgnoreCase)) { Message("Même dossier", "C'est le profil de ce PC qui reçoit les données. Choisissez celui de l'ancien disque.", "OK", null); return; }
                if (profils == null) profils = new List<Profil>();
                var nouveau = new Profil { Dossier = p, Nom = Path.GetFileName(p) == "" ? p : Path.GetFileName(p), Lettre = Path.GetPathRoot(p).TrimEnd('\\'), Disque = "dossier choisi" };
                profils.Insert(0, nouveau); choisi = 0; defil = 0; Invalidate();
            }
        }
        void Continuer()
        {
            ancien = profils[choisi];
            if (ancien.Dossier.Equals(Cible, StringComparison.OrdinalIgnoreCase)) { Message("Même profil", "L'ancien profil et celui de ce PC sont le même dossier.", "OK", null); return; }
            arretMesure = true;
            var l = Analyse.Elements(ancien.Dossier, Cible);
            elements = l; arretMesure = false; defilPerso = 0;
            Mesurer(l);
            Aller("choix");
        }
        void Mesurer(IEnumerable<Element> liste)
        {
            var l = liste.Where(e => e.Present && !e.Mesure).ToList();
            Fil(() => { foreach (var e in l) { if (arretMesure) return; Analyse.Mesurer(e, () => arretMesure); } });
            Animer();
        }

        // ------------------------------------------------------------------ 2. Dossiers et logiciels
        int defilPerso;
        void PageChoix(Graphics g)
        {
            EnTete(g, "Que faut-il récupérer ?", ancien.Nom + " (" + ancien.Lettre + ")   →   " + Path.GetFileName(Cible) + " sur ce PC", () => { arretMesure = true; Aller("source"); });
            var r = new RectangleF(28, 124, 560, 466);
            if (Vu(r)) verre.Plaque(g, r, 30, Color.Transparent, 104, true);
            var dossiers = elements.Where(e => !e.Appli && !e.Perso).ToList();
            Titre(g, "Dossiers", r.X + 26, r.Y + 20, r.Width - 52, dossiers.Count(e => e.Coche) + " sur " + dossiers.Count(e => e.Present));
            for (int i = 0; i < dossiers.Count; i++)
            {
                var e = dossiers[i]; var c = new RectangleF(r.X + 20 + (i % 2) * 268, r.Y + 54 + (i / 2) * 66, 252, 58);
                Case(g, "el-" + e.Id, c, e.Nom, DetailTaille(e), e.Coche && e.Present, e.Present, () => { e.Coche = !e.Coche; Invalidate(); });
            }
            // Dossiers ajoutes a la main
            float y = r.Y + 54 + 4 * 66 + 6; var persos = elements.Where(e => e.Perso).ToList();
            using (var s = new Pen(Color.FromArgb(40, 255, 255, 255), 1)) g.DrawLine(s, r.X + 26, y - 4, r.Right - 26, y - 4);
            verre.Texte(g, "Autres dossiers", verre.Police("gras", 14), Teintes.Texte, new RectangleF(r.X + 26, y + 6, 200, 24), -1, 0);
            Bouton(g, "ajouter", new RectangleF(r.Right - 196, y + 2, 172, 34), "+ Ajouter un dossier", "verre", AjouterDossier, true, 13);
            y += 44;
            if (persos.Count == 0) verre.Texte(g, "Par exemple un dossier de comptabilité à la racine de l'ancien disque. Il arrive dans Documents\\Ancien PC.", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(r.X + 26, y, r.Width - 52, 40), -1, -1, true);
            defilPerso = Math.Max(0, Math.Min(defilPerso, persos.Count - 3));
            for (int i = defilPerso; i < Math.Min(persos.Count, defilPerso + 3); i++, y += 34)
            {
                var e = persos[i]; var id = "retirer-" + i;
                verre.Texte(g, e.Nom, verre.Police("gras", 13.5f), Teintes.Texte, new RectangleF(r.X + 28, y, 150, 26), -1, 0);
                verre.Texte(g, "→ " + Court(e.Vers), verre.Police("normal", 12), Teintes.Tiers, new RectangleF(r.X + 182, y, 250, 26), -1, 0);
                verre.Texte(g, e.Mesure ? Fs.Taille(e.Taille) : "…", verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(r.Right - 140, y, 80, 26), 1, 0);
                var x = new RectangleF(r.Right - 50, y + 2, 22, 22);
                zones.Add(new Zone { Id = id, R = Verre.Reduit(x, -4), Clic = () => { elements.Remove(e); Invalidate(); } });
                using (var b = new SolidBrush(survol == id || focus == id ? Teintes.Rouge : Color.FromArgb(60, 255, 255, 255))) g.FillEllipse(b, x);
                Verre.Symbole(g, "croix", Verre.Reduit(x, 6), Color.White, 1.8f);
            }
            if (persos.Count > 3) verre.Texte(g, "molette : " + persos.Count + " dossiers", verre.Police("normal", 11.5f), Teintes.Tiers, new RectangleF(r.X + 26, r.Bottom - 22, r.Width - 52, 16), 1, 0);

            // Logiciels
            var d = new RectangleF(604, 124, 348, 344);
            if (Vu(d)) verre.Plaque(g, d, 30, Color.Transparent, 104, true);
            Titre(g, "Logiciels", d.X + 24, d.Y + 20, d.Width - 48);
            float yl = d.Y + 54;
            foreach (var e in elements.Where(x => x.Appli))
            {
                var el = e; var c = new RectangleF(d.X + 16, yl, d.Width - 32, 90);
                string det = !e.Present ? "Pas trouvé sur l'ancien disque" : e.Detail + (e.Mesure ? "  ·  " + Fs.Taille(e.Taille) : "");
                Case(g, "el-" + e.Id, c, e.Nom, det, e.Coche && e.Present, e.Present, () => { el.Coche = !el.Coche; Invalidate(); }, e.Present ? (e.Manque != null ? e.Manque + " : à installer pour retrouver ses données." : e.Note) : "");
                yl += 96;
            }
            // Fichier deja present
            var q = new RectangleF(604, 480, 348, 110);
            if (Vu(q)) verre.Plaque(g, q, 26, Color.Transparent, 104, true);
            verre.Texte(g, "Fichier différent déjà sur ce PC", verre.Police("gras", 14), Teintes.Texte, new RectangleF(q.X + 22, q.Y + 14, q.Width - 44, 22), -1, 0);
            Segments(g, "regle", new RectangleF(q.X + 18, q.Y + 42, q.Width - 36, 34), new[] { "Les deux", "Plus récent", "Passer" }, (int)regle, i => { regle = (Conflit)i; Invalidate(); });
            verre.Texte(g, new[] { "L'ancien est copié en « nom (ancien PC) ».", "Le plus récent des deux est gardé.", "Celui de ce PC reste, l'ancien est sauté." }[(int)regle], verre.Police("normal", 12), Teintes.Tiers, new RectangleF(q.X + 22, q.Y + 82, q.Width - 44, 20), -1, 0);

            BoutonPasser(g, 250);
            var choisis = elements.Where(e => e.Coche && e.Present).ToList();
            long total = choisis.Sum(e => e.Taille); bool fini = choisis.All(e => e.Mesure); long libre = Fs.Libre(Cible);
            string bilan = choisis.Count == 0 ? "Rien de coché" : (fini ? "" : "au moins ") + Fs.Taille(total) + " à copier" + (libre >= 0 ? "  ·  " + Fs.Taille(libre) + " libres" : "");
            verre.Texte(g, bilan, verre.Police("gras", 14), libre >= 0 && total > libre ? Teintes.Rouge : Teintes.Second, new RectangleF(290, 606, 300, 52), 0, 0);
            Bouton(g, "lancer", new RectangleF(604, 606, 348, 52), "Lancer le transfert", "accent", Lancer, choisis.Count > 0, 17);
        }
        static string DetailTaille(Element e)
        {
            if (!e.Present) return "Absent de l'ancien disque";
            if (!e.Mesure) return e.Taille > 0 ? Fs.Taille(e.Taille) + "…" : "Calcul de la taille…";
            if (e.Fichiers == 0) return e.Nuage > 0 ? "Tout est resté en ligne (OneDrive)" : "Vide";
            var t = Fs.Taille(e.Taille) + "  ·  " + e.Fichiers.ToString("N0") + (e.Fichiers > 1 ? " fichiers" : " fichier");
            return t;
        }
        string Court(string chemin)
        {
            if (Cible != null && chemin.StartsWith(Cible, StringComparison.OrdinalIgnoreCase)) return chemin.Substring(Cible.Length).TrimStart('\\', '/');
            return chemin;
        }
        void AjouterDossier()
        {
            using (var f = new FolderBrowserDialog { Description = "Dossier de l'ancien disque à récupérer en plus", ShowNewFolderButton = false, SelectedPath = ancien.Dossier })
            {
                if (f.ShowDialog(this) != DialogResult.OK) return;
                var p = f.SelectedPath;
                if (elements.Any(e => e.Perso && e.Sources[0].De.TrimEnd('\\').Equals(p.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase))) return;
                if (Cible != null && (p.StartsWith(Cible, StringComparison.OrdinalIgnoreCase) || p.TrimEnd('\\').Equals(Path.GetPathRoot(Cible).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase))) { Message("Dossier de ce PC", "Choisissez un dossier de l'ancien disque.", "OK", null); return; }
                var e2 = Analyse.Perso(p, ancien.Dossier, Cible); elements.Add(e2);
                defilPerso = Math.Max(0, elements.Count(e => e.Perso) - 3);
                Mesurer(new[] { e2 }); Invalidate();
            }
        }
        void Lancer()
        {
            var choisis = elements.Where(e => e.Coche && e.Present).ToList();
            var ouverts = choisis.Where(e => Transfert.Ouverts(new[] { e.Id })).Select(e => e.Nom).ToList();
            if (ouverts.Count > 0) { Message(string.Join(" et ", ouverts) + " ouvert", "Il va être fermé pour que ses données soient copiées sans être écrasées.", "Fermer et lancer", Demarrer, "Annuler", null); return; }
            Demarrer();
        }
        void Demarrer()
        {
            arretMesure = true;
            var choisis = elements.Where(e => e.Coche && e.Present).ToList();
            t = new Transfert(choisis, regle, ancien.Dossier, Cible, Journal);
            mesures.Clear(); vitesse = 0; enCours = choisis;
            var x = t; var th = new System.Threading.Thread(x.Executer) { IsBackground = true }; th.Start();
            Aller("copie"); Animer();
        }
        List<Element> enCours;

        // ------------------------------------------------------------------ 3. Copie
        Transfert dernier;
        void PageCopie(Graphics g)
        {
            var x = t ?? dernier; if (x == null) return;
            EnTete(g, "Transfert en cours", "Ne débranchez pas l'ancien disque. Vous pouvez réduire cette fenêtre.", null);
            var r = new RectangleF(28, 124, 924, 466);
            verre.Plaque(g, r, 30, Color.Transparent, 104, true);
            bool inventaire = x.Phase == "inventaire" || x.Phase == "place";
            float f = x.Total > 0 ? (float)x.Fait / x.Total : 0;
            if (inventaire)
            {
                verre.Texte(g, "Inventaire", verre.Police("fin", 54), Teintes.Texte, new RectangleF(r.X + 36, r.Y + 26, 420, 74), -1, 0);
                verre.Texte(g, x.NbTotal.ToString("N0") + " fichiers trouvés  ·  " + Fs.Taille(x.Total), verre.Police("gras", 17), Teintes.Texte, new RectangleF(r.X + 460, r.Y + 36, 430, 26), 1, 0);
            }
            else
            {
                verre.Texte(g, ((int)Math.Floor(f * 100)) + " %", verre.Police("fin", 64), Teintes.Texte, new RectangleF(r.X + 36, r.Y + 20, 300, 84), -1, 0);
                verre.Texte(g, Fs.Taille(x.Fait) + " sur " + Fs.Taille(x.Total), verre.Police("gras", 18), Teintes.Texte, new RectangleF(r.X + 400, r.Y + 34, 490, 26), 1, 0);
                string reste = vitesse > 1024 ? Fs.Taille((long)vitesse) + "/s  ·  encore " + Duree((x.Total - x.Fait) / vitesse) : "Calcul de la vitesse…";
                verre.Texte(g, x.NbFait.ToString("N0") + " / " + x.NbTotal.ToString("N0") + " fichiers  ·  " + reste, verre.Police("normal", 14), Teintes.Second, new RectangleF(r.X + 300, r.Y + 64, 590, 22), 1, 0);
            }
            verre.Barre(g, new RectangleF(r.X + 36, r.Y + 122, r.Width - 72, 24), inventaire ? 0.02f : f, chrono.Elapsed.TotalSeconds);
            verre.Texte(g, Court(x.EnCours ?? ""), verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(r.X + 38, r.Y + 158, r.Width - 76, 20), -1, 0);
            Compteurs(g, x, r.Y + 208, r);
            verre.Texte(g, "Fichier différent déjà sur ce PC : " + new[] { "les deux sont gardés", "le plus récent est gardé", "celui de ce PC est gardé" }[(int)regle] + ".", verre.Police("normal", 13), Teintes.Tiers, new RectangleF(r.X + 38, r.Bottom - 50, r.Width - 76, 22), -1, 0);
            Bouton(g, "arreter", new RectangleF(604, 606, 348, 52), x.Arret ? "Arrêt en cours…" : "Arrêter", "rouge", () => Message("Arrêter le transfert ?", "Les fichiers déjà copiés restent sur ce PC. Le fichier en cours n'est pas gardé à moitié.", "Arrêter", () => { if (t != null) t.Arret = true; }, "Continuer", null, "rouge"), !x.Arret, 16);
        }
        void Compteurs(Graphics g, Transfert x, float y, RectangleF r)
        {
            var l = new[] { new { N = x.Copies + x.Remplaces, T = "copiés", C = Teintes.Vert }, new { N = x.Doublons, T = "déjà sur ce PC", C = Teintes.Second }, new { N = x.Renommes, T = "renommés (ancien PC)", C = Teintes.Bleu }, new { N = x.Erreurs, T = "erreurs", C = x.Erreurs > 0 ? Teintes.Rouge : Teintes.Second } };
            float w = (r.Width - 72 - 3 * 16) / 4;
            for (int i = 0; i < 4; i++)
            {
                var c = new RectangleF(r.X + 36 + i * (w + 16), y, w, 104);
                using (var p = Verre.Forme(c, 20)) using (var b = new SolidBrush(Color.FromArgb(22, 255, 255, 255))) g.FillPath(b, p);
                verre.Bord(g, c, 20, 0.4f);
                verre.Texte(g, l[i].N.ToString("N0"), verre.Police("gras", 30), Teintes.Texte, new RectangleF(c.X + 20, c.Y + 16, c.Width - 30, 40), -1, 0);
                using (var b = new SolidBrush(l[i].C)) g.FillEllipse(b, c.X + 22, c.Y + 70, 9, 9);
                verre.Texte(g, l[i].T, verre.Police("normal", 13), Teintes.Second, new RectangleF(c.X + 38, c.Y + 63, c.Width - 46, 22), -1, 0);
            }
        }
        static string Duree(double s)
        {
            if (double.IsInfinity(s) || double.IsNaN(s) || s < 0) return "…";
            if (s < 60) return "moins d'une minute";
            if (s < 3600) return Math.Ceiling(s / 60) + " min";
            return Math.Floor(s / 3600) + " h " + ((int)(s % 3600 / 60)).ToString("00");
        }

        // ------------------------------------------------------------------ 4. Resultat
        void Fini(Transfert x)
        {
            dernier = x;
            Transfert.EcrireStatut(o.Statut, x.Statut, x.Statut == "ANNULE" ? "Arrêté par le technicien" : x.Message != "" ? x.Message : x.Erreurs > 0 ? x.Erreurs + " fichier(s) non copié(s)" : "Transfert terminé", x, ancien.Dossier, Cible, enCours);
            statutEcrit = o.Statut != null;
            Aller("fin");
        }
        void PageFin(Graphics g)
        {
            var x = dernier; if (x == null) return;
            bool place = x.Manque > 0, annule = x.Statut == "ANNULE", ok = x.Statut == "FAIT";
            string titre = place ? "Pas assez de place" : annule ? "Transfert arrêté" : ok ? "Transfert terminé" : "Transfert terminé avec des erreurs";
            EnTete(g, titre, ancien.Nom + " (" + ancien.Lettre + ")   →   " + Path.GetFileName(Cible) + "  ·  " + Fs.Taille(x.Copie) + " copiés", place ? (Action)(() => Aller("choix")) : null);
            var r = new RectangleF(28, 124, 924, 466);
            verre.Plaque(g, r, 30, Color.Transparent, 104, true);
            var o2 = new RectangleF(r.X + 32, r.Y + 30, 60, 60);
            using (var b = new SolidBrush(ok ? Teintes.Vert : place || x.Erreurs > 0 && !annule ? Teintes.Orange : Teintes.Orange)) g.FillEllipse(b, o2);
            verre.Bord(g, o2, 30, 0.8f);
            Verre.Symbole(g, ok ? "ok" : "attention", Verre.Reduit(o2, 16), Color.White, 3f);
            string phrase = place ? x.Message : annule ? "Ce qui était déjà copié reste sur ce PC. Relancer le même transfert ne recopie pas les fichiers déjà là." : ok ? "Tout ce qui était coché est sur ce PC." : x.Erreurs + (x.Erreurs > 1 ? " fichiers n'ont" : " fichier n'a") + " pas pu être copié" + (x.Erreurs > 1 ? "s" : "") + " : la liste est ci-dessous et dans le journal.";
            verre.Texte(g, phrase, verre.Police("normal", 15), Teintes.Texte, new RectangleF(r.X + 112, r.Y + 30, r.Width - 150, 60), -1, 0, true);

            // Chiffres
            float y = r.Y + 120;
            var lignes = new List<string[]> { new[] { "Copiés", (x.Copies + x.Remplaces).ToString("N0") + "  ·  " + Fs.Taille(x.Copie) }, new[] { "Déjà sur ce PC", x.Doublons.ToString("N0") }, new[] { "Renommés « (ancien PC) »", x.Renommes.ToString("N0") } };
            if (x.Gardes > 0) lignes.Add(new[] { "Gardés tels quels sur ce PC", x.Gardes.ToString("N0") });
            if (x.Nuage > 0) lignes.Add(new[] { "Restés en ligne (OneDrive)", x.Nuage.ToString("N0") });
            lignes.Add(new[] { "Erreurs", x.Erreurs.ToString("N0") });
            foreach (var l in lignes)
            {
                verre.Texte(g, l[0], verre.Police("normal", 14), Teintes.Second, new RectangleF(r.X + 36, y, 230, 26), -1, 0);
                verre.Texte(g, l[1], verre.Police("gras", 14), l[0] == "Erreurs" && x.Erreurs > 0 ? Teintes.Rouge : Teintes.Texte, new RectangleF(r.X + 266, y, 180, 26), -1, 0);
                y += 32;
            }
            // A faire ensuite
            float X = r.X + 470, W = r.Width - 470 - 36; float yy = r.Y + 120;
            var faire = AFaire(x);
            verre.Texte(g, faire.Count > 0 ? "À faire ensuite" : "", verre.Police("gras", 15), Teintes.Texte, new RectangleF(X, yy, W, 24), -1, 0); yy += 32;
            foreach (var f in faire)
            {
                float h = Math.Min(80, verre.Mesure(g, f, verre.Police("normal", 13), W - 20).Height + 4);
                using (var b = new SolidBrush(Teintes.Bleu)) g.FillEllipse(b, X, yy + 6, 7, 7);
                verre.Texte(g, f, verre.Police("normal", 13), Teintes.Second, new RectangleF(X + 18, yy, W - 18, h), -1, -1, true);
                yy += h + 10; if (yy > r.Bottom - 40) break;
            }
            if (x.PremieresErreurs.Count > 0 && y < r.Bottom - 60)
            {
                y += 10; verre.Texte(g, "Premières erreurs", verre.Police("gras", 13), Teintes.Texte, new RectangleF(r.X + 36, y, 400, 20), -1, 0); y += 24;
                foreach (var e in x.PremieresErreurs.Take(Math.Max(1, (int)((r.Bottom - 20 - y) / 20))))
                { verre.Texte(g, Court(e), verre.Police("normal", 12), Teintes.Tiers, new RectangleF(r.X + 36, y, 410, 18), -1, 0); y += 20; }
            }
            Bouton(g, "journal", new RectangleF(28, 606, 190, 52), "Voir le journal", "verre", () => Ouvrir(x.Journal), File.Exists(x.Journal), 14);
            Bouton(g, "ouvrir", new RectangleF(230, 606, 190, 52), "Ouvrir le profil", "verre", () => Ouvrir(Cible), true, 14);
            if (!o.Installation || annule || place) Bouton(g, "nouveau", new RectangleF(432, 606, 160, 52), "Recommencer", "verre", () => { dernier = null; Aller(place ? "choix" : "source"); }, true, 14);
            Bouton(g, "terminer", new RectangleF(604, 606, 348, 52), o.Installation ? "Terminer et continuer" : "Terminer", "accent", () => { fermetureVoulue = true; Close(); }, true, 17);
        }
        List<string> AFaire(Transfert x)
        {
            var l = new List<string>();
            if (enCours == null) return l;
            if (enCours.Any(e => e.Id == "outlook"))
                l.Add(x.PstCopies.Count > 0 ? "Outlook : ajoutez le compte mail, puis Fichier > Ouvrir > Fichier de données Outlook pour " + (x.PstCopies.Count > 1 ? "les " + x.PstCopies.Count + " PST (" + Court(Fs.Parent(x.PstCopies[0])) + "…)." : Court(x.PstCopies[0]) + ".") : "Outlook : ajoutez le compte mail ; les signatures sont déjà en place.");
            if (enCours.Any(e => e.Id == "chrome")) l.Add("Chrome : les mots de passe et les connexions aux sites ne suivent pas (chiffrés par l'ancien Windows). Se connecter au compte Google les ramène s'ils y étaient synchronisés.");
            if (enCours.Any(e => e.Manque != null)) l.Add(string.Join(", ", enCours.Where(e => e.Manque != null).Select(e => e.Nom)) + " : à installer sur ce PC, ses données y sont déjà.");
            var nav = enCours.Where(e => e.Id == "chrome" || e.Id == "firefox").Select(e => e.Nom.Replace("Google ", "").Replace("Mozilla ", "")).ToList();
            if (x.MisDeCote.Count > 0) l.Add("Ce que " + string.Join(" et ", nav) + (nav.Count > 1 ? " avaient" : " avait") + " déjà sur ce PC est gardé à côté, dans les dossiers « … avant-transfert ».");
            if (x.Nuage > 0) l.Add(x.Nuage + " fichier(s) OneDrive étaient seulement en ligne : ils reviennent en se connectant à OneDrive.");
            return l;
        }
        void Ouvrir(string chemin) { try { Process.Start(new ProcessStartInfo(chemin) { UseShellExecute = true }); } catch { } }

        // ------------------------------------------------------------------ Ne pas faire de transfert, fermeture
        void Passer()
        {
            Message("Ne pas faire de transfert ?", o.Installation ? "L'installation continue, et le rapport de fin indiquera que le transfert n'a pas été fait." : "Le transfert de données se ferme sans rien copier.", "Ne pas transférer", () =>
            {
                arretMesure = true;
                Transfert.EcrireStatut(o.Statut, "IGNORE", "Pas de transfert, choisi par le technicien", null, ancien != null ? ancien.Dossier : null, Cible, null);
                statutEcrit = o.Statut != null; fermetureVoulue = true; Close();
            }, "Annuler", null);
        }
        protected override void OnFormClosing(FormClosingEventArgs a)
        {
            if (a.CloseReason == CloseReason.UserClosing && !fermetureVoulue)
            {
                if (t != null) { a.Cancel = true; Message("Arrêter le transfert ?", "Les fichiers déjà copiés restent sur ce PC.", "Arrêter", () => { if (t != null) t.Arret = true; }, "Continuer", null, "rouge"); return; }
                if (page != "fin") { a.Cancel = true; Passer(); return; }
            }
            if (t != null) { t.Arret = true; for (int i = 0; i < 50 && t != null && t.Phase != "fin"; i++) System.Threading.Thread.Sleep(100); }
            arretMesure = true;
            if (!statutEcrit && o.Statut != null)
                Transfert.EcrireStatut(o.Statut, dernier != null ? dernier.Statut : "IGNORE", dernier != null ? "Fenêtre fermée" : "Fenêtre fermée sans transfert", dernier, ancien != null ? ancien.Dossier : null, Cible, enCours);
            base.OnFormClosing(a);
        }
    }
}
