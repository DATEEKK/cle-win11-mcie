// Images du guide d'aide rapide : ecrans de Windows 11, clavier et materiel, redessines simplement. Elles restent nettes a toutes les tailles.
// Un cercle orange montre ou regarder ou cliquer. Dessin dans une page de 550 x 318.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;

namespace Mcie
{
    // Petits symboles propres a l'Aide MCIE (les autres sont dans Verre.cs)
    static class Dessins
    {
        public static void Symbole(Graphics g, string id, RectangleF r, Color c, float trait)
        {
            float x = r.X, y = r.Y, w = r.Width, h = r.Height;
            Func<float, float, PointF> pt = (a, b) => new PointF(x + a * w, y + b * h);
            using (var s = new Pen(c, trait) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
            using (var b = new SolidBrush(c))
                switch (id)
                {
                    case "ticket":        // bulle de message
                        using (var p = new GraphicsPath()) { p.AddArc(x + w * .02f, y + h * .06f, w * .3f, h * .3f, 180, 90); p.AddArc(x + w * .68f, y + h * .06f, w * .3f, h * .3f, 270, 90); p.AddArc(x + w * .68f, y + h * .46f, w * .3f, h * .3f, 0, 90); p.AddLine(pt(.5f, .76f), pt(.26f, .97f)); p.AddLine(pt(.26f, .97f), pt(.26f, .76f)); p.AddArc(x + w * .02f, y + h * .46f, w * .3f, h * .3f, 90, 90); p.CloseFigure(); g.DrawPath(s, p); }
                        g.DrawLine(s, pt(.28f, .32f), pt(.72f, .32f)); g.DrawLine(s, pt(.28f, .52f), pt(.56f, .52f)); break;
                    case "guide":         // livre ouvert
                        g.DrawBezier(s, pt(.5f, .24f), pt(.36f, .1f), pt(.18f, .1f), pt(.03f, .15f)); g.DrawBezier(s, pt(.5f, .24f), pt(.64f, .1f), pt(.82f, .1f), pt(.97f, .15f));
                        g.DrawBezier(s, pt(.5f, .92f), pt(.36f, .78f), pt(.18f, .78f), pt(.03f, .83f)); g.DrawBezier(s, pt(.5f, .92f), pt(.64f, .78f), pt(.82f, .78f), pt(.97f, .83f));
                        g.DrawLine(s, pt(.03f, .15f), pt(.03f, .83f)); g.DrawLine(s, pt(.97f, .15f), pt(.97f, .83f)); g.DrawLine(s, pt(.5f, .24f), pt(.5f, .92f)); break;
                    case "tel":           // combine
                        using (var p = new GraphicsPath())
                        {
                            p.AddBezier(pt(.08f, .2f), pt(.08f, .62f), pt(.38f, .92f), pt(.8f, .92f)); p.AddBezier(pt(.8f, .92f), pt(.9f, .92f), pt(.94f, .82f), pt(.92f, .7f));
                            p.AddLine(pt(.92f, .7f), pt(.7f, .6f)); p.AddLine(pt(.7f, .6f), pt(.58f, .7f)); p.AddBezier(pt(.58f, .7f), pt(.45f, .64f), pt(.36f, .55f), pt(.3f, .42f)); p.AddLine(pt(.3f, .42f), pt(.4f, .3f)); p.AddLine(pt(.4f, .3f), pt(.3f, .08f));
                            p.AddBezier(pt(.3f, .08f), pt(.18f, .06f), pt(.08f, .1f), pt(.08f, .2f)); p.CloseFigure(); g.DrawPath(s, p);
                        }
                        break;
                    case "lieu":
                        using (var p = new GraphicsPath()) { p.AddArc(x + w * .14f, y + h * .02f, w * .72f, h * .72f, 155, 230); p.AddLine(p.GetLastPoint(), pt(.5f, .98f)); p.CloseFigure(); g.DrawPath(s, p); }
                        g.DrawEllipse(s, x + w * .37f, y + h * .25f, w * .26f, h * .26f); break;
                    case "lent":          // compteur
                        g.DrawArc(s, x + w * .04f, y + h * .1f, w * .92f, h * .92f, 160, 220); g.DrawLine(s, pt(.5f, .58f), pt(.28f, .36f)); g.FillEllipse(b, x + w * .43f, y + h * .51f, w * .14f, h * .14f); break;
                    case "ecran": Verre.Symbole(g, "pc", r, c, trait); break;
                    case "logiciel":      // fenetre avec une croix
                        using (var p = Verre.Forme(new RectangleF(x + w * .03f, y + h * .1f, w * .94f, h * .8f), w * .13f)) g.DrawPath(s, p);
                        g.DrawLine(s, pt(.03f, .32f), pt(.97f, .32f)); g.DrawLine(s, pt(.39f, .5f), pt(.61f, .72f)); g.DrawLine(s, pt(.61f, .5f), pt(.39f, .72f)); break;
                    case "imprimante":
                        g.DrawLines(s, new[] { pt(.24f, .34f), pt(.24f, .06f), pt(.76f, .06f), pt(.76f, .34f) });
                        g.DrawLines(s, new[] { pt(.24f, .72f), pt(.06f, .72f), pt(.06f, .34f), pt(.94f, .34f), pt(.94f, .72f), pt(.76f, .72f) }); g.DrawRectangle(s, x + w * .24f, y + h * .56f, w * .52f, h * .38f); break;
                    case "wifi":
                        foreach (var k in new[] { .92f, .58f, .24f }) g.DrawArc(s, x + w * (.5f - k * .55f), y + h * (.84f - k * .8f), w * k * 1.1f, h * k * 1.1f, 222, 96);
                        g.FillEllipse(b, x + w * .43f, y + h * .76f, w * .14f, h * .14f); break;
                    case "son": case "muet":
                        g.DrawLines(s, new[] { pt(.04f, .36f), pt(.04f, .64f), pt(.22f, .64f), pt(.48f, .88f), pt(.48f, .12f), pt(.22f, .36f), pt(.04f, .36f) });
                        g.DrawArc(s, x + w * .46f, y + h * .32f, w * .26f, h * .36f, -65, 130); g.DrawArc(s, x + w * .44f, y + h * .14f, w * .52f, h * .72f, -60, 120); break;
                    case "micro":
                        using (var p = Verre.Forme(new RectangleF(x + w * .34f, y + h * .03f, w * .32f, h * .54f), w * .16f)) g.DrawPath(s, p);
                        g.DrawArc(s, x + w * .18f, y + h * .16f, w * .64f, h * .58f, 0, 180); g.DrawLine(s, pt(.5f, .74f), pt(.5f, .95f)); g.DrawLine(s, pt(.32f, .96f), pt(.68f, .96f)); break;
                    case "casque":
                        g.DrawArc(s, x + w * .08f, y + h * .08f, w * .84f, h * .9f, 180, 180);
                        foreach (var k in new[] { .02f, .74f }) using (var p = Verre.Forme(new RectangleF(x + w * k, y + h * .5f, w * .24f, h * .42f), w * .08f)) g.DrawPath(s, p); break;
                    case "camera":
                        using (var p = Verre.Forme(new RectangleF(x + w * .02f, y + h * .24f, w * .62f, h * .52f), w * .1f)) g.DrawPath(s, p);
                        g.DrawLines(s, new[] { pt(.66f, .44f), pt(.96f, .26f), pt(.96f, .74f), pt(.66f, .56f) }); break;
                    case "avion": g.DrawLines(s, new[] { pt(.5f, .04f), pt(.42f, .16f), pt(.42f, .38f), pt(.05f, .62f), pt(.05f, .7f), pt(.42f, .6f), pt(.44f, .82f), pt(.32f, .93f), pt(.5f, .9f), pt(.68f, .93f), pt(.56f, .82f), pt(.58f, .6f), pt(.95f, .7f), pt(.95f, .62f), pt(.58f, .38f), pt(.58f, .16f), pt(.5f, .04f) }); break;
                    case "marche": g.DrawArc(s, x + w * .12f, y + h * .16f, w * .76f, h * .76f, -58, 296); g.DrawLine(s, pt(.5f, .04f), pt(.5f, .46f)); break;
                    case "redemarrer": g.DrawArc(s, x + w * .1f, y + h * .1f, w * .8f, h * .8f, -20, 300); g.DrawLines(s, new[] { pt(.62f, .33f), pt(.89f, .37f), pt(.93f, .1f) }); break;
                    case "veille": using (var p = new GraphicsPath()) { p.AddArc(x + w * .06f, y + h * .06f, w * .88f, h * .88f, 10, 250); p.AddArc(x + w * .3f, y - h * .06f, w * .72f, h * .72f, 215, -190); p.CloseFigure(); g.DrawPath(s, p); } break;
                    case "loupe": g.DrawEllipse(s, x + w * .08f, y + h * .08f, w * .58f, h * .58f); g.DrawLine(s, pt(.6f, .6f), pt(.92f, .92f)); break;
                    case "dossier": g.DrawLines(s, new[] { pt(.04f, .86f), pt(.04f, .16f), pt(.38f, .16f), pt(.48f, .28f), pt(.96f, .28f), pt(.96f, .86f), pt(.04f, .86f) }); break;
                    default: Verre.Symbole(g, id, r, c, trait); break;
                }
        }
    }

