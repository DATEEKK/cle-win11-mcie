// Le transfert lui-meme : inventaire, place libre, puis copie en fusionnant avec ce qui est deja sur ce PC.
// Regles :
//  - un fichier absent du nouveau PC est copie, avec ses dates ;
//  - le meme fichier deja present (meme taille, meme date a 2 s pres) n'est pas recopie : doublon ;
//  - un fichier different du meme nom suit le choix du technicien : garder les deux (« nom (ancien PC).ext »), garder le plus recent, ou ne pas copier ;
//  - les donnees de logiciels (Chrome, Firefox) remplacent celles du nouveau PC, d'abord mises de cote (« … avant-transfert ») ; sinon on n'y touche pas ;
//  - chaque fichier est ecrit sous un nom provisoire puis renomme : un arret ou une coupure ne laisse jamais un fichier a moitie copie.
// Tout est note dans le journal, et le resultat dans le fichier de statut lu par le rapport de fin d'installation (Verify.ps1).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

namespace Mcie
{
    enum Conflit { LesDeux = 0, PlusRecent = 1, Passer = 2 }

    class Transfert
    {
        // Jumeau : l'ancien PC a deux fichiers differents pour le meme endroit (Documents et OneDrive\Documents) : toujours garder les deux
        class Tache { public string De, Vers; public Entree Info; public bool Remplacer, Jumeau; public Source Source; }
        static bool Pareils(Entree a, Entree b) { return !a.Dossier && a.Taille == b.Taille && Math.Abs(a.Ecrit - b.Ecrit) <= 2 * 10000000L; }

        public volatile bool Arret;
        public string Phase = "inventaire";            // inventaire, place, copie, fin
        public long Total, Fait; public int NbTotal, NbFait;
        public int Copies, Doublons, Renommes, Remplaces, Gardes, Nuage, Erreurs;
        public long Copie;                              // octets reellement ecrits
        public string EnCours = "", Statut = "", Message = "";
        public readonly List<string> PremieresErreurs = new List<string>();
        public readonly List<string> MisDeCote = new List<string>();
        public readonly List<string> PstCopies = new List<string>();
        public long Manque;                             // place manquante sur le disque du PC
        readonly List<Element> elements; readonly Conflit regle; readonly string journal;
        readonly string ancien, ici;
        readonly HashSet<Source> laissees = new HashSet<Source>();    // logiciels de ce PC impossibles a mettre de cote : pas touches
        StreamWriter log; readonly object verrou = new object();

        public Transfert(List<Element> choisis, Conflit regle, string ancien, string ici, string journal)
        {
            elements = choisis; this.regle = regle; this.ancien = ancien; this.ici = ici; this.journal = journal;
        }
        public string Journal { get { return journal; } }

        void Noter(string t) { lock (verrou) { try { if (log != null) { log.WriteLine(DateTime.Now.ToString("HH:mm:ss") + "  " + t); } } catch { } } }
        void Echec(string chemin, Exception x)
        {
            Erreurs++;
            var w = x as System.ComponentModel.Win32Exception;
            var m = w != null && w.NativeErrorCode == 5 ? "accès refusé" : w != null && w.NativeErrorCode == 32 ? "fichier ouvert par un autre programme" : w != null && w.NativeErrorCode == 112 ? "disque du PC plein" : w != null && (w.NativeErrorCode == 23 || w.NativeErrorCode == 1117) ? "secteur illisible sur l'ancien disque" : x.Message;
            Noter("ERREUR    " + chemin + " : " + m + (w != null ? " (code " + w.NativeErrorCode + ")" : ""));
            lock (PremieresErreurs) if (PremieresErreurs.Count < 30) PremieresErreurs.Add(chemin + " : " + m);
        }

