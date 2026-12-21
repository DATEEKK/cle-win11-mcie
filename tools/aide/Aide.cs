// Fenetre « Aide MCIE » : le formulaire, les captures, le choix de la messagerie et la confirmation.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows.Forms;

namespace Mcie
{
    class Aide : FenetreVerre
    {
        static readonly string[] Categories = { "Problème mail", "Problème performance", "Problème serveur / NAS", "Outlook", "Autre" };
        readonly TextBox entreprise, nom, contact, description, mailContrat, mailPro;
        int categorie = -1;
        readonly List<Bitmap> captures = new List<Bitmap>();
        List<Messagerie> messageries = new List<Messagerie>(); Messagerie messagerie;
        string anydesk = null;            // null : recherche en cours
        HashSet<string> manque = new HashSet<string>();
        bool occupe;

        public Aide(string titre) : base(980, 680, titre)
        {
            Reglages.Charger();
            entreprise = NouveauChamp("entreprise", 80, false, false, "Ex. : Dupont SARL");
            nom = NouveauChamp("nom", 60, false, false, "Ex. : Jean Dupont");
            contact = NouveauChamp("contact", 60, false, false, "Ex. : 06 12 34 56 78");
            description = NouveauChamp("description", 1200, true, false);
            mailContrat = NouveauChamp("mail-contrat", 120); mailPro = NouveauChamp("mail-pro", 120);
            entreprise.Text = Reglages.Lire("ENTREPRISE"); nom.Text = Reglages.Lire("NOM"); contact.Text = Reglages.Lire("TELEPHONE");
            foreach (var c in new[] { "entreprise", "nom", "contact" }) { var id = c; LireChamp(id).TextChanged += delegate { if (manque.Remove(id)) Invalidate(); }; }
            AllowDrop = true;
            DragEnter += (o, a) => { if (a.Data.GetDataPresent(DataFormats.FileDrop)) a.Effect = DragDropEffects.Copy; };
            DragDrop += (o, a) => AjouterFichiers(a.Data.GetData(DataFormats.FileDrop) as string[]);
            Load += delegate
            {
                messageries = Messagerie.Detecter();
                var garde = Reglages.Lire("MESSAGERIE");
                messagerie = messageries.FirstOrDefault(m => m.Id == garde && m.Presente) ?? Messagerie.Proposer(messageries);
                ChampActif(entreprise.Text == "" ? "entreprise" : nom.Text == "" ? "nom" : contact.Text == "" ? "contact" : "description");
                Fil(() => { var c = InfosPc.AnyDesk(); Ici(() => { anydesk = c; Invalidate(); }); Captures.Nettoyer(); });
            };
        }