    static class Illustrations
    {
        static readonly Color Encre = Color.FromArgb(28, 32, 44), Gris = Color.FromArgb(104, 112, 130), Clair = Color.FromArgb(243, 245, 250), Trait = Color.FromArgb(218, 223, 233), Bleu = Color.FromArgb(0, 103, 192), Alerte = Color.FromArgb(255, 122, 26);
        const float W = 550, H = 318;
        [ThreadStatic] static Graphics g; [ThreadStatic] static Verre v;

        public static void Dessiner(Graphics q, Verre verre, string image, RectangleF r, float rayon)
        {
            g = q; v = verre; var etat = g.Save();
            using (var p = Verre.Forme(r, rayon))
            {
                g.SetClip(p, CombineMode.Intersect);
                using (var b = new LinearGradientBrush(Verre.Reduit(r, -1), Color.FromArgb(150, 196, 246), Color.FromArgb(88, 112, 214), 50f)) g.FillPath(b, p);
                using (var b = new SolidBrush(Color.FromArgb(34, 255, 255, 255))) { g.FillEllipse(b, r.X - 90, r.Y + r.Height * .45f, 420, 420); g.FillEllipse(b, r.Right - 260, r.Y - 200, 420, 420); }
            }
            g.TranslateTransform(r.X, r.Y); g.ScaleTransform(r.Width / W, r.Height / H);
            var t = image.Split(':'); var quoi = t.Length > 1 ? t[1] : "";
            switch (t[0])
            {
                case "touches": Touches(quoi.Split('+')); break;
                case "taches": GestionnaireDesTaches(quoi, false); break;
                case "taches-fin": GestionnaireDesTaches(quoi, true); break;
                case "relancer": Relancer(quoi); break;
                case "arret-redemarrage": ArretRedemarrage(); break;
                case "demarrer": Demarrer(); break;
                case "bouton-pc": BoutonPc(); break;
                case "ecran-voyant": EcranVoyant(); break;
                case "ecran-cables": EcranCables(); break;
                case "patienter": Patienter(); break;
                case "recuperer": Recuperer(); break;
                case "imprimante-papier": ImprimanteEtat(true); break;
                case "imprimante-bouton": ImprimanteEtat(false); break;
                case "imprimante-reglages": ImprimanteReglages(); break;
                case "imprimante-file": ImprimanteFile(); break;
                case "wifi": PanneauRapide(true); break;
                case "volume": PanneauRapide(false); break;
                case "cable-reseau": CableReseau(); break;
                case "box": Box(); break;
                case "lecteur-reseau": LecteurReseau(); break;
                case "son-sortie": ReglagesSon(true); break;
                case "son-entree": ReglagesSon(false); break;
                case "visio": Visio(); break;
            }
            g.Restore(etat);
            verre.Bord(q, r, rayon, 0.5f);
        }

