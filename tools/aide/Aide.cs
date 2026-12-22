// Fenetre « Aide MCIE » : le formulaire (support ticket), les captures, le choix de la messagerie et la confirmation.
// L'accueil est dans Accueil.cs, le guide d'aide rapide dans Guide.cs.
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
    partial class Aide : FenetreVerre
    {
        static readonly string[] Categories = { "Problème mail", "Outlook", "Problème performance", "Problème réseau", "Problème serveur / NAS", "Logiciel bloqué", "Écran", "Imprimante", "Son / micro", "Téléphonie", "Autre" };
        // Une petite question en plus, facultative, quand la reponse est simple pour le client. Rien pour les pannes plus complexes.
        class Precision { public string Titre, Exemple; public string[] Pour; public string Id { get { return "precision-" + Pour[0]; } } }
        static readonly Precision[] Precisions =
        {
            new Precision { Titre = "Adresse mail concernée", Exemple = "Ex. : contact@dupont.fr", Pour = new[] { "Problème mail", "Outlook" } },
            new Precision { Titre = "Dossier ou lecteur concerné", Exemple = "Ex. : Comptabilité, lecteur Z", Pour = new[] { "Problème serveur / NAS" } },
            new Precision { Titre = "Logiciel concerné", Exemple = "Ex. : Word, Chrome, Sage", Pour = new[] { "Logiciel bloqué" } },
            new Precision { Titre = "Imprimante concernée", Exemple = "Ex. : HP de l'accueil", Pour = new[] { "Imprimante" } },
            new Precision { Titre = "Logiciel de visio utilisé", Exemple = "Ex. : Teams, Zoom", Pour = new[] { "Son / micro" } },
            new Precision { Titre = "Numéro ou poste concerné", Exemple = "Ex. : 04 75 00 00 00, poste 12", Pour = new[] { "Téléphonie" } }
        };
        Precision Question { get { return categorie < 0 ? null : Precisions.FirstOrDefault(q => q.Pour.Contains(Categories[categorie])); } }
        // Case a remplir une fois la categorie choisie : la petite question si elle est vide, sinon la description
        string CaseSuivante { get { var q = Question; return q != null && LireChamp(q.Id).TextLength == 0 ? q.Id : "description"; } }

        readonly TextBox entreprise, nom, contact, description;
        int categorie = -1;
        readonly List<Bitmap> captures = new List<Bitmap>();
        List<Messagerie> messageries = new List<Messagerie>(); Messagerie messagerie;
        string anydesk = null, ip = null;            // null : recherche en cours
        HashSet<string> manque = new HashSet<string>();
        bool occupe;
        System.Windows.Forms.Timer veille;         // attend que Chrome affiche l'adresse du client (verification de Gmail ou Outlook Web)

        public Aide(string titre, int voulue = 0) : base(980, 680, titre)
        {
            Reglages.Charger();
            ordre = new[] { "accueil", "guide", "fiche", "formulaire" };
            using (var s = System.Reflection.Assembly.GetExecutingAssembly().GetManifestResourceStream("devanture.jpg")) if (s != null) using (var i = Image.FromStream(s)) devanture = new Bitmap(i);
            entreprise = NouveauChamp("entreprise", 80, false, false, "Ex. : Dupont SARL");
            nom = NouveauChamp("nom", 60, false, false, "Ex. : Jean Dupont");
            contact = NouveauChamp("contact", 60, false, false, "Ex. : 06 12 34 56 78");
            description = NouveauChamp("description", 1200, true, false);
            foreach (var q in Precisions) NouveauChamp(q.Id, 100, false, false, q.Exemple);
            entreprise.Text = Reglages.Lire("ENTREPRISE"); nom.Text = Reglages.Lire("NOM"); contact.Text = Reglages.Lire("TELEPHONE");
            foreach (var c in new[] { "entreprise", "nom", "contact" }) { var id = c; LireChamp(id).TextChanged += delegate { if (manque.Remove(id)) Invalidate(); }; }
            AllowDrop = true;
            DragEnter += (o, a) => { if (a.Data.GetDataPresent(DataFormats.FileDrop)) a.Effect = DragDropEffects.Copy; };
            DragDrop += (o, a) => { if (feuille != null) return; if (page != "formulaire") Formulaire(null); AjouterFichiers(a.Data.GetData(DataFormats.FileDrop) as string[]); };
            Load += delegate
            {
                messageries = Messagerie.Detecter(); messagerie = Messagerie.Proposer(messageries, Reglages.Lire("MESSAGERIE"));
                Invalidate(); Montrer(voulue); Fil(Barre.Assurer);
                Fil(() => { var a = InfosPc.Ip(); Ici(() => { ip = a; Invalidate(); }); var c = InfosPc.AnyDesk(); Ici(() => { anydesk = c; Invalidate(); }); Captures.Nettoyer(); });
            };
        }

        // Page demandee depuis l'icone a cote de l'heure (1 : support ticket, 2 : guide). Une demande en cours de remplissage n'est pas effacee.
        void Montrer(int voulue)
        {
            if (occupe || feuille != null) return;
            if (voulue == 1 && page != "formulaire") Formulaire(null);
            if (voulue == 2 && page != "guide") Aller("guide");
        }
        protected override void WndProc(ref System.Windows.Forms.Message m)
        {
            if (Programme.MessagePage != 0 && m.Msg == (int)Programme.MessagePage) Montrer((int)m.WParam);
            else base.WndProc(ref m);
        }

        // Le client revient sur cette fenetre, peut-etre apres avoir ajoute son compte mail : on regarde a nouveau
        protected override void OnActivated(EventArgs a)
        {
            base.OnActivated(a);
            if (messageries.Count == 0 || veille != null || occupe) return;
            Fil(() =>
            {
                var l = Messagerie.Detecter();
                Ici(() =>
                {
                    foreach (var m in messageries) { var n = l.First(x => x.Id == m.Id); m.Chemin = n.Chemin; m.Nouvel = n.Nouvel; m.Configuree = n.Configuree; m.ParDefaut = n.ParDefaut; m.Adresse = n.Adresse; }
                    if (messagerie == null || messagerie.SansCompte) messagerie = Messagerie.Proposer(messageries, Reglages.Lire("MESSAGERIE")) ?? messagerie;
                    if (messagerie != null) manque.Remove("messagerie");
                    Invalidate();
                });
            });
        }

        // ================================================================== Pages
        protected override void Page(Graphics g)
        {
            Cadre(g);
            if (page == "accueil") PageAccueil(g);
            else if (page == "guide") PageGuide(g);
            else if (page == "fiche") PageFiche(g);
            else PageFormulaire(g);
        }
        // Titre de la page, avec le bouton rond qui revient a la page d'avant
        void EnTete(Graphics g, string titre, string detail, Action retour)
        {
            float x = 224;
            if (retour != null)
            {
                var r = new RectangleF(x, 49, 44, 44); Bouton(g, "retour", r, "", "verre", retour);
                if (Vu(r)) using (var s = new Pen(Color.White, 2.2f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round }) g.DrawLines(s, new[] { new PointF(r.X + 25, r.Y + 14), new PointF(r.X + 17, r.Y + 22), new PointF(r.X + 25, r.Y + 30) });
                x += 62;
            }
            verre.Texte(g, titre, verre.Police("gras", 27), Teintes.Texte, new RectangleF(x, 40, 940 - x, 36));
            verre.Texte(g, detail, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x + 1, 78, 950 - x, 24));
        }
        // Ouvre le formulaire, avec la categorie de la fiche de depannage si on en vient
        string avantFormulaire = "accueil";
        void Formulaire(string cat)
        {
            avantFormulaire = page == "fiche" ? "fiche" : "accueil";
            if (cat != null) { categorie = Array.IndexOf(Categories, cat); manque.Remove("categorie"); }
            Aller("formulaire");
            ChampActif(entreprise.Text == "" ? "entreprise" : nom.Text == "" ? "nom" : contact.Text == "" ? "contact" : CaseSuivante);
        }

        void PageFormulaire(Graphics g)
        {
            EnTete(g, "Support ticket", "Remplissez ces cases : le mail se prépare tout seul, vous n'aurez plus qu'à l'envoyer.", () => Aller(avantFormulaire));

            var f = new RectangleF(28, 124, 560, 466); float x = f.X + 28, l = f.Width - 56, d = (l - 16) / 2;
            verre.Plaque(g, f, 30, Color.Transparent, 104, true);
            Titre(g, "Nom de l'entreprise", x, 142, "entreprise"); Champ(g, "entreprise", new RectangleF(x, 166, l, 44), manque.Contains("entreprise"));
            Titre(g, "Votre nom", x, 220, "nom"); Champ(g, "nom", new RectangleF(x, 244, d, 44), manque.Contains("nom"));
            Titre(g, "Votre téléphone", x + d + 16, 220, "contact"); Champ(g, "contact", new RectangleF(x + d + 16, 244, d, 44), manque.Contains("contact"));
            Titre(g, "Quel est le problème ?", x, 298, "categorie");
            Deroulant(g, "categorie", new RectangleF(x, 322, l, 44), "Choisissez dans la liste", Categories, categorie, i => { categorie = i; manque.Remove("categorie"); if (description.TextLength == 0) ChampActif(CaseSuivante); }, manque.Contains("categorie"));
            var q = Question; float y = q == null ? 376 : 454;
            if (q != null)
            {
                Titre(g, q.Titre, x, 376, null); Champ(g, q.Id, new RectangleF(x, 400, l, 44));
                verre.Texte(g, "facultatif", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x + l - 102, 376, 100, 20), 1, 0);
            }
            Titre(g, "Décrivez-le en quelques mots", x, y, null); Champ(g, "description", new RectangleF(x, y + 24, l, 544 - y));

            CarteCaptures(g, new RectangleF(604, 124, 348, 186));
            CarteMessagerie(g, new RectangleF(604, 322, 348, 112));
            CarteInfos(g, new RectangleF(604, 446, 348, 144));

            if (manque.Count > 0) verre.Texte(g, "Remplissez les cases entourées en rouge.", verre.Police("gras", 14), Color.FromArgb(255, 150, 144), new RectangleF(170, 610, 410, 44), 1, 0);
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
            var m = messagerie; bool pret = m != null && m.Prete, alerte = m == null || m.SansCompte;
            var s = m == null ? "Aucune adresse trouvée" : pret ? m.Adresse : m.SansCompte ? "Aucun compte mail dedans" : m.AVerifier ? "Adresse à vérifier" : "Compte configuré";
            if (pret) Verre.Symbole(g, "ok", new RectangleF(r.X + 22, r.Y + 81, 14, 14), Teintes.Vert, 2.2f);
            verre.Texte(g, s, verre.Police("normal", 12.5f), pret ? Teintes.Vert : alerte ? Teintes.Orange : Teintes.Tiers, new RectangleF(r.X + (pret ? 42 : 22), r.Y + 78, pret ? 174 : 196, 20), -1, 0);
            bool verifier = m != null && m.AVerifier;
            Bouton(g, "changer", new RectangleF(r.Right - 22 - 104, r.Y + 54, 104, 38), m == null ? "Choisir" : verifier ? "Vérifier" : "Changer", m == null || verifier ? "clair" : "verre", () => { if (verifier) Verifier(m, null); else FeuilleMessagerie(null); });
        }
        void CarteInfos(Graphics g, RectangleF r)
        {
            verre.Plaque(g, r, 26, Color.Transparent, 104, true);
            TitreCarte(g, r, "pc", "Ajouté automatiquement");
            var l = new[] { "Nom NetBIOS", InfosPc.NomPc, "Adresse IP", ip ?? "recherche…", "AnyDesk", anydesk ?? "recherche…", "Session", InfosPc.Session };
            for (int i = 0; i < l.Length / 2; i++)
            {
                verre.Texte(g, l[2 * i], verre.Police("normal", 13), Teintes.Tiers, new RectangleF(r.X + 22, r.Y + 45 + 22 * i, 96, 22), -1, 0);
                verre.Texte(g, l[2 * i + 1], verre.Police("gras", 13), Teintes.Texte, new RectangleF(r.X + 120, r.Y + 45 + 22 * i, r.Width - 142, 22), -1, 0);
            }
        }

        // ================================================================== Captures
        protected override bool Touche(Keys k)
        {
            if (feuille == null && !ListeOuverte && page != "accueil")
            {
                bool saisie = page == "formulaire";
                if (k == Keys.Escape || (k == Keys.Back && !saisie)) { Aller(page == "fiche" ? "guide" : saisie ? avantFormulaire : "accueil"); return true; }
                if (page == "fiche" && (k == Keys.Right || k == Keys.Left)) { Etape(etape + (k == Keys.Right ? 1 : -1)); return true; }
            }
            if (k != (Keys.Control | Keys.V) || feuille != null || page != "formulaire") return false;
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
            var liste = messageries.OrderByDescending(m => m.Prete).ThenByDescending(m => m.ParDefaut).ThenByDescending(m => m.Presente && m.Configuree).ThenByDescending(m => m.Presente && !m.Web).ThenByDescending(m => m.Presente).ToList();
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
                        if (m.Presente) zones.Add(new Zone { Id = id, R = c, Clic = () => Choisir(m, suite) });
                        float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id ? 1 : 0, 260, 30)));
                        using (var p = Verre.Forme(c, 17))
                        {
                            using (var b = new SolidBrush(choisie ? Color.FromArgb(120, 40, 130, 255) : Color.FromArgb((int)(m.Presente ? 24 + 30 * s : 10), 255, 255, 255))) g.FillPath(b, p);
                            verre.Bord(g, c, 17, m.Presente ? 0.5f : 0.2f);
                            if (focus == id) using (var t = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) g.DrawPath(t, p);
                        }
                        verre.Texte(g, m.Nom, verre.Police("gras", 15.5f), m.Presente ? Teintes.Texte : Teintes.Tiers, new RectangleF(c.X + 20, c.Y + 7, 220, 22), -1, 0);
                        verre.Texte(g, m.Prete ? m.Adresse : m.Id == "outlook" && m.Nouvel ? "Logiciel Outlook de Windows" : details[m.Id], verre.Police("normal", 12.5f), m.Presente ? Teintes.Second : Teintes.Tiers, new RectangleF(c.X + 20, c.Y + 28, 260, 20), -1, 0);
                        if (m.Prete) Badge(g, "Adresse trouvée", Teintes.Vert, c.Right - 16, c.Y + 16);
                        else if (!m.Presente) Badge(g, m.Web ? "Chrome absent" : "Pas installé", Teintes.Tiers, c.Right - 16, c.Y + 16);
                        else if (m.SansCompte) Badge(g, "Aucun compte", Teintes.Orange, c.Right - 16, c.Y + 16);
                        else Badge(g, m.Web ? "À vérifier" : "Compte configuré", Teintes.Bleu, c.Right - 16, c.Y + 16);
                    }
                    Bouton(g, "m-fermer", new RectangleF(r.X + 24, r.Bottom - 66, r.Width - 48, 42), "Annuler", "verre", Echapper);
                }
            });
        }
        void Choisir(Messagerie m, Action suite)
        {
            if (m.SansCompte) { AjouterCompte(m, suite); return; }
            messagerie = m; manque.Remove("messagerie"); Reglages.Ecrire("MESSAGERIE", m.Id);
            if (m.Id == "outlookweb" && (m.AVerifier || Reglages.Lire("OUTLOOKWEB") == "")) FeuilleCompteOutlook(() => Verifier(m, suite));
            else if (m.AVerifier) Verifier(m, suite);
            else { Fermer(); if (suite != null) suite(); }
        }
        // Logiciel de mail installe mais vide : le client ajoute son adresse dedans, puis elle est reconnue a son retour ici
        void AjouterCompte(Messagerie m, Action suite)
        {
            Message("Aucune adresse mail dans " + m.Nom, m.Nom + " est installé, mais aucun compte mail n'y est encore ajouté.\n\nOuvrez-le et ajoutez votre adresse, puis revenez ici : elle sera reconnue toute seule.", "Ouvrir " + m.Nom,
                () => { try { m.OuvrirAccueil(false); } catch (Exception x) { Ici(() => Message(m.Nom + " ne s'est pas ouvert", x.Message, "Fermer", null)); } }, "Autre messagerie", () => FeuilleMessagerie(suite), "accent", true);
        }
        // Gmail ou Outlook Web : ouvert dans Chrome, le client se connecte si besoin, et l'adresse est lue dans le titre de la fenetre
        void Verifier(Messagerie m, Action suite)
        {
            if (m.Id == "outlookweb" && Reglages.Lire("OUTLOOKWEB") == "") { FeuilleCompteOutlook(() => Verifier(m, suite)); return; }
            if (m.Prete) { Fermer(); if (suite != null) suite(); return; }
            try { m.OuvrirAccueil(Reglages.Lire("OUTLOOKWEB") == "PERSO"); } catch (Exception x) { Message(m.Nom + " ne s'est pas ouvert", x.Message, "Fermer", null); return; }
            FinVeille();
            Message("Vérification de " + m.Nom, m.Nom + " s'ouvre dans Chrome. Connectez-vous si on vous le demande.\n\nDès que votre boîte mail est affichée, votre adresse est reconnue et cette fenêtre revient toute seule.",
                "Continuer sans vérifier", () => { FinVeille(); if (suite != null) { m.Configuree = true; suite(); } }, "Annuler", FinVeille, "verre");
            var debut = DateTime.Now;
            var v = veille = new System.Windows.Forms.Timer { Interval = 700 };
            v.Tick += delegate
            {
                string a = ""; try { a = Comptes.DansChrome(m.Id); } catch { }
                if (a == "") { if ((DateTime.Now - debut).TotalMinutes > 10) FinVeille(); return; }
                FinVeille(); m.Adresse = a; Comptes.Retenir(m.Id, a); messagerie = m; manque.Remove("messagerie");
                if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
                TopMost = true; Activate(); TopMost = false;
                Message("Votre mail est prêt", (a.Contains("@") ? "Adresse trouvée : " : "Compte trouvé : ") + a + "\n\nVos demandes partiront avec " + m.Nom + ". Ce choix est retenu.", suite == null ? "Terminé" : "Continuer", suite);
            };
            v.Start();
        }
        void FinVeille() { if (veille != null) { veille.Stop(); veille.Dispose(); veille = null; } }

        void FeuilleCompteOutlook(Action suite)
        {
            Action<string> choisir = v => { Reglages.Ecrire("OUTLOOKWEB", v); Fermer(); if (suite != null) suite(); };
            Message("Quel compte Outlook ?", "Compte professionnel : adresse au nom de votre entreprise (Microsoft 365).\n\nCompte personnel : adresse @outlook.fr, @hotmail.fr ou @live.fr.", "Professionnel", () => choisir("PRO"), "Personnel", () => choisir("PERSO"));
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
            if (!Adresse(Reglages.Destinataire)) { Message("Adresse de MCIE manquante", "L'adresse qui reçoit les demandes n'est pas renseignée sur ce PC. Appelez-nous au " + TelephoneMcie + ".", "Fermer", null); return; }
            if (messagerie == null) { FeuilleMessagerie(Envoyer); return; }
            if (messagerie.SansCompte) { AjouterCompte(messagerie, Envoyer); return; }
            if (messagerie.AVerifier && !messagerie.Configuree) { Verifier(messagerie, Envoyer); return; }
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
            var q = Question;
            return new Demande
            {
                Question = q == null ? "" : q.Titre, Reponse = q == null ? "" : Ligne(LireChamp(q.Id).Text), Ip = InfosPc.Ip(),      // relue maintenant : le PC a pu changer de reseau
                Entreprise = Ligne(entreprise.Text), Nom = Ligne(nom.Text), Contact = Ligne(contact.Text), Categorie = Categories[categorie], Description = description.Text.Trim(), NbCaptures = captures.Count,
                A = Reglages.Destinataire, NomPc = InfosPc.NomPc, Session = InfosPc.Session, AnyDesk = anydesk ?? "non trouvé"
            };
        }
        static string Ligne(string s) { return System.Text.RegularExpressions.Regex.Replace(s, @"\s+", " ").Trim(); }

        void OuvrirMail()
        {
            occupe = true; fini = false; Invalidate();
            var d = Preparer(); var m = messagerie; bool perso = Reglages.Lire("OUTLOOKWEB") == "PERSO"; m.SansPieces = false;
            var images = captures.ToList();
            var fil = new Thread(() =>
            {
                string erreur = null;
                try { if (!m.Web) d.Captures = Captures.Enregistrer(images); m.Ouvrir(d, perso); }
                catch (Exception x) { erreur = x is System.Reflection.TargetInvocationException && x.InnerException != null ? x.InnerException.Message : x.Message; }
                Ici(() => { occupe = false; if (erreur == null) Confirmer(m, d); else Echec(m, d, erreur); });
                if (erreur == null && m.AttendreEnvoi()) Ici(() => { if (!fini) Merci(); });
            }) { IsBackground = true };
            fil.SetApartmentState(ApartmentState.STA); fil.Start();
        }
        // Le mail est parti : le client sait que MCIE s'en occupe
        bool fini;
        void Merci()
        {
            fini = true;
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            TopMost = true; Activate(); TopMost = false;
            Message("Votre demande est envoyée", "Nous allons entrer en contact avec vous pour régler votre problème le plus rapidement possible.", "Fermer", Close);
        }
        void Confirmer(Messagerie m, Demande d)
        {
            if (fini) return;
            bool coller = captures.Count > 0 && (m.Web || m.SansPieces);
            if (coller && m.SansPieces) Captures.Copier(captures);
            var texte = "Le mail est ouvert dans " + m.Nom + ", déjà rempli.\n\n" + (coller ? "Cliquez à la fin du message, appuyez sur Ctrl+V pour ajouter " + (captures.Count == 1 ? "la capture" : "les captures") + ", puis cliquez sur Envoyer." : "Il ne reste qu'à cliquer sur Envoyer dans " + m.Nom + ".") + "\n\nLe mail est parti ? Cliquez sur « C'est envoyé ».";
            if (coller) Message("Dernière étape", texte, "C'est envoyé", Merci, "Recopier les captures", () => { Captures.Copier(captures); Ici(() => Confirmer(m, d)); }, "accent", true);
            else Message("Dernière étape", texte, "C'est envoyé", Merci, "Rouvrir le mail", OuvrirMail, "accent", true);
        }
        void Echec(Messagerie m, Demande d, string erreur)
        {
            Message(m.Nom + " ne s'est pas ouvert", erreur + "\n\nVous pouvez choisir une autre messagerie, ou copier le message pour le coller dans un mail à " + d.A + ".", "Autre messagerie", () => FeuilleMessagerie(Envoyer), "Copier le message",
                () => { try { Clipboard.SetText("À : " + d.A + "\r\nObjet : " + d.Objet + "\r\n\r\n" + d.Corps); } catch { } }, "accent", true);
        }
    }
}