        // ================================================================== Page
        protected override void Page(Graphics g)
        {
            Cadre(g);
            verre.Texte(g, "Besoin d'aide ?", verre.Police("gras", 27), Teintes.Texte, new RectangleF(224, 44, 600, 36));
            verre.Texte(g, "Remplissez ces cases : le mail se prépare tout seul, vous n'aurez plus qu'à l'envoyer.", verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(225, 82, 720, 24));

            var f = new RectangleF(28, 124, 560, 466); float x = f.X + 28, l = f.Width - 56, d = (l - 16) / 2;
            verre.Plaque(g, f, 30, Color.Transparent, 104, true);
            Titre(g, "Nom de l'entreprise", x, 142, "entreprise"); Champ(g, "entreprise", new RectangleF(x, 166, l, 44), manque.Contains("entreprise"));
            Titre(g, "Votre nom", x, 220, "nom"); Champ(g, "nom", new RectangleF(x, 244, d, 44), manque.Contains("nom"));
            Titre(g, "Téléphone ou contact", x + d + 16, 220, "contact"); Champ(g, "contact", new RectangleF(x + d + 16, 244, d, 44), manque.Contains("contact"));
            Titre(g, "Quel est le problème ?", x, 298, "categorie");
            Deroulant(g, "categorie", new RectangleF(x, 322, l, 44), "Choisissez dans la liste", Categories, categorie, i => { categorie = i; manque.Remove("categorie"); if (description.TextLength == 0) ChampActif("description"); }, manque.Contains("categorie"));
            Titre(g, "Décrivez-le en quelques mots", x, 376, null); Champ(g, "description", new RectangleF(x, 400, l, 168));

            CarteCaptures(g, new RectangleF(604, 124, 348, 196));
            CarteMessagerie(g, new RectangleF(604, 334, 348, 112));
            CarteInfos(g, new RectangleF(604, 460, 348, 130));

            if (manque.Count > 0) verre.Texte(g, "Remplissez les cases entourées en rouge.", verre.Police("gras", 14), Color.FromArgb(255, 150, 144), new RectangleF(170, 610, 410, 44), 1, 0);
            Lien(g, "reglages", new RectangleF(30, 621, 110, 24), "Réglages", Teintes.Tiers, FeuilleReglages, -1, 12.5f);
            Bouton(g, "envoyer", new RectangleF(604, 606, 348, 52), occupe ? "Ouverture du mail…" : "Envoyer la demande", "accent", Envoyer, !occupe, 17);
        }
        void Titre(Graphics g, string t, float x, float y, string id)
        {
            verre.Texte(g, t, verre.Police("gras", 13), id != null && manque.Contains(id) ? Color.FromArgb(255, 150, 144) : Teintes.Second, new RectangleF(x + 2, y, 260, 20), -1, 0);
        }
        void TitreCarte(Graphics g, RectangleF r, string symbole, string t)
        {
            Verre.Symbole(g, symbole, new RectangleF(r.X + 22, r.Y + 19, 20, 20), Teintes.Second, 1.7f);
            verre.Texte(g, t, verre.Police("gras", 14.5f), Teintes.Texte, new RectangleF(r.X + 52, r.Y + 17, 270, 24), -1, 0);
        }

        void CarteCaptures(Graphics g, RectangleF r)
        {
            verre.Plaque(g, r, 26, Color.Transparent, 104, true);
            TitreCarte(g, r, "photo", "Captures d'écran");
            verre.Texte(g, captures.Count == 0 ? "facultatif" : captures.Count + " sur " + Captures.Max, verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(r.Right - 122, r.Y + 17, 100, 24), 1, 0);
            float b = (r.Width - 44 - 10) / 2; bool place = captures.Count < Captures.Max;
            Bouton(g, "capturer", new RectangleF(r.X + 22, r.Y + 54, b, 40), "Prendre l'écran", "verre", Capturer, place);
            Bouton(g, "ajouter", new RectangleF(r.X + 32 + b, r.Y + 54, b, 40), "Ajouter une image", "verre", ChoisirImages, place);
            if (captures.Count == 0) { verre.Texte(g, "Une photo de l'écran nous aide à comprendre. Vous pouvez aussi glisser une image ici ou faire Ctrl+V.", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(r.X + 24, r.Y + 112, r.Width - 48, 60), -1, -1, true); return; }
            for (int i = 0; i < captures.Count; i++)
            {
                int n = i; var c = new RectangleF(r.X + 22 + i * 62, r.Y + 116, 54, 54); var id = "enlever-" + i;
                using (var p = Verre.Forme(c, 11))
                {
                    using (var t = new TextureBrush(Vignette(captures[i])))
                    { t.TranslateTransform(c.X, c.Y); t.ScaleTransform(54f / 108, 54f / 108); g.FillPath(t, p); }
                    verre.Bord(g, c, 11, 0.6f);
                }
                var o = new RectangleF(c.Right - 14, c.Y - 7, 21, 21); bool vif = survol == id || focus == id;
                zones.Add(new Zone { Id = id, R = Verre.Reduit(o, -3), Clic = () => Enlever(n) });
                using (var s = new SolidBrush(vif ? Teintes.Rouge : Color.FromArgb(240, 52, 62, 96))) g.FillEllipse(s, o);
                Verre.Symbole(g, "croix", Verre.Reduit(o, 5), Color.White, 1.8f);
            }
        }
        readonly Dictionary<Bitmap, Bitmap> vignettes = new Dictionary<Bitmap, Bitmap>();
        Bitmap Vignette(Bitmap b)
        {
            Bitmap v; if (vignettes.TryGetValue(b, out v)) return v;
            v = new Bitmap(108, 108); float c = Math.Min(b.Width, b.Height);
            using (var g = Graphics.FromImage(v)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(b, new RectangleF(0, 0, 108, 108), new RectangleF((b.Width - c) / 2, (b.Height - c) / 2, c, c), GraphicsUnit.Pixel); }
            return vignettes[b] = v;
        }

