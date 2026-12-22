// Guide d'aide rapide : fiches de depannage illustrees, une etape a la fois. Il explique seulement : aucune action n'est lancee sur le PC.
// Pour ajouter une fiche : une entree dans Fiches, avec une image de Illustrations.cs par etape.
using System;
using System.Drawing;
using System.Drawing.Drawing2D;

namespace Mcie
{
    class EtapeGuide { public string Titre, Texte, Image; public EtapeGuide(string titre, string texte, string image) { Titre = titre; Texte = texte; Image = image; } }
    class Fiche { public string Symbole, Titre, Resume, Categorie; public EtapeGuide[] Etapes; }

    partial class Aide
    {
        static readonly Fiche[] Fiches =
        {
            new Fiche { Symbole = "mail", Titre = "Outlook ne s'ouvre pas ou ne se ferme pas", Resume = "On ferme Outlook complètement, puis on le relance.", Categorie = "Outlook", Etapes = new[]
            {
                new EtapeGuide("Ouvrez le Gestionnaire des tâches", "Appuyez en même temps sur les touches Ctrl, Maj et Échap.", "touches:Ctrl+Maj+Échap"),
                new EtapeGuide("Cliquez sur Outlook dans la liste", "S'il apparaît plusieurs fois, commencez par le premier.", "taches:Outlook"),
                new EtapeGuide("Cliquez sur « Fin de tâche »", "Le bouton est en haut de la fenêtre. Un mail en cours d'écriture peut être perdu.", "taches-fin:Outlook"),
                new EtapeGuide("Relancez Outlook", "Attendez 10 secondes, puis ouvrez Outlook comme d'habitude.", "relancer:Outlook")
            } },
            new Fiche { Symbole = "lent", Titre = "PC lent, figé ou bug général", Resume = "Un vrai redémarrage règle beaucoup de bugs.", Categorie = "Problème performance", Etapes = new[]
            {
                new EtapeGuide("Enregistrez votre travail", "Dans chaque logiciel ouvert, appuyez sur Ctrl et S, puis fermez-le.", "touches:Ctrl+S"),
                new EtapeGuide("Arrêter n'est pas redémarrer", "Après « Arrêter », Windows peut garder une partie du bug en mémoire. « Redémarrer » recharge tout à neuf.", "arret-redemarrage"),
                new EtapeGuide("Choisissez « Redémarrer »", "Cliquez sur Démarrer, puis sur le bouton Marche/Arrêt en bas, puis sur Redémarrer.", "demarrer"),
                new EtapeGuide("Plus rien ne répond ?", "Gardez le bouton du PC appuyé 10 secondes : il s'éteint. Attendez un peu, puis rallumez-le. Le travail non enregistré est perdu.", "bouton-pc")
            } },
            new Fiche { Symbole = "ecran", Titre = "Écran noir ou affichage bloqué", Resume = "On vérifie l'écran et ses câbles, puis on relance l'affichage.", Categorie = "Écran", Etapes = new[]
            {
                new EtapeGuide("Vérifiez que l'écran est allumé", "Un petit voyant doit être allumé. Sinon, appuyez sur le bouton de l'écran.", "ecran-voyant"),
                new EtapeGuide("Vérifiez les câbles", "Débranchez puis rebranchez le câble entre l'écran et le PC, des deux côtés. Vérifiez aussi la prise de courant.", "ecran-cables"),
                new EtapeGuide("Relancez l'affichage", "Appuyez en même temps sur Windows, Ctrl, Maj et B. L'écran clignote et le PC peut biper : c'est normal, rien n'est fermé.", "touches:Windows+Ctrl+Maj+B"),
                new EtapeGuide("Toujours noir ?", "Gardez le bouton du PC appuyé 10 secondes pour l'éteindre. Attendez un peu, puis rallumez-le.", "bouton-pc")
            } },
            new Fiche { Symbole = "logiciel", Titre = "Logiciel bloqué (Word, Excel, Chrome…)", Resume = "On ferme seulement le logiciel qui ne répond plus.", Categorie = "Logiciel bloqué", Etapes = new[]
            {
                new EtapeGuide("Attendez une minute", "Un gros fichier peut bloquer un logiciel un moment. Il se débloque souvent tout seul.", "patienter"),
                new EtapeGuide("Ouvrez le Gestionnaire des tâches", "Appuyez en même temps sur les touches Ctrl, Maj et Échap.", "touches:Ctrl+Maj+Échap"),
                new EtapeGuide("Fermez le logiciel bloqué", "Cliquez sur son nom dans la liste, puis sur « Fin de tâche ». Ce qui n'est pas enregistré peut être perdu.", "taches-fin:Excel"),
                new EtapeGuide("Relancez-le", "Word et Excel proposent souvent de récupérer votre document : cliquez dessus pour le rouvrir.", "recuperer")
            } },
            new Fiche { Symbole = "imprimante", Titre = "Imprimante bloquée", Resume = "On vérifie l'imprimante, puis on vide sa file d'attente.", Categorie = "Imprimante", Etapes = new[]
            {
                new EtapeGuide("Regardez le papier et les voyants", "Remettez du papier, retirez une feuille coincée. Un voyant rouge ou orange indique souvent le problème.", "imprimante-papier"),
                new EtapeGuide("Éteignez et rallumez l'imprimante", "Éteignez-la, attendez 10 secondes, rallumez-la, puis attendez qu'elle soit prête.", "imprimante-bouton"),
                new EtapeGuide("Ouvrez la file d'attente", "Démarrer, Paramètres, Bluetooth et appareils, Imprimantes et scanners. Cliquez sur votre imprimante, puis ouvrez la file d'attente.", "imprimante-reglages"),
                new EtapeGuide("Annulez les documents bloqués", "Annulez tous les documents de la liste, puis relancez une seule impression.", "imprimante-file")
            } },
            new Fiche { Symbole = "wifi", Titre = "Internet, Wi-Fi ou NAS", Resume = "On vérifie la connexion, la box, puis les dossiers du réseau.", Categorie = "Problème réseau", Etapes = new[]
            {
                new EtapeGuide("Vérifiez le Wi-Fi", "Cliquez sur les icônes en bas à droite de l'écran. Le Wi-Fi doit être allumé et le mode Avion éteint.", "wifi"),
                new EtapeGuide("Vérifiez le câble réseau", "Si le PC a un câble, débranchez-le et rebranchez-le jusqu'au clic. Un petit voyant s'allume sur la prise.", "cable-reseau"),
                new EtapeGuide("Redémarrez la box", "Débranchez-la, attendez 30 secondes, rebranchez-la, puis attendez 5 minutes. Prévenez vos collègues avant.", "box"),
                new EtapeGuide("Rouvrez le dossier du NAS", "Ouvrez l'Explorateur de fichiers, cliquez sur « Ce PC », puis faites un double-clic sur le lecteur réseau.", "lecteur-reseau")
            } },
            new Fiche { Symbole = "son", Titre = "Son ou micro en visio", Resume = "On choisit le bon casque et le bon micro.", Categorie = "Son / micro", Etapes = new[]
            {
                new EtapeGuide("Montez le son", "Cliquez sur le haut-parleur en bas à droite, puis montez le volume. Vérifiez aussi que le casque est bien branché.", "volume"),
                new EtapeGuide("Choisissez le bon haut-parleur", "Démarrer, Paramètres, Système, Son. Dans « Sortie », cochez votre casque ou vos haut-parleurs.", "son-sortie"),
                new EtapeGuide("Choisissez le bon micro", "Plus bas, dans « Entrée », cochez votre micro. Parlez : la barre du volume doit bouger.", "son-entree"),
                new EtapeGuide("Vérifiez dans la visio", "Le micro ne doit pas être barré. Dans les réglages audio de la visio, choisissez le même casque et le même micro.", "visio")
            } }
        };
        Fiche fiche = Fiches[0]; int etape;