        // ------------------------------------------------------------------ Briques
        static RectangleF R(float x, float y, float w, float h) { return new RectangleF(x, y, w, h); }
        static void T(string t, float x, float y, float w, float h, float taille, Color c, bool gras = false, int cote = -1) { v.Texte(g, t, v.Police(gras ? "gras" : "normal", taille), c, R(x, y, w, h), cote, 0); }
        static void Plein(RectangleF r, float rayon, Color c) { using (var p = Verre.Forme(r, rayon)) using (var b = new SolidBrush(c)) g.FillPath(b, p); }
        static void Contour(RectangleF r, float rayon, Color c, float trait) { using (var p = Verre.Forme(r, rayon)) using (var s = new Pen(c, trait)) g.DrawPath(s, p); }
        static void Rond(float cx, float cy, float rayon, Color c) { using (var b = new SolidBrush(c)) g.FillEllipse(b, cx - rayon, cy - rayon, 2 * rayon, 2 * rayon); }
        static void Ligne(Color c, float trait, params float[] xy)
        {
            var l = new List<PointF>(); for (int i = 0; i < xy.Length; i += 2) l.Add(new PointF(xy[i], xy[i + 1]));
            using (var s = new Pen(c, trait) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round }) g.DrawLines(s, l.ToArray());
        }
        static void Ombre(RectangleF r, float rayon) { for (int i = 6; i > 0; i--) Plein(R(r.X - i, r.Y - i + 5, r.Width + 2 * i, r.Height + 2 * i), rayon + i, Color.FromArgb(9, 10, 20, 60)); }
        static void Carte(RectangleF r, float rayon) { Ombre(r, rayon); Plein(r, rayon, Color.White); }
        static void Fenetre(RectangleF r, string titre)
        {
            Ombre(r, 10); Plein(r, 10, Clair);
            T(titre, r.X + 16, r.Y, r.Width - 110, 32, 12.5f, Encre);
            float x = r.Right - 20, y = r.Y + 16;
            Ligne(Gris, 1.2f, x - 4, y - 4, x + 4, y + 4); Ligne(Gris, 1.2f, x + 4, y - 4, x - 4, y + 4); Contour(R(x - 32, y - 4, 8, 8), 1.5f, Gris, 1.2f); Ligne(Gris, 1.2f, x - 60, y, x - 52, y);
        }
        // Montre ou regarder ou cliquer
        static void Ici(RectangleF r, float rayon) { Contour(Verre.Reduit(r, -3), rayon + 3, Color.FromArgb(70, Alerte), 8); Contour(Verre.Reduit(r, -3), rayon + 3, Alerte, 3); }
        static void Souris(float x, float y)
        {
            using (var p = new GraphicsPath())
            {
                p.AddPolygon(new[] { new PointF(x, y), new PointF(x, y + 25), new PointF(x + 6, y + 19.5f), new PointF(x + 10.5f, y + 29), new PointF(x + 15, y + 27), new PointF(x + 10.8f, y + 18), new PointF(x + 18.5f, y + 17.5f) });
                using (var s = new Pen(Color.White, 3.4f) { LineJoin = LineJoin.Round }) g.DrawPath(s, p);
                g.FillPath(Brushes.Black, p);
            }
        }
        // Icone d'un logiciel : carre de couleur avec sa lettre
        static void Icone(string nom, float x, float y, float c)
        {
            var t = nom == "Outlook" ? Color.FromArgb(0, 110, 205) : nom == "Excel" ? Color.FromArgb(22, 128, 70) : nom == "Word" ? Color.FromArgb(36, 86, 180) : nom == "Chrome" ? Color.FromArgb(232, 176, 24) : Color.FromArgb(120, 130, 150);
            Plein(R(x, y, c, c), c * .24f, t);
            if (nom == "Outlook") Verre.Symbole(g, "mail", R(x + c * .16f, y + c * .16f, c * .68f, c * .68f), Color.White, Math.Max(1.2f, c * .07f));
            else T(nom.Substring(0, 1), x, y - c * .02f, c, c, c * .62f, Color.White, true, 0);
        }
        static void BarreDesTaches(string active)
        {
            Plein(R(-10, 276, W + 20, 60), 0, Color.FromArgb(240, 243, 246, 252));
            float x = 170; foreach (var n in new[] { "windows", "loupe", "dossier", "Outlook", "Excel", "Chrome" })
            {
                if (n == "windows") Verre.Symbole(g, n, R(x + 3, 287, 21, 21), Bleu);
                else if (char.IsLower(n[0])) Dessins.Symbole(g, n, R(x + 4, 288, 19, 19), Gris, 2);
                else Icone(n, x, 284, 27);
                if (n == active) Plein(R(x + 7, 313, 13, 3), 1.5f, Bleu);
                x += 38;
            }
        }
        static void Coche(float x, float y, bool oui)
        {
            using (var s = new Pen(oui ? Bleu : Gris, oui ? 5 : 1.6f)) g.DrawEllipse(s, x + (oui ? 2.5f : 1), y + (oui ? 2.5f : 1), oui ? 11 : 14, oui ? 11 : 14);
        }
        static void Glissiere(float x, float y, float w, float f) { Plein(R(x, y - 2, w, 4), 2, Color.FromArgb(188, 194, 206)); Plein(R(x, y - 2, w * f, 4), 2, Bleu); Rond(x + w * f, y, 9, Color.White); Contour(R(x + w * f - 9, y - 9, 18, 18), 9, Trait, 1); Rond(x + w * f, y, 5, Bleu); }
        static void Attendre(float x, float y, string t)     // pastille « 10 secondes »
        {
            var l = v.Mesure(g, t, v.Police("gras", 17), 300).Width + 62; Ombre(R(x, y, l, 42), 21); Plein(R(x, y, l, 42), 21, Color.White);
            using (var s = new Pen(Alerte, 2.6f) { StartCap = LineCap.Round, EndCap = LineCap.Round }) { g.DrawEllipse(s, x + 15, y + 11, 20, 20); g.DrawLines(s, new[] { new PointF(x + 25, y + 16), new PointF(x + 25, y + 21.5f), new PointF(x + 29, y + 23.5f) }); }
            T(t, x + 46, y - 1, l, 42, 17, Encre, true);
        }

        // ------------------------------------------------------------------ Clavier
        static void Touches(string[] noms)
        {
            var l = new float[noms.Length]; float total = 0;
            for (int i = 0; i < noms.Length; i++) { l[i] = noms[i].Length <= 1 ? 88 : noms[i] == "Windows" ? 96 : 104; total += l[i] + (i > 0 ? 38 : 0); }
            float z = Math.Min(1, 510 / total); var m = g.Transform; g.TranslateTransform((W - total * z) / 2, 106 + (1 - z) * 44); g.ScaleTransform(z, z);
            float x = 0;
            for (int i = 0; i < noms.Length; i++)
            {
                if (i > 0) { T("+", x, 0, 38, 88, 30, Color.White, true, 0); x += 38; }
                var r = R(x, 0, l[i], 88); Ombre(r, 16); Plein(R(x, 5, l[i], 88), 16, Color.FromArgb(176, 186, 208)); Plein(r, 16, Color.White); Plein(R(x + 7, 5, l[i] - 14, 72), 11, Clair);
                if (noms[i] == "Windows") Verre.Symbole(g, "windows", R(x + 32, 25, 32, 32), Encre);
                else T(noms[i], x, 0, l[i], 82, noms[i].Length <= 1 ? 32 : 24, Encre, true, 0);
                x += l[i];
            }
            g.Transform = m; m.Dispose();
            T(noms.Length > 2 ? "Gardez les premières touches appuyées, puis appuyez sur la dernière" : "Gardez " + noms[0] + " appuyé, puis appuyez sur " + noms[1], 20, 232, W - 40, 30, 15, Color.White, true, 0);
        }

