// Historique des changements majeurs, un par sorte de cle : petite horloge en haut de chaque carte de l'accueil.
// Le texte vient de HISTORIQUE.md (racine du depot), avec une copie dans le logiciel.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;

namespace Mcie
{
    class Changement { public string Date; public List<string> Lignes = new List<string>(); }

    static class Historique
    {
        static string FichierVu { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MCIE", "historique-vu.txt"); } }
        public static string Nom(string sorte) { return sorte == "MiseANiveau" ? "Mise à niveau" : sorte; }

        // La copie la plus complete : celle du depot, ou celle du logiciel s'il est plus recent
        static string Texte()
        {
            string a = "", b = "";
            try { a = File.ReadAllText(Path.Combine(Outils.Repo ?? "", "HISTORIQUE.md"), Encoding.UTF8); } catch { }
            try { using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("HISTORIQUE.md")) using (var r = new StreamReader(s, Encoding.UTF8)) b = r.ReadToEnd(); } catch { }
            a = a.Replace("\r", ""); b = b.Replace("\r", "");
            return a.Length >= b.Length ? a : b;
        }

        public static List<Changement> Lire(string sorte)
        {
            var l = new List<Changement>(); bool dedans = false;
            foreach (var ligne in Texte().Split('\n').Select(x => x.Trim()))
            {
                if (ligne.StartsWith("## ")) dedans = ligne.Substring(3).Trim().Equals(Nom(sorte), StringComparison.OrdinalIgnoreCase);
                else if (dedans && ligne.StartsWith("### ")) l.Add(new Changement { Date = ligne.Substring(4).Trim() });
                else if (dedans && ligne.StartsWith("- ") && l.Count > 0) l[l.Count - 1].Lignes.Add(ligne.Substring(2).Trim());
            }
            return l;
        }

        // Point discret sur l'horloge tant que les derniers changements n'ont pas ete lus sur ce PC
        static string Marque(string sorte, List<Changement> l) { return sorte + "=" + (l.Count == 0 ? "" : l[0].Date + "/" + l.Sum(c => c.Lignes.Count)); }
        static string[] Vus() { try { return File.ReadAllLines(FichierVu, Encoding.UTF8); } catch { return new string[0]; } }
        public static bool Nouveau(string sorte, List<Changement> l) { return l.Count > 0 && !Vus().Contains(Marque(sorte, l)); }
        public static void NoterVu(string sorte, List<Changement> l)
        {
            try { Directory.CreateDirectory(Path.GetDirectoryName(FichierVu)); File.WriteAllLines(FichierVu, Vus().Where(x => !x.StartsWith(sorte + "=")).Concat(new[] { Marque(sorte, l) }).ToArray(), Encoding.UTF8); } catch { }
        }
    }

    partial class Fenetre
    {
        readonly Dictionary<string, List<Changement>> histo = new Dictionary<string, List<Changement>>();
        readonly HashSet<string> histoNouveau = new HashSet<string>();
        readonly Dictionary<string, int> aTelecharger = new Dictionary<string, int>();   // fichiers qui manquent sur ce PC, par sorte de cle

        // Ce qu'affichent les trois cartes : fichiers deja sur ce PC et historique
        void ChargerCartes()
        {
            Fil(() =>
            {
                foreach (var sorte in new[] { "Pro", "Famille", MiseANiveau })
                {
                    var s = sorte; var l = Historique.Lire(s); bool neuf = Historique.Nouveau(s, l);
                    int manque = Outils.Repo == null ? -1 : Outils.Fichiers(s).Count(f => !f.Present);
                    Ici(() => { histo[s] = l; aTelecharger[s] = manque; if (neuf) histoNouveau.Add(s); else histoNouveau.Remove(s); Invalidate(); });
                }
            });
        }