        // ------------------------------------------------------------------ Liste des fiches
        void PageGuide(Graphics g)
        {
            EnTete(g, "Guide d'aide rapide", "Choisissez votre panne : le guide vous montre quoi faire, étape par étape.", () => Aller("accueil"));
            const float w = 220.5f, h = 240;
            for (int i = 0; i <= Fiches.Length; i++)
            {
                var r = new RectangleF(28 + (i % 4) * (w + 14), 124 + (i / 4) * (h + 14), w, h); var f = i < Fiches.Length ? Fiches[i] : null; var id = "fiche-" + i;
                zones.Add(new Zone { Id = id, R = r, Clic = f == null ? (Action)(() => Formulaire(null)) : () => { fiche = f; etape = 0; Aller("fiche"); } });
                float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id ? 1 : 0, 260, 30)));
                if (!Vu(r)) continue;
                verre.Plaque(g, r, 26, f == null ? Color.FromArgb(170, 20, 104, 255) : Color.Transparent, f == null ? 40 : 104, true);
                using (var p = Verre.Forme(r, 26))
                {
                    if (s > 0.01f) using (var b = new SolidBrush(Color.FromArgb((int)(26 * s), 255, 255, 255))) g.FillPath(b, p);
                    if (focus == id) using (var t = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t, p);
                }
                var o = new RectangleF(r.X + 20, r.Y + 20, 52, 52);
                using (var b = new SolidBrush(Color.FromArgb(40, 255, 255, 255))) g.FillEllipse(b, o);
                verre.Bord(g, o, 26, 0.6f);
                Dessins.Symbole(g, f == null ? "ticket" : f.Symbole, Verre.Reduit(o, 14), Color.White, 2);
                verre.Texte(g, f == null ? "Autre problème ?" : f.Titre, verre.Police("gras", 17), Teintes.Texte, new RectangleF(r.X + 20, r.Y + 90, r.Width - 34, 96), -1, -1, true);
                verre.Texte(g, f == null ? "Contacter le support  ›" : f.Etapes.Length + " étapes  ›", verre.Police("normal", 13.5f), f == null ? Color.White : Teintes.Second, new RectangleF(r.X + 20, r.Bottom - 42, r.Width - 34, 22), -1, 0);
            }
        }

        // ------------------------------------------------------------------ Une fiche
        void Etape(int n) { if (n < 0 || n >= fiche.Etapes.Length) return; etape = n; Invalidate(); }
        void PageFiche(Graphics g)
        {
            EnTete(g, fiche.Titre, fiche.Resume, () => Aller("guide"));
            var gauche = new RectangleF(28, 124, 326, 466); var droite = new RectangleF(370, 124, 582, 466); int n = fiche.Etapes.Length; var ici = fiche.Etapes[etape];
            verre.Plaque(g, gauche, 28, Color.Transparent, 104, true);
            for (int i = 0; i < n; i++)
            {
                int k = i; var id = "etape-" + i; var r = new RectangleF(gauche.X + 12, gauche.Y + 14 + i * 82, gauche.Width - 24, 76); bool la = i == etape;
                zones.Add(new Zone { Id = id, R = r, Clic = () => Etape(k) });
                float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id ? 1 : 0, 260, 30)));
                using (var p = Verre.Forme(r, 18))
                {
                    if (la || s > 0.01f) using (var b = new SolidBrush(la ? Color.FromArgb(150, 30, 124, 255) : Color.FromArgb((int)(30 * s), 255, 255, 255))) g.FillPath(b, p);
                    if (la) verre.Bord(g, r, 18, 0.6f);
                    if (focus == id) using (var t = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t, p);
                }
                var o = new RectangleF(r.X + 14, r.Y + 22, 32, 32);
                using (var b = new SolidBrush(la ? Color.White : i < etape ? Teintes.Vert : Color.FromArgb(44, 255, 255, 255))) g.FillEllipse(b, o);
                if (i < etape) Verre.Symbole(g, "ok", Verre.Reduit(o, 8), Color.White, 2.4f);
                else verre.Texte(g, (i + 1).ToString(), verre.Police("gras", 15), la ? Color.FromArgb(20, 90, 220) : Teintes.Texte, new RectangleF(o.X, o.Y - 1, 32, 32), 0, 0);
                verre.Texte(g, fiche.Etapes[i].Titre, verre.Police("gras", 15), la || i < etape ? Teintes.Texte : Teintes.Second, new RectangleF(r.X + 58, r.Y + 8, r.Width - 68, 60), -1, 0, true);
            }
            float b2 = (gauche.Width - 24 - 10) / 2, yb = gauche.Bottom - 62;
            Bouton(g, "precedent", new RectangleF(gauche.X + 12, yb, b2, 46), "Précédent", "verre", () => Etape(etape - 1), etape > 0, 14.5f);
            bool fin = etape == n - 1;
            Bouton(g, "suivant", new RectangleF(gauche.X + 22 + b2, yb, b2, 46), fin ? "C'est réglé" : "Suivant", "clair", () => { if (fin) Aller("accueil"); else Etape(etape + 1); }, true, 14.5f);

            verre.Plaque(g, droite, 28, Color.Transparent, 104, true);
            Illustrations.Dessiner(g, verre, ici.Image, new RectangleF(droite.X + 16, droite.Y + 16, 550, 318), 20);
            verre.Texte(g, ici.Titre, verre.Police("gras", 21), Teintes.Texte, new RectangleF(droite.X + 26, droite.Y + 348, droite.Width - 52, 30), -1, 0);
            verre.Texte(g, ici.Texte, verre.Police("normal", 15.5f), Teintes.Second, new RectangleF(droite.X + 26, droite.Y + 382, droite.Width - 52, 72), -1, -1, true);

            verre.Texte(g, "Étape " + (etape + 1) + " sur " + n, verre.Police("normal", 13.5f), Teintes.Tiers, new RectangleF(42, 606, 300, 52), -1, 0);
            Bouton(g, "support", new RectangleF(droite.X, 606, droite.Width, 52), "Le problème persiste ? Contacter le support", "accent", () => Formulaire(fiche.Categorie), true, 16.5f);
        }
    }
}
