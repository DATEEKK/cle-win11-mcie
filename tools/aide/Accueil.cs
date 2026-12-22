// Accueil de l'Aide MCIE : deux grandes cases (support ticket ou guide d'aide rapide) et la case de contact de MCIE.
using System;
using System.Drawing;
using System.Drawing.Drawing2D;

namespace Mcie
{
    partial class Aide
    {
        const string TelephoneMcie = "04 75 38 44 71", Rue = "31 rue Nationale", Ville = "07170 Villeneuve-de-Berg";
        Bitmap devanture;             // photo du magasin (MCIE\Assets\devanture.jpg, dans le programme)

        void PageAccueil(Graphics g)
        {
            EnTete(g, "Comment pouvons-nous vous aider ?", "Choisissez une des deux cases.", null);
            GrandeCase(g, "ticket", new RectangleF(28, 124, 454, 272), Color.FromArgb(190, 20, 104, 255), "SUPPORT TICKET", "Décrivez votre problème : un mail déjà rempli s'ouvre, il ne reste qu'à l'envoyer.", "Ouvrir un ticket", () => Formulaire(null));
            GrandeCase(g, "guide", new RectangleF(498, 124, 454, 272), Color.FromArgb(180, 130, 60, 235), "Guide d'aide rapide", "Les pannes les plus courantes, expliquées en images et étape par étape.", "Voir le guide", () => Aller("guide"));
            Contact(g, new RectangleF(28, 412, 924, 214));
            Lien(g, "reglages", new RectangleF(30, 640, 110, 24), "Réglages", Teintes.Tiers, FeuilleReglages, -1, 12.5f);
            var v = System.Reflection.Assembly.GetExecutingAssembly().GetName().Version;
            verre.Texte(g, "Version " + v.ToString(3), verre.Police("normal", 12), Teintes.Tiers, new RectangleF(L - 230, 640, 200, 24), 1, 0);
        }

        void GrandeCase(Graphics g, string id, RectangleF r, Color teinte, string titre, string texte, string bouton, Action clic)
        {
            zones.Add(new Zone { Id = "case-" + id, R = r, Clic = clic });         // toute la case est cliquable
            float s = (float)Math.Max(0, Math.Min(1, Vers("s:case-" + id, survol == "case-" + id || survol == id ? 1 : 0, 260, 30)));
            if (Vu(r))
            {
                verre.Plaque(g, r, 30, teinte, 40, true);
                if (s > 0.01f || focus == "case-" + id) using (var p = Verre.Forme(r, 30))
                {
                    using (var b = new SolidBrush(Color.FromArgb((int)(22 * s), 255, 255, 255))) g.FillPath(b, p);
                    if (focus == "case-" + id) using (var t = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t, p);
                }
                var o = new RectangleF(r.X + 28, r.Y + 28, 58, 58);
                using (var p = Verre.Forme(o, 29)) using (var b = new SolidBrush(Color.FromArgb(48, 255, 255, 255))) g.FillPath(b, p);
                verre.Bord(g, o, 29, 0.7f);
                Dessins.Symbole(g, id, Verre.Reduit(o, 16), Color.White, 2.1f);
                verre.Texte(g, titre, verre.Police("gras", 29), Color.White, new RectangleF(r.X + 28, r.Y + 100, r.Width - 48, 38), -1, 0);
                verre.Texte(g, texte, verre.Police("normal", 14.5f), Color.FromArgb(228, 255, 255, 255), new RectangleF(r.X + 29, r.Y + 142, r.Width - 70, 44), -1, -1, true);
            }
            Bouton(g, id, new RectangleF(r.X + 24, r.Bottom - 68, r.Width - 48, 46), bouton, "clair", clic, true, 16);
        }

        void Contact(Graphics g, RectangleF r)
        {
            if (!Vu(r)) return;
            verre.Plaque(g, r, 30, Color.Transparent, 104, true);
            float x = r.X + 28;
            if (devanture != null)
            {
                var i = new RectangleF(r.X + 16, r.Y + 16, (r.Height - 32) * devanture.Width / devanture.Height, r.Height - 32);
                using (var p = Verre.Forme(i, 18)) using (var t = new TextureBrush(devanture, WrapMode.TileFlipXY))
                { t.TranslateTransform(i.X, i.Y); t.ScaleTransform(i.Width / devanture.Width, i.Height / devanture.Height); g.FillPath(t, p); }
                verre.Bord(g, i, 18, 0.6f);
                x = i.Right + 32;
            }
            verre.Texte(g, "Contact MCIE", verre.Police("normal", 13), Teintes.Second, new RectangleF(x, r.Y + 24, 300, 20), -1, 0);
            verre.Texte(g, "Micro Concept Informatique", verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 45, r.Right - x - 20, 30), -1, 0);
            Ligne(g, "tel", x, r.Y + 92, TelephoneMcie, null, 20);
            Ligne(g, "lieu", x, r.Y + 146, Rue, Ville, 15);
        }
        void Ligne(Graphics g, string symbole, float x, float y, string t, string t2, float taille)
        {
            var o = new RectangleF(x, y, 42, 42);
            using (var b = new SolidBrush(Color.FromArgb(38, 255, 255, 255))) g.FillEllipse(b, o);
            Dessins.Symbole(g, symbole, Verre.Reduit(o, 12), Color.White, 1.9f);
            verre.Texte(g, t, verre.Police("gras", taille), Teintes.Texte, new RectangleF(x + 58, y, 360, t2 == null ? 42 : 22), -1, 0);
            if (t2 != null) verre.Texte(g, t2, verre.Police("normal", 14), Teintes.Second, new RectangleF(x + 58, y + 21, 360, 20), -1, 0);
        }
    }
}
