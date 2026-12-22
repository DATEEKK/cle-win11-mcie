// Pages de la mise a niveau : verification du PC, questions (memes textes que l'ecran d'installation de la cle, tools\winpe\questions.c),
// recapitulatif, puis avancement jusqu'au redemarrage.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace Mcie
{
    class Fenetre : FenetreVerre
    {
        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint etat);
        readonly string racine, cleARetirer;
        Cle cle; Poste poste; readonly Reponses rep = new Reponses();
        readonly TextBox champTag, champMail, champMdp, champCle;
        string erreurClient = "", erreurGlpi = "";

        public Fenetre(string dossier, string suite) : base(980, 680, "MCIE - Mise à niveau vers Windows 11")
        {
            racine = dossier; cleARetirer = suite; ordre = new[] { "examen", "bloque", "questions", "avance" };
            champTag = NouveauChamp("tag", 100, false, false, "Rechercher une entreprise"); champTag.TextChanged += delegate { vise = 0; defil = 0; Invalidate(); };
            champMail = NouveauChamp("mail", 120, false, false, "Ex. : contact@dupont.fr"); champMdp = NouveauChamp("mdp", 64, false, true, "Mot de passe"); champCle = NouveauChamp("cle", 40, false, false, "XXXXX-XXXXX-XXXXX-XXXXX-XXXXX");
            page = suite == null ? "examen" : "avance";
            if (suite != null) etape = 1;
        }
        protected override void OnShown(EventArgs a) { base.OnShown(a); if (cleARetirer == null) Examiner(); else Fil(Suite); }
        void Examiner()
        {
            Fil(() =>
            {
                Cle c = null; Poste p = null; string raison = null;
                try { c = new Cle(racine); p = Poste.Examiner(c); } catch (Exception x) { raison = "La vérification du PC a échoué : " + x.Message; }
                Ici(() =>
                {
                    cle = c; poste = p ?? new Poste(); if (raison != null) poste.Bloquants.Add(raison);
                    if (poste.Bloquants.Count == 0) Preparer();
                    Aller(poste.Bloquants.Count > 0 ? "bloque" : "questions");
                });
            });
        }
        // Choix de depart : comme l'ecran d'installation, tout est coche. Pas de bureautique sans la demander, et rien de ce que le PC a deja.
        void Preparer()
        {
            if (cle.Famille) rep.Profil = "PARTICULIER";
            rep.Apps.Clear(); foreach (var l in cle.Logiciels) if (l.Present || (l.SurCle && (l.Type != "bitdefender" || poste.AutreAntivirus == ""))) rep.Apps.Add(l.Num);
        }

        protected override void Page(Graphics g)
        {
            Cadre(g);
            verre.Texte(g, "Passer ce PC à Windows 11", verre.Police("gras", 25), Teintes.Texte, new RectangleF(214, 42, 560, 34));
            verre.Texte(g, poste == null || poste.Nom == null ? "Les fichiers, les logiciels et les réglages sont gardés." : poste.Nom + "  ·  " + poste.Windows + "  ·  session " + poste.Session, verre.Police("normal", 14), Teintes.Second, new RectangleF(215, 78, 700, 22));
            if (page == "examen") PageExamen(g); else if (page == "bloque") PageBloque(g); else if (page == "questions") PageQuestions(g); else PageAvance(g);
        }
        protected override bool FondMobile { get { return page != "avance"; } }
        protected override bool Vivre(bool tout)
        {
            if (page != "examen" && (page != "avance" || etat != "encours")) return false;
            if (WindowState == FormWindowState.Minimized) return false;
            // Une heure peut-etre, sur un PC lent : seules les zones qui bougent sont redessinees
            if (!tout) { Invalidate(Px(zoneRoue)); if (zoneBarre.Width > 0) Invalidate(Px(zoneBarre)); }
            return true;
        }
        RectangleF zoneRoue, zoneBarre;

        // ------------------------------------------------------------------ Verification
        void PageExamen(Graphics g)
        {
            var r = new RectangleF(28, 126, 924, 524); verre.Plaque(g, r, 32, Color.Transparent, 104, true);
            using (var s = new Pen(Color.FromArgb(50, 255, 255, 255), 5)) g.DrawEllipse(s, 460, 320, 60, 60);
            using (var s = new Pen(Teintes.Bleu, 5) { StartCap = LineCap.Round, EndCap = LineCap.Round }) g.DrawArc(s, 460, 320, 60, 60, (float)(chrono.Elapsed.TotalSeconds * 300 % 360), 100);
            zoneRoue = new RectangleF(450, 310, 80, 80); zoneBarre = RectangleF.Empty;
            verre.Texte(g, "Vérification de ce PC", verre.Police("gras", 20), Teintes.Texte, new RectangleF(r.X, 404, r.Width, 30), 0);
            Animer();
        }
        void PageBloque(Graphics g)
        {
            var r = new RectangleF(28, 126, 924, 524); verre.Plaque(g, r, 32, Color.Transparent, 104, true); float x = r.X + 36, y = r.Y + 88, w = r.Width - 72;
            verre.Texte(g, poste.Bloquants.Count > 1 ? "À régler avant de commencer" : "La mise à niveau ne peut pas commencer", verre.Police("gras", 24), Teintes.Texte, new RectangleF(x, r.Y + 30, w, 36));
            foreach (var b in poste.Bloquants.Take(6))
            {
                float h = verre.Mesure(g, b, verre.Police("normal", 15), w - 44).Height + 4;
                using (var f = new SolidBrush(Teintes.Rouge)) g.FillEllipse(f, x, y, 26, 26); Verre.Symbole(g, "attention", new RectangleF(x + 6, y + 6, 14, 14), Color.White, 2.2f);
                verre.Texte(g, b, verre.Police("normal", 15), Teintes.Texte, new RectangleF(x + 42, y + 2, w - 44, h), -1, -1, true); y += Math.Max(30, h) + 16;
            }
            verre.Texte(g, "Rien n'a été modifié sur ce PC.", verre.Police("normal", 13.5f), Teintes.Tiers, new RectangleF(x, r.Bottom - 68, 400, 40), -1, 0);
            Bouton(g, "fermer-page", new RectangleF(r.Right - 36 - 200 - 12 - 130, r.Bottom - 72, 130, 44), "Fermer", "verre", Close, true, 15);
            Bouton(g, "revoir", new RectangleF(r.Right - 36 - 200, r.Bottom - 72, 200, 44), "Vérifier à nouveau", "accent", () => { Aller("examen"); Examiner(); }, true, 15);
        }

        // ------------------------------------------------------------------ Questions
        // Tuile a choix unique (rond) ou case a cocher. fige : visible mais pas modifiable, note : la raison, en dessous
        void Tuile(Graphics g, string id, RectangleF r, string texte, bool oui, bool rond, Action clic, bool fige = false, string note = "")
        {
            if (!fige) zones.Add(new Zone { Id = id, R = r, Clic = () => { clic(); Invalidate(); } });
            float s = (float)Math.Max(0, Math.Min(1, Vers("s:" + id, survol == id && !fige ? 1 : 0, 260, 30))), k = (float)Math.Max(0, Math.Min(1, Vers("k:" + id, oui ? 1 : 0, 300, 30))) * (fige ? .45f : 1);
            if (!Vu(r)) return;
            using (var p = Verre.Forme(r, 15))
            {
                using (var b = new SolidBrush(Color.FromArgb((int)(22 + 22 * s), 255, 255, 255))) g.FillPath(b, p);
                if (k > 0.01f) using (var b = new LinearGradientBrush(Verre.Reduit(r, -1), Color.FromArgb((int)(215 * k), 64, 116, 208), Color.FromArgb((int)(215 * k), 36, 78, 168), 90f)) g.FillPath(b, p);
                verre.Bord(g, r, 15, .4f + .35f * k + .2f * s);
                if (focus == id) using (var t = new Pen(Color.FromArgb(230, 120, 190, 255), 2)) using (var h = Verre.Forme(Verre.Reduit(r, -3), 18)) g.DrawPath(t, h);
            }
            var c = new RectangleF(r.X + 14, r.Y + r.Height / 2 - 11, 22, 22); int a = fige ? 130 : 255;
            using (var p = Verre.Forme(c, rond ? 11 : 6))
            {
                if (oui) using (var b = new SolidBrush(Color.FromArgb(a, 255, 255, 255))) g.FillPath(b, p); else using (var t = new Pen(Color.FromArgb(fige ? 70 : 140, 255, 255, 255), 1.6f)) g.DrawPath(t, p);
            }
            if (oui) { if (rond) using (var b = new SolidBrush(Color.FromArgb(30, 110, 235))) g.FillEllipse(b, Verre.Reduit(c, 6)); else Verre.Symbole(g, "ok", Verre.Reduit(c, 4), Color.FromArgb(30, 110, 235), 2.6f); }
            verre.Texte(g, texte, verre.Police("gras", 14.5f), oui && !fige ? Teintes.Texte : fige ? Teintes.Tiers : Teintes.Second, new RectangleF(r.X + 46, note == "" ? r.Y - 1 : r.Y + 4, r.Width - 56, note == "" ? r.Height : 22), -1, 0);
            if (note != "") verre.Texte(g, note, verre.Police("normal", 12), Teintes.Tiers, new RectangleF(r.X + 46, r.Y + 24, r.Width - 56, 17), -1, 0);
        }
        void Titre(Graphics g, string t, float x, float y, float w, string erreur = "", string droite = "")
        {
            verre.Texte(g, t, verre.Police("gras", 14), Teintes.Second, new RectangleF(x + 2, y, w, 20));
            if (erreur != "" || droite != "") verre.Texte(g, erreur != "" ? erreur : droite, verre.Police("normal", 12.5f), erreur != "" ? Teintes.Rouge : Teintes.Tiers, new RectangleF(x, y, w - 4, 20), 1);
        }
        string LienDuProfil { get { return rep.Particulier ? cle.LienFamille : rep.Profil != "" || cle.LienPro != "" ? cle.LienPro : ""; } }
        bool AvecGlpi { get { return rep.Profil == "CONTRAT" && cle.GlpiLa && !poste.Glpi; } }

        void PageQuestions(Graphics g)
        {
            var a = new RectangleF(28, 120, 456, 474); var b = new RectangleF(496, 120, 456, 474);
            verre.Plaque(g, a, 30, Color.Transparent, 104, true); verre.Plaque(g, b, 30, Color.Transparent, 104, true);
            float x = a.X + 26, w = a.Width - 52, m = (w - 10) / 2, y = a.Y + 22;

            Titre(g, "Profil du poste", x, y, w, erreurClient); y += 24;
            bool pro = rep.Profil == "PRO" || rep.Profil == "CONTRAT" || (rep.Profil == "" && proOuvert);
            Tuile(g, "pro", new RectangleF(x, y, m, 48), "Pro", pro, true, () => { proOuvert = true; if (rep.Particulier) rep.Profil = ""; erreurClient = ""; }, cle.Famille);
            Tuile(g, "part", new RectangleF(x + m + 10, y, m, 48), "Particulier", rep.Particulier, true, () => { rep.Profil = "PARTICULIER"; proOuvert = false; rep.Glpi = false; erreurClient = erreurGlpi = ""; }, cle.Famille); y += 66;
            if (cle.Famille) { verre.Texte(g, "Clé Famille : pour un client pro, prenez une clé Pro.", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x + 2, y - 8, w, 20)); y += 24; }
            else if (pro)
            {
                Titre(g, "Client", x, y, w); y += 24;
                Tuile(g, "cl-pro", new RectangleF(x, y, m, 48), "Pro", rep.Profil == "PRO", true, () => { rep.Profil = "PRO"; rep.Glpi = false; erreurClient = erreurGlpi = ""; });
                Tuile(g, "cl-contrat", new RectangleF(x + m + 10, y, m, 48), "Contrat", rep.Profil == "CONTRAT", true, () => { rep.Profil = "CONTRAT"; erreurClient = ""; }); y += 66;
            }
            Titre(g, "Options", x, y, w, erreurGlpi); y += 24;
            bool secours = pro && cle.CompteSecours != "" && (cle.MotSecours != "" || poste.SessionSecours);
            if (secours) Tuile(g, "secours", new RectangleF(x, y, m, 46), "Session " + cle.CompteSecours, rep.Secours || poste.SessionSecours, false, () => rep.Secours = !rep.Secours, poste.SessionSecours, poste.SessionSecours ? "déjà là" : "");
            Tuile(g, "ps", new RectangleF(secours ? x + m + 10 : x, y, secours ? m : w, 46), "PowerShell à la fin", rep.PowerShell, false, () => rep.PowerShell = !rep.PowerShell); y += 56;
            if (AvecGlpi)
            {
                Tuile(g, "glpi", new RectangleF(x, y, m, 46), "Installer GLPI", rep.Glpi, false, () => { rep.Glpi = !rep.Glpi; erreurGlpi = ""; if (rep.Glpi && rep.Tag == "") FeuilleEntreprise(null); });
                if (rep.Glpi) Bouton(g, "entreprise", new RectangleF(x + m + 10, y, m, 46), rep.Tag != "" ? rep.NomEntreprise : "Entreprise…", "verre", () => FeuilleEntreprise(null));
            }
            else if (rep.Profil == "CONTRAT") verre.Texte(g, poste.Glpi ? "GLPI est déjà sur ce PC : il reste tel quel." : "GLPI n'est pas sur cette clé : à recréer avec MCIE-CLE.", verre.Police("normal", 12.5f), Teintes.Second, new RectangleF(x + 2, y, w, 20));
            verre.Texte(g, "Le réseau et les logiciels du client ne sont pas touchés.", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x + 2, a.Bottom - 36, w, 20));

            // ---- a droite : bureautique et logiciels
            x = b.X + 26; y = b.Y + 22; bool fige = poste.Bureautique == "Office";
            Titre(g, "Bureautique", x, y, w, "", poste.Bureautique != "" ? poste.Bureautique + " est déjà sur ce PC" : ""); y += 24;
            var offices = new[] { "365", "2021", "LIBRE", "AUCUNE" }; var noms = new[] { "Microsoft 365", "Office 2021", "LibreOffice", "Aucune" };
            for (int i = 0; i < 4; i++)
            {
                var o = offices[i]; bool absent = i < 2 ? !cle.OfficeLa : i == 2 && (!cle.LibreLa || poste.Bureautique == "LibreOffice");
                Tuile(g, "of" + i, new RectangleF(x + (i % 2) * (m + 10), y + i / 2 * 56, m, 46), noms[i], rep.Office == o, true, () => rep.Office = o, i < 3 && (fige || absent), i < 3 && absent && !fige && poste.Bureautique == "" ? "pas sur la clé" : "");
            }
            y += 128;
            var liste = cle.Logiciels; Titre(g, "Logiciels", x, y, w); y += 24; int rang = 0;
            foreach (var l in liste)
            {
                var n = l.Num; bool bit = l.Type == "bitdefender"; bool autre = bit && !l.Present && poste.AutreAntivirus != "", absent = !l.Present && (!l.SurCle || (bit && LienDuProfil == ""));
                Tuile(g, "app" + n, new RectangleF(x + (rang % 2) * (m + 10), y + rang / 2 * 54, m, 46), l.Nom, l.Present || (rep.Apps.Contains(n) && !autre && !absent), false, () => { if (!rep.Apps.Remove(n)) rep.Apps.Add(n); }, l.Present || autre || absent, l.Present ? "déjà là" : autre ? "autre antivirus présent" : absent ? "pas sur la clé" : ""); rang++;
            }
            y += (rang + 1) / 2 * 54 + 4;
            verre.Texte(g, poste.AutreAntivirus != "" ? "Antivirus de ce PC : " + poste.AutreAntivirus + "." : "AnyDesk et les mises à jour sont ajoutés d'office.", verre.Police("normal", 12.5f), Teintes.Tiers, new RectangleF(x + 2, b.Bottom - 36, w, 20));

            Bouton(g, "quitter", new RectangleF(28, 612, 150, 44), "Fermer", "verre", Close, true, 15);
            Bouton(g, "continuer", new RectangleF(496, 608, 456, 52), "Continuer", "accent", Continuer, true, 17);
        }
        bool proOuvert;
        void Continuer()
        {
            erreurClient = rep.Profil == "" ? (proOuvert ? "Choisissez Pro ou Contrat." : "Choisissez Pro ou Particulier.") : ""; erreurGlpi = "";
            if (erreurClient != "") { Invalidate(); return; }
            if (!AvecGlpi) rep.Glpi = false;
            if (rep.Glpi && rep.Tag == "") { erreurGlpi = "Choisissez l'entreprise."; FeuilleEntreprise(null); return; }
            if (rep.Office == "365" || rep.Office == "2021") FeuilleOffice(); else FeuilleRecap();
        }

        // ------------------------------------------------------------------ Feuilles
        int vise, defil;
        void FeuilleEntreprise(Action suite)
        {
            champTag.Text = ""; vise = defil = 0;
            Action valider = () => { var t = cle.Chercher(champTag.Text); if (t.Count == 0) return; var e1 = t[Math.Min(vise, t.Count - 1)]; rep.Tag = e1[0]; rep.NomEntreprise = e1[1]; rep.Glpi = true; erreurGlpi = ""; Fermer(); };
            Ouvrir(new Feuille
            {
                Largeur = 560, Hauteur = 500, Entree = valider, Echap = () => { if (rep.Tag == "") rep.Glpi = false; },
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60; var t = cle.Chercher(champTag.Text); const int lignes = 6;
                    verre.Texte(g, "Quelle entreprise ?", verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 24, w, 30));
                    verre.Texte(g, t.Count + (t.Count > 1 ? " entreprises" : " entreprise"), verre.Police("normal", 13.5f), Teintes.Tiers, new RectangleF(x, r.Y + 30, w, 24), 1);
                    verre.Texte(g, "Le PC sera rangé dans cette entreprise dans GLPI.", verre.Police("normal", 14), Teintes.Second, new RectangleF(x, r.Y + 56, w, 22));
                    Champ(g, "tag", new RectangleF(x, r.Y + 88, w, 46)); float y = r.Y + 144;
                    if (t.Count == 0) verre.Texte(g, "Aucune entreprise ne correspond.", verre.Police("normal", 15), Teintes.Second, new RectangleF(x, y + 20, w, 30), 0);
                    defil = Math.Max(0, Math.Min(defil, t.Count - lignes)); vise = Math.Max(0, Math.Min(vise, t.Count - 1));
                    for (int i = 0; i < lignes && i + defil < t.Count; i++)
                    {
                        int n = i + defil; var id = "ent" + i; var c = new RectangleF(x, y + i * 44, w - 14, 40);
                        zones.Add(new Zone { Id = id, R = c, Clic = () => { if (vise == n) valider(); else { vise = n; Invalidate(); } } });
                        using (var p = Verre.Forme(c, 12)) using (var b = new SolidBrush(n == vise ? Color.FromArgb(210, 40, 120, 245) : Color.FromArgb(survol == id ? 40 : 16, 255, 255, 255))) g.FillPath(b, p);
                        verre.Texte(g, t[n][1], verre.Police(n == vise ? "gras" : "normal", 14.5f), Teintes.Texte, new RectangleF(c.X + 14, c.Y - 1, c.Width - 130, c.Height), -1, 0);
                        if (t[n][0] != t[n][1]) verre.Texte(g, t[n][0], verre.Police("normal", 12.5f), n == vise ? Teintes.Texte : Teintes.Tiers, new RectangleF(c.Right - 124, c.Y - 1, 112, c.Height), 1, 0);
                    }
                    if (t.Count > lignes)
                    {
                        float h = lignes * 44 - 4, k = Math.Max(24, h * lignes / t.Count), d = (h - k) * defil / (t.Count - lignes);
                        using (var p = Verre.Forme(new RectangleF(r.Right - 36, y, 6, h), 3)) using (var b = new SolidBrush(Color.FromArgb(30, 255, 255, 255))) g.FillPath(b, p);
                        using (var p = Verre.Forme(new RectangleF(r.Right - 36, y + d, 6, k), 3)) using (var b = new SolidBrush(Color.FromArgb(130, 255, 255, 255))) g.FillPath(b, p);
                    }
                    Bouton(g, "ent-non", new RectangleF(x, r.Bottom - 70, 160, 44), "Annuler", "verre", Echapper, true, 15);
                    Bouton(g, "ent-oui", new RectangleF(x + 172, r.Bottom - 70, w - 172, 44), "Choisir cette entreprise", "accent", valider, t.Count > 0, 15);
                }
            });
            ChampActif("tag");
        }
        // Liste des entreprises : fleches et molette, meme pendant la saisie
        void Defiler(int pas, bool choix)
        {
            int n = cle.Chercher(champTag.Text).Count; if (n == 0) return;
            if (choix) { vise = Math.Max(0, Math.Min(n - 1, vise + pas)); if (vise < defil) defil = vise; if (vise > defil + 5) defil = vise - 5; } else defil = Math.Max(0, Math.Min(n - 6, defil + pas));
            Invalidate();
        }
        protected override bool Touche(Keys k) { if (champTag.Visible && (k == Keys.Down || k == Keys.Up)) { Defiler(k == Keys.Down ? 1 : -1, true); return true; } return false; }
        protected override void OnMouseWheel(MouseEventArgs a) { base.OnMouseWheel(a); if (champTag.Visible) Defiler(a.Delta > 0 ? -2 : 2, false); }

        // Microsoft 365 ou Office 2021 : le compte (adresse, mot de passe), et la cle de produit d'Office 2021 si la cle USB n'en a pas
        void FeuilleOffice()
        {
            bool avecCle = rep.Office == "2021" && cle.CleOffice == ""; string erreurCle = "", erreurMail = "";
            Action passer = () => { rep.Compte365 = rep.MotDePasse = rep.CleOffice = ""; champMail.Text = champMdp.Text = champCle.Text = ""; FeuilleRecap(); };
            Action valider = () =>
            {
                string mail = champMail.Text.Trim(), produit = avecCle ? Regex.Replace(champCle.Text.ToUpperInvariant(), "[^A-Z0-9]", "") : ""; erreurCle = erreurMail = "";
                if (produit != "" && produit.Length != 25) erreurCle = "Une clé a 25 lettres et chiffres.";
                if (mail == "" && champMdp.Text != "") erreurMail = "Indiquez l'adresse de ce compte.";
                else if (mail != "" && !Regex.IsMatch(mail, @"^[^@\s""=]+@[^@\s""=.][^@\s""=]*\.[^@\s""=.]+$")) erreurMail = "Cette adresse est incomplète.";
                if (erreurCle != "" || erreurMail != "") { Invalidate(); return; }
                rep.Compte365 = mail; rep.MotDePasse = champMdp.Text; rep.CleOffice = produit == "" ? "" : string.Join("-", Enumerable.Range(0, 5).Select(i => produit.Substring(i * 5, 5)));
                FeuilleRecap();
            };
            champMdp.UseSystemPasswordChar = true;
            Ouvrir(new Feuille
            {
                Largeur = 560, Hauteur = avecCle ? 458 : 370,
                Entree = () => { if (champMail.Focused && champMail.Text.Trim() != "" && champMdp.Text == "") ChampActif("mdp"); else valider(); },
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60, y = r.Y + 112;
                    verre.Texte(g, rep.Office == "365" ? "Compte Microsoft 365" : "Office 2021", verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 24, w, 30)); verre.Texte(g, "Facultatif", verre.Police("normal", 13.5f), Teintes.Tiers, new RectangleF(x, r.Y + 30, w, 24), 1);
                    verre.Texte(g, avecCle ? "Une clé de produit, ou le compte Microsoft qui possède la licence. Le mot de passe est effacé du PC après la connexion." : "Office sera connecté à ce compte sur le bureau. Le mot de passe est effacé du PC après la connexion.", verre.Police("normal", 14), Teintes.Second, new RectangleF(x, r.Y + 58, w, 42), -1, -1, true);
                    if (avecCle) { Titre(g, "Clé de produit", x, y, w, erreurCle); Champ(g, "cle", new RectangleF(x, y + 24, w, 46), erreurCle != ""); y += 88; }
                    Titre(g, "Adresse du compte", x, y, w, erreurMail); Champ(g, "mail", new RectangleF(x, y + 24, w, 46), erreurMail != ""); y += 88;
                    Titre(g, "Mot de passe du compte", x, y, w); Champ(g, "mdp", new RectangleF(x, y + 24, w - 122, 46));
                    Bouton(g, "of-voir", new RectangleF(x + w - 110, y + 25, 110, 44), champMdp.UseSystemPasswordChar ? "Afficher" : "Masquer", "verre", () => { champMdp.UseSystemPasswordChar = !champMdp.UseSystemPasswordChar; Invalidate(); }, true, 14); y += 98;
                    Bouton(g, "of-non", new RectangleF(x, y, 130, 44), "Retour", "verre", Echapper, true, 15); Bouton(g, "of-ignorer", new RectangleF(x + 142, y, 130, 44), "Ignorer", "verre", passer, true, 15);
                    Bouton(g, "of-oui", new RectangleF(x + 284, y, w - 284, 44), "Continuer", "accent", valider, true, 15);
                }
            });
            ChampActif(avecCle ? "cle" : "mail");
        }

        void FeuilleRecap()
        {
            var ajout = cle.Logiciels.Where(l => !l.Present && rep.Apps.Contains(l.Num) && l.SurCle && (l.Type != "bitdefender" || (LienDuProfil != "" && poste.AutreAntivirus == ""))).Select(l => l.Nom).ToList();
            // Coche mais impossible pour ce profil : retire, pour que le rapport ne le reclame pas
            foreach (var l in cle.Logiciels) if (!l.Present && !ajout.Contains(l.Nom)) rep.Apps.Remove(l.Num);
            if (rep.Office != "AUCUNE") ajout.Insert(0, (rep.Office == "365" ? "Microsoft 365" : rep.Office == "2021" ? "Office 2021" : "LibreOffice") + (rep.Office != "LIBRE" && rep.Compte365 != "" ? " (compte saisi)" : ""));
            if (!poste.AnyDesk) ajout.Add("AnyDesk"); if (!rep.Particulier) ajout.Add("Aide MCIE");
            double besoin = Copie.Lister(cle, rep).Sum(f => (double)f.Octets) / 1e9 + Poste.Place;
            if (poste.Libre < besoin) { Message("Pas assez de place", string.Format("Avec ces choix, il faut {0:0} Go libres sur C:, il y en a {1:0}. Choisissez « Aucune » en bureautique, ou libérez de la place.", Math.Ceiling(besoin), poste.Libre), "Retour", null); return; }
            var lignes = new List<string[]>
            {
                new[] { "PC", poste.Nom + "   ·   " + (rep.Particulier ? "Particulier" : rep.Profil == "CONTRAT" ? "Contrat" : "Pro") + (!rep.Particulier && rep.Secours && !poste.SessionSecours && cle.MotSecours != "" ? "   ·   avec la session " + cle.CompteSecours : "") },
                new[] { "Windows", poste.Windows + "  →  Windows 11 " + poste.NomEdition },
                new[] { "À installer", string.Join(", ", ajout) }
            };
            if (rep.Glpi) lignes.Add(new[] { "GLPI", rep.NomEntreprise });
            lignes.Add(new[] { "Fond d'écran", poste.FondClient ? "Gardé (" + poste.Fond + ")" : poste.Fond == "MCIE" ? "Celui de MCIE, déjà en place" : "Fond de Windows, remplacé par celui de MCIE" });
            lignes.Add(new[] { "Gardé", "Fichiers, logiciels, comptes, réseau et lecteurs réseau" });
            var notes = new List<string>(poste.ASavoir); notes.Add("Vérifiez que le client a une sauvegarde, et fermez ses documents : le PC redémarrera tout seul.");
            // Une ligne trop longue (beaucoup de logiciels) passe sur plusieurs lignes
            Font police = verre.Police("normal", 13), forte = verre.Police("gras", 14); Func<Graphics, string, float> hauteur = (g, t) => Math.Max(26, verre.Mesure(g, t, forte, 456).Height + 4) + 8;
            float haut; using (var g = CreateGraphics()) { g.ScaleTransform(e, e); haut = notes.Sum(n => verre.Mesure(g, n, police, 566).Height + 8) + lignes.Sum(l => hauteur(g, l[1])); }
            Ouvrir(new Feuille
            {
                Largeur = 640, Hauteur = 176 + haut, Entree = null,
                Dessin = (g, r) =>
                {
                    float x = r.X + 30, w = r.Width - 60, y = r.Y + 74;
                    verre.Texte(g, "Tout est bon ?", verre.Police("gras", 21), Teintes.Texte, new RectangleF(x, r.Y + 24, w, 30));
                    foreach (var l in lignes) { verre.Texte(g, l[0], verre.Police("normal", 14), Teintes.Tiers, new RectangleF(x, y, 120, 26), -1, 0); float h = hauteur(g, l[1]); verre.Texte(g, l[1], forte, Teintes.Texte, new RectangleF(x + 124, h > 34 ? y + 2 : y, w - 124, h - 8), -1, h > 34 ? -1 : 0, h > 34); y += h; }
                    y += 6;
                    foreach (var n in notes) { float h = verre.Mesure(g, n, police, 566).Height; using (var b = new SolidBrush(Teintes.Orange)) g.FillEllipse(b, x + 1, y + 6, 5, 5); verre.Texte(g, n, police, Teintes.Orange, new RectangleF(x + 14, y, 566, h + 3), -1, -1, true); y += h + 8; }
                    Bouton(g, "rec-non", new RectangleF(x, r.Bottom - 72, 160, 46), "Retour", "verre", Echapper, true, 15);
                    Bouton(g, "rec-oui", new RectangleF(x + 172, r.Bottom - 72, w - 172, 46), "Passer à Windows 11", "accent", Lancer, true, 16);
                }
            });
        }

        // ------------------------------------------------------------------ Avancement
        static readonly string[] Etapes = { "Copie sur le PC", "Retrait de la clé", "Préparation de Windows 11", "Redémarrage", "Installation de Windows 11", "Logiciels et mises à jour" };
        int etape, compte = 60; bool attendre; volatile bool arret; double fraction; string detail = "", echec = ""; volatile string etat = "encours";     // encours, pret, erreur
        double Pct { get { return etape == 0 ? 25 * fraction : etape == 1 ? 25 : etape == 2 ? 25 + 74 * fraction : 100; } }

        void Lancer()
        {
            arret = false; etat = "encours"; etape = 0; fraction = 0; detail = ""; Aller("avance"); try { SetThreadExecutionState(0x80000001); } catch { }
            Fil(() =>
            {
                try
                {
                    Copie.Faire(cle, poste, rep, (f, t) => Ici(() => { fraction = f; detail = t; Invalidate(); }), () => arret);
                    if (arret) throw new OperationCanceledException();
                    // La suite tourne depuis C: pour que la cle puisse etre retiree
                    Process.Start(new ProcessStartInfo(Environment.GetEnvironmentVariable("MCIE_SUITE_TEST") ?? Lieux.Programme, "/suite \"" + racine.TrimEnd('\\') + "\"") { UseShellExecute = false, WorkingDirectory = Lieux.C });
                    Ici(() => { etat = "relais"; Close(); });
                }
                catch (OperationCanceledException) { Nettoyer(); Ici(() => { etat = "arrete"; Aller("questions"); }); }
                catch (Exception x) { Lieux.Journal("Copie : " + x); Nettoyer(); Ici(() => Echec(x is IOException || x is UnauthorizedAccessException ? "La copie de la clé a échoué : " + x.Message : x.Message)); }
            });
        }
        // Rien n'a ete change dans Windows : les fichiers copies sont retires, le journal reste
        void Nettoyer()
        {
            try { Lieux.Effacer(Lieux.Sources); } catch { }
            try { if (File.Exists(Path.Combine(Lieux.Mcie, "Scripts", "MiseANiveau.ps1"))) Lieux.Script("Annuler"); } catch { }
            foreach (var f in new[] { "config.ini", "answers.ini", "compte.bin" }) try { File.Delete(Path.Combine(Lieux.Mcie, f)); } catch { }
        }
        void Echec(string raison) { echec = raison; etat = "erreur"; try { SetThreadExecutionState(0x80000000); } catch { } Animer(); Invalidate(); }

        void Suite()
        {
            try
            {
                try { SetThreadExecutionState(0x80000001); } catch { }
                // Sans retirer la cle, le PC demarrerait dessus au lieu de continuer
                while (Directory.Exists(Path.Combine(cleARetirer + Path.DirectorySeparatorChar, "MCIE"))) { if (arret) { Nettoyer(); Ici(() => { etat = "arrete"; Close(); }); return; } Thread.Sleep(700); }
                Ici(() => { etape = 2; fraction = 0; detail = "Relevé des réglages du client"; Invalidate(); });
                if (Lieux.Script("Avant") != 0) throw new Exception("La préparation a échoué. Détail : C:\\MCIE\\Logs\\mcie.log");
                Lieux.Etape("Préparation de Windows 11"); Ici(() => detail = "C'est l'étape la plus longue. Le PC reste utilisable, mais mieux vaut ne rien ouvrir."); double montre = -1;
                var raison = Installateur.Faire(f => { if (f - montre < .005) return; montre = f; Ici(() => { fraction = f; Invalidate(); }); });
                if (raison != null) { Nettoyer(); Ici(() => Echec(raison)); return; }
                Lieux.Etape("Installation de Windows 11"); Ici(() => { etape = 3; etat = "pret"; Animer(); Invalidate(); });
                while (compte > 0) { Thread.Sleep(1000); if (!attendre) Ici(() => { compte--; Invalidate(); }); }
                Installateur.Redemarrer();
            }
            catch (Exception x) { Lieux.Journal("Migration : " + x); Nettoyer(); Ici(() => Echec(x.Message)); }
        }

        void PageAvance(Graphics g)
        {
            var r = new RectangleF(28, 126, 606, 524); var d = new RectangleF(652, 126, 300, 524); float x = r.X + 36, w = r.Width - 72;
            verre.Plaque(g, r, 32, Color.Transparent, 104, true);
            zoneBarre = RectangleF.Empty; bool ko = etat == "erreur", pret = etat == "pret", retrait = etape == 1 && !ko;
            if (ko || pret || retrait)
            {
                var teinte = ko ? Teintes.Rouge : pret ? Teintes.Vert : Teintes.Bleu; var rond = new RectangleF(x, r.Y + 60, 84, 84);
                using (var b = new SolidBrush(Teintes.A(50, teinte))) g.FillEllipse(b, rond); using (var b = new SolidBrush(teinte)) g.FillEllipse(b, Verre.Reduit(rond, 9)); verre.Bord(g, Verre.Reduit(rond, 9), 60, .9f);
                Verre.Symbole(g, ko ? "attention" : pret ? "ok" : "cle", Verre.Reduit(rond, 25), Color.White, 4f);
                verre.Texte(g, ko ? "La mise à niveau n'a pas démarré" : pret ? "Prêt à redémarrer" : "Retirez la clé USB", verre.Police("gras", 28), Color.White, new RectangleF(x, r.Y + 176, w, 40));
                verre.Texte(g, ko ? echec + "\n\nRien n'a été modifié : Windows 10 et les données du client sont intacts." : pret ? "Windows 11 s'installe pendant le redémarrage : l'écran affiche un pourcentage et le PC redémarre plusieurs fois. Ensuite, ouvrez la session « " + SessionSuite() + " » : les logiciels et les mises à jour se font tout seuls."
                    : "Tout est copié sur le PC. La suite démarre dès que la clé est retirée, elle peut déjà servir ailleurs.", verre.Police("normal", 15), Teintes.Second, new RectangleF(x, r.Y + 224, w, 170), -1, -1, true);
                if (pret)
                {
                    verre.Texte(g, attendre ? "Redémarrage en attente." : "Redémarrage dans " + compte + " s", verre.Police("gras", 15), Teintes.Orange, new RectangleF(x, r.Bottom - 122, w, 24));
                    Bouton(g, "attendre", new RectangleF(r.Right - 36 - 230 - 12 - 130, r.Bottom - 72, 130, 44), "Attendre", "verre", () => { attendre = true; Invalidate(); }, !attendre, 15);
                    Bouton(g, "redemarrer", new RectangleF(r.Right - 36 - 230, r.Bottom - 72, 230, 44), "Redémarrer maintenant", "accent", () => { attendre = true; compte = 0; }, true, 15);
                }
                else if (ko)
                {
                    var j = Path.Combine(Lieux.Logs, "mise-a-niveau.log");
                    if (File.Exists(j)) Bouton(g, "journal", new RectangleF(r.Right - 36 - 130 - 12 - 160, r.Bottom - 72, 160, 44), "Voir le journal", "verre", () => { try { Process.Start(j); } catch { } }, true, 14);
                    Bouton(g, "fini", new RectangleF(r.Right - 36 - 130, r.Bottom - 72, 130, 44), "Fermer", "accent", Close, true, 15);
                }
                else Bouton(g, "arreter", new RectangleF(r.Right - 36 - 130, r.Bottom - 72, 130, 42), "Annuler", "verre", Arreter, !arret);
            }
            else
            {
                var n = ((int)Pct).ToString(); var fin = verre.Police("fin", 118);
                verre.Texte(g, "Avant le redémarrage", verre.Police("gras", 17), Teintes.Second, new RectangleF(x, r.Y + 32, w, 26));
                verre.Texte(g, n, fin, Color.White, new RectangleF(x - 6, r.Y + 54, 300, 170)); verre.Texte(g, "%", verre.Police("fin", 44), Teintes.Second, new RectangleF(x + verre.Mesure(g, n, fin, 400).Width + 4, r.Y + 84, 80, 60));
                verre.Barre(g, new RectangleF(x, r.Y + 212, w, 22), (float)(Pct / 100), chrono.Elapsed.TotalSeconds);
                zoneBarre = new RectangleF(x - 4, r.Y + 206, w + 8, 34);
                verre.Texte(g, Etapes[etape], verre.Police("gras", 20), Teintes.Texte, new RectangleF(x, r.Y + 262, w, 30));
                verre.Texte(g, arret ? "Arrêt en cours…" : detail, verre.Police("normal", 14.5f), Teintes.Second, new RectangleF(x, r.Y + 298, w, 44), -1, -1, true);
                verre.Texte(g, etape == 0 ? "Ne retirez pas encore la clé USB." : "N'éteignez pas le PC.", verre.Police("normal", 13), Teintes.Orange, new RectangleF(x, r.Bottom - 70, 330, 44), -1, 0);
                if (etape == 0) Bouton(g, "arreter", new RectangleF(r.Right - 36 - 130, r.Bottom - 72, 130, 42), "Annuler", "verre", Arreter, !arret);
            }
            zoneRoue = verre.Etapes(g, d, Etapes, Etapes.Select((q, i) => i < etape ? 2 : i > etape ? 0 : ko ? 3 : 1).ToArray(), chrono.Elapsed.TotalSeconds);
            if (etat == "encours") Animer();
        }
        string session; string SessionSuite() { return session ?? (session = Cle.Val(Cle.Lire(Path.Combine(Lieux.Mcie, "answers.ini")), "UTILISATEUR")); }
        void Arreter() { Message("Arrêter ?", "Rien n'a encore été modifié dans Windows. Les fichiers copiés sur le PC seront retirés.", "Continuer", null, "Tout arrêter", () => arret = true, "accent", true); }
        protected override void OnFormClosing(FormClosingEventArgs a)
        {
            // Pendant l'installateur de Microsoft, la fenetre reste : elle donne le resultat et redemarre le PC
            if (a.CloseReason == CloseReason.UserClosing && page == "avance" && (etat == "encours" || etat == "pret"))
            {
                a.Cancel = true;
                if (etape < 2) Arreter(); else Message(etat == "pret" ? "Il reste à redémarrer" : "Préparation en cours", etat == "pret" ? "Windows 11 s'installera au prochain redémarrage du PC." : "Laissez cette fenêtre ouverte : elle prépare Windows 11. Vous pouvez la réduire.", "D'accord", null);
            }
            base.OnFormClosing(a);
        }
    }
}