        void CarteMessagerie(Graphics g, RectangleF r)
        {
            verre.Plaque(g, r, 26, Color.Transparent, 104, true);
            TitreCarte(g, r, "mail", "Envoyer avec");
            var t = messagerie == null ? "À choisir" : messagerie.Nom;
            verre.Texte(g, t, verre.Police("gras", 19), manque.Contains("messagerie") ? Color.FromArgb(255, 150, 144) : Teintes.Texte, new RectangleF(r.X + 22, r.Y + 50, 200, 28), -1, 0);
            var s = messagerie == null ? "Votre messagerie habituelle" : messagerie.ParDefaut ? "Messagerie de ce PC" : messagerie.Web ? "Dans Google Chrome" : "Installé sur ce PC";
            verre.Texte(g, s, verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(r.X + 22, r.Y + 78, 200, 20), -1, 0);
            Bouton(g, "changer", new RectangleF(r.Right - 22 - 104, r.Y + 54, 104, 38), messagerie == null ? "Choisir" : "Changer", messagerie == null ? "clair" : "verre", () => FeuilleMessagerie(null));
        }
        void CarteInfos(Graphics g, RectangleF r)
        {
            verre.Plaque(g, r, 26, Color.Transparent, 104, true);
            TitreCarte(g, r, "pc", "Ajouté automatiquement");
            var l = new[] { "Nom du PC", InfosPc.NomPc, "AnyDesk", anydesk ?? "recherche…", "Session", InfosPc.Session };
            for (int i = 0; i < 3; i++)
            {
                verre.Texte(g, l[2 * i], verre.Police("normal", 13), Teintes.Tiers, new RectangleF(r.X + 22, r.Y + 46 + 23 * i, 86, 22), -1, 0);
                verre.Texte(g, l[2 * i + 1], verre.Police("gras", 13), Teintes.Texte, new RectangleF(r.X + 108, r.Y + 46 + 23 * i, r.Width - 130, 22), -1, 0);
            }
        }

        // ================================================================== Captures
        protected override bool Touche(Keys k)
        {
            if (k != (Keys.Control | Keys.V) || feuille != null) return false;
            try
            {
                if (Clipboard.ContainsImage()) { using (var i = Clipboard.GetImage()) if (i != null) { Ajouter(Captures.Preparer(i)); return true; } }
                if (Clipboard.ContainsFileDropList()) return AjouterFichiers(Clipboard.GetFileDropList().Cast<string>().ToArray());
            }
            catch { }
            return false;    // du texte : le champ s'en occupe
        }
        void Ajouter(Bitmap b) { if (b == null) return; if (captures.Count >= Captures.Max) { b.Dispose(); return; } captures.Add(b); Invalidate(); }
        bool AjouterFichiers(string[] f)
        {
            var l = (f ?? new string[0]).Select(Captures.Lire).Where(b => b != null).ToList();
            foreach (var b in l) Ajouter(b);
            return l.Count > 0;
        }
        void Enlever(int n) { var b = captures[n]; captures.RemoveAt(n); Bitmap v; if (vignettes.TryGetValue(b, out v)) { vignettes.Remove(b); v.Dispose(); } b.Dispose(); survol = focus = ""; Invalidate(); }
        void ChoisirImages()
        {
            using (var d = new OpenFileDialog { Title = "Ajouter une image", Multiselect = true, Filter = "Images|" + string.Join(";", Captures.Extensions.Select(x => "*" + x).ToArray()) })
                if (d.ShowDialog(this) == DialogResult.OK) AjouterFichiers(d.FileNames);
        }
        void Capturer()
        {
            Opacity = 0; Hide();
            var t = new System.Windows.Forms.Timer { Interval = 350 };       // le temps que la fenetre disparaisse de l'ecran
            t.Tick += delegate
            {
                t.Dispose();
                try { using (var c = new ChoixZone(e)) { c.ShowDialog(); Ajouter(c.Resultat); } } catch { }
                Show(); Opacity = 1; Activate(); Invalidate();
            };
            t.Start();
        }