        // En haut a droite d'une carte : horloge, et etat des fichiers. Au passage de la souris, l'horloge s'ouvre et montre son nom
        void CoinCarte(Graphics g, string sorte, RectangleF r)
        {
            var id = "histo-" + sorte; List<Changement> l; histo.TryGetValue(sorte, out l);
            float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id || focus == id ? 1 : 0, 260, 30)));
            float w = 32 + 76 * s; var p0 = new RectangleF(r.Right - 24 - w, r.Y + 26, w, 32);
            if (l != null && l.Count > 0) zones.Add(new Zone { Id = id, R = p0, Clic = () => FeuilleHistorique(sorte) });
            if (!Vu(r)) return;
            int manque; float droite = r.Right - 24 - 32 - 10;
            if (aTelecharger.TryGetValue(sorte, out manque) && manque >= 0 && s < 0.98f)
            {
                var f = verre.Police("gras", 12); var t = manque == 0 ? "Prêt à copier" : manque + " à télécharger"; float lt = verre.Mesure(g, t, f, 300).Width, a = 1 - s;
                var b0 = new RectangleF(droite - lt - 34, r.Y + 30, lt + 34, 24);
                using (var p = Verre.Forme(b0, 12)) using (var b = new SolidBrush(Color.FromArgb((int)(34 * a), 255, 255, 255))) g.FillPath(b, p);
                Verre.Symbole(g, manque == 0 ? "ok" : "bas", new RectangleF(b0.X + 9, b0.Y + 6, 12, 12), Color.FromArgb((int)(235 * a), 255, 255, 255), 1.7f);
                verre.Texte(g, t, f, Color.FromArgb((int)(235 * a), 255, 255, 255), new RectangleF(b0.X + 25, b0.Y - 1, lt + 6, 24), -1, 0);
            }
            if (l == null || l.Count == 0) return;
            using (var p = Verre.Forme(p0, 16)) using (var b = new SolidBrush(Color.FromArgb((int)(30 + 34 * s), 255, 255, 255))) g.FillPath(b, p);
            verre.Bord(g, p0, 16, 0.45f + 0.3f * s);
            Verre.Symbole(g, "horloge", new RectangleF(p0.Right - 24, p0.Y + 8, 16, 16), Color.White, 1.5f);
            if (s > 0.5f) verre.Texte(g, "Historique", verre.Police("gras", 12.5f), Color.FromArgb((int)(510 * (s - 0.5f)), 255, 255, 255), new RectangleF(p0.X + 14, p0.Y - 1, 70, 32), -1, 0);
            if (histoNouveau.Contains(sorte)) using (var b = new SolidBrush(Teintes.Orange)) g.FillEllipse(b, p0.Right - 9, p0.Y - 1, 8, 8);
        }

        void FeuilleHistorique(string sorte)
        {
            var l = histo[sorte]; Historique.NoterVu(sorte, l); histoNouveau.Remove(sorte);
            var teinte = sorte == "Pro" ? Color.FromArgb(255, 92, 98) : sorte == "Famille" ? Color.FromArgb(84, 152, 255) : Color.FromArgb(44, 206, 150);
            const float bas = 84, haut = 100; float total = 0, vue = 0, cible = 0;
            R("defile").X = 0; R("defile").V = 0; R("defile").Cible = 0;
            Ouvrir(new Feuille
            {
                Largeur = 600, Hauteur = 540, Entree = Echapper,
                Molette = d => { cible = Math.Max(0, Math.Min(Math.Max(0, total - vue), cible + d)); Vers("defile", cible, 240, 31); },
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60; vue = r.Height - haut - bas;
                    verre.Texte(g, "Historique", verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 26, w, 30));
                    verre.Texte(g, (sorte == MiseANiveau ? "Clé de mise à niveau" : "Clé Windows 11 " + sorte) + "  ·  changements majeurs", verre.Police("normal", 14), Teintes.Second, new RectangleF(x, r.Y + 58, w, 22));
                    float pos = (float)Vers("defile", cible, 240, 31), y = r.Y + haut - pos + 4; var z = new RectangleF(r.X + 2, r.Y + haut, r.Width - 4, vue);
                    var avant = g.Save(); g.SetClip(z, CombineMode.Intersect);
                    var gras = verre.Police("gras", 15); var texte = verre.Police("normal", 13.5f);
                    for (int i = 0; i < l.Count; i++)
                    {
                        float debut = y;
                        using (var b = new SolidBrush(Teintes.A(60, teinte))) g.FillEllipse(b, x, y + 2, 16, 16);
                        using (var b = new SolidBrush(teinte)) g.FillEllipse(b, x + 4, y + 6, 8, 8);
                        verre.Texte(g, l[i].Date, gras, Teintes.Texte, new RectangleF(x + 30, y, w - 30, 22));
                        y += 28;
                        foreach (var t in l[i].Lignes)
                        {
                            float h = verre.Mesure(g, t, texte, w - 58).Height + 2;
                            if (y + h > z.Y && y < z.Bottom)
                            {
                                using (var b = new SolidBrush(Teintes.Tiers)) g.FillEllipse(b, x + 31, y + 7, 4, 4);
                                verre.Texte(g, t, texte, Teintes.Second, new RectangleF(x + 45, y, w - 55, h), -1, -1, true);
                            }
                            y += h + 6;
                        }
                        y += 14;
                        if (i < l.Count - 1) using (var s = new Pen(Color.FromArgb(46, 255, 255, 255), 1.5f)) g.DrawLine(s, x + 8, debut + 24, x + 8, y - 4);
                    }
                    g.Restore(avant); total = y + pos - r.Y - haut;
                    using (var s = new Pen(Color.FromArgb(28, 255, 255, 255))) { if (pos > 1) g.DrawLine(s, x, z.Y, x + w, z.Y); g.DrawLine(s, x, z.Bottom, x + w, z.Bottom); }
                    if (total > vue + 1)
                    {   // place dans la liste
                        float hb = Math.Max(36, vue * vue / total), yb = z.Y + 4 + (vue - 8 - hb) * Math.Max(0, Math.Min(1, pos / (total - vue)));
                        using (var p = Verre.Forme(new RectangleF(r.Right - 16, yb, 4, hb), 2)) using (var b = new SolidBrush(Color.FromArgb(110, 255, 255, 255))) g.FillPath(b, p);
                        if (pos < total - vue - 2) verre.Texte(g, "Molette de la souris pour la suite", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x, r.Bottom - 64, 300, 42), -1, 0);
                    }
                    Bouton(g, "histo-ok", new RectangleF(r.Right - 30 - 150, r.Bottom - 64, 150, 42), "Fermer", "accent", Echapper, true, 15);
                }
            });
        }
    }
}