        public void Executer()
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(journal));
                log = new StreamWriter(journal, true, new UTF8Encoding(true)) { AutoFlush = true };
            }
            catch { log = null; }
            Noter("=== Transfert de données MCIE " + System.Reflection.Assembly.GetExecutingAssembly().GetName().Version.ToString(3) + " sur " + Environment.MachineName);
            Noter("Ancien profil : " + ancien + "   ->   nouveau profil : " + ici);
            Noter("Éléments : " + string.Join(", ", elements.Select(e => e.Nom)) + "   ·   fichier déjà présent et différent : " + new[] { "garder les deux", "garder le plus récent", "ne pas copier" }[(int)regle]);
            try { Faire(); }
            catch (Exception x) { Statut = "ERREURS"; Message = x.Message; Noter("ARRET     " + x); }
            Noter(string.Format("=== Fin : {0}. {1} copiés ({2}), {3} déjà présents, {4} renommés « (ancien PC) », {5} remplacés, {6} gardés tels quels sur ce PC, {7} restés dans le nuage, {8} erreurs",
                Statut, Copies, Fs.Taille(Copie), Doublons, Renommes, Remplaces, Gardes, Nuage, Erreurs));
            lock (verrou) { try { if (log != null) log.Dispose(); } catch { } log = null; }
            Phase = "fin";
        }

        void Faire()
        {
            // 1. Inventaire : tout ce qui sera copie, sans doublon de destination (un PST du dossier Documents est aussi dans « Outlook »)
            var taches = new List<Tache>(); var dossiers = new List<string>(); var vus = new Dictionary<string, Tache>(StringComparer.OrdinalIgnoreCase);
            var logiciels = new List<Source>();
            foreach (var e in elements)
                foreach (var s in e.Sources)
                {
                    if (Arret) break;
                    if (s.Fichier)
                    {
                        var i = Fs.Lire(s.De); if (i == null || vus.ContainsKey(s.Vers)) continue;
                        var seul = new Tache { De = s.De, Vers = s.Vers, Info = i, Remplacer = s.Remplacer, Source = s };
                        vus.Add(s.Vers, seul); taches.Add(seul); Total += i.Taille; NbTotal++;
                        if (e.Id == "outlook") PstCopies.Add(s.Vers);
                        continue;
                    }
                    if (s.Sauvegarder && Fs.Existe(s.Vers)) logiciels.Add(s);
                    dossiers.Add(s.Vers);
                    var src = s;
                    Analyse.Parcourir(s, "", (rel, x) =>
                    {
                        if (x.Nuage) { Nuage++; return; }
                        var v = Path.Combine(src.Vers, rel); Tache deja; bool jumeau = vus.TryGetValue(v, out deja);
                        if (jumeau && Pareils(deja.Info, x)) return;
                        var tache = new Tache { De = Path.Combine(src.De, rel), Vers = v, Info = x, Remplacer = src.Remplacer, Jumeau = jumeau, Source = src };
                        if (!jumeau) vus.Add(v, tache);
                        taches.Add(tache); Total += x.Taille; NbTotal++;
                        if (x.Nom.EndsWith(".pst", StringComparison.OrdinalIgnoreCase)) PstCopies.Add(v);
                        EnCours = Path.Combine(src.De, rel);
                    }, (rel, x) => Echec(rel == "" ? src.De : Path.Combine(src.De, rel), x), () => Arret, rel => dossiers.Add(Path.Combine(src.Vers, rel)));
                }
            Noter("Inventaire : " + NbTotal + " fichiers, " + Fs.Taille(Total) + (Nuage > 0 ? ", " + Nuage + " fichiers OneDrive restés en ligne (rien à copier sur ce disque)" : ""));
            if (Arret) { Statut = "ANNULE"; return; }

            // 2. Place libre sur le disque du PC (avec une marge de 2 Go pour Windows)
            Phase = "place";
            long libre = Fs.Libre(ici);
            if (libre >= 0 && Total + (2L << 30) > libre)
            {
                Manque = Total + (2L << 30) - libre;
                Statut = "ERREURS"; Message = "Pas assez de place sur ce PC : il faut " + Fs.Taille(Total) + ", il reste " + Fs.Taille(libre) + ". Décochez des dossiers.";
                Noter("ARRET     " + Message); return;
            }

            // 3. Logiciels : leurs donnees du nouveau PC sont mises de cote, puis remplacees
            Fermer(elements.Select(e => e.Id));
            foreach (var s in logiciels)
            {
                // Transfert interrompu puis relance : ce qui est deja copie est identique, rien a remettre de cote. Des que le client s'en est servi
                // (un fichier different), ses donnees sont mises de cote a nouveau : jamais remplacees sans copie.
                if (Fs.Existe(s.Vers.TrimEnd('\\', '/') + " avant-transfert") && !taches.Any(t => { if (t.Source != s) return false; var la = Fs.Lire(t.Vers); return la != null && !Pareils(la, t.Info); })) continue;
                var d = s.Vers.TrimEnd('\\', '/') + " avant-transfert"; int n = 2;
                while (Fs.Existe(d)) d = s.Vers.TrimEnd('\\', '/') + " avant-transfert " + n++;
                try { Fs.Deplacer(s.Vers, d, false); MisDeCote.Add(d); Noter("MIS DE CÔTÉ " + s.Vers + " -> " + d); }
                catch (Exception x)
                {
                    // Pas de copie de sauvegarde, donc on n'y touche pas
                    Echec(s.Vers, x); laissees.Add(s); taches.RemoveAll(t => t.Source == s);
                    Noter("LAISSÉ    " + s.Vers + " : impossible à mettre de côté, ses données restent celles de ce PC");
                }
            }
            Total = taches.Sum(t => t.Info.Taille); NbTotal = taches.Count;

            // 4. Copie
            Phase = "copie";
            foreach (var d in dossiers) { if (Arret) break; try { Fs.CreerDossier(d); } catch (Exception x) { Echec(d, x); } }
            var tampon = new byte[1 << 20];
            foreach (var t in taches)
            {
                if (Arret) break;
                EnCours = t.De;
                try { Un(t, tampon); }
                catch (OperationCanceledException) { break; }
                catch (Exception x) { Echec(t.De, x); }
                NbFait++;
            }
            if (Arret) { Statut = "ANNULE"; Noter("ARRET     demandé par le technicien"); return; }
            foreach (var e in elements.Where(x => x.Id == "chrome")) ProfilsChrome(e);
            Statut = Erreurs > 0 ? "ERREURS" : "FAIT";
        }

        // Un fichier. Fait avance meme quand il n'y a rien a copier : la barre suit tout l'inventaire
        static readonly int Lent = int.Parse("0" + Environment.GetEnvironmentVariable("MCIE_TRANSFERT_LENT"));   // essais : pause par fichier, en ms
        void Un(Tache t, byte[] tampon)
        {
            if (Lent > 0) Thread.Sleep(Lent);
            var i = Fs.Lire(t.Vers); var vers = t.Vers; bool remplacer = false;
            if (i != null)
            {
                bool pareil = Pareils(i, t.Info);
                if (pareil) { Doublons++; Fait += t.Info.Taille; return; }
                if (t.Remplacer && !i.Dossier) remplacer = true;
                else if (regle == Conflit.Passer && !i.Dossier && !t.Jumeau) { Gardes++; Fait += t.Info.Taille; Noter("GARDÉ     " + t.Vers + " (celui de ce PC est différent)"); return; }
                else if (regle == Conflit.PlusRecent && !i.Dossier && !t.Jumeau)
                {
                    if (t.Info.Ecrit <= i.Ecrit + 2 * 10000000L) { Gardes++; Fait += t.Info.Taille; Noter("GARDÉ     " + t.Vers + " (celui de ce PC est plus récent)"); return; }
                    remplacer = true;
                }
                else
                {
                    // garder les deux : « nom (ancien PC).ext », puis « (ancien PC 2) »... ; deja copie lors d'un transfert precedent : doublon
                    var dir = Fs.Parent(t.Vers); var nom = Path.GetFileNameWithoutExtension(t.Vers); var ext = Path.GetExtension(t.Vers);
                    for (int n = 1; ; n++)
                    {
                        vers = Path.Combine(dir, nom + (n == 1 ? " (ancien PC)" : " (ancien PC " + n + ")") + ext);
                        var j = Fs.Lire(vers); if (j == null) break;
                        if (Pareils(j, t.Info)) { Doublons++; Fait += t.Info.Taille; return; }
                    }
                    Renommes++;
                    Noter("RENOMMÉ   " + t.Vers + " existe déjà : copié en " + Path.GetFileName(vers));
                }
            }
            var tmp = vers + ".mcie-tmp"; long avant = Fait;
            try
            {
                Fs.CreerDossier(Fs.Parent(vers));
                using (var l = Fs.Lecture(t.De))
                using (var e = Fs.Ecriture(tmp))
                {
                    int n;
                    while ((n = l.Read(tampon, 0, tampon.Length)) > 0)
                    {
                        if (Arret) throw new OperationCanceledException();
                        e.Write(tampon, 0, n); Fait += n; Copie += n;
                    }
                    Fs.Dates(e, tmp, t.Info.Cree, t.Info.Ecrit);
                }
                Fs.DatesApres(tmp, t.Info.Cree, t.Info.Ecrit);
                var ecrit = Fs.Lire(tmp);
                if (ecrit == null || ecrit.Taille != t.Info.Taille) throw new IOException("taille copiée différente (" + (ecrit == null ? 0 : ecrit.Taille) + " au lieu de " + t.Info.Taille + " octets)");
                Fs.Deplacer(tmp, vers, remplacer);
                uint garder = t.Info.Attributs & (1 | 2 | 0x20 | 0x2000);    // lecture seule, cache, archive, non indexe
                if ((garder & 3) != 0) Fs.Attributs(vers, garder);
                if (remplacer) Remplaces++; else Copies++;
                if (remplacer) Noter("REMPLACÉ  " + vers);
            }
            catch (OperationCanceledException) { Fs.Effacer(tmp); Fait = avant + t.Info.Taille; throw; }
            catch { Fs.Effacer(tmp); Fait = avant + t.Info.Taille; throw; }
            Fait = avant + t.Info.Taille;
        }

        // Navigateurs et Outlook ouverts sur ce PC : ils ecraseraient leurs fichiers a la fermeture
        static void Fermer(IEnumerable<string> ids)
        {
            var noms = new List<string>();
            foreach (var id in ids) { if (id == "chrome") noms.Add("chrome"); if (id == "firefox") noms.Add("firefox"); if (id == "outlook") noms.Add("OUTLOOK"); }
            foreach (var n in noms) foreach (var p in Process.GetProcessesByName(n)) { try { p.Kill(); p.WaitForExit(8000); } catch { } }
        }
        public static bool Ouverts(IEnumerable<string> ids)
        {
            foreach (var id in ids) { var n = id == "chrome" ? "chrome" : id == "firefox" ? "firefox" : id == "outlook" ? "OUTLOOK" : null; if (n != null && Process.GetProcessesByName(n).Length > 0) return true; }
            return false;
        }

        // Chrome ne montre que les profils notes dans « Local State » : ceux de l'ancien PC y sont ajoutes. Sa cle de chiffrement reste celle du
        // nouveau PC (celle de l'ancien ne s'ouvre qu'avec son compte Windows) : les mots de passe et cookies de l'ancien PC restent illisibles.
        void ProfilsChrome(Element e)
        {
            if (e.LocalState == null || !Fs.Existe(e.LocalState) || e.Sources.All(laissees.Contains)) return;
            try
            {
                var vieux = Analyse.LireJson(e.LocalState);
                var cache = Analyse.Chemin(vieux, "profile", "info_cache"); if (cache == null) return;
                foreach (var s in e.Sources.Where(laissees.Contains)) cache.Remove(Path.GetFileName(s.De));
                Dictionary<string, object> neuf = Fs.Existe(e.LocalStateIci) ? Analyse.LireJson(e.LocalStateIci) : null;
                if (neuf == null) { neuf = vieux; neuf.Remove("os_crypt"); }
                else
                {
                    object p; if (!neuf.TryGetValue("profile", out p) || !(p is Dictionary<string, object>)) neuf["profile"] = p = new Dictionary<string, object>();
                    var prof = (Dictionary<string, object>)p; object c;
                    if (!prof.TryGetValue("info_cache", out c) || !(c is Dictionary<string, object>)) prof["info_cache"] = c = new Dictionary<string, object>();
                    foreach (var k in cache) ((Dictionary<string, object>)c)[k.Key] = k.Value;   // nom, avatar et compte Google de chaque profil de l'ancien PC
                    object ordre; if (Analyse.Chemin(vieux, "profile") != null && Analyse.Chemin(vieux, "profile").TryGetValue("profiles_order", out ordre)) prof["profiles_order"] = ordre;
                    object dernier; if (Analyse.Chemin(vieux, "profile").TryGetValue("last_used", out dernier)) prof["last_used"] = dernier;
                }
                var texte = new JavaScriptSerializer { MaxJsonLength = int.MaxValue, RecursionLimit = 400 }.Serialize(neuf);
                var tmp = e.LocalStateIci + ".mcie-tmp";
                Fs.CreerDossier(Fs.Parent(e.LocalStateIci));
                using (var f = Fs.Ecriture(tmp)) { var b = new UTF8Encoding(false).GetBytes(texte); f.Write(b, 0, b.Length); }
                Fs.Deplacer(tmp, e.LocalStateIci, true);
                Noter("CHROME    profils ajoutés à Local State : " + string.Join(", ", cache.Keys));
            }
            catch (Exception x) { Echec(e.LocalStateIci, x); }
        }

        // Fichier de statut : lu par Verify.ps1 pour le rapport de fin d'installation (et donc GLPI). INI en UTF-8.
        public static void EcrireStatut(string fichier, string statut, string detail, Transfert t, string ancien, string ici, IEnumerable<Element> choisis)
        {
            if (string.IsNullOrEmpty(fichier)) return;
            var l = new List<string> { "STATUT=" + statut, "DATE=" + DateTime.Now.ToString("yyyy-MM-ddTHH:mm:ss"), "DETAIL=" + Une(detail) };
            if (ancien != null) l.Add("SOURCE=" + ancien);
            if (ici != null) l.Add("DESTINATION=" + ici);
            if (choisis != null) l.Add("ELEMENTS=" + string.Join(", ", choisis.Select(e => e.Nom)));
            if (t != null)
            {
                l.Add("FICHIERS=" + t.Copies + " copies, " + t.Remplaces + " remplaces, " + t.Doublons + " deja presents, " + t.Renommes + " renommes (ancien PC), " + t.Gardes + " gardes sur ce PC");
                l.Add("OCTETS=" + t.Copie); l.Add("TAILLE=" + Fs.Taille(t.Copie)); l.Add("ERREURS=" + t.Erreurs); l.Add("NUAGE=" + t.Nuage);
                l.Add("PREMIERES_ERREURS=" + Une(string.Join(" | ", t.PremieresErreurs.Take(5))));
                l.Add("PST=" + Une(string.Join(" | ", t.PstCopies.Take(10))));
                l.Add("JOURNAL=" + t.Journal);
            }
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(fichier));
                File.WriteAllLines(fichier, l, new UTF8Encoding(true));
            }
            catch { }
        }
        static string Une(string s) { return (s ?? "").Replace("\r", " ").Replace("\n", " "); }
    }
}