        // ------------------------------------------------------------------ Fenetres de Windows
        static void GestionnaireDesTaches(string choisi, bool fin)
        {
            var r = R(38, 18, 474, 282); Fenetre(r, "Gestionnaire des tâches");
            var c = R(r.X + 46, r.Y + 34, r.Width - 46, r.Height - 34); Plein(R(c.X, c.Y, c.Width - 1, c.Height - 1), 9, Color.White);
            for (int i = 0; i < 5; i++) Plein(R(r.X + 15, r.Y + 46 + i * 32, 16, 16), 4, i == 0 ? Bleu : Color.FromArgb(200, 206, 218));
            T("Processus", c.X + 16, c.Y + 4, 140, 36, 16, Encre, true);
            var b = R(c.Right - 134, c.Y + 7, 120, 30);
            Plein(b, 6, fin ? Color.White : Clair); Contour(b, 6, Trait, 1.2f); Contour(R(b.X + 12, b.Y + 9, 12, 12), 6, fin ? Encre : Gris, 1.4f); Ligne(fin ? Encre : Gris, 1.4f, b.X + 14.5f, b.Y + 18.5f, b.X + 21.5f, b.Y + 11.5f);
            T("Fin de tâche", b.X + 31, b.Y - 1, 90, 30, 13, fin ? Encre : Gris);
            T("Nom", c.X + 16, c.Y + 42, 100, 24, 12, Gris); T("Processeur", c.Right - 170, c.Y + 42, 70, 24, 12, Gris, false, 1); T("Mémoire", c.Right - 90, c.Y + 42, 74, 24, 12, Gris, false, 1);
            Ligne(Trait, 1, c.X, c.Y + 67, c.Right - 1, c.Y + 67);
            var noms = new[] { "Chrome", "Outlook", "Excel", "Word" };
            for (int i = 0; i < 4; i++)
            {
                float y = c.Y + 72 + i * 42; bool la = noms[i] == choisi;
                if (la) Plein(R(c.X + 6, y, c.Width - 13, 38), 7, Color.FromArgb(205, 228, 250));
                Icone(noms[i], c.X + 18, y + 8, 22); T((noms[i] == "Chrome" ? "Google " : "Microsoft ") + noms[i], c.X + 50, y - 1, 200, 38, 14, Encre, la);
                T(la ? "0 %" : "0," + (i + 2) + " %", c.Right - 170, y - 1, 70, 38, 13, Gris, false, 1); T((310 - 47 * i) + " Mo", c.Right - 90, y - 1, 74, 38, 13, Gris, false, 1);
                if (la && !fin) { Ici(R(c.X + 6, y, c.Width - 13, 38), 7); Souris(c.X + 190, y + 18); }
            }
            if (fin) { Ici(b, 6); Souris(b.X + 78, b.Y + 18); }
        }
        static void Relancer(string nom)
        {
            Attendre(182, 62, "10 secondes"); BarreDesTaches(nom);
            var i = R(270, 146, 72, 72); Ombre(i, 18); Icone(nom, i.X, i.Y, 72);
            Ligne(Color.White, 4, 298, 232, 298, 262); Ligne(Color.White, 4, 288, 253, 298, 264, 308, 253);
            Ici(R(280, 280, 35, 35), 8); Souris(302, 296);
        }
        static void ArretRedemarrage()
        {
            for (int i = 0; i < 2; i++)
            {
                bool bon = i == 1; var r = R(28 + i * 254, 34, 240, 250); Carte(r, 20); float cx = r.X + 120;
                Rond(cx, r.Y + 64, 37, bon ? Color.FromArgb(32, 176, 88) : Color.FromArgb(150, 160, 180)); Dessins.Symbole(g, bon ? "redemarrer" : "marche", R(cx - 17, r.Y + 47, 34, 34), Color.White, 3.6f);
                T(bon ? "Redémarrer" : "Arrêter", r.X, r.Y + 112, 240, 32, 22, Encre, true, 0);
                var l = bon ? new[] { "Windows repart à neuf", "Les bugs sont effacés" } : new[] { "Windows garde des choses", "Le bug peut revenir" };
                for (int k = 0; k < 2; k++) T(l[k], r.X, r.Y + 148 + k * 23, 240, 24, 14.5f, Gris, false, 0);
                var p = R(r.X + 52, r.Bottom - 48, 136, 30); Plein(p, 15, bon ? Color.FromArgb(220, 246, 228) : Color.FromArgb(253, 233, 218));
                T(bon ? "À faire" : "Pas suffisant", p.X, p.Y - 1, p.Width, 30, 13.5f, bon ? Color.FromArgb(16, 124, 58) : Color.FromArgb(190, 84, 10), true, 0);
            }
        }
        static void Demarrer()
        {
            BarreDesTaches(""); var r = R(96, 14, 340, 250); Ombre(r, 12); Plein(r, 12, Clair);
            Plein(R(r.X + 20, r.Y + 16, 300, 26), 13, Color.White); Contour(R(r.X + 20, r.Y + 16, 300, 26), 13, Trait, 1); Dessins.Symbole(g, "loupe", R(r.X + 32, r.Y + 23, 12, 12), Gris, 1.5f); T("Rechercher", r.X + 54, r.Y + 15, 120, 26, 12.5f, Gris);
            var n = new[] { "Outlook", "Word", "Excel", "Chrome" }; for (int i = 0; i < 4; i++) { Icone(n[i], r.X + 38 + i * 74, r.Y + 58, 34); T(n[i], r.X + 18 + i * 74, r.Y + 95, 74, 18, 11.5f, Encre, false, 0); }
            Ligne(Trait, 1, r.X, r.Bottom - 48, r.Right, r.Bottom - 48); Rond(r.X + 38, r.Bottom - 24, 12, Color.FromArgb(190, 200, 218)); T("Votre nom", r.X + 60, r.Bottom - 41, 120, 32, 13, Encre);
            var b = R(r.Right - 48, r.Bottom - 40, 32, 32); Dessins.Symbole(g, "marche", R(b.X + 8, b.Y + 8, 16, 16), Encre, 1.9f);
            var m = R(r.Right - 138, r.Y + 78, 172, 118); Ombre(m, 10); Plein(m, 10, Color.White);
            var l = new[] { "Veille", "Arrêter", "Redémarrer" }; var s = new[] { "veille", "marche", "redemarrer" };
            for (int i = 0; i < 3; i++)
            {
                if (i == 2) Plein(R(m.X + 5, m.Y + 6 + i * 36, m.Width - 10, 34), 6, Color.FromArgb(205, 228, 250));
                Dessins.Symbole(g, s[i], R(m.X + 18, m.Y + 15 + i * 36, 16, 16), Encre, 1.8f); T(l[i], m.X + 46, m.Y + 5 + i * 36, 120, 34, 14.5f, Encre, i == 2);
            }
            Ici(R(m.X + 5, m.Y + 78, m.Width - 10, 34), 6); Ici(b, 8); Souris(m.X + 132, m.Y + 95);
            Ici(R(168, 283, 29, 29), 7); Numero(154, 286, 1); Numero(b.X - 16, b.Y + 2, 2); Numero(m.Right + 6, m.Y + 80, 3);
        }
        static void Numero(float x, float y, int n) { x -= 14; y -= 6; Rond(x + 11, y + 11, 13, Color.White); Rond(x + 11, y + 11, 11, Alerte); T(n.ToString(), x, y - 1, 22, 22, 14, Color.White, true, 0); }
        static void Patienter()
        {
            var r = R(80, 44, 390, 196); Fenetre(r, "Classeur1 - Excel (Ne répond pas)");
            Plein(R(r.X + 1, r.Y + 34, r.Width - 2, r.Height - 35), 8, Color.White);
            for (int i = 1; i < 6; i++) Ligne(Trait, 1, r.X, r.Y + 34 + i * 27, r.Right, r.Y + 34 + i * 27);
            for (int i = 1; i < 5; i++) Ligne(Trait, 1, r.X + i * 78, r.Y + 34, r.X + i * 78, r.Bottom);
            Plein(R(r.X, r.Y + 34, r.Width, r.Height - 34), 8, Color.FromArgb(150, 255, 255, 255));
            using (var s = new Pen(Color.FromArgb(60, Bleu), 7)) g.DrawEllipse(s, 247, 122, 56, 56);
            using (var s = new Pen(Bleu, 7) { StartCap = LineCap.Round, EndCap = LineCap.Round }) g.DrawArc(s, 247, 122, 56, 56, -90, 110);
            float d = v.Mesure(g, "Classeur1 - Excel (Ne répond pas)", v.Police("normal", 12.5f), 400).Width, l = v.Mesure(g, "(Ne répond pas)", v.Police("normal", 12.5f), 400).Width; Ici(R(r.X + 15 + d - l, r.Y + 5, l + 3, 23), 6); Attendre(204, 256, "1 minute");
        }
        static void Recuperer()
        {
            var r = R(38, 24, 474, 270); Fenetre(r, "Word"); Plein(R(r.X, r.Y + 32, r.Width, 26), 0, Color.FromArgb(36, 86, 180)); T("Fichier      Accueil      Insertion      Affichage", r.X + 16, r.Y + 31, 400, 26, 12, Color.White);
            var p = R(r.X + 10, r.Y + 68, 196, 192); Plein(p, 8, Color.White); T("Récupération de", p.X + 14, p.Y + 8, 170, 22, 14.5f, Encre, true); T("document", p.X + 14, p.Y + 27, 170, 22, 14.5f, Encre, true);
            for (int i = 0; i < 2; i++)
            {
                var c = R(p.X + 10, p.Y + 60 + i * 62, 176, 54); Plein(c, 7, i == 0 ? Color.FromArgb(205, 228, 250) : Clair); Icone("Word", c.X + 10, c.Y + 14, 26);
                T(i == 0 ? "Devis client" : "Courrier", c.X + 46, c.Y + 6, 126, 22, 13.5f, Encre, true); T("Version récupérée", c.X + 46, c.Y + 26, 126, 20, 11.5f, Gris);
                if (i == 0) { Ici(c, 7); Souris(c.X + 142, c.Y + 26); }
            }
            Plein(R(r.X + 222, r.Y + 72, 236, 198), 3, Color.White); for (int i = 0; i < 7; i++) Plein(R(r.X + 246, r.Y + 98 + i * 21, i % 3 == 2 ? 120 : 186, 6), 3, Trait);
        }
        static void Menu(RectangleF r, string titre, string page)
        {
            Fenetre(r, "Paramètres"); var l = new[] { "Système", "Bluetooth et appareils", "Réseau et Internet", "Applications" };
            for (int i = 0; i < 4; i++)
            {
                float y = r.Y + 42 + i * 34; bool la = l[i] == page; if (la) { Plein(R(r.X + 8, y, 150, 30), 6, Color.White); Plein(R(r.X + 8, y + 8, 3, 14), 1.5f, Bleu); }
                Plein(R(r.X + 18, y + 9, 12, 12), 3, la ? Bleu : Color.FromArgb(188, 196, 212)); T(l[i], r.X + 36, y - 1, 124, 30, 11.5f, Encre, la);
            }
            T(titre, r.X + 174, r.Y + 36, 290, 34, 18, Encre, true);
        }
        static void ImprimanteReglages()
        {
            var r = R(28, 20, 494, 278); Menu(r, "Imprimantes et scanners", "Bluetooth et appareils"); float x = r.X + 174, w = 304;
            var a = R(x, r.Y + 78, w, 46); Plein(a, 8, Color.White); Dessins.Symbole(g, "imprimante", R(x + 14, a.Y + 12, 22, 22), Encre, 1.7f); T("Votre imprimante", x + 50, a.Y - 1, 200, 46, 14.5f, Encre, true); Verre.Symbole(g, "fleche", R(a.Right - 28, a.Y + 16, 13, 13), Gris, 1.7f);
            Ligne(Color.FromArgb(150, 160, 180), 2.4f, x + w / 2, a.Bottom + 8, x + w / 2, a.Bottom + 24); Ligne(Color.FromArgb(150, 160, 180), 2.4f, x + w / 2 - 6, a.Bottom + 18, x + w / 2, a.Bottom + 25, x + w / 2 + 6, a.Bottom + 18);
            var c = R(x, a.Bottom + 34, w, 92); Plein(c, 8, Color.White); T("Votre imprimante", x + 16, c.Y + 8, 200, 26, 13, Gris);
            var b = R(x + 14, c.Y + 42, w - 28, 36); Plein(b, 7, Bleu); T("Ouvrir la file d'attente", b.X, b.Y - 1, b.Width, 36, 14.5f, Color.White, true, 0);
            Numero(a.X - 2, a.Y - 4, 1); Ici(b, 7); Numero(b.X - 2, b.Y - 6, 2); Souris(b.Right - 52, b.Y + 18);
        }
        static void ImprimanteFile()
        {
            var r = R(38, 22, 474, 274); Fenetre(r, "File d'attente - Votre imprimante"); Plein(R(r.X, r.Y + 34, r.Width, r.Height - 35), 8, Color.White);
            T("Document", r.X + 22, r.Y + 84, 150, 26, 12, Gris); T("État", r.X + 250, r.Y + 84, 150, 26, 12, Gris); Ligne(Trait, 1, r.X, r.Y + 112, r.Right, r.Y + 112);
            var l = new[] { "Facture.pdf", "Devis client.docx", "Tableau.xlsx" };
            for (int i = 0; i < 3; i++)
            {
                float y = r.Y + 116 + i * 48; if (i == 0) Plein(R(r.X + 6, y + 2, r.Width - 12, 44), 7, Color.FromArgb(254, 236, 232));
                Verre.Symbole(g, "office", R(r.X + 24, y + 14, 20, 20), Gris, 1.5f); T(l[i], r.X + 54, y, 190, 47, 14.5f, Encre, i == 0); T(i == 0 ? "Erreur" : "En attente", r.X + 250, y, 150, 47, 14, i == 0 ? Color.FromArgb(200, 44, 36) : Gris, i == 0);
            }
            var b = R(r.X + 18, r.Y + 44, 156, 34); Plein(b, 7, Clair); Contour(b, 7, Trait, 1.2f); Ligne(Encre, 1.8f, b.X + 16, b.Y + 12, b.X + 26, b.Y + 22); Ligne(Encre, 1.8f, b.X + 26, b.Y + 12, b.X + 16, b.Y + 22); T("Annuler tout", b.X + 40, b.Y - 1, 110, 34, 14.5f, Encre, true);
            Ici(b, 7); Souris(b.X + 128, b.Y + 18);
        }
        static void PanneauRapide(bool wifi)
        {
            BarreDesTaches(""); float x = 440;
            foreach (var s in new[] { "wifi", "son" }) { Dessins.Symbole(g, s, R(x, 288, 19, 19), Encre, 1.9f); x += 28; } T("10:24", x + 2, 283, 50, 30, 13, Encre);
            var r = R(214, 18, 316, 244); Ombre(r, 12); Plein(r, 12, Clair);
            var l = new[] { "Wi-Fi", "Bluetooth", "Mode Avion" }; var d = new[] { "wifi", "logiciels", "avion" };
            for (int i = 0; i < 3; i++)
            {
                var c = R(r.X + 18 + i * 96, r.Y + 20, 86, 52); bool on = i < 2; Plein(c, 8, on ? Bleu : Color.White); Contour(c, 8, on ? Bleu : Trait, 1.2f);
                Dessins.Symbole(g, d[i], R(c.X + 32, c.Y + 15, 22, 22), on ? Color.White : Encre, 2); T(l[i], c.X - 8, c.Bottom + 4, c.Width + 16, 22, 12.5f, Encre, false, 0);
                if (wifi && i != 1) { Ici(c, 8); T(i == 0 ? "allumé" : "éteint", c.X - 8, c.Bottom + 24, c.Width + 16, 20, 12.5f, i == 0 ? Bleu : Gris, true, 0); }
            }
            if (wifi)
            {
                var n = R(r.X + 18, r.Y + 142, 280, 84); Plein(n, 9, Color.White); Dessins.Symbole(g, "wifi", R(n.X + 16, n.Y + 16, 24, 24), Bleu, 2.2f); T("Votre réseau Wi-Fi", n.X + 56, n.Y + 9, 200, 22, 14, Encre, true); T("Connecté", n.X + 56, n.Y + 30, 200, 20, 12.5f, Color.FromArgb(16, 124, 58), true);
                T("Pas connecté ? Cliquez sur votre réseau.", n.X + 16, n.Y + 56, 260, 20, 12, Gris);
                Ici(R(436, 283, 27, 29), 7); Souris(456, 298);
            }
            else
            {
                var n = R(r.X + 18, r.Y + 126, 280, 96); Plein(n, 9, Color.White); T("Volume", n.X + 16, n.Y + 8, 120, 24, 14, Encre, true); T("80", n.Right - 66, n.Y + 8, 50, 24, 14, Encre, true, 1);
                Dessins.Symbole(g, "son", R(n.X + 16, n.Y + 48, 22, 22), Encre, 2); Glissiere(n.X + 56, n.Y + 59, 204, .8f); Ici(R(n.X + 48, n.Y + 44, 220, 30), 12); Souris(n.X + 222, n.Y + 62);
                Ici(R(464, 283, 27, 29), 7);
            }
        }
        static void LecteurReseau()
        {
            var r = R(28, 20, 494, 278); Fenetre(r, "Ce PC"); Plein(R(r.X + 150, r.Y + 34, r.Width - 151, r.Height - 35), 8, Color.White);
            var l = new[] { "Accueil", "Bureau", "Documents", "Ce PC", "Réseau" };
            for (int i = 0; i < 5; i++) { float y = r.Y + 44 + i * 34; bool la = i == 3; if (la) Plein(R(r.X + 8, y, 134, 30), 6, Color.FromArgb(205, 228, 250)); Dessins.Symbole(g, la ? "pc" : i == 4 ? "reseau" : "dossier", R(r.X + 18, y + 8, 14, 14), la ? Bleu : Gris, 1.5f); T(l[i], r.X + 42, y - 1, 100, 30, 13, Encre, la); }
            float x = r.X + 168; T("Périphériques et lecteurs", x, r.Y + 42, 280, 24, 12.5f, Gris); Lecteur(R(x, r.Y + 68, 300, 56), "Windows (C:)", .42f, false);
            T("Emplacements réseau", x, r.Y + 136, 280, 24, 12.5f, Gris); var c = R(x, r.Y + 162, 300, 56); Plein(c, 7, Color.FromArgb(226, 239, 252)); Lecteur(c, "Partage (Z:)", .6f, true);
            Ici(R(r.X + 8, r.Y + 146, 134, 30), 6); Numero(r.X + 6, r.Y + 142, 1); Ici(c, 7); Numero(c.X, c.Y - 4, 2); Souris(c.X + 176, c.Y + 28); T("Double-clic", x + 150, c.Bottom + 8, 150, 24, 13.5f, Alerte, true, 1);
        }
        static void Lecteur(RectangleF c, string nom, float f, bool reseau)
        {
            Plein(R(c.X + 12, c.Y + 18, 40, 20), 4, Color.FromArgb(168, 178, 198)); Rond(c.X + 45, c.Y + 28, 2.6f, Color.FromArgb(70, 220, 110)); if (reseau) { Ligne(Color.FromArgb(32, 160, 84), 3, c.X + 14, c.Y + 45, c.X + 50, c.Y + 45); Ligne(Color.FromArgb(32, 160, 84), 3, c.X + 32, c.Y + 39, c.X + 32, c.Y + 45); }
            T(nom, c.X + 66, c.Y + 6, 200, 22, 13.5f, Encre, true); Plein(R(c.X + 66, c.Y + 33, 210, 10), 3, Color.FromArgb(222, 226, 234)); Plein(R(c.X + 66, c.Y + 33, 210 * f, 10), 3, Bleu);
        }
        static void ReglagesSon(bool sortie)
        {
            var r = R(28, 20, 494, 278); Menu(r, "Système  ›  Son", "Système"); float x = r.X + 174, w = 304;
            var c = R(x, r.Y + 78, w, 186); Plein(c, 8, Color.White); T(sortie ? "Sortie" : "Entrée", x + 16, c.Y + 8, 200, 26, 15, Encre, true); T(sortie ? "Où entendre le son" : "Avec quoi parler", x + 90, c.Y + 9, 200, 26, 12.5f, Gris, false, 1);
            var l = sortie ? new[] { "Casque", "Haut-parleurs", "Écran" } : new[] { "Micro du casque", "Micro de la webcam" };
            for (int i = 0; i < l.Length; i++) { float y = c.Y + 38 + i * 32; Coche(x + 18, y + 8, i == 0); Dessins.Symbole(g, i == 0 ? (sortie ? "casque" : "micro") : sortie ? (i == 1 ? "son" : "pc") : "camera", R(x + 46, y + 7, 17, 17), Encre, 1.6f); T(l[i], x + 74, y - 1, 200, 32, 13.5f, Encre, i == 0); }
            float yv = c.Bottom - 24; T(sortie ? "Volume" : "Volume d'entrée", x + 16, yv - 13, 110, 26, 12.5f, Encre);
            if (sortie) Glissiere(x + 92, yv, 186, .8f);
            else { Ligne(Trait, 1, x, yv - 34, x + w, yv - 34); for (int i = 0; i < 14; i++) Plein(R(x + 130 + i * 11.5f, yv - 8, 7, 16), 2, i < 9 ? Color.FromArgb(32, 176, 88) : Color.FromArgb(216, 221, 231)); Ici(R(x + 124, yv - 14, 170, 28), 8); }
            Ici(R(x + 8, c.Y + 39, w - 16, 30), 7); Souris(x + 206, c.Y + 54);
        }
        static void Visio()
        {
            var r = R(38, 18, 474, 282); Ombre(r, 12); Plein(r, 12, Color.FromArgb(32, 35, 48)); T("Réunion en cours", r.X + 18, r.Y, 200, 34, 13, Color.FromArgb(214, 220, 234));
            var t = new[] { Color.FromArgb(98, 116, 214), Color.FromArgb(38, 150, 140) };
            for (int i = 0; i < 2; i++) { var c = R(r.X + 18 + i * 222, r.Y + 38, 214, 146); Plein(c, 10, Color.FromArgb(52, 57, 76)); Rond(c.X + 107, c.Y + 58, 24, t[i]); using (var b = new SolidBrush(t[i])) g.FillPie(b, c.X + 62, c.Y + 90, 90, 90, 180, 180); T(i == 0 ? "Vous" : "Votre collègue", c.X + 12, c.Bottom - 28, 120, 24, 12, Color.White, true); }
            var n = new[] { "micro", "camera", "casque" }; var x = new[] { 172f, 252f, 332f };
            for (int i = 0; i < 3; i++) { Rond(x[i] + 23, r.Y + 218, 23, Color.FromArgb(70, 76, 100)); Dessins.Symbole(g, n[i], R(x[i] + 12, r.Y + 207, 22, 22), Color.White, 2); }
            T("Micro allumé", 135, r.Y + 246, 120, 22, 12.5f, Color.FromArgb(120, 226, 156), true, 0); T("Réglages audio", 295, r.Y + 246, 120, 22, 12.5f, Color.White, true, 0);
            Ici(R(172, r.Y + 195, 46, 46), 23); Ici(R(332, r.Y + 195, 46, 46), 23); Souris(200, r.Y + 220);
            // micro coupe, pour comparer
            Rond(82, r.Y + 218, 23, Color.FromArgb(196, 48, 52)); Dessins.Symbole(g, "micro", R(71, r.Y + 207, 22, 22), Color.White, 2); Ligne(Color.White, 2.6f, 70, r.Y + 206, 94, r.Y + 230); T("Micro coupé", 32, r.Y + 246, 100, 22, 12.5f, Color.FromArgb(255, 150, 144), true, 0);
        }