        // ================================================================== Choix de la messagerie
        void FeuilleMessagerie(Action suite)
        {
            var details = new Dictionary<string, string> { { "gmail", "Dans Google Chrome" }, { "outlookweb", "Dans Google Chrome" }, { "outlook", "Logiciel Outlook d'Office" }, { "emclient", "Logiciel eM Client" }, { "thunderbird", "Logiciel Thunderbird" } };
            var liste = messageries.OrderByDescending(m => m.ParDefaut).ThenByDescending(m => m.Presente && !m.Web).ThenByDescending(m => m.Presente).ToList();
            Ouvrir(new Feuille
            {
                Largeur = 520, Hauteur = 484,
                Dessin = (g, r) =>
                {
                    verre.Texte(g, "Avec quelle messagerie envoyer ?", verre.Police("gras", 20), Teintes.Texte, new RectangleF(r.X + 30, r.Y + 24, r.Width - 60, 30));
                    verre.Texte(g, "Choisissez celle que vous utilisez d'habitude. Votre choix sera retenu.", verre.Police("normal", 13.5f), Teintes.Second, new RectangleF(r.X + 30, r.Y + 56, r.Width - 60, 22));
                    for (int i = 0; i < liste.Count; i++)
                    {
                        var m = liste[i]; var id = "m-" + m.Id; var c = new RectangleF(r.X + 24, r.Y + 92 + i * 62, r.Width - 48, 56); bool choisie = messagerie == m;
                        if (m.Presente) zones.Add(new Zone { Id = id, R = c, Clic = () => { messagerie = m; manque.Remove("messagerie"); Reglages.Ecrire("MESSAGERIE", m.Id); if (m.Id == "outlookweb") FeuilleCompteOutlook(suite); else { Fermer(); if (suite != null) suite(); } } });
                        float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id ? 1 : 0, 260, 30)));
                        using (var p = Verre.Forme(c, 17))
                        {
                            using (var b = new SolidBrush(choisie ? Color.FromArgb(120, 40, 130, 255) : Color.FromArgb((int)(m.Presente ? 24 + 30 * s : 10), 255, 255, 255))) g.FillPath(b, p);
                            verre.Bord(g, c, 17, m.Presente ? 0.5f : 0.2f);
                            if (focus == id) using (var t = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t, p);
                        }
                        verre.Texte(g, m.Nom, verre.Police("gras", 15.5f), m.Presente ? Teintes.Texte : Teintes.Tiers, new RectangleF(c.X + 20, c.Y + 7, 220, 22), -1, 0);
                        verre.Texte(g, m.Id == "outlook" && m.Nouvel ? "Logiciel Outlook de Windows" : details[m.Id], verre.Police("normal", 12.5f), m.Presente ? Teintes.Second : Teintes.Tiers, new RectangleF(c.X + 20, c.Y + 28, 260, 20), -1, 0);
                        if (m.ParDefaut) Badge(g, "Messagerie de ce PC", Teintes.Vert, c.Right - 16, c.Y + 16);
                        else if (!m.Presente) Badge(g, m.Web ? "Chrome absent" : "Pas installé", Teintes.Tiers, c.Right - 16, c.Y + 16);
                        else if (!m.Web) Badge(g, "Installé", Teintes.Bleu, c.Right - 16, c.Y + 16);
                    }
                    Bouton(g, "m-fermer", new RectangleF(r.X + 24, r.Bottom - 66, r.Width - 48, 42), "Annuler", "verre", Echapper);
                }
            });
        }
        void FeuilleCompteOutlook(Action suite)
        {
            Action<string> choisir = v => { Reglages.Ecrire("OUTLOOKWEB", v); Fermer(); if (suite != null) suite(); };
            Message("Quel compte Outlook ?", "Compte professionnel : adresse au nom de votre entreprise (Microsoft 365).\n\nCompte personnel : adresse @outlook.fr, @hotmail.fr ou @live.fr.", "Professionnel", () => choisir("PRO"), "Personnel", () => choisir("PERSO"));
        }

        // ================================================================== Reglages (adresse de destination)
        void FeuilleReglages()
        {
            bool contrat = Reglages.Contrat; string erreur = "";
            mailContrat.Text = Reglages.MailContrat; mailPro.Text = Reglages.MailPro;
            Action valider = () =>
            {
                if (!Adresse(contrat ? mailContrat.Text : mailPro.Text)) { erreur = contrat ? "mail-contrat" : "mail-pro"; ChampActif(erreur); return; }
                Reglages.Ecrire("PROFIL", contrat ? "CONTRAT" : "PRO", "MAIL_CONTRAT", mailContrat.Text, "MAIL_PRO", mailPro.Text); Fermer();
            };
            Ouvrir(new Feuille
            {
                Largeur = 480, Hauteur = 396, Entree = valider,
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60;
                    verre.Texte(g, "Réglages", verre.Police("gras", 20), Teintes.Texte, new RectangleF(x, r.Y + 24, 200, 30));
                    verre.Texte(g, "La demande est envoyée à l'adresse du type de client.", verre.Police("normal", 13.5f), Teintes.Second, new RectangleF(x, r.Y + 56, w, 22));
                    Segments(g, "profil", new RectangleF(x, r.Y + 90, w, 42), new[] { "Sous contrat", "Pro" }, contrat ? 0 : 1, i => { contrat = i == 0; Invalidate(); });
                    verre.Texte(g, "Mail Contrat", verre.Police("gras", 13), contrat ? Teintes.Texte : Teintes.Tiers, new RectangleF(x + 2, r.Y + 148, w, 20), -1, 0);
                    Champ(g, "mail-contrat", new RectangleF(x, r.Y + 172, w, 44), erreur == "mail-contrat");
                    verre.Texte(g, "Mail Pro", verre.Police("gras", 13), contrat ? Teintes.Tiers : Teintes.Texte, new RectangleF(x + 2, r.Y + 228, w, 20), -1, 0);
                    Champ(g, "mail-pro", new RectangleF(x, r.Y + 252, w, 44), erreur == "mail-pro");
                    Bouton(g, "r-annuler", new RectangleF(x, r.Bottom - 68, 150, 42), "Annuler", "verre", Echapper);
                    Bouton(g, "r-ok", new RectangleF(x + 162, r.Bottom - 68, w - 162, 42), "Enregistrer", "accent", valider, true, 15);
                }
            });
        }
        static bool Adresse(string a) { return System.Text.RegularExpressions.Regex.IsMatch(a.Trim(), @"^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"); }

        // ================================================================== Envoi
        void Envoyer()
        {
            if (occupe) return;
            manque = new HashSet<string>();
            foreach (var c in new[] { "entreprise", "nom", "contact" }) if (LireChamp(c).Text.Trim() == "") manque.Add(c);
            if (categorie < 0) manque.Add("categorie");
            if (manque.Count > 0)
            {
                var premier = new[] { "entreprise", "nom", "contact" }.FirstOrDefault(manque.Contains);
                if (premier != null) ChampActif(premier); else focus = "categorie";
                Invalidate(); return;
            }
            Reglages.Ecrire("ENTREPRISE", entreprise.Text, "NOM", nom.Text, "TELEPHONE", contact.Text);
            if (!Adresse(Reglages.Destinataire)) { Message("Adresse de MCIE à compléter", "L'adresse qui reçoit les demandes n'est pas renseignée. Ajoutez-la dans les réglages.", "Ouvrir les réglages", FeuilleReglages, "Annuler"); return; }
            if (messagerie == null) { FeuilleMessagerie(Envoyer); return; }
            // Un mail sur Internet n'accepte pas de piece jointe a l'ouverture : les captures passent par Ctrl+V, on l'explique avant
            if (messagerie.Web && captures.Count > 0)
            {
                Captures.Copier(captures);
                Message(captures.Count == 1 ? "Votre capture est prête à coller" : "Vos captures sont prêtes à coller", "Le mail va s'ouvrir dans Chrome.\n\n1.  Cliquez à la fin du message.\n2.  Appuyez sur Ctrl+V : " + (captures.Count == 1 ? "la capture apparaît." : "les captures apparaissent.") + "\n3.  Cliquez sur Envoyer.", "Ouvrir le mail", OuvrirMail, "Annuler");
                return;
            }
            OuvrirMail();
        }
        Demande Preparer()
        {
            return new Demande
            {
                Entreprise = Ligne(entreprise.Text), Nom = Ligne(nom.Text), Contact = Ligne(contact.Text), Categorie = Categories[categorie], Description = description.Text.Trim(),
                A = Reglages.Destinataire, NomPc = InfosPc.NomPc, Session = InfosPc.Session, AnyDesk = anydesk ?? "non trouvé"
            };
        }
        static string Ligne(string s) { return System.Text.RegularExpressions.Regex.Replace(s, @"\s+", " ").Trim(); }

        void OuvrirMail()
        {
            occupe = true; Invalidate();
            var d = Preparer(); var m = messagerie; bool perso = Reglages.Lire("OUTLOOKWEB") == "PERSO"; m.SansPieces = false;
            var images = captures.ToList();
            var fil = new Thread(() =>
            {
                string erreur = null;
                try { if (!m.Web) d.Captures = Captures.Enregistrer(images); m.Ouvrir(d, perso); }
                catch (Exception x) { erreur = x is System.Reflection.TargetInvocationException && x.InnerException != null ? x.InnerException.Message : x.Message; }
                Ici(() => { occupe = false; if (erreur == null) Confirmer(m, d); else Echec(m, d, erreur); });
            }) { IsBackground = true };
            fil.SetApartmentState(ApartmentState.STA); fil.Start();
        }
        void Confirmer(Messagerie m, Demande d)
        {
            bool coller = captures.Count > 0 && (m.Web || m.SansPieces);
            if (coller && m.SansPieces) Captures.Copier(captures);
            var texte = "Le mail est ouvert dans " + m.Nom + ", déjà rempli.\n\n" + (coller ? "Cliquez à la fin du message, appuyez sur Ctrl+V pour ajouter " + (captures.Count == 1 ? "la capture" : "les captures") + ", puis cliquez sur Envoyer." : "Il ne reste qu'à cliquer sur Envoyer dans " + m.Nom + ".");
            if (coller) Message("Dernière étape", texte, "Terminé", Close, "Recopier les captures", () => { Captures.Copier(captures); Ici(() => Confirmer(m, d)); }, "accent", true);
            else Message("Dernière étape", texte, "Terminé", Close, "Rouvrir le mail", OuvrirMail, "accent", true);
        }
        void Echec(Messagerie m, Demande d, string erreur)
        {
            Message(m.Nom + " ne s'est pas ouvert", erreur + "\n\nVous pouvez choisir une autre messagerie, ou copier le message pour le coller dans un mail à " + d.A + ".", "Autre messagerie", () => FeuilleMessagerie(Envoyer), "Copier le message",
                () => { try { Clipboard.SetText("À : " + d.A + "\r\nObjet : " + d.Objet + "\r\n\r\n" + d.Corps); } catch { } }, "accent", true);
        }
    }
}
