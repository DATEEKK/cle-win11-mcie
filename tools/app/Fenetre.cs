// Fenetre du logiciel : socle (dessin, souris, clavier, animations, feuilles) puis pages (Accueil, Fichiers du PC, Progression).
// Chaque dessin redeclare ses zones cliquables (Bouton, Interrupteur...) : pas de controles Windows, sauf le champ du token.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace Mcie
{
    [ComImport, Guid("EA1AFB91-9E28-4B86-90E9-9E9F8A5EEFAF"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IBarreDesTaches
    {
        void HrInit(); void AddTab(IntPtr h); void DeleteTab(IntPtr h); void ActivateTab(IntPtr h); void SetActiveAlt(IntPtr h); void MarkFullscreenWindow(IntPtr h, bool f);
        void SetProgressValue(IntPtr h, ulong fait, ulong total); void SetProgressState(IntPtr h, int etat);
    }

    partial class Fenetre : FenetreVerre       // suite dans Historique.cs
    {
        static readonly CultureInfo fr = CultureInfo.GetCultureInfo("fr-FR");
        static readonly Version version = Assembly.GetExecutingAssembly().GetName().Version;

        [DllImport("user32.dll")] static extern bool FlashWindow(IntPtr h, bool f);
        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint etat);

        readonly TextBox champToken;

        public Fenetre() : base(980, 680, "MCIE - Clé Windows 11")
        {
            ordre = new[] { "accueil", "fichiers", "progression" };
            champToken = NouveauChamp("token", 300, false, true);
            Outils.Repo = Outils.TrouverDepot();
            Load += delegate
            {
                creation = Creation.Reprendre();
                if (creation != null) { page = "progression"; SuivreCreation(); }
                Actualiser(); ChargerVersions(); VerifierLogiciel(); VerifierToken(); MesurerFichiers(); ChargerCartes(); ChargerControle();
            };
        }

        // Barre et roue de la page de progression
        protected override bool Vivre(bool tout)
        {
            if (page != "progression" || creation == null || creation.Etat != "encours" || EnTransition) return false;
            double but = creation.PctAffiche();
            if (but > pctVu) pctVu = Math.Min(but, pctVu + Math.Max(0.01, (but - pctVu) * 0.06));
            if (!tout) { Invalidate(Px(zoneBarre)); Invalidate(Px(zoneRoue)); }
            return true;
        }
        protected override bool FondMobile { get { return page != "progression"; } }

        System.Windows.Forms.Timer branchement;
        protected override void WndProc(ref System.Windows.Forms.Message m)
        {
            base.WndProc(ref m);
            if (m.Msg == 0x219 && verre != null)   // cle branchee ou retiree : une seule verification une fois Windows pret
            {
                if (branchement == null) { branchement = new System.Windows.Forms.Timer { Interval = 1500 }; branchement.Tick += delegate { branchement.Stop(); ChercherDisques(); if (page == "accueil") Actualiser(); }; }
                branchement.Stop(); branchement.Start();
            }
        }
        protected override void OnFormClosing(FormClosingEventArgs a)
        {
            if (a.CloseReason == CloseReason.UserClosing && creation != null && creation.Etat == "encours" && !fermetureVoulue)
            {
                a.Cancel = true;
                Message("La création est en cours", "Si vous fermez le logiciel, la création continue en arrière-plan. Rouvrez-le pour retrouver l'avancement. Ne retirez pas la clé USB.",
                    "Rester", null, "Fermer quand même", () => { fermetureVoulue = true; Close(); });
                return;
            }
            base.OnFormClosing(a);
        }
        bool fermetureVoulue;

        // ================================================================== Pages
        protected override void Page(Graphics g)
        {
            EnTete(g);
            if (page == "accueil") PageAccueil(g);
            else if (page == "fichiers") PageFichiers(g);
            else PageProgression(g);
        }

        void EnTete(Graphics g)
        {
            Cadre(g);
            if (page == "progression") return;
            Segments(g, "nav", new RectangleF(L / 2f - 160, 56, 320, 40), new[] { "Clé USB", "Fichiers du PC" }, page == "accueil" ? 0 : 1, i => { if (i == 1) MesurerFichiers(); Aller(i == 0 ? "accueil" : "fichiers"); });
            var t = new RectangleF(L - 28 - 176, 56, 176, 40);
            Bouton(g, "token", t, "", "verre", () => FeuilleToken(null));
            using (var b = new SolidBrush(tokenCouleur)) g.FillEllipse(b, t.X + 18, t.Y + 16, 8, 8);
            verre.Texte(g, tokenTexte, verre.Police("gras", 13), Teintes.Texte, new RectangleF(t.X + 34, t.Y - 1, t.Width - 44, t.Height), -1, 0);
        }

        // ------------------------------------------------------------------ Accueil
        string gitValeur = "Vérification…", gitDetail = "", cleValeur = "Recherche…", cleDetail = "", versionsEtat = "Recherche chez Microsoft…";
        Color gitCouleur = Teintes.Tiers, cleCouleur = Teintes.Tiers, versionsCouleur = Teintes.Second;
        bool gitAction, gitOccupe, gitAJour; string nomMax = "";      // version de Windows validee pour les cles
        List<VersionWindows> versions; int buildCle;
        Version versionEnLigne; bool majEnCours, chercheMaj; string etatMaj = "Rechercher une mise à jour";

        void PageAccueil(Graphics g)
        {
            CarteCle(g, "Pro", "Windows 11", "Pro", "Avec le compte de secours MCIE07", new RectangleF(28, 126, 296, 232), Color.FromArgb(215, 236, 24, 36));
            CarteCle(g, "Famille", "Windows 11", "Famille", "Sans compte de secours", new RectangleF(342, 126, 296, 232), Color.FromArgb(185, 16, 104, 255));
            CarteCle(g, MiseANiveau, "Windows 10 vers 11", "Mise à niveau", "Garde les fichiers et logiciels du client", new RectangleF(656, 126, 296, 232), Color.FromArgb(190, 0, 158, 108));
            CarteEtat(g, "Configuration", gitValeur, gitCouleur, gitDetail, new RectangleF(656, 376, 296, 113), gitAction && !gitOccupe ? (Outils.Repo == null ? "Télécharger" : "Mettre à jour") : null, "git", MettreAJourGit);
            if (controle != null && Outils.Repo != null && !gitOccupe && gitAJour)
            {
                int n = controle.Problemes.Count; string jour = controle.Date.ToString("dd/MM");
                Lien(g, "controle", new RectangleF(678, 465, 262, 18), controle.Arrete ? "Contrôle arrêté depuis le " + jour + "  ›" : n == 0 ? "Contrôle du " + jour + " : tout va bien  ›" : "Contrôle du " + jour + " : " + n + (n == 1 ? " point à voir  ›" : " points à voir  ›"),
                    n == 0 && !controle.Arrete ? Teintes.Vert : Teintes.Orange, DetailControle, -1, 12.5f);
            }
            CarteEtat(g, "Clé USB", cleValeur, cleCouleur, cleDetail, new RectangleF(656, 505, 296, 113), "Vérifier", "verifier", Actualiser);

            var r = new RectangleF(28, 376, 610, 242);
            if (Vu(r))
            {
                verre.Plaque(g, r, 28, Color.Transparent, 104, true);
                verre.Texte(g, "Versions de Windows 11", verre.Police("gras", 17), Teintes.Texte, new RectangleF(r.X + 26, r.Y + 20, 300, 24));
                verre.Texte(g, versionsEtat, verre.Police("normal", 13), versionsCouleur, new RectangleF(r.X + 26, r.Y + 46, r.Width - 52, 20));
                if (versions != null)
                {
                    var derniere = DesCles();
                    float y = r.Y + 80;
                    foreach (var v in versions.Take(3))
                    {
                        using (var s = new Pen(Color.FromArgb(26, 255, 255, 255))) g.DrawLine(s, r.X + 26, y, r.Right - 26, y);
                        verre.Texte(g, "Windows 11 " + v.Nom, verre.Police("gras", 14), Teintes.Texte, new RectangleF(r.X + 26, y, 200, 49), -1, 0);
                        verre.Texte(g, v.Sortie.ToString("d MMMM yyyy", fr), verre.Police("normal", 13), Teintes.Second, new RectangleF(r.X + 210, y, 200, 49), -1, 0);
                        string badge = null; var c = Teintes.Tiers;
                        if (buildCle != 0 && v.Build == buildCle) { badge = "Sur la clé"; c = Teintes.Vert; }
                        else if (v.Nom.EndsWith("H1")) badge = "Nouveaux PC seulement";
                        else if (nomMax != "" && string.CompareOrdinal(v.Nom, nomMax) > 0) { badge = "Pas encore validée"; c = Teintes.Orange; }
                        else if (v == derniere) { badge = v == versions.FirstOrDefault(x => x.Nom.EndsWith("H2")) ? "Dernière version" : "Version des clés"; c = Teintes.Bleu; }
                        if (badge != null) Badge(g, badge, c, r.Right - 26, y + 12);
                        y += 50;
                    }
                }
            }
            Lien(g, "versions", new RectangleF(r.Right - 176, r.Y + 20, 150, 24), "Toutes les versions  ›", Teintes.Bleu, () => Outils.Ouvrir(Outils.PageVersions), 1, 13);

            Lien(g, "dossier", new RectangleF(30, 634, 560, 24), Outils.Repo == null ? "Configuration pas encore téléchargée" : "Dossier : " + Outils.Repo, Teintes.Tiers, ChoisirDepot);
            if (versionEnLigne != null && versionEnLigne > version) Bouton(g, "logiciel", new RectangleF(L - 28 - 250, 630, 250, 34), majEnCours ? "Téléchargement…" : "Mettre à jour le logiciel (" + versionEnLigne.ToString(3) + ")", "accent", MettreAJourLogiciel, !majEnCours, 13);
            else Lien(g, "chercher", new RectangleF(L - 28 - 310, 634, 310, 24), "Version " + version.ToString(3) + "  ·  " + etatMaj, Teintes.Tiers, ForcerMiseAJour, 1);
        }

        // Controle automatique de GitHub : Internet donne-t-il toujours tout ce que prennent les cles ?
        Controle controle;
        void ChargerControle() { Fil(() => { var c = Outils.LireControle(); Ici(() => { controle = c; Invalidate(); }); }); }
        void DetailControle()
        {
            Action ouvrir = () => Outils.Ouvrir("https://github.com/DATEEKK/cle-win11-mcie/actions/workflows/veille.yml");
            if (controle.Arrete)
            {
                Message("Contrôle automatique arrêté", "GitHub vérifie chaque lundi que les clés trouvent encore Windows, les pilotes et les logiciels. Il ne l'a plus fait depuis le " + controle.Date.ToString("dd/MM/yyyy") +
                    ". Sur la page qui va s'ouvrir, cliquez sur « Enable workflow » si ce bouton est affiché, puis sur « Run workflow ».", "Ouvrir la page", ouvrir, "Fermer", () => { });
                return;
            }
            var lignes = controle.Problemes.Concat(controle.Infos).Select(x => "•  " + x).ToList();
            if (controle.Problemes.Count == 0) lignes.Insert(0, "Windows, pilotes, logiciels et Office : tout ce que prennent les clés est disponible.");
            Message("Contrôle du " + controle.Date.ToString("d MMMM yyyy", fr), string.Join("\n\n", lignes), "OK", null);
        }

        const string MiseANiveau = "MiseANiveau";      // troisieme sorte de cle, a cote des editions Pro et Famille

        void CarteCle(Graphics g, string sorte, string dessus, string titre, string detail, RectangleF r, Color teinte)
        {
            if (Vu(r))
            {
                verre.Plaque(g, r, 30, teinte, 40, true);
                var rond = new RectangleF(r.X + 24, r.Y + 20, 44, 44);
                using (var p = Verre.Forme(rond, 22)) using (var b = new SolidBrush(Color.FromArgb(44, 255, 255, 255))) g.FillPath(b, p);
                verre.Bord(g, rond, 22, 0.7f);
                if (sorte == MiseANiveau) FlecheHaut(g, Verre.Reduit(rond, 13)); else Verre.Symbole(g, "windows", Verre.Reduit(rond, 13), Color.White);
                verre.Texte(g, dessus, verre.Police("normal", 14), Color.FromArgb(225, 255, 255, 255), new RectangleF(r.X + 26, r.Y + 74, r.Width - 44, 20));
                verre.Texte(g, titre, verre.Police("gras", 38), Color.White, new RectangleF(r.X + 24, r.Y + 87, r.Width - 34, 52));
                verre.Texte(g, detail, verre.Police("normal", 13), Color.FromArgb(220, 255, 255, 255), new RectangleF(r.X + 26, r.Y + 141, r.Width - 44, 20));
            }
            CoinCarte(g, sorte, r);
            Bouton(g, "creer-" + sorte, new RectangleF(r.X + 20, r.Bottom - 62, r.Width - 40, 44), "Créer la clé", "clair", () => CreerCle(sorte), true, 15);
        }
        static void FlecheHaut(Graphics g, RectangleF r)
        {
            float x = r.X + r.Width / 2, a = r.Width * 0.4f;
            using (var s = new Pen(Color.White, 2.4f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
            { g.DrawLine(s, x, r.Bottom, x, r.Y); g.DrawLines(s, new[] { new PointF(x - a, r.Y + a), new PointF(x, r.Y), new PointF(x + a, r.Y + a) }); }
        }

        void CarteEtat(Graphics g, string titre, string valeur, Color c, string detail, RectangleF r, string bouton, string id, Action clic)
        {
            if (Vu(r))
            {
                verre.Plaque(g, r, 26, Color.Transparent, 104, true);
                verre.Texte(g, titre, verre.Police("normal", 13), Teintes.Second, new RectangleF(r.X + 22, r.Y + 17, 150, 20));
                using (var b = new SolidBrush(Teintes.A(60, c))) g.FillEllipse(b, r.X + 21, r.Y + 45, 16, 16);
                using (var b = new SolidBrush(c)) g.FillEllipse(b, r.X + 25, r.Y + 49, 8, 8);
                verre.Texte(g, valeur, verre.Police("gras", 18), Teintes.Texte, new RectangleF(r.X + 44, r.Y + 40, r.Width - 60, 26), -1, 0);
                verre.Texte(g, detail, verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(r.X + 22, r.Y + 73, r.Width - 40, 36), -1, -1, true);
            }
            if (bouton != null) Bouton(g, id, new RectangleF(r.Right - 16 - 112, r.Y + 12, 112, 28), bouton, bouton == "Vérifier" ? "verre" : "accent", clic, true, 12.5f);
        }

        // ------------------------------------------------------------------ Fichiers du PC
        List<FichierPc> fichiers = new List<FichierPc>();
        readonly HashSet<string> coches = new HashSet<string>();
        string sorteFichiers = "Pro";      // Pro, Famille ou MiseANiveau
        double libre = -1;                 // place libre sur le disque de ces fichiers

        void PageFichiers(Graphics g)
        {
            var r = new RectangleF(28, 126, 924, 442);
            if (Vu(r))
            {
                verre.Plaque(g, r, 30, Color.Transparent, 104, true);
                verre.Texte(g, "Fichiers gardés sur ce PC", verre.Police("gras", 19), Teintes.Texte, new RectangleF(r.X + 28, r.Y + 22, 500, 28));
                verre.Texte(g, fichiers.Count == 0 ? "Recherche des fichiers…" : (fichiers.All(f => f.Present) ? "Tout est déjà sur ce PC" : fichiers.Count(f => f.Present) + " sur " + fichiers.Count + " déjà sur ce PC") + " (" + Outils.Go(fichiers.Sum(f => (double)f.Taille)) + "). Cochez ceux à refaire ou à télécharger.", verre.Police("normal", 13), Teintes.Second, new RectangleF(r.X + 28, r.Y + 51, 510, 20));
            }
            var sortes = new[] { "Pro", "Famille", MiseANiveau };
            Segments(g, "edition", new RectangleF(r.Right - 28 - 330, r.Y + 26, 330, 38), new[] { "Pro", "Famille", "Mise à niveau" }, Array.IndexOf(sortes, sorteFichiers), i => { sorteFichiers = sortes[i]; coches.Clear(); MesurerFichiers(); Invalidate(); });
            float y = r.Y + 86;
            foreach (var f in fichiers)
            {
                var id = f.Id; bool force = id == "image" && coches.Contains("windows"), oui = force || coches.Contains(id);
                var ligne = new RectangleF(r.X + 14, y, r.Width - 28, 69);
                float s = (float)Math.Max(0, Math.Min(1, Vers("s:f-" + id, survol == "f-" + id && !force ? 1 : 0, 260, 30)));
                if (s > 0.01f) using (var p = Verre.Forme(ligne, 18)) using (var b = new SolidBrush(Color.FromArgb((int)(20 * s), 255, 255, 255))) g.FillPath(b, p);
                using (var t = new Pen(Color.FromArgb(24, 255, 255, 255))) g.DrawLine(t, r.X + 28, y, r.Right - 28, y);
                var rond = new RectangleF(r.X + 28, y + 14, 42, 42);
                using (var p = Verre.Forme(rond, 13)) using (var b = new SolidBrush(Color.FromArgb(34, 255, 255, 255))) g.FillPath(b, p);
                Verre.Symbole(g, id, Verre.Reduit(rond, 11.5f), Color.White, 1.6f);
                verre.Texte(g, f.Nom, verre.Police("gras", 15), Teintes.Texte, new RectangleF(r.X + 86, y + 14, 330, 22));
                verre.Texte(g, f.Detail, verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(r.X + 86, y + 37, 380, 20));
                Badge(g, f.Etat, f.Present ? Teintes.Vert : Teintes.Orange, r.X + 86 + verre.Mesure(g, f.Nom, verre.Police("gras", 15), 400).Width + 14 + verre.Mesure(g, f.Etat, verre.Police("gras", 12), 300).Width + 22, y + 12);
                bool la = f.Taille > 0;
                if (la) verre.Texte(g, Outils.Go(f.Taille), verre.Police("gras", 14), Teintes.Texte, new RectangleF(r.Right - 330, y + 14, 220, 22), 1);
                if (la) verre.Texte(g, "Du " + f.Date.ToString("d MMMM yyyy", fr), verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(r.Right - 330, y + 37, 220, 20), 1);
                Interrupteur(g, "f-" + id, ligne, r.Right - 78, y + 20, oui, force, () => { if (!coches.Remove(id)) coches.Add(id); Invalidate(); });
                y += 70;
            }
            bool tous = fichiers.Count > 0 && fichiers.All(f => coches.Contains(f.Id)), serre = libre >= 0 && libre < 40e9;
            verre.Texte(g, "Rien n'est effacé avant que la nouvelle version soit complète.", verre.Police("normal", 13), Teintes.Tiers, new RectangleF(32, 594, 460, 20));
            if (libre >= 0) verre.Texte(g, Outils.Go(libre) + " libres sur ce PC" + (serre ? " : prévoyez 40 Go pour tout refaire." : "."), verre.Police("normal", 13), serre ? Teintes.Orange : Teintes.Tiers, new RectangleF(32, 614, 460, 20));
            Bouton(g, "tous", new RectangleF(L - 28 - 220 - 12 - 170, 592, 170, 42), tous ? "Tout décocher" : "Tout cocher", "verre", () => { if (tous) coches.Clear(); else foreach (var f in fichiers) coches.Add(f.Id); Invalidate(); });
            Bouton(g, "rafraichir", new RectangleF(L - 28 - 220, 592, 220, 42), coches.Count == 0 ? "Rafraîchir" : "Rafraîchir (" + (coches.Count + (coches.Contains("windows") && !coches.Contains("image") ? 1 : 0)) + ")", "accent", RafraichirFichiers, coches.Count > 0, 15);
        }

        void MesurerFichiers()
        {
            var ed = sorteFichiers;
            Fil(() => { var l = Outils.Fichiers(ed); var place = Outils.Repo == null ? -1 : Outils.Libre(); Ici(() => { libre = place; if (ed == sorteFichiers) { fichiers = l; Invalidate(); } }); });
            if (fichiers.Count == 0) fichiers = new List<FichierPc>();
        }

        void RafraichirFichiers()
        {
            if (Outils.Repo == null) { SansDepot(); return; }
            RafraichirFichiers("-Preparer " + (sorteFichiers == MiseANiveau ? "-MiseANiveau" : "-Edition " + sorteFichiers) + " -Rafraichir " + string.Join(",", coches.ToArray()));
        }

        void RafraichirFichiers(string arguments) { refaire = () => RafraichirFichiers(arguments); Demarrer(new Creation { Titre = "Fichiers du PC", Preparation = true }, arguments); }

        // ------------------------------------------------------------------ Creation d'une cle
        List<DisqueUsb> disques; int choixDisque = -1; bool deZero, demarrage2023;
        Action refaire;                        // « Réessayer » et « Créer une autre clé » de la page de fin

        void SansDepot() { Message("Configuration à télécharger", "La configuration MCIE n'est pas encore sur ce PC. Le logiciel va la récupérer sur GitHub.", "Télécharger", TelechargerDepot, "Annuler"); }

        // sorte : Pro, Famille ou MiseANiveau
        void CreerCle(string sorte)
        {
            if (Outils.Repo == null) { SansDepot(); return; }
            if (Outils.LireToken() == "" || tokenRefuse) { FeuilleToken(() => FeuilleCreation(sorte)); return; }
            FeuilleCreation(sorte);
        }

        void ChercherDisques()
        {
            Fil(() =>
            {
                var l = Outils.Disques();
                Ici(() =>
                {
                    disques = l;
                    // choix automatique seulement s'il n'y a aucun doute : une seule cle, de taille normale
                    if (!l.Any(d => d.Numero == choixDisque)) choixDisque = l.Count == 1 && l[0].Taille < Outils.GrosDisque && l[0].Taille >= Outils.CleMini && !l[0].Protege ? l[0].Numero : -1;
                    Invalidate();
                });
            });
        }

        void FeuilleCreation(string sorte)
        {
            bool niveau = sorte == MiseANiveau;
            disques = null; choixDisque = -1; deZero = false; demarrage2023 = false; ChercherDisques();
            // Cle qui contient deja cette sorte d'installation : la mettre a jour (seuls les fichiers changes sont ecrits) ou la refaire entierement
            Action<bool> lancer = formater =>
            {
                var d = disques == null ? null : disques.FirstOrDefault(x => x.Numero == choixDisque);
                if (d == null) return;
                refaire = () => { Aller("accueil"); CreerCle(sorte); };     // la cle est toujours choisie et confirmee a nouveau
                Demarrer(new Creation { Titre = niveau ? "Clé de mise à niveau" : "Clé Windows 11 " + sorte, Sorte = sorte, MiseANiveau = niveau },
                    (niveau ? "-MiseANiveau" : "-Edition " + sorte) + " -DiskNumber " + d.Numero + " -TailleDisque " + d.Taille + (formater ? " -FormaterCle" : "") + (deZero ? " -Rafraichir windows,image,logiciels,office" + (niveau ? "" : ",pilotes") : "") + (demarrage2023 ? " -Demarrage2023" : ""));
            };
            Ouvrir(new Feuille
            {
                Largeur = 560, Hauteur = 570,
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60;
                    verre.Texte(g, niveau ? "Créer une clé de mise à niveau" : "Créer une clé Windows 11 " + sorte, verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 26, w, 30));
                    verre.Texte(g, disques != null && disques.Count > 3 ? disques.Count + " disques USB branchés, 3 affichés : débranchez ceux qui ne servent pas." : niveau ? "Choisissez la clé USB (16 Go suffisent)." : "Choisissez la clé USB (32 Go conseillés).",
                        verre.Police("normal", 14), disques != null && disques.Count > 3 ? Teintes.Orange : Teintes.Second, new RectangleF(x, r.Y + 58, w, 22));
                    float y = r.Y + 94;
                    if (disques == null || disques.Count == 0)
                    {
                        var b0 = new RectangleF(x, y, w, 126);
                        using (var p = Verre.Forme(b0, 20)) using (var b = new SolidBrush(Color.FromArgb(56, 6, 10, 28))) g.FillPath(b, p);
                        Verre.Symbole(g, "cle", new RectangleF(b0.X + w / 2 - 17, b0.Y + 20, 34, 34), Teintes.Second, 1.8f);
                        verre.Texte(g, disques == null ? "Recherche des clés USB…" : "Branchez une clé USB : elle apparaîtra ici toute seule.", verre.Police("normal", 14), Teintes.Second, new RectangleF(b0.X, b0.Y + 68, w, 30), 0, 0);
                    }
                    else foreach (var d in disques.Take(3))
                    {
                        var dd = d; bool oui = d.Numero == choixDisque, petit = d.Taille < Outils.CleMini || d.Protege; var id = "d-" + d.Numero;
                        var c = new RectangleF(x, y, w, 58);
                        if (!petit) zones.Add(new Zone { Id = id, R = c, Clic = () => { choixDisque = dd.Numero; Invalidate(); } });
                        float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id || focus == id ? 1 : 0, 260, 30))), k = (float)Math.Max(0, Math.Min(1, Vers("k:" + id, oui ? 1 : 0, 300, 28)));
                        using (var p = Verre.Forme(c, 18))
                        {
                            using (var b = new SolidBrush(Color.FromArgb((int)(24 + 18 * s), 255, 255, 255))) g.FillPath(b, p);
                            using (var b = new SolidBrush(Color.FromArgb((int)(80 * k), 40, 130, 255))) g.FillPath(b, p);
                        }
                        verre.Bord(g, c, 18, 0.35f + 0.4f * k);
                        Verre.Symbole(g, "cle", new RectangleF(c.X + 18, c.Y + 16, 26, 26), Color.White, 1.6f);
                        bool gros = d.Taille >= Outils.GrosDisque;
                        verre.Texte(g, d.Nom, verre.Police("gras", 15), Teintes.Texte, new RectangleF(c.X + 58, c.Y + 9, w - 120, 22));
                        verre.Texte(g, Outils.Go(d.Taille) + (d.Lettres != "" ? "  ·  " + d.Lettres : "") + (d.Contenu != "" ? "  ·  clé " + (d.Contenu == MiseANiveau ? "de mise à niveau" : "Windows 11 " + d.Contenu) + (d.Date != "" ? " du " + d.Date : "") : d.Etiquette != "" ? "  ·  " + d.Etiquette : "") + (d.Protege ? "  ·  contient Windows ou MCIE-CLE, jamais effacé" : petit ? "  ·  trop petite, il faut au moins 16 Go" : gros ? "  ·  gros disque, vérifiez bien" : ""), verre.Police("normal", 12.5f), gros || petit ? Teintes.Orange : Teintes.Second, new RectangleF(c.X + 58, c.Y + 31, w - 120, 20));
                        var rond = new RectangleF(c.Right - 40, c.Y + 18, 22, 22);
                        using (var b = new SolidBrush(Color.FromArgb((int)(255 * k), 40, 130, 255))) g.FillEllipse(b, rond);
                        if (!petit) using (var t = new Pen(Color.FromArgb(150, 255, 255, 255), 1.4f)) g.DrawEllipse(t, rond);
                        if (k > 0.5f) Verre.Symbole(g, "ok", Verre.Reduit(rond, 4), Color.White, 2);
                        y += 64;
                    }
                    y = r.Y + 298;
                    using (var t = new Pen(Color.FromArgb(28, 255, 255, 255))) g.DrawLine(t, x, y, x + w, y);
                    verre.Texte(g, "Repartir de zéro", verre.Police("gras", 14.5f), Teintes.Texte, new RectangleF(x, y + 12, 300, 22));
                    verre.Texte(g, niveau ? "Retélécharge Windows, Office et logiciels. Plus long." : "Retélécharge Windows, Office, logiciels et pilotes. Plus long.", verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(x, y + 34, 430, 20));
                    Interrupteur(g, "zero", new RectangleF(x, y + 6, w, 52), x + w - 50, y + 18, deZero, false, () => { deZero = !deZero; Invalidate(); });
                    if (niveau)
                    {
                        verre.Texte(g, "Comment s'en servir", verre.Police("gras", 14.5f), Teintes.Texte, new RectangleF(x, y + 70, 400, 22));
                        verre.Texte(g, "Dans la session Windows 10 du client, lancez MISE-A-NIVEAU-WIN11.", verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(x, y + 92, w, 20));
                    }
                    else
                    {   // Signature du demarrage de la cle : 2011 convient a presque tous les PC, 2023 aux PC les plus recents
                        verre.Texte(g, "Démarrage pour PC très récent", verre.Police("gras", 14.5f), Teintes.Texte, new RectangleF(x, y + 70, 400, 22));
                        verre.Texte(g, "À cocher seulement si un PC refuse la clé à cause de Secure Boot.", verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(x, y + 92, 430, 20));
                        Interrupteur(g, "sb2023", new RectangleF(x, y + 64, w, 52), x + w - 50, y + 76, demarrage2023, false, () => { demarrage2023 = !demarrage2023; Invalidate(); });
                    }
                    var ch = disques == null ? null : disques.FirstOrDefault(q => q.Numero == choixDisque);
                    bool deja = ch != null && ch.Contenu == sorte;
                    if (deja)
                    {
                        verre.Texte(g, "Cette clé contient déjà " + (niveau ? "la mise à niveau" : "Windows 11 " + sorte) + " : la mettre à jour ou la refaire ?", verre.Police("gras", 14.5f), Teintes.Texte, new RectangleF(x, r.Bottom - 142, w, 22), 0, 0);
                        verre.Texte(g, "Mettre à jour écrit seulement ce qui a changé, c'est plus rapide.", verre.Police("normal", 13), Teintes.Second, new RectangleF(x, r.Bottom - 120, w, 20), 0, 0);
                        verre.Texte(g, "Vos autres fichiers sont effacés dans les deux cas, sauf le dossier Rapports.", verre.Police("normal", 13), Teintes.Orange, new RectangleF(x, r.Bottom - 100, w, 20), 0, 0);
                    }
                    else verre.Texte(g, ch != null ? "« " + ch.Nom + " » sera effacé, sauf le dossier Rapports." : "", verre.Police("normal", 13), Teintes.Orange, new RectangleF(x, r.Bottom - 108, w, 22), 0, 0);
                    Bouton(g, "annuler", new RectangleF(x, r.Bottom - 72, deja ? 110 : 160, 44), "Annuler", "verre", Echapper, true, 15);
                    if (deja) Bouton(g, "effacer", new RectangleF(x + 122, r.Bottom - 72, 172, 44), "Refaire la clé", "rouge", () => lancer(true), true, 15);
                    if (deja) Bouton(g, "majcle", new RectangleF(x + 306, r.Bottom - 72, w - 306, 44), "Mettre à jour", "accent", () => lancer(false), true, 15);
                    else Bouton(g, "effacer", new RectangleF(x + 172, r.Bottom - 72, w - 172, 44), "Effacer et créer la clé", "rouge", () => lancer(true), ch != null, 15);
                }
            });
        }

        // ------------------------------------------------------------------ Progression
        Creation creation; double pctVu;
        RectangleF zoneBarre = new RectangleF(60, 200, 540, 220), zoneRoue;
        IBarreDesTaches barreTaches;

        void Demarrer(Creation c, string arguments)
        {
            creation = c; pctVu = 0;
            SuivreCreation();
            Aller("progression");
            creation.Lancer(arguments);
        }
        void SuivreCreation()
        {
            var c = creation; pctVu = c.Pct; bool finSignalee = false;
            try { SetThreadExecutionState(0x80000001); } catch { }   // pas de mise en veille pendant la creation
            c.Change += () => Ici(() =>
            {
                if (c != creation) return;
                bool fin = c.Etat != "encours";
                if (fin)
                {
                    try { SetThreadExecutionState(0x80000000); } catch { }
                    if (c.Etat == "fini") pctVu = 100;
                    if (ActiveForm == null) try { FlashWindow(Handle, true); } catch { }
                    if (!finSignalee) { finSignalee = true; if (c.Etat != "annule") Signaler(c); }
                    coches.Clear(); MesurerFichiers(); ChargerCartes(); Actualiser();
                }
                Text = fin ? "MCIE - Clé Windows 11" : (int)pctVu + " % - MCIE";
                BarreTaches(fin ? (c.Etat == "erreur" ? 4 : 0) : 2, pctVu);
                Animer(); Invalidate();
            });
            Animer();
        }
        // Creation finie pendant que l'utilisateur fait autre chose : son et message de Windows en bas a droite
        void Signaler(Creation c)
        {
            if (Environment.OSVersion.Platform != PlatformID.Win32NT || ActiveForm != null) return;
            try
            {
                System.Media.SystemSounds.Asterisk.Play();
                var n = new NotifyIcon { Icon = Icon, Text = "MCIE - Clé Windows 11", Visible = true };
                Action devant = () => { if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal; Activate(); };
                n.BalloonTipClicked += delegate { devant(); }; n.Click += delegate { devant(); };
                n.ShowBalloonTip(10000, c.Titre, c.Etat == "fini" ? (c.Preparation ? "Les fichiers sont à jour." : "La clé est prête.") : "Un problème est survenu : ouvrez le logiciel pour voir lequel.", ToolTipIcon.None);
                var t = new System.Windows.Forms.Timer { Interval = 20000 }; t.Tick += delegate { t.Dispose(); n.Dispose(); }; t.Start();
            }
            catch { }
        }
        void BarreTaches(int etat, double pct)
        {
            if (Environment.OSVersion.Platform != PlatformID.Win32NT) return;
            try
            {
                if (barreTaches == null) { barreTaches = (IBarreDesTaches)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("56FDF344-FD6D-11d0-958A-006097C9A090"))); barreTaches.HrInit(); }
                barreTaches.SetProgressState(Handle, etat); if (etat != 0) barreTaches.SetProgressValue(Handle, (ulong)Math.Max(1, pct), 100);
            }
            catch { }
        }

        void PageProgression(Graphics g)
        {
            var c = creation; if (c == null) return;
            var r = new RectangleF(28, 126, 606, 524); var d = new RectangleF(652, 126, 300, 524);
            bool cours = c.Etat == "encours"; float x = r.X + 36, w = r.Width - 72;
            verre.Plaque(g, r, 32, Color.Transparent, 104, true);
            verre.Texte(g, c.Titre, verre.Police("gras", 17), Teintes.Second, new RectangleF(x, r.Y + 32, w, 26));

            if (cours)
            {
                verre.Texte(g, ((int)pctVu).ToString(), verre.Police("fin", 118), Color.White, new RectangleF(x - 6, r.Y + 54, 300, 170));
                float lp = verre.Mesure(g, ((int)pctVu).ToString(), verre.Police("fin", 118), 400).Width;
                verre.Texte(g, "%", verre.Police("fin", 44), Teintes.Second, new RectangleF(x + lp + 4, r.Y + 84, 80, 60));
                verre.Barre(g, new RectangleF(x, r.Y + 212, w, 22), (float)(pctVu / 100), chrono.Elapsed.TotalSeconds);
                zoneBarre = new RectangleF(x - 10, r.Y + 58, w + 20, 192);
                bool arret = c.AnnulationDemandee, attendCle = c.CleVide || c.Phase == "cle";
                string etape = c.ArretForce ? "Arrêt forcé" : arret ? "Arrêt en cours" : c.Etape;
                string detail = c.ArretBloque ? (attendCle ? "Windows attend encore la clé USB : débranchez-la, l'arrêt se fera aussitôt." : "Windows termine une écriture. Si rien ne change d'ici une minute, redémarrez le PC.")
                    : c.ArretForce ? "Encore quelques secondes…" : arret ? "Il se fait dès que l'étape en cours le permet. Si c'est trop long, forcez l'arrêt." : c.Detail != "" ? c.Detail : "En cours…";
                verre.Texte(g, etape, verre.Police("gras", 20), Teintes.Texte, new RectangleF(x, r.Y + 262, w, 56), -1, -1, true);
                float bas = r.Y + 270 + Math.Min(56, verre.Mesure(g, etape, verre.Police("gras", 20), w).Height);
                verre.Texte(g, detail, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x, bas, w, arret ? 48 : 24), -1, -1, arret);
                var duree = DateTime.Now - c.Debut;
                verre.Texte(g, "En cours depuis " + (duree.TotalMinutes < 1 ? "moins d'une minute" : duree.TotalHours < 1 ? (int)duree.TotalMinutes + " min" : (int)duree.TotalHours + " h " + duree.Minutes.ToString("00")) + ". Vous pouvez réduire la fenêtre et continuer à travailler.", verre.Police("normal", 13), Teintes.Tiers, new RectangleF(x, r.Y + 372, w, 40), -1, -1, true);
                if (!c.Preparation && !c.ArretBloque) verre.Texte(g, "Ne retirez pas la clé USB.", verre.Police("normal", 13), Teintes.Orange, new RectangleF(x, r.Bottom - 70, 300, 44), -1, 0);
                if (arret) Bouton(g, "forcer", new RectangleF(r.Right - 36 - 160, r.Bottom - 72, 160, 42), "Forcer l'arrêt", "rouge", () => c.Forcer(), !c.ArretForce);
                else Bouton(g, "arreter", new RectangleF(r.Right - 36 - 130, r.Bottom - 72, 130, 42), "Annuler", "verre", () =>
                    Message(c.CleVide ? "Arrêter la création ?" : "Annuler ?", c.CleVide ? "La clé est déjà en partie écrite : elle ne sera pas utilisable et il faudra la refaire." : "Ce qui est déjà téléchargé et terminé est gardé pour la prochaine fois.",
                        "Continuer", null, "Tout arrêter", () => c.Annuler()));
            }
            else
            {
                bool ok = c.Etat == "fini", stop = c.Etat == "annule";
                var teinte = ok ? Teintes.Vert : stop ? Teintes.Orange : Teintes.Rouge;
                float z = (float)Vers("fin", 1, 170, 14); if (R("fin").X >= 1 && !R("fin").Bouge && finVue != c) { finVue = c; R("fin").X = 0.2; Animer(); }
                float t = 84 * z; var rond = new RectangleF(x + 42 - t / 2, r.Y + 118 - t / 2, t, t);
                using (var b = new SolidBrush(Teintes.A(50, teinte))) g.FillEllipse(b, rond);
                if (rond.Width > 30) { using (var b = new SolidBrush(teinte)) g.FillEllipse(b, Verre.Reduit(rond, 9)); verre.Bord(g, Verre.Reduit(rond, 9), 60, 0.9f); Verre.Symbole(g, ok ? "ok" : stop ? "moins" : "attention", Verre.Reduit(rond, 25), Color.White, 4.2f); }
                string titre = ok ? (c.Preparation ? "Les fichiers sont à jour" : "La clé est prête") : stop ? "Arrêté" : "Un problème est survenu";
                string texte = ok ? (c.Detail != "" ? c.Detail + ". " : "") + (c.Preparation ? "Les prochaines clés les utiliseront." : c.MiseANiveau ? "Branchez-la sur un PC sous Windows 10, ouvrez la session du client et lancez MISE-A-NIVEAU-WIN11." : "Vous pouvez la retirer et installer un PC.")
                    : (stop ? "" : c.Message + "\n") + (c.CleVide ? "La clé USB a été effacée : refaites-la avant de l'utiliser." : c.Preparation ? "Les anciens fichiers sont toujours là." : "La clé USB n'a pas été modifiée.") + (stop && c.ArretForce ? " Les fichiers de travail seront nettoyés à la prochaine création." : "");
                verre.Texte(g, titre, verre.Police("gras", 28), Color.White, new RectangleF(x, r.Y + 176, w, 40));
                verre.Texte(g, texte, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x, r.Y + 220, w, 84), -1, -1, true);
                if (c.Avertissements.Count > 0)
                {
                    verre.Texte(g, "À savoir", verre.Police("gras", 14), Teintes.Orange, new RectangleF(x, r.Y + 306, w, 22));
                    float y = r.Y + 330; int n = 0;
                    foreach (var a in c.Avertissements)
                    {
                        float h = Math.Min(36, verre.Mesure(g, a, verre.Police("normal", 12.5f), w - 16).Height + 2);
                        if (y + h > r.Bottom - 104) { verre.Texte(g, "Et " + (c.Avertissements.Count - n) + " autre(s), dans le journal.", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x + 14, y, w, 20)); break; }
                        using (var b = new SolidBrush(Teintes.Orange)) g.FillEllipse(b, x + 1, y + 6, 5, 5);
                        verre.Texte(g, a, verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(x + 14, y, w - 14, h), -1, -1, true);
                        y += h + 5; n++;
                    }
                }
                // une autre cle a la suite, ou un nouvel essai : seulement si le choix de depart est connu (pas apres une reprise)
                bool encore = refaire != null && (ok ? !c.Preparation : !stop); float droite = r.Right - 36;
                if (encore) { droite -= 190; Bouton(g, "encore", new RectangleF(droite, r.Bottom - 72, 190, 44), ok ? "Créer une autre clé" : "Réessayer", "accent", () => { BarreTaches(0, 0); refaire(); }, true, 15); droite -= 12; }
                float l = encore ? 130 : 170; droite -= l;
                Bouton(g, "termine", new RectangleF(droite, r.Bottom - 72, l, 44), ok ? "Terminé" : "Retour", encore ? "verre" : "accent", () => { BarreTaches(0, 0); Aller(c.Preparation ? "fichiers" : "accueil"); }, true, 15);
                if (c.Journal != "" && File.Exists(c.Journal)) Bouton(g, "journal", new RectangleF(droite - 12 - 150, r.Bottom - 72, 150, 44), "Voir le journal", "verre", () => Outils.Ouvrir(c.Journal), true, 14);
            }

            // ---- liste des etapes
            var plan = new List<string> { "recherche" }; plan.AddRange(c.Plan);
            int rang = c.Rang(c.Phase);
            var noms = plan.Select(p => p == "recherche" ? "Préparation" : Creation.NomPhase(p, false)).ToArray();
            var etats = plan.Select(p => c.Etat == "fini" || c.Rang(p) < rang ? 2 : c.Rang(p) > rang ? 0 : cours ? 1 : c.Etat == "annule" ? 4 : 3).ToArray();
            zoneRoue = verre.Etapes(g, d, noms, etats, chrono.Elapsed.TotalSeconds);
        }
        Creation finVue;

        // ================================================================== Token GitHub
        string tokenTexte = "Token GitHub"; Color tokenCouleur = Teintes.Tiers; bool tokenRefuse, tokenBientot;

        void EtatToken(string token, int code)
        {
            tokenRefuse = token != "" && (code == 401 || code == 403 || code == 404);
            int jours = code == 200 && Outils.FinToken.HasValue ? (Outils.FinToken.Value - DateTime.Now.Date).Days : 9999;      // a refaire avant sa date de fin
            tokenBientot = jours <= 30;
            tokenTexte = token == "" ? "Ajouter le token" : tokenRefuse ? "Token refusé" : tokenBientot ? "Token : " + Math.Max(0, jours) + (jours < 2 ? " jour" : " jours") : code == 200 ? "Token GitHub OK" : "Token enregistré";
            tokenCouleur = token == "" || tokenBientot ? Teintes.Orange : tokenRefuse ? Teintes.Rouge : code == 200 ? Teintes.Vert : Teintes.Tiers;
            Invalidate();
        }
        void VerifierToken() { Fil(() => { var token = Outils.LireToken(); int code = token == "" ? 0 : Outils.TesterToken(token); Ici(() => EtatToken(token, code)); }); }

        // suite : ouverte par « Créer la clé », avec « Continuer sans »
        void FeuilleToken(Action suite)
        {
            string etat = ""; var couleur = Teintes.Orange; bool occupe = false; Feuille f = null;
            champToken.Text = "";
            try { var copie = Clipboard.GetText().Trim(); if (Regex.IsMatch(copie, @"^(github_pat_|ghp_)\w+$")) { champToken.Text = copie; etat = "Token repris de ce que vous avez copié."; couleur = Teintes.Vert; } } catch { }
            if (etat == "" && tokenRefuse) etat = "Le token enregistré n'est plus accepté par GitHub (expiré ou supprimé).";
            if (etat == "" && tokenBientot && Outils.FinToken.HasValue) etat = "Le token actuel s'arrête le " + Outils.FinToken.Value.ToString("dd/MM/yyyy") + ". Faites-en un nouveau sur GitHub, puis collez-le ici.";
            Action valider = () =>
            {
                var token = champToken.Text.Trim();
                if (occupe) return;
                if (token == "") { etat = "Collez d'abord le token."; couleur = Teintes.Orange; Invalidate(); return; }
                occupe = true; etat = "Vérification sur GitHub…"; couleur = Teintes.Second; Invalidate();
                Fil(() =>
                {
                    int code = Outils.TesterToken(token);
                    Ici(() =>
                    {
                        if (feuille != f || feuilleFermee) return;
                        occupe = false; couleur = Teintes.Rouge;
                        if (code == 200)
                        {
                            try { Outils.EnregistrerToken(token); } catch (Exception x) { etat = "Enregistrement impossible : " + x.Message; Invalidate(); return; }
                            EtatToken(token, code); champToken.Text = "";
                            if (suite != null) suite(); else Fermer();
                            return;
                        }
                        etat = code == 401 ? "Token refusé par GitHub : mal copié, expiré ou supprimé."
                            : code == 403 || code == 404 ? "Ce token n'a pas accès au dépôt privé cle-win11-mcie-prive, ou config-prive.ini n'y est pas."
                            : "GitHub ne répond pas. Vérifiez la connexion Internet et réessayez.";
                        Invalidate();
                    });
                });
            };
            f = new Feuille
            {
                Largeur = 520, Hauteur = 306, Entree = valider,
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60;
                    verre.Texte(g, "Token GitHub", verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 26, w, 30));
                    verre.Texte(g, "Collez le token donné par MCIE. Il sert à récupérer le mot de passe MCIE07, Bitdefender et AnyDesk. À faire une seule fois sur ce PC.", verre.Police("normal", 14), Teintes.Second, new RectangleF(x, r.Y + 60, w, 42), -1, -1, true);
                    var c = new RectangleF(x, r.Y + 116, w, 46);
                    Champ(g, "token", c);
                    verre.Texte(g, etat, verre.Police("normal", 13), couleur, new RectangleF(x, r.Y + 172, w, 40), -1, -1, true);
                    Bouton(g, "t-annuler", new RectangleF(x, r.Bottom - 70, 150, 42), suite != null ? "Continuer sans" : "Annuler", "verre", () => { if (suite != null) suite(); else Echapper(); });
                    Bouton(g, "t-ok", new RectangleF(x + 162, r.Bottom - 70, w - 162, 42), "Enregistrer", "accent", valider, !occupe, 15);
                }
            };
            Ouvrir(f); ChampActif("token");
        }

        // ================================================================== Configuration GitHub et cle branchee
        void Actualiser()
        {
            if (gitOccupe) return;
            gitValeur = "Vérification…"; gitCouleur = Teintes.Tiers; gitDetail = ""; gitAction = false;
            cleValeur = "Recherche…"; cleCouleur = Teintes.Tiers; cleDetail = ""; Invalidate();
            Fil(() =>
            {
                string gv, gd; Color gc; bool retard = false, joignable = false; string head = null;
                if (!Outils.EstDepot(Outils.Repo)) Outils.Repo = Outils.TrouverDepot();
                if (Outils.Repo == null) { retard = true; gv = "À télécharger"; gc = Teintes.Orange; gd = "Première utilisation : récupérez la configuration MCIE."; }
                else
                {
                    head = Outils.Git("rev-parse --short HEAD");
                    int code; Outils.Git("fetch --quiet origin main", 30000, out code);
                    var derriere = code == 0 ? Outils.Git("rev-list --count HEAD..origin/main") : null;
                    var date = Outils.Git("log -1 --format=%cd --date=format:%d/%m/%Y HEAD");
                    if (code != 0) { gv = "Hors ligne"; gc = Teintes.Orange; gd = "GitHub ne répond pas. Version de ce PC : " + date + "."; }
                    else if ((joignable = true) && derriere == "0") { gv = "À jour"; gc = Teintes.Vert; gd = "Dernière modification le " + date + "."; }
                    else { retard = true; gv = derriere + (derriere == "1" ? " nouveauté" : " nouveautés"); gc = Teintes.Orange; gd = "Elles seront prises à la prochaine création."; }
                }
                string cv, cd, v, max = Outils.Reglage("WINDOWS_NOM"); Color cc;
                var lecteur = Outils.TrouverCle(out v); int build = Outils.BuildDe(v);
                if (lecteur == null) { cv = "Aucune clé MCIE"; cc = Teintes.Tiers; cd = "Branchez une clé pour la vérifier."; }
                else
                {
                    var mDate = Regex.Match(v, @"le (\d{2}/\d{2}/\d{4})"); var mCommit = Regex.Match(v, @"commit ([0-9a-f]{7,})"); var mEdition = Regex.Match(v, @"Edition : (\w+)");
                    string nb = null;
                    var sorte = mEdition.Success ? mEdition.Groups[1].Value : "Pro";
                    if (mCommit.Success && head != null) nb = mCommit.Groups[1].Value.StartsWith(head) || head.StartsWith(mCommit.Groups[1].Value) ? "0" : Outils.Retard(mCommit.Groups[1].Value, sorte);
                    cv = (nb == "0" ? "À jour" : nb == null ? "Clé MCIE" : "À refaire") + "  ·  " + lecteur; cc = nb == "0" ? Teintes.Vert : nb == null ? Teintes.Bleu : Teintes.Orange;
                    cd = (sorte == MiseANiveau ? "Mise à niveau" : "Windows 11 " + sorte) + ", créée le " + (mDate.Success ? mDate.Groups[1].Value : "?") + (nb == "0" ? "." : nb == null ? ". Changements depuis : inconnus." : ". " + nb + (nb == "1" ? " changement depuis." : " changements depuis."));
                }
                Ici(() => { if (!gitOccupe) { gitValeur = gv; gitCouleur = gc; gitDetail = gd; gitAction = retard; gitAJour = joignable; } nomMax = max; cleValeur = cv; cleCouleur = cc; cleDetail = cd; buildCle = build; EtatVersions(); Invalidate(); });
            });
        }

        void Occupe(string valeur, string detail) { gitOccupe = true; gitValeur = valeur; gitCouleur = Teintes.Bleu; gitDetail = detail; Invalidate(); }
        void EchecGit(string sortie) { gitOccupe = false; gitAction = true; gitValeur = "Échec"; gitCouleur = Teintes.Rouge; gitDetail = sortie.Length > 110 ? sortie.Substring(0, 110) + "…" : sortie; Invalidate(); }

        // Premier lancement : telecharge la configuration (git clone)
        void TelechargerDepot()
        {
            var cible = Outils.DossierParDefaut;
            Occupe("Téléchargement…", "Récupération de la configuration sur GitHub.");
            Fil(() =>
            {
                int code; string sortie;
                if (Directory.Exists(cible) && Directory.EnumerateFileSystemEntries(cible).Any()) { code = -1; sortie = "Le dossier " + cible + " existe déjà et n'est pas vide."; }
                else sortie = Outils.Git("clone " + Outils.UrlDepot + " \"" + cible + "\"", 900000, out code, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), true);
                Ici(() =>
                {
                    if (code == 0 && Outils.EstDepot(cible)) { Outils.Enregistrer(cible); gitOccupe = false; Actualiser(); MesurerFichiers(); ChargerCartes(); return; }
                    EchecGit(sortie);
                    if (code == -2) Message("Git est nécessaire", "Git n'est pas installé sur ce PC. Il sert à récupérer la configuration MCIE. Installez-le, puis rouvrez ce logiciel.", "Télécharger Git", () => Outils.Ouvrir("https://git-scm.com/download/win"), "Plus tard");
                });
            });
        }

        void ChoisirDepot()
        {
            if (creation != null && creation.Etat == "encours") return;
            using (var dlg = new FolderBrowserDialog { Description = "Choisissez le dossier de la configuration (celui qui contient CREER-CLE.bat)." })
            {
                if (Outils.Repo != null) dlg.SelectedPath = Outils.Repo;
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                if (!Outils.EstDepot(dlg.SelectedPath)) { Message("Dossier incorrect", "Ce dossier ne contient pas la configuration MCIE (CREER-CLE.bat et la copie GitHub).", "OK", null); return; }
                Outils.Enregistrer(dlg.SelectedPath); Actualiser(); MesurerFichiers(); ChargerCartes();
            }
        }

        // git pull. Si cet outil est lance depuis le depot lui-meme, Windows empeche d'ecraser l'exe ouvert : il est renomme avant.
        void MettreAJourGit()
        {
            if (Outils.Repo == null) { TelechargerDepot(); return; }
            Occupe("Mise à jour…", "Récupération de la configuration sur GitHub.");
            Fil(() =>
            {
                var exe = Assembly.GetExecutingAssembly().Location; var ancien = Path.ChangeExtension(exe, ".old.exe");
                string outil; Outils.VersionOutilDepot(out outil);
                bool renomme = false;
                if (MemeFichier(outil)) try { if (File.Exists(ancien)) File.Delete(ancien); File.Move(exe, ancien); renomme = true; } catch { }
                int code; var sortie = Outils.Tirer(120000, out code);
                if (code != 0)
                {   // historique GitHub reecrit, ou fichiers modifies sur ce PC : proposer de repartir de GitHub
                    int cf; Outils.Git("fetch --quiet origin main", 60000, out cf);
                    var avance = cf == 0 ? Outils.Git("rev-list --count origin/main..HEAD") : null;
                    if (avance != null && Demander("Remplacer la configuration ?", (avance != "0" ? "La configuration sur GitHub a été réorganisée et ne correspond plus à celle de ce PC." : "Des fichiers de la configuration ont été modifiés sur ce PC, ce qui bloque la mise à jour.") + " La remplacer par celle de GitHub ? Les fichiers déjà téléchargés sont gardés.", "Remplacer", "Annuler"))
                        sortie = Outils.Git("reset --hard origin/main", 120000, out code);
                }
                if (renomme && !File.Exists(exe)) { int c2; Outils.Git("checkout -- appli/MCIE-CLE.exe", 30000, out c2); if (!File.Exists(exe)) try { File.Move(ancien, exe); } catch { } }
                Ici(() => { if (code != 0) { EchecGit(sortie); return; } gitOccupe = false; Actualiser(); VerifierLogiciel(); ChargerCartes(); });
            });
        }
        static bool MemeFichier(string chemin)
        {
            try { return string.Equals(Path.GetFullPath(chemin), Path.GetFullPath(Assembly.GetExecutingAssembly().Location), StringComparison.OrdinalIgnoreCase); } catch { return false; }
        }

        // ================================================================== Mise a jour du logiciel, versions de Windows
        void VerifierLogiciel() { Fil(() => { var v = Outils.VersionLogicielEnLigne(); Ici(() => { versionEnLigne = v; Invalidate(); }); }); }

        // Clic sur le numero de version : recherche immediate, et installation tout de suite s'il y a plus recent
        void ForcerMiseAJour()
        {
            if (chercheMaj || majEnCours) return;
            chercheMaj = true; etatMaj = "Recherche…"; Invalidate();
            Fil(() =>
            {
                var v = Outils.VersionLogicielEnLigne();
                Ici(() =>
                {
                    chercheMaj = false; versionEnLigne = v;
                    etatMaj = v == null ? "GitHub ne répond pas, réessayer" : "À jour, vérifier encore";
                    if (v != null && v > version) MettreAJourLogiciel(); else Invalidate();
                });
            });
        }

        // Telecharge l'installateur depuis GitHub et le lance en mode silencieux : il ferme l'outil, le remplace et le relance
        void MettreAJourLogiciel()
        {
            majEnCours = true; Invalidate();
            Fil(() =>
            {
                string f = null, erreur = null;
                try { f = Outils.TelechargerInstallateur(); } catch (Exception x) { erreur = x.Message; }
                Ici(() =>
                {
                    if (erreur == null) try { Process.Start(f, "/S"); Close(); return; } catch (Exception x) { erreur = x.Message; }
                    majEnCours = false; Message("Mise à jour impossible", erreur, "OK", null);
                });
            });
        }

        void ChargerVersions()
        {
            Fil(() =>
            {
                List<VersionWindows> v = null;
                try { v = Outils.VersionsMicrosoft(); } catch { }
                Ici(() => { versions = v != null && v.Count > 0 ? v : null; EtatVersions(); Invalidate(); });
            });
            versionsEtat = "Recherche chez Microsoft…";
        }
        void EtatVersions()
        {
            versionsCouleur = Teintes.Second;
            if (versions == null) { versionsEtat = "Les versions s'affichent quand Microsoft répond."; return; }
            var d = DesCles(); var neuve = versions.FirstOrDefault(x => x.Nom.EndsWith("H2"));
            bool attente = neuve != null && neuve != d;      // une version plus recente que celle essayee par MCIE est sortie
            if (buildCle == 0) versionsEtat = attente ? "La " + neuve.Nom + " est sortie. Les clés restent en " + d.Nom + " jusqu'à ce qu'elle soit essayée." : "La plus récente est la " + d.Nom + ", sortie le " + d.Sortie.ToString("d MMMM yyyy", fr) + ".";
            else if (d.Build > buildCle) { versionsEtat = "La " + d.Nom + " est disponible. La clé branchée contient une version plus ancienne : refaites-la."; versionsCouleur = Teintes.Orange; }
            else { versionsEtat = attente ? "La clé branchée est à jour (" + d.Nom + "). La " + neuve.Nom + " n'est pas encore validée." : "La clé branchée contient la dernière version (" + d.Nom + ")."; versionsCouleur = Teintes.Vert; }
        }
        // Version mise sur les cles : la plus recente, sans depasser celle validee dans config.ini. Les versions « H1 » recentes sont reservees aux nouveaux PC.
        VersionWindows DesCles()
        {
            return versions.FirstOrDefault(x => x.Nom.EndsWith("H2") && (nomMax == "" || string.CompareOrdinal(x.Nom, nomMax) <= 0)) ?? versions.FirstOrDefault(x => x.Nom.EndsWith("H2")) ?? versions[0];
        }
    }
}