        // ------------------------------------------------------------------ Materiel
        static void Moniteur(float x, float y, float w, float h, bool allume)
        {
            Ombre(R(x, y, w, h), 12); Plein(R(x + w / 2 - 22, y + h - 4, 44, 40), 0, Color.FromArgb(150, 160, 182)); Plein(R(x + w / 2 - 62, y + h + 32, 124, 11), 5, Color.FromArgb(124, 134, 158));
            Plein(R(x, y, w, h), 12, Color.FromArgb(38, 42, 56)); var e = R(x + 9, y + 9, w - 18, h - 30);
            using (var p = Verre.Forme(e, 6)) if (allume) using (var b = new LinearGradientBrush(e, Color.FromArgb(56, 132, 240), Color.FromArgb(118, 78, 220), 40f)) g.FillPath(b, p); else g.FillPath(Brushes.Black, p);
        }
        static void Tour(float x, float y, float w, float h)
        {
            Ombre(R(x, y, w, h), 10); Plein(R(x, y, w, h), 10, Color.FromArgb(52, 57, 74)); Plein(R(x + 12, y + 74, w - 24, 5), 2.5f, Color.FromArgb(84, 91, 114)); Plein(R(x + 12, y + 86, w - 24, 5), 2.5f, Color.FromArgb(84, 91, 114));
            for (int i = 0; i < 5; i++) Ligne(Color.FromArgb(76, 83, 104), 2, x + 16, y + h - 62 + i * 9, x + w - 16, y + h - 62 + i * 9);
        }
        static void BoutonPc()
        {
            Moniteur(62, 56, 220, 146, false); Tour(330, 40, 112, 212);
            Rond(386, 80, 19, Color.FromArgb(28, 31, 42)); Dessins.Symbole(g, "marche", R(376, 70, 20, 20), Color.FromArgb(120, 210, 255), 2.4f); Ici(R(364, 58, 44, 44), 22);
            using (var s = new Pen(Color.White, 3)) { g.DrawArc(s, 420, 62, 26, 36, -60, 120); g.DrawArc(s, 432, 52, 34, 56, -60, 120); }
            Attendre(176, 262, "Appuyez 10 secondes");
        }
        static void EcranVoyant()
        {
            Moniteur(135, 34, 280, 190, false); Rond(384, 214, 4, Color.FromArgb(80, 230, 120)); Contour(R(355, 208, 16, 11), 3, Color.FromArgb(130, 140, 164), 1.4f); Ici(R(348, 201, 46, 25), 9);
            Ligne(Color.White, 2.4f, 398, 216, 438, 232); T("Voyant et bouton", 420, 232, 126, 26, 14.5f, Color.White, true, 0);
            T("Éteint : appuyez sur le bouton", 100, 278, 350, 28, 15, Color.White, true, 0);
        }
        static void EcranCables()
        {
            Moniteur(46, 40, 236, 160, false); Tour(392, 36, 106, 212);
            using (var s = new Pen(Color.FromArgb(26, 29, 40), 8) { StartCap = LineCap.Round, EndCap = LineCap.Round }) g.DrawBezier(s, 226, 184, 256, 300, 320, 268, 392, 172);
            foreach (var p in new[] { new PointF(212, 166), new PointF(384, 158) }) { Plein(R(p.X, p.Y, 30, 22), 5, Color.FromArgb(66, 142, 250)); Ici(R(p.X, p.Y, 30, 22), 5); }
            T("Des deux côtés", 226, 276, 200, 28, 15.5f, Color.White, true, 0);
        }
        static void ImprimanteEtat(bool papier)
        {
            float x = 146, y = 116; Plein(R(x + 56, 34, 146, 100), 4, Color.White); for (int i = 0; i < 4; i++) Plein(R(x + 74, 50 + i * 14, i == 3 ? 60 : 110, 5), 2.5f, Trait);
            Ombre(R(x, y, 258, 122), 16); Plein(R(x, y, 258, 122), 16, Color.FromArgb(60, 66, 86)); Plein(R(x, y, 258, 30), 14, Color.FromArgb(80, 87, 110)); Plein(R(x + 40, y + 74, 178, 12), 5, Color.FromArgb(24, 27, 38)); Plein(R(x + 54, y + 80, 150, 66), 3, Color.White);
            for (int i = 0; i < 3; i++) Plein(R(x + 70, y + 96 + i * 14, i == 2 ? 70 : 116, 5), 2.5f, Trait);
            Rond(x + 222, y + 50, 5.5f, papier ? Color.FromArgb(255, 82, 64) : Color.FromArgb(80, 230, 120)); Rond(x + 202, y + 50, 5.5f, Color.FromArgb(108, 116, 140));
            Rond(x + 30, y + 52, 13, Color.FromArgb(32, 36, 48)); Dessins.Symbole(g, "marche", R(x + 23, y + 45, 14, 14), Color.FromArgb(120, 210, 255), 1.9f);
            if (papier) { Ici(R(x + 56, 34, 146, 82), 6); Ici(R(x + 192, y + 38, 42, 24), 11); T("Papier", 32, 58, 160, 30, 16, Color.White, true, 1); T("Voyants", x + 270, y + 34, 120, 30, 16, Color.White, true); }
            else { Ici(R(x + 14, y + 36, 32, 32), 16); Attendre(210, 272, "10 secondes"); }
        }
        static void Prise(float x, float y)     // fiche RJ45 vue de dessus
        {
            Plein(R(x - 120, y + 17, 130, 22), 0, Color.FromArgb(66, 142, 250)); Plein(R(x, y, 92, 56), 7, Color.FromArgb(226, 236, 250)); Contour(R(x, y, 92, 56), 7, Color.FromArgb(150, 166, 194), 1.8f);
            Plein(R(x + 12, y + 18, 40, 20), 3, Color.FromArgb(186, 200, 224)); for (int i = 0; i < 6; i++) Ligne(Color.FromArgb(222, 164, 40), 3, x + 64, y + 10 + i * 7.2f, x + 88, y + 10 + i * 7.2f);
        }
        static void CableReseau()
        {
            var r = R(330, 70, 170, 170); Ombre(r, 14); Plein(r, 14, Color.FromArgb(52, 57, 74)); T("PC", r.X, r.Y + 132, r.Width, 30, 15, Color.White, true, 0);
            Plein(R(r.X - 1, 114, 64, 76), 5, Color.FromArgb(22, 25, 34)); for (int i = 0; i < 6; i++) Ligne(Color.FromArgb(222, 164, 40), 2.4f, r.X + 40, 128 + i * 9.4f, r.X + 56, 128 + i * 9.4f);
            Rond(r.X + 88, 130, 8, Color.FromArgb(80, 230, 120)); Ici(R(r.X + 74, 116, 28, 28), 14); T("Voyant", r.X + 66, 144, 80, 26, 13.5f, Color.White, true);
            Prise(166, 124); Ligne(Color.White, 4, 272, 152, 312, 152); Ligne(Color.White, 4, 302, 142, 313, 152, 302, 162); T("Poussez jusqu'au clic", 60, 206, 260, 30, 16, Color.White, true, 0);
        }
        static void Box()
        {
            var r = R(80, 96, 200, 104); foreach (var a in new[] { 108f, 252f }) Plein(R(a - 4, 42, 8, 60), 4, Color.FromArgb(66, 72, 94)); Ombre(r, 16); Plein(r, 16, Color.White); T("Box Internet", r.X, r.Y + 14, r.Width, 32, 17, Encre, true, 0);
            for (int i = 0; i < 4; i++) Rond(r.X + 56 + i * 29, r.Y + 72, 6, i == 0 ? Alerte : Color.FromArgb(200, 208, 222));
            using (var s = new Pen(Color.FromArgb(26, 29, 40), 7) { StartCap = LineCap.Round }) g.DrawBezier(s, 280, 172, 320, 236, 340, 148, 374, 148);
            Plein(R(368, 130, 36, 36), 8, Color.FromArgb(38, 42, 56)); Ligne(Color.FromArgb(190, 198, 214), 5, 404, 141, 418, 141); Ligne(Color.FromArgb(190, 198, 214), 5, 404, 155, 418, 155);
            var p = R(446, 108, 76, 80); Ombre(p, 14); Plein(p, 14, Color.White); Contour(R(456, 120, 56, 56), 28, Trait, 2); Rond(474, 148, 4.5f, Encre); Rond(494, 148, 4.5f, Encre);
            Ici(R(366, 128, 56, 40), 9); Attendre(180, 240, "30 secondes, puis rebranchez");
        }
    }
}
