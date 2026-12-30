// MCIE-Demarrage.exe : ecran du debut de l'installation, lance par MCIE\WinPE\Ask.cmd dans WinPE.
//   MCIE-Demarrage.exe questions <dossier MCIE de la cle> <dossier de sortie> <disques, ex. 0,1> <UEFI|BIOS>
//       Ecrit <sortie>\mcie-choix.txt (lu par Ask.cmd, caracteres simples) et <sortie>\mcie-reponses.ini (answers.ini du PC, UTF-8).
//       Codes : 0 installer, 2 passer aux questions en mode texte, 3 affichage impossible, 4 eteindre le PC.
//   MCIE-Demarrage.exe suivi <fichier de suivi> <UEFI|BIOS>
//       Affiche l'avancement : Ask.cmd ecrit le numero de l'etape dans le fichier, « 9 » a la fin, « F » pour fermer.
// Ce programme n'efface rien et n'installe rien : il pose les questions et affiche. Ask.cmd fait le travail.
// C, sans autre bibliotheque que kernel32, user32, gdi32 et msvcrt, toutes dans WinPE (liste.h charge celles du reseau). Construit par tools\app\construire.sh.
#include <winsock2.h>
#include "dessin.h"
#include <winioctl.h>
#include <stdio.h>
#include <wchar.h>

#define L 980
#define H 640
#define LOGO_L 540
#define LOGO_H 240

typedef struct { R4 r; int id; } Zone;
static Zone zones[64]; static int nbZones, survol = -1, focus = 0;
static HWND fen; static const BYTE *img; static volatile LONG affiche;
static double secondes(void) { static LARGE_INTEGER f, d; LARGE_INTEGER n; if (!f.QuadPart) { QueryPerformanceFrequency(&f); QueryPerformanceCounter(&d); } QueryPerformanceCounter(&n); return (double)(n.QuadPart - d.QuadPart) / f.QuadPart; }

// ------------------------------------------------------------------ Donnees
enum { F_USER = 1, F_PC, F_TAG, F_CLE, B_SECOURS, B_PRO, B_CONTRAT, B_OFFICE = 10, B_APP = 20, B_DISQUE = 40, B_INSTALLER = 60, B_ANNULER, B_EFFACER, B_ETEINDRE, B_TEXTE, B_OUI, B_ENTREPRISE, B_PS, B_IGNORER, B_RETIRER, B_CLIENT_PRO, B_RAFRAICHIR, B_TRANSFERT, B_TAG = 100 };       // les champs de texte d'abord : 1 a F_CLE
typedef struct { WCHAR t[72]; int n, curseur, max; } Champ;
static Champ champs[5] = { { {0}, 0, 0, 0 }, { {0}, 0, 0, 20 }, { {0}, 0, 0, 15 }, { {0}, 0, 0, 40 }, { {0}, 0, 0, 29 } };
static int client, office = 0, famille, feuille;      // feuille : 0 page, 1 disque a effacer, 2 eteindre, 3 entreprise (TAG GLPI), 4 cle Office 2021
static int secoursPossible, secours = 1;     // compte administrateur de secours : propose si la cle a son nom et son mot de passe, coche au depart
static int ps = 1;                           // fenetre PowerShell vide a la fin de l'installation : seulement si la case est cochee, cochee au depart
static int transfert;                        // transfert de donnees d'un ancien disque, a la fin (MCIE\Transfert\MCIE-Transfert.exe) : decoche au depart
static int cleOffice;                        // la cle USB a deja une cle Office 2021 (CLE_OFFICE2021) : rien a demander
static struct { int num; WCHAR nom[48]; int oui; } apps[12]; static int nbApps;
static struct { int num; WCHAR nom[90], taille[24]; } disques[8]; static int nbDisques, disque = -1;
static WCHAR reserves[24]; static WCHAR dossier[MAX_PATH], sortie[MAX_PATH];
enum { E_CLIENT = F_CLE + 1, NB_ERREURS };
static WCHAR erreurs[NB_ERREURS][90];       // d'abord les champs, puis le client
// Entreprises de GLPI : la liste de la cle (MCIE\GLPI\tags.txt, une ligne « TAG;Nom affiche » ou « TAG », avec « ;SANS CONTRAT » a la fin pour celles qui n'en ont pas).
// En choisir une coche « Contrat » ou « Sans contrat » a la place du technicien. Il peut passer lui-meme une entreprise sous contrat en « Sans contrat » (GLPI ne
// l'a pas encore notee ainsi), jamais l'inverse : un contrat se decide dans GLPI. Sans contrat, GLPI ne recoit que le nom du PC, son code AnyDesk et le rapport.
// Entreprise absente de la liste : le technicien doit la relire par Internet (liste.h) avant de pouvoir continuer sans elle.
typedef struct { WCHAR tag[128], nom[128], cle[260]; int sans; } Entreprise;      // cle : texte de recherche, en minuscules sans accents
static Entreprise *tags; static int nbTags, *trouves, nbTrouves, entreprise = -1, vise, defil;
static int horsListe;                        // sans entreprise de la liste : 1 absente de la liste a jour, 2 liste pas relue faute de reseau
static int majEnCours, majCode = -1, majNeuves;      // « Rafraîchir » : dernier resultat (MAJ_..., -1 pas encore demande), entreprises ajoutees
#define LIGNES_TAG 7
static int listeClients(void) { return !famille && nbTags; }
static int avecGlpi(void) { return client && entreprise >= 0; }
static void choisirClient(int c, int e1) { client = c; entreprise = e1; horsListe = 0; erreurs[E_CLIENT][0] = 0; }      // la case et l'entreprise vont toujours ensemble
static const WCHAR *offices[4] = { L"Microsoft 365", L"Office 2021", L"LibreOffice", L"Aucune" };
static const char *codesOffice[4] = { "365", "2021", "LIBRE", "AUCUN" };

static int lireLigne(FILE *f, WCHAR *l, int n)
{
    char b[2100]; if (!fgets(b, sizeof b, f)) return 0;
    b[strcspn(b, "\r\n")] = 0; char *d = b; if ((BYTE)d[0] == 0xEF && (BYTE)d[1] == 0xBB) d += 3;
    MultiByteToWideChar(CP_UTF8, 0, d, -1, l, n); l[n - 1] = 0; return 1;
}
// Minuscules, sans accents, ponctuation en espaces : « saint remy » trouve « Saint-Rémy »
static void simplifier(const WCHAR *t, WCHAR *d, int n)
{
    WCHAR b[600]; int k = FoldStringW(MAP_COMPOSITE, t, -1, b, 600), j = 0; if (!k) { wcsncpy(b, t, 599); b[599] = 0; }
    for (WCHAR *p = b; *p && j < n - 2; p++)
    {
        WCHAR c = *p; if (c >= 0x300 && c <= 0x36F) continue;
        if (c == 0x153 || c == 0x152) { d[j++] = L'o'; d[j++] = L'e'; continue; }
        c = (WCHAR)(UINT_PTR)CharLowerW((LPWSTR)(UINT_PTR)c); d[j++] = c < 128 && !((c >= L'a' && c <= L'z') || (c >= L'0' && c <= L'9')) ? L' ' : c;
    }
    d[j] = 0;
}
// « ;SANS CONTRAT » a la fin de la ligne : enleve du nom et signale
static int sansContrat(WCHAR *nom)
{
    WCHAR *p = wcsrchr(nom, L';'), *m = p; if (!p) return 0;
    do m++; while (*m == L' ');
    if (_wcsnicmp(m, L"sans contrat", 12)) return 0;
    while (p > nom && p[-1] == L' ') p--;
    *p = 0; return 1;
}
static int parNom(const void *a, const void *b) { return lstrcmpiW(((const Entreprise *)a)->nom, ((const Entreprise *)b)->nom); }
static void lireTags(const WCHAR *c)
{
    WCHAR l[1024]; FILE *f = _wfopen(c, L"rb"); if (!f) return;
    int place = 0;
    while (lireLigne(f, l, 1024))
    {
        if (l[0] == L'#') continue;
        WCHAR *q = wcschr(l, L';'); if (q) *q++ = 0;
        WCHAR *t = l; while (*t == L' ') t++; int k = lstrlenW(t); while (k && t[k - 1] == L' ') t[--k] = 0;
        if (!k || k > 127) continue;       // un TAG coupe rangerait le PC au mauvais endroit
        if (nbTags == place) { place = place ? place * 2 : 256; Entreprise *n = (Entreprise *)realloc(tags, place * sizeof *tags); if (!n) break; tags = n; }
        Entreprise *e1 = &tags[nbTags++]; memset(e1, 0, sizeof *e1); if (q) { while (*q == L' ') q++; e1->sans = sansContrat(q); } lstrcpyW(e1->tag, t); wcsncpy(e1->nom, q && *q ? q : t, 127);
        WCHAR b[260]; _snwprintf(b, 259, L"%ls %ls", e1->nom, lstrcmpW(e1->nom, e1->tag) ? e1->tag : L""); b[259] = 0; simplifier(b, e1->cle, 260);
    }
    fclose(f); if (!nbTags) return;
    qsort(tags, nbTags, sizeof *tags, parNom); if (!(trouves = (int *)calloc(nbTags, sizeof(int)))) nbTags = 0;
}
// Tous les mots tapes doivent s'y trouver ; les noms qui commencent par la recherche passent devant
static void chercher(void)
{
    WCHAR q[128], m[128]; simplifier(champs[F_TAG].t, q, 128); int n = lstrlenW(q); while (n && q[n - 1] == L' ') q[--n] = 0; WCHAR *d = q; while (*d == L' ') { d++; n--; }
    nbTrouves = 0; vise = defil = 0;
    for (int tour = 0; tour < 2; tour++) for (int i = 0; i < nbTags; i++)
    {
        int debut = !wcsncmp(tags[i].cle, d, n), ok = 1; if (debut != !tour) continue;
        lstrcpyW(m, d); for (WCHAR *p = m; ok && *p; ) { while (*p == L' ') p++; WCHAR *z = p; while (*z && *z != L' ') z++; WCHAR fin = *z; *z = 0; ok = wcsstr(tags[i].cle, p) != 0; p = fin ? z + 1 : z; }
        if (ok) trouves[nbTrouves++] = i;
    }
    if (!champs[F_TAG].n && entreprise >= 0) for (int i = 0; i < nbTrouves; i++) if (trouves[i] == entreprise) { vise = i; defil = max(0, min(i - LIGNES_TAG / 2, nbTrouves - LIGNES_TAG)); }
}
static void lireDonnees(WCHAR *listeDisques)
{
    WCHAR c[MAX_PATH], l[1024]; FILE *f;
    _snwprintf(c, MAX_PATH, L"%ls\\config.ini", dossier);
    if ((f = _wfopen(c, L"rb"))) { while (lireLigne(f, l, 1024)) { if (!_wcsnicmp(l, L"EDITION=Famille", 15)) famille = 1; if (!_wcsnicmp(l, L"COMPTE_ADMIN2=", 14)) wcsncpy(reserves, l + 14, 23); if (!_wcsnicmp(l, L"MDP_ADMIN2=", 11) && l[11] > 32) secoursPossible = 1; if (!_wcsnicmp(l, L"CLE_OFFICE2021=", 15) && l[15] > 32) cleOffice = 1; } fclose(f); }
    if (!reserves[0]) secoursPossible = 0;
    _snwprintf(c, MAX_PATH, L"%ls\\apps.txt", dossier);
    if ((f = _wfopen(c, L"rb")))
    {
        while (nbApps < 10 && lireLigne(f, l, 1024))
        {
            WCHAR *p = wcschr(l, L';'); if (!p || l[0] == L'#') continue;
            WCHAR *q = wcschr(++p, L';'); if (q) *q = 0;
            apps[nbApps].num = _wtoi(l); wcsncpy(apps[nbApps].nom, p, 47); apps[nbApps++].oui = !q || _wcsnicmp(q + 1, L"bitdefender;", 12);      // tout est coche au depart, sauf Bitdefender
        }
        fclose(f);
    }
    int sd = 0; for (WCHAR *p = listeDisques; *p && nbDisques < 8; )
    {
        while (*p && (*p < L'0' || *p > L'9')) p++;
        if (!*p) break;
        int n = (int)wcstol(p, &p, 10), i = nbDisques++; disques[i].num = n; _snwprintf(disques[i].nom, 89, L"Disque %d", n);
        _snwprintf(c, MAX_PATH, L"\\\\.\\PhysicalDrive%d", n);
        HANDLE h = CreateFileW(c, 0, FILE_SHARE_READ | FILE_SHARE_WRITE, 0, OPEN_EXISTING, 0, 0); if (h == INVALID_HANDLE_VALUE) continue;
        BYTE b[1024] = { 0 }; DWORD lu; STORAGE_PROPERTY_QUERY q = { StorageDeviceProperty, PropertyStandardQuery, { 0 } };
        if (DeviceIoControl(h, IOCTL_STORAGE_QUERY_PROPERTY, &q, sizeof q, b, sizeof b - 1, &lu, 0))
        {
            STORAGE_DEVICE_DESCRIPTOR *d = (STORAGE_DEVICE_DESCRIPTOR *)b; char m[90] = ""; 
            if (d->ProductIdOffset && d->ProductIdOffset < sizeof b) { const char *s = (char *)b + d->ProductIdOffset; while (*s == ' ') s++; strncpy(m, s, 88); int k = (int)strlen(m); while (k && m[k - 1] == ' ') m[--k] = 0; }
            if (m[0]) _snwprintf(disques[i].nom, 89, L"%hs", m);
            if (d->BusType == BusTypeSd || d->BusType == BusTypeMmc) { sd = 1; disques[i].nom[60] = 0; lstrcatW(disques[i].nom, L" (eMMC ou carte SD)"); }
        }
        DISK_GEOMETRY_EX g; 
        if (DeviceIoControl(h, IOCTL_DISK_GET_DRIVE_GEOMETRY_EX, 0, 0, &g, sizeof g, &lu, 0))
        { double go = g.DiskSize.QuadPart / 1e9; if (go >= 995) _snwprintf(disques[i].taille, 23, L"%.1f To", go / 1000); else _snwprintf(disques[i].taille, 23, L"%.0f Go", go); for (WCHAR *s = disques[i].taille; *s; s++) if (*s == L'.') *s = L','; }
        CloseHandle(h);
    }
    if (nbDisques == 1 && !sd) disque = 0;      // une carte SD oubliee dans le PC ressemble a une memoire eMMC : le technicien doit la choisir lui-meme
    if (!famille) { _snwprintf(c, MAX_PATH, L"%ls\\GLPI\\tags.txt", dossier); lireTags(c); }
}

// Memes regles que Ask.cmd
static int permis(int c, WCHAR x) { if (c == F_TAG) return 1; int an = (x >= L'0' && x <= L'9') || (x >= L'a' && x <= L'z') || (x >= L'A' && x <= L'Z'); if (c == F_CLE) return an || x == L'-'; return c == F_PC ? an || x == L'-' : an || x == L' ' || x == L'.' || x == L'-' || x == L'_'; }
static void rogner(Champ *c) { while (c->n && c->t[c->n - 1] == L' ') c->t[--c->n] = 0; int d = 0; while (c->t[d] == L' ') d++; if (d) { memmove(c->t, c->t + d, (c->n - d + 1) * sizeof(WCHAR)); c->n -= d; } if (c->curseur > c->n) c->curseur = c->n; }
static int verifier(void)
{
    static const WCHAR *pris[] = { L"administrateur", L"administrator", L"invite", L"guest", L"defaultaccount", L"defaultuser0", L"wdagutilityaccount", L"system",
                                    L"administrateurs", L"administrators", L"utilisateurs", L"users", L"invites", L"guests" };      // groupes de Windows : meme espace de noms que les comptes
    Champ *u = &champs[F_USER], *p = &champs[F_PC]; memset(erreurs, 0, sizeof erreurs); rogner(u);
    if (!u->n) lstrcpyW(erreurs[1], L"Indiquez un nom d'utilisateur.");
    else if (u->t[u->n - 1] == L'.') lstrcpyW(erreurs[1], L"Le nom ne peut pas finir par un point.");
    else { int r = reserves[0] && !_wcsicmp(u->t, reserves); for (int i = 0; i < (int)(sizeof pris / sizeof *pris); i++) r |= !_wcsicmp(u->t, pris[i]); if (r) lstrcpyW(erreurs[1], L"Ce nom est déjà pris par Windows ou MCIE."); }
    int ch = 1; for (int i = 0; i < p->n; i++) if (p->t[i] < L'0' || p->t[i] > L'9') ch = 0;
    if (!p->n) lstrcpyW(erreurs[2], L"Indiquez un nom NetBIOS.");
    else if (ch) lstrcpyW(erreurs[2], L"Ajoutez au moins une lettre.");
    else if (!_wcsicmp(p->t, u->t)) lstrcpyW(erreurs[2], L"Il doit être différent du nom d'utilisateur.");
    if (!famille && !client) lstrcpyW(erreurs[E_CLIENT], nbTags ? L"Cherchez l'entreprise." : L"Choisissez Pro ou Contrat.");
    for (int i = 1; i < NB_ERREURS; i++) if (erreurs[i][0]) return i;
    return 0;
}
// Page facultative apres « Continuer » : la cle d'Office 2021, si la cle USB n'en a pas
static int avecCle(void) { return office == 1 && !cleOffice; }
// Cle de produit : cinq groupes de cinq, les tirets se mettent tout seuls
static void grouper(Champ *c)
{
    WCHAR b[40]; int n = 0, avant = 0; for (int i = 0; i < c->n; i++) if (c->t[i] != L'-' && n < 25) { b[n++] = c->t[i]; if (i < c->curseur) avant++; }
    c->n = 0; for (int i = 0; i < n; i++) { if (i && i % 5 == 0) c->t[c->n++] = L'-'; c->t[c->n++] = b[i]; }
    c->t[c->n] = 0; c->curseur = avant + (avant ? (avant - 1) / 5 : 0);
}
static int verifierOffice(void)      // vide : ignore
{
    erreurs[F_CLE][0] = 0;
    if (avecCle() && champs[F_CLE].n && champs[F_CLE].n != 29) lstrcpyW(erreurs[F_CLE], L"Une clé a 25 lettres et chiffres.");
    return !erreurs[F_CLE][0];
}
static int ecrire(void)
{
    WCHAR c[MAX_PATH]; FILE *f; Champ *u = &champs[F_USER], *p = &champs[F_PC]; char liste[80] = "";
    for (int i = 0; i < nbApps; i++) if (apps[i].oui) sprintf(liste + strlen(liste), "%s%d", liste[0] ? " " : "", apps[i].num);
    const char *cl = client == 1 ? "PRO" : client == 2 ? "CONTRAT" : "";
    _snwprintf(c, MAX_PATH, L"%ls\\mcie-reponses.ini", sortie); if (!(f = _wfopen(c, L"wb"))) return 0;
    fprintf(f, "\xEF\xBB\xBFUTILISATEUR=%ls\r\nNOMPC=%ls\r\n", u->t, p->t); if (cl[0]) fprintf(f, "CLIENT=%s\r\n", cl); if (secoursPossible) fprintf(f, "ADMIN_SECOURS=%s\r\n", secours ? "OUI" : "NON");
    fprintf(f, "OFFICE=%s\r\nAPPS=%s\r\nPOWERSHELL=%s\r\nTRANSFERT=%s\r\n", codesOffice[office], liste, ps ? "OUI" : "NON", transfert ? "OUI" : "NON");
    if (avecCle() && champs[F_CLE].n) fprintf(f, "CLE_OFFICE2021=%ls\r\n", champs[F_CLE].t);
    if (listeClients()) fprintf(f, "GLPI=%s\r\n", avecGlpi() ? "OUI" : "NON");
    if (listeClients()) fprintf(f, "ENTREPRISE=%s\r\n", entreprise >= 0 ? "LISTE" : horsListe == 1 ? "ABSENTE" : "NON_VERIFIEE");      // pour le rapport de fin
    if (avecGlpi()) { char t[512]; WideCharToMultiByte(CP_UTF8, 0, tags[entreprise].tag, -1, t, sizeof t, 0, 0); fprintf(f, "GLPI_TAG=%s\r\n", t); }      // accents compris
    int ok = !ferror(f); fclose(f);
    _snwprintf(c, MAX_PATH, L"%ls\\mcie-choix.txt", sortie); if (!(f = _wfopen(c, L"wb"))) return 0;
    fprintf(f, "USERNAME_MCIE=%ls\r\nPC_MCIE=%ls\r\nCLIENT=%s\r\nOFFICE=%s\r\nAPPS_MCIE=%s\r\nCIBLE=%d\r\nGLPI=%s\r\n", u->t, p->t, cl, codesOffice[office], liste, disques[disque].num, avecGlpi() ? "OUI" : "NON");
    ok &= !ferror(f); fclose(f); return ok;
}

#include "liste.h"

// ------------------------------------------------------------------ Elements
static void zone(int id, R4 r) { if (nbZones < 64) { zones[nbZones].r = r; zones[nbZones++].id = id; } }
static void cadreFocus(int id, R4 r, float rayon) { if (focus == id) contour(r4(r.x - 3, r.y - 3, r.w + 6, r.h + 6), rayon + 3, COUL(120, 190, 255), .9f, 2); }
static void bouton(int id, R4 r, const WCHAR *t, char style, int actif, float taille)     // a accent, r rouge, v verre
{
    DWORD encre = TEXTE; int s = survol == id;
    if (actif) zone(id, r);
    if (!actif) { remplir(r, r.h / 2, BLANC, BLANC, .1f, .1f); encre = TIERS; }
    else if (style == 'v') { remplir(r, r.h / 2, BLANC, BLANC, s ? .22f : .12f, s ? .22f : .12f); bord(r, r.h / 2, .62f); }
    else
    {
        if (style == 'a') remplir(r, r.h / 2, s ? COUL(140, 192, 255) : COUL(105, 172, 255), COUL(24, 124, 255), 1, 1); else remplir(r, r.h / 2, s ? COUL(250, 150, 150) : COUL(244, 122, 124), COUL(236, 58, 62), 1, 1);
        remplir(r4(r.x + 3, r.y + 1.5f, r.w - 6, r.h / 2), r.h / 4, BLANC, BLANC, .27f, .02f); bord(r, r.h / 2, .7f);
    }
    if (actif) cadreFocus(id, r, r.h / 2);
    texte(t, r4(r.x + 8, r.y - 1, r.w - 16, r.h), 'g', taille, encre, 0, 0);
}
static void titre(const WCHAR *t, float x, float y, const WCHAR *err, float l)
{
    texte(t, r4(x + 2, y, l, 20), 'g', 13, err && err[0] ? ROSE : SECOND, -1, 0);
    if (err && err[0]) texte(err, r4(x + 2, y, l - 4, 20), 'n', 12.5f, ROSE, 1, 0);
}
static void champ(int id, R4 r)
{
    Champ *c = &champs[id]; WCHAR t[72]; lstrcpyW(t, c->t); zone(id, r);
    remplir(r, 15, CHAMP, CHAMP, 1, 1); bord(r, 15, .5f);
    if (erreurs[id][0]) contour(r, 15, ROUGE, 1, 1.8f); else if (focus == id) contour(r, 15, COUL(90, 170, 255), .9f, 1.8f);
    if (!c->n && (focus != id || id == F_TAG)) texte(id == F_TAG ? L"Rechercher une entreprise" : id == F_USER ? L"Ex. : Jean Dupont" : id == F_CLE ? L"XXXXX-XXXXX-XXXXX-XXXXX-XXXXX" : L"Ex. : PC-ACCUEIL", r4(r.x + 16, r.y - 1, r.w - 32, r.h), 'n', 15.5f, COUL(104, 116, 146), -1, 0);
    texte(t, r4(r.x + 16, r.y - 1, r.w - 32, r.h), 'n', 15.5f, BLANC, -1, 0);
    if (focus == id && (!feuille || id >= F_TAG) && fmod(secondes(), 1.06) < .6) { float x = r.x + 16 + mesure(t, c->curseur, 'n', 15.5f); if (x < r.x + r.w - 12) trait(x + .5f, r.y + 13, x + .5f, r.y + r.h - 13, BLANC, 1.4f); }
}
// CONTRAT en violet comme dans GLPI, rien d'autre n'a cette couleur ici ; SANS CONTRAT en gris. Rend la largeur prise, bord droit en x
#define VIOLET1 COUL(122, 80, 222)
#define VIOLET2 COUL(74, 47, 159)
static float pastille(float x, float milieu, float taille, int contrat)
{
    const WCHAR *t = contrat ? L"CONTRAT" : L"SANS CONTRAT"; float l = mesure(t, -1, 'g', taille) + taille * 1.7f, h = taille * 1.95f; R4 r = r4(x - l, milieu - h / 2, l, h);
    if (contrat) { remplir(r, h * .36f, VIOLET1, VIOLET2, 1, 1); bord(r, h * .36f, .6f); } else { remplir(r, h * .36f, COUL(28, 34, 58), COUL(28, 34, 58), .75f, .75f); contour(r, h * .36f, SECOND, .8f, 1.2f); }
    texte(t, r4(r.x - 4, r.y - .5f, r.w + 8, r.h), 'g', taille, TEXTE, 0, 0);
    return l;
}
// Carte a cocher ou a choisir
static void tuile(int id, R4 r, const WCHAR *t, int oui, int rond)
{
    int s = survol == id; zone(id, r);
    if (oui && id == B_CONTRAT) remplir(r, 15, VIOLET1, VIOLET2, .95f, .95f); else if (oui) remplir(r, 15, COUL(64, 146, 255), COUL(30, 110, 240), .55f, .45f); else remplir(r, 15, BLANC, BLANC, s ? .17f : .09f, s ? .17f : .09f);
    bord(r, 15, oui ? .7f : .4f); cadreFocus(id, r, 15);
    R4 o = r4(r.x + 14, r.y + (r.h - 20) / 2, 20, 20);
    if (oui) { remplir(o, rond ? 10 : 6, BLANC, BLANC, 1, 1); if (rond) { DWORD p = id == B_CONTRAT ? VIOLET2 : COUL(30, 110, 240); remplir(r4(o.x + 6, o.y + 6, 8, 8), 4, p, p, 1, 1); } else coche(r4(o.x + 3, o.y + 3, 14, 14), COUL(30, 110, 240), 2.4f); }
    else contour(r4(o.x + 1, o.y + 1, 18, 18), rond ? 9 : 5, BLANC, .4f, 1.6f);
    texte(t, r4(r.x + 44, r.y - 1, r.w - 50, r.h), 'g', 14.5f, oui ? TEXTE : SECOND, -1, 0);
}

// ------------------------------------------------------------------ Pages
static void decor(void)
{
    copier(&toile, &fond); logo(24, 14, 66, img, LOGO_L, LOGO_H);
}
// L'entreprise : un champ a chercher ; une fois choisie, son nom et CONTRAT, et une croix pour l'enlever
static const WCHAR *nomClient(void) { return entreprise >= 0 ? tags[entreprise].nom : horsListe == 1 ? L"Pas dans GLPI" : horsListe ? L"Pas vérifiée dans GLPI" : client == 1 ? L"Pro" : L"Sans entreprise ni GLPI"; }
static void loupe(float x, float y, DWORD c) { contour(r4(x, y, 13, 13), 6.5f, c, 1, 1.8f); trait(x + 11.2f, y + 11.2f, x + 16, y + 16, c, 1.9f); }
static void entrepriseChoisie(R4 c)
{
    int s = survol == B_ENTREPRISE, oui = entreprise >= 0 || horsListe, contrat = client == 2; float d = c.x + c.w; zone(B_ENTREPRISE, c);
    remplir(c, 15, CHAMP, CHAMP, 1, 1); bord(c, 15, s ? .8f : .5f); if (oui) contour(c, 15, contrat ? COUL(150, 116, 240) : SECOND, .9f, 1.8f); cadreFocus(B_ENTREPRISE, c, 15);
    if (!oui) { loupe(c.x + 17, c.y + 14.5f, SECOND); texte(L"Rechercher l'entreprise", r4(c.x + 46, c.y - 1, c.w - 60, c.h), 'n', 15.5f, SECOND, -1, 0); return; }
    R4 x = r4(d - 42, c.y + 5, 36, 36); int sx = survol == B_RETIRER; zone(B_RETIRER, x); if (sx) remplir(x, 11, BLANC, BLANC, .14f, .14f); cadreFocus(B_RETIRER, x, 11);
    float cx = x.x + 18, cy = x.y + 18; trait(cx - 5, cy - 5, cx + 5, cy + 5, sx ? TEXTE : SECOND, 1.8f); trait(cx - 5, cy + 5, cx + 5, cy - 5, sx ? TEXTE : SECOND, 1.8f);
    float p = pastille(d - 48, c.y + c.h / 2, contrat ? 12.5f : 11, contrat); texte(nomClient(), r4(c.x + 16, c.y - 1, c.w - p - 76, c.h), 'g', 15.5f, TEXTE, -1, 0);
}
static float yApp(int i, float *h) { int l = (nbApps + 1) / 2; *h = l > 3 ? 38 : 46; return 328 + (i / 2) * (*h + 8); }
static void page(void)
{
    WCHAR b[160];
    texte(L"Préparer ce PC", r4(224, 14, 500, 36), 'g', 27, TEXTE, -1, 0);
    _snwprintf(b, 159, L"Répondez ici, puis Windows 11 %ls s'installe tout seul.", famille ? L"Famille" : L"Pro"); texte(b, r4(225, 52, 720, 24), 'n', 14.5f, SECOND, -1, 0);
    R4 g = r4(28, 100, 456, 430), d = r4(500, 100, 452, 430); float x = g.x + 26, w = g.w - 52;
    // Le client d'abord : la liste de la cle dit s'il est sous contrat. Avec elle, les lignes se resserrent un peu
    int liste = listeClients(); float y = 122, m2 = (w - 10) / 2, hc = liste ? 44 : 46, et = liste ? 22 : 24, ecart = liste ? 16 : 20;
    if (!famille)
    {
        titre(L"Client", x, y, erreurs[E_CLIENT], w);
        if (liste && client && !erreurs[E_CLIENT][0]) texte(!avecGlpi() ? L"Sans GLPI" : client == 2 ? L"GLPI complet" : L"GLPI : nom du PC, AnyDesk et rapport", r4(x, y, w - 2, 20), 'n', 12.5f, SECOND, 1, 0);
        y += 24; if (liste) { entrepriseChoisie(r4(x, y, w, 46)); y += 54; }
        float ht = liste ? 44 : 50; R4 a = r4(x, y, m2, ht), c = r4(x + m2 + 10, y, m2, ht);
        tuile(B_PRO, a, L"Pro, sans contrat", client == 1, 1); tuile(B_CONTRAT, c, L"Contrat", client == 2, 1);
        if (erreurs[E_CLIENT][0]) { contour(a, 15, ROUGE, 1, 1.8f); contour(c, 15, ROUGE, 1, 1.8f); }
        y += ht + 16;
    }
    titre(L"Nom d'utilisateur", x, y, erreurs[1], w); champ(F_USER, r4(x, y + et, w, hc)); y += et + hc + ecart;
    titre(L"Nom NetBIOS", x, y, erreurs[2], w); champ(F_PC, r4(x, y + et, w, hc)); y += et + hc + ecart;
    // Options : la session de secours, la fenetre PowerShell et le transfert de donnees cote a cote
    titre(L"Options", x, y, 0, w); y += et;
    if (secoursPossible)
    {
        float m3 = (w - 20) / 3;
        tuile(B_SECOURS, r4(x, y, m3, 44), reserves, secours, 0);
        tuile(B_PS, r4(x + m3 + 10, y, m3, 44), L"PowerShell", ps, 0);
        tuile(B_TRANSFERT, r4(x + 2 * (m3 + 10), y, m3, 44), L"Transfert", transfert, 0);
    }
    else { tuile(B_PS, r4(x, y, m2, 44), L"PowerShell à la fin", ps, 0); tuile(B_TRANSFERT, r4(x + m2 + 10, y, m2, 44), L"Transfert de données", transfert, 0); }
    y += 51;
    if (client == 2 && !nbTags) texte(L"GLPI n'est pas sur cette clé : à recréer avec MCIE-CLE.", r4(x + 2, y, w, 20), 'n', 12.5f, SECOND, -1, 0);
    else texte(secoursPossible ? L"Session admin, fenêtre PowerShell, données d'un ancien disque." : L"À la fin : une fenêtre de commandes, et les données d'un ancien disque.", r4(x + 2, y, w, 20), 'n', 12.5f, TIERS, -1, 0);
    float X = d.x + 26, W = d.w - 52, m = (W - 10) / 2;
    titre(L"Bureautique", X, 122, 0, W);
    for (int i = 0; i < 4; i++) tuile(B_OFFICE + i, r4(X + (i % 2) * (m + 10), 146 + (i / 2) * 56.f, m, 48), offices[i], office == i, 1);
    int n = 0; for (int i = 0; i < nbApps; i++) n += apps[i].oui;
    titre(L"Logiciels", X, 304, 0, W); _snwprintf(b, 159, L"%d sur %d", n, nbApps); texte(b, r4(X, 304, W - 4, 20), 'n', 12.5f, TIERS, 1, 0);
    for (int i = 0; i < nbApps; i++) { float h, y = yApp(i, &h); tuile(B_APP + i, r4(X + (i % 2) * (m + 10), y, m, h), apps[i].nom, apps[i].oui, 0); }
    texte(L"AnyDesk et les mises à jour sont ajoutés d'office.", r4(X + 2, 500, W, 20), 'n', 12.5f, TIERS, -1, 0);
    bouton(B_INSTALLER, r4(d.x, 552, d.w, 56), L"Continuer", 'a', 1, 17);
    bouton(B_ETEINDRE, r4(g.x, 559, 150, 42), L"Éteindre le PC", 'v', 1, 14);
    // discret : questions en mode texte, si cet ecran pose probleme
    R4 t = r4(g.x + 166, 559, 160, 42); zone(B_TEXTE, t); texte(L"Mode texte (F8)", t, 'n', 12.5f, survol == B_TEXTE || focus == B_TEXTE ? TEXTE : TIERS, -1, 0);
}
static void feuilleDisque(void)
{
    int avecClient = client != 0; float h = 306 + 62.f * nbDisques + (avecClient ? 26 : 0); R4 r = r4((L - 560) / 2.f, (H - h) / 2, 560, h); float x = r.x + 30, w = r.w - 60, y = r.y + 88; WCHAR b[200], l[200];
    plaque(r, 30, BLANC, .10f, .5f, 1);
    texte(nbDisques > 1 || disque < 0 ? L"Quel disque effacer ?" : L"Ce disque va être effacé", r4(x, r.y + 24, w, 30), 'g', 21, TEXTE, -1, 0);
    texte(L"Tout son contenu sera perdu. La clé USB n'est pas dans la liste.", r4(x, r.y + 55, w, 22), 'n', 14, SECOND, -1, 0);
    for (int i = 0; i < nbDisques; i++, y += 62)
    {
        R4 c = r4(x, y, w, 54); int id = B_DISQUE + i, s = survol == id; zone(id, c);
        if (disque == i) remplir(c, 17, COUL(64, 146, 255), COUL(30, 110, 240), .55f, .45f); else remplir(c, 17, BLANC, BLANC, s ? .19f : .1f, s ? .19f : .1f);
        bord(c, 17, .5f); cadreFocus(id, c, 17); R4 o = r4(c.x + 16, c.y + 17, 20, 20);
        if (disque == i) { remplir(o, 10, BLANC, BLANC, 1, 1); remplir(r4(o.x + 6, o.y + 6, 8, 8), 4, COUL(30, 110, 240), COUL(30, 110, 240), 1, 1); } else contour(r4(o.x + 1, o.y + 1, 18, 18), 9, BLANC, .4f, 1.6f);
        texte(disques[i].nom, r4(c.x + 50, c.y - 1, w - 160, 54), 'g', 15.5f, TEXTE, -1, 0); texte(disques[i].taille, r4(c.x + w - 116, c.y - 1, 100, 54), 'n', 14.5f, SECOND, 1, 0);
    }
    y += 12; trait(x, y, x + w, y, COUL(110, 120, 150), 1); y += 14;
    b[0] = 0; for (int i = 0; i < nbApps; i++) if (apps[i].oui && lstrlenW(b) < 145) { if (b[0]) lstrcatW(b, L", "); lstrcatW(b, apps[i].nom); }
    const WCHAR *noms[4] = { L"Nom NetBIOS", L"Compte", L"Logiciels", L"Client" };
    for (int k = 0; k < 3 + avecClient; k++)
    {
        int i = !avecClient ? k : k ? k - 1 : 3; float yl = y + 26 * k, p = 0;       // le client en tete
        if (i == 3) { p = pastille(x + w, yl + 11, 11, client == 2) + 10; lstrcpyW(l, nomClient()); }
        else if (i == 0) lstrcpyW(l, champs[F_PC].t);
        else if (i == 1) _snwprintf(l, 199, L"%ls%ls%ls", champs[F_USER].t, !secoursPossible ? L"" : secours ? L"   ·   avec la session " : L"   ·   sans la session ", secoursPossible ? reserves : L"");
        else _snwprintf(l, 199, L"%ls%ls%ls%ls%ls", office < 3 ? offices[office] : b[0] ? L"" : L"aucun", avecCle() && champs[F_CLE].n ? L" (clé saisie)" : L"", office < 3 && b[0] ? L", " : L"", b, transfert ? L"   ·   puis transfert de données" : L"");
        l[199] = 0; texte(noms[i], r4(x, yl, 108, 24), 'n', 13.5f, TIERS, -1, 0); texte(l, r4(x + 112, yl + (i == 2 ? 2 : 0), w - 112 - p, i == 2 ? 44 : 24), 'g', 13.5f, TEXTE, -1, i == 2);
    }
    bouton(B_ANNULER, r4(x, r.y + r.h - 72, 160, 46), L"Retour", 'v', 1, 15);
    bouton(B_EFFACER, r4(x + 172, r.y + r.h - 72, w - 172, 46), L"Effacer et installer Windows", 'r', disque >= 0, 15);
}
static void feuilleTag(void)
{
    R4 r = r4((L - 600) / 2.f, (H - 548) / 2.f, 600, 548); float x = r.x + 30, w = r.w - 60, y = r.y + 146; WCHAR b[80];
    plaque(r, 30, BLANC, .10f, .5f, 1);
    texte(L"Quelle entreprise ?", r4(x, r.y + 24, w, 30), 'g', 21, TEXTE, -1, 0);
    _snwprintf(b, 79, nbTrouves > 1 ? L"%d entreprises" : L"%d entreprise", nbTrouves); texte(b, r4(x, r.y + 28, w, 24), 'n', 13.5f, TIERS, 1, 0);
    if (majCode == MAJ_OK && majNeuves) _snwprintf(b, 79, majNeuves > 1 ? L"Liste à jour : %d entreprises ajoutées." : L"Liste à jour : 1 entreprise ajoutée.", majNeuves); else lstrcpyW(b, L"Liste à jour, sans nouvelle entreprise.");
    texte(majEnCours ? L"Lecture de la liste par Internet..." : majCode == MAJ_OK ? b : nbTrouves && majCode > 0 ? messagesMaj[majCode] : L"La clé coche ensuite Contrat ou Sans contrat toute seule.", r4(x, r.y + 54, w, 22), 'n', 14, majEnCours || majCode < 0 || (majCode > 0 && !nbTrouves) ? SECOND : majCode ? ROSE : VERT, -1, 0);
    champ(F_TAG, r4(x, r.y + 88, w, 46));
    if (!nbTrouves && majEnCours) roue(r4(x + w / 2 - 17, y + 96, 34, 34), secondes());
    else if (!nbTrouves)
    {
        texte(majCode == MAJ_OK ? L"Cette entreprise n'est pas dans GLPI." : L"Aucune entreprise à ce nom sur la clé.", r4(x, y + 84, w, 30), 'g', 16, TEXTE, 0, 0);
        texte(majCode == MAJ_OK ? L"Créez son entité avec un TAG dans GLPI, puis rafraîchissez la liste." : majCode > 0 ? messagesMaj[majCode] : L"Elle vient peut-être d'être créée dans GLPI : rafraîchissez la liste.", r4(x, y + 114, w, 26), 'n', 14, majCode > 0 ? ROSE : SECOND, 0, 0);
    }
    for (int k = 0; k < LIGNES_TAG && defil + k < nbTrouves; k++, y += 45)
    {
        int n = defil + k, i = trouves[n], id = B_TAG + n; Entreprise *t = &tags[i]; R4 c = r4(x, y, w - (nbTrouves > LIGNES_TAG ? 16 : 0), 40); zone(id, c);
        if (n == vise) remplir(c, 13, COUL(64, 146, 255), COUL(30, 110, 240), .55f, .45f); else if (survol == id) remplir(c, 13, BLANC, BLANC, .15f, .15f); else remplir(c, 13, BLANC, BLANC, .06f, .06f);
        int deux = lstrcmpW(t->nom, t->tag) != 0;
        float d = c.x + c.w - 12, p = pastille(d, c.y + 20, 10.5f, !t->sans), l = c.w - p - 24, g = i == entreprise ? 28 : 0; if (g) coche(r4(c.x + 14, c.y + 12, 16, 16), BLANC, 2.2f);
        float lt = deux ? min(mesure(t->tag, -1, 'n', 13) + 14, l * .4f) : 0;       // le nom prend toute la place que laisse le TAG
        texte(t->nom, r4(c.x + 16 + g, c.y - 1, l - lt - 20 - g, 40), 'g', 14.5f, TEXTE, -1, 0);
        if (deux) texte(t->tag, r4(c.x + l - lt, c.y - 1, lt, 40), 'n', 13, SECOND, 1, 0);
    }
    if (nbTrouves > LIGNES_TAG) { float h = 45.f * LIGNES_TAG - 5, p = max(28.f, h * LIGNES_TAG / nbTrouves), d = (h - p) * defil / (nbTrouves - LIGNES_TAG); R4 o = r4(x + w - 6, r.y + 146, 5, h); remplir(o, 2.5f, BLANC, BLANC, .08f, .08f); remplir(r4(o.x, o.y + d, 5, p), 2.5f, BLANC, BLANC, .4f, .4f); }
    // Continuer sans l'entreprise : seulement une fois la liste relue, ou essayee
    float yb = r.y + r.h - 70; bouton(B_ANNULER, r4(x, yb, 116, 44), L"Annuler", 'v', 1, 15);
    if (nbTrouves) { bouton(B_RAFRAICHIR, r4(x + 128, yb, 140, 44), L"Rafraîchir", 'v', !majEnCours, 15); bouton(B_OUI, r4(x + 280, yb, w - 280, 44), L"Choisir cette entreprise", 'a', 1, 15); }
    else if (majCode < 0 || majEnCours) bouton(B_RAFRAICHIR, r4(x + 128, yb, w - 128, 44), L"Rafraîchir la liste", 'a', !majEnCours, 15);
    else { bouton(B_CLIENT_PRO, r4(x + 128, yb, 210, 44), L"Continuer sans contrat", 'v', 1, 15); bouton(B_RAFRAICHIR, r4(x + 350, yb, w - 350, 44), majCode ? L"Réessayer" : L"Rafraîchir", 'a', 1, 15); }
}
static void feuilleOffice(void)
{
    R4 r = r4((L - 560) / 2.f, (H - 260) / 2.f, 560, 260); float x = r.x + 30, w = r.w - 60, y = r.y + 94; plaque(r, 30, BLANC, .10f, .5f, 1);
    texte(L"Office 2021", r4(x, r.y + 24, w, 30), 'g', 21, TEXTE, -1, 0); texte(L"Facultatif", r4(x, r.y + 28, w, 24), 'n', 13.5f, TIERS, 1, 0);
    texte(L"La clé de produit sera entrée et activée sur le bureau.", r4(x, r.y + 56, w, 24), 'n', 14, SECOND, -1, 0);
    titre(L"Clé de produit", x, y, erreurs[F_CLE], w); champ(F_CLE, r4(x, y + 24, w, 46)); y += 98;
    bouton(B_ANNULER, r4(x, y, 130, 44), L"Retour", 'v', 1, 15); bouton(B_IGNORER, r4(x + 142, y, 130, 44), L"Ignorer", 'v', 1, 15);
    bouton(B_OUI, r4(x + 284, y, w - 284, 44), L"Continuer", 'a', 1, 15);
}
static void feuilleEteindre(void)
{
    R4 r = r4((L - 460) / 2.f, (H - 200) / 2.f, 460, 200); plaque(r, 30, BLANC, .10f, .5f, 1);
    texte(L"Éteindre le PC ?", r4(r.x + 30, r.y + 26, 400, 30), 'g', 20, TEXTE, -1, 0);
    texte(L"Rien n'a été effacé. Le PC garde son contenu.", r4(r.x + 30, r.y + 64, 400, 24), 'n', 14.5f, SECOND, -1, 0);
    bouton(B_ANNULER, r4(r.x + 30, r.y + 126, 194, 44), L"Retour", 'v', 1, 15); bouton(B_OUI, r4(r.x + 236, r.y + 126, 194, 44), L"Éteindre", 'a', 1, 15);
}

// ------------------------------------------------------------------ Affichage : chaque changement glisse en fondu depuis l'image affichee
static Img vue; static BITMAPINFO bmi;
static void pousser(HDC dc) { StretchDIBits(dc, zoneClip.left, zoneClip.top, zoneClip.right - zoneClip.left, zoneClip.bottom - zoneClip.top, zoneClip.left, HE - zoneClip.bottom, zoneClip.right - zoneClip.left, zoneClip.bottom - zoneClip.top, vue.p, &bmi, DIB_RGB_COLORS, SRCCOPY); }
static void afficher(int fondu)
{
    GdiFlush(); HDC dc = GetDC(fen);
    if (fondu)
    {
        // seulement la partie de l'ecran qui change
        RECT z = { LE, HE, 0, 0 };
        for (int y = 0; y < HE; y++) { DWORD *a = vue.p + (size_t)y * LE, *b = toile.p + (size_t)y * LE; for (int x = 0; x < LE; x++) if ((a[x] ^ b[x]) & 0xFFFFFF) { if (x < z.left) z.left = x; if (x > z.right) z.right = x; if (y < z.top) z.top = y; z.bottom = y; } }
        if (z.left > z.right) { ReleaseDC(fen, dc); return; }
        z.right++; z.bottom++; zoneClip = z;
        Img de; allouer(&de, LE, HE); copier(&de, &vue); double t0 = secondes(), t;
        while ((t = (secondes() - t0) / (fondu / 1000.0)) < 1)
        {
            int k = (int)(256 * (1 - (1 - t) * (1 - t)));
            for (int y = z.top; y < z.bottom; y++) for (int x = z.left; x < z.right; x++)
            { size_t i = (size_t)y * LE + x; DWORD a = de.p[i], b = toile.p[i]; vue.p[i] = (((a & 0xFF00FF) * (256 - k) + (b & 0xFF00FF) * k) >> 8 & 0xFF00FF) | (((a & 0xFF00) * (256 - k) + (b & 0xFF00) * k) >> 8 & 0xFF00); }
            pousser(dc); Sleep(1);
        }
        free(de.p);
    }
    copier(&vue, &toile); pousser(dc); ReleaseDC(fen, dc); tout(); InterlockedExchange(&affiche, 1);
}
static Img pageFloue;
static void dessiner(int fondu)
{
    tout(); nbZones = 0; 
    if (feuille) { copier(&toile, &pageFloue); if (feuille == 1) feuilleDisque(); else if (feuille == 3) feuilleTag(); else if (feuille == 4) feuilleOffice(); else feuilleEteindre(); }
    else { copier(&toile, &base); page(); }
    afficher(fondu);
}
static void ouvrir(int f)
{
    survol = -1; focus = 0; feuille = 0; tout(); copier(&toile, &base); page(); GdiFlush();
    if (!pageFloue.p) allouer(&pageFloue, LE, HE);
    flouter(&toile, &pageFloue, 15 * e, .66f, .01f);
    if (f == 3) { memset(champs[F_TAG].t, 0, sizeof champs[F_TAG].t); champs[F_TAG].n = champs[F_TAG].curseur = 0; chercher(); }
    feuille = f; if (f == 4) champs[F_CLE].curseur = champs[F_CLE].n; focus = f == 3 ? F_TAG : f == 4 ? F_CLE : f == 1 ? (disque < 0 ? B_DISQUE : B_ANNULER) : B_ANNULER; dessiner(220);
}
static void quitter(int code) { ExitProcess(code); }

static void avancer(int pas)
{
    int i = 0; while (i < nbZones && zones[i].id != focus) i++;
    if (i == nbZones) i = pas > 0 ? -1 : 0;
    // l'ordre de lecture : le mode texte se saute pour aller plus vite
    do { i = (i + pas + nbZones) % nbZones; } while (zones[i].id == B_TEXTE);
    focus = zones[i].id;
    if (focus <= F_CLE) champs[focus].curseur = champs[focus].n;
    dessiner(0);
}
static void viser(int n)        // ligne visee dans la liste des entreprises, toujours visible
{
    if (!nbTrouves) return;
    vise = max(0, min(n, nbTrouves - 1)); if (vise < defil) defil = vise; if (vise >= defil + LIGNES_TAG) defil = vise - LIGNES_TAG + 1;
    dessiner(0);
}
// Retour a la page, sur ce qu'il reste a remplir
static void fermerListe(void) { feuille = 0; survol = -1; focus = !champs[F_USER].n ? F_USER : !champs[F_PC].n ? F_PC : B_INSTALLER; dessiner(220); }
static void rafraichir(void) { if (majEnCours) return; majEnCours = 1; CloseHandle(CreateThread(0, 0, majListe, 0, 0, 0)); SetTimer(fen, 2, 120, 0); focus = F_TAG; dessiner(120); }
// Fin de la lecture : la nouvelle liste remplace l'ancienne, l'entreprise deja choisie le reste (retrouvee par son TAG)
static void finMaj(int code)
{
    KillTimer(fen, 2); majEnCours = 0; if (feuille && feuille != 3) return;       // deja plus loin : la cle a la nouvelle liste, cet ecran garde l'ancienne
    majCode = code;
    if (code == MAJ_OK)
    {
        Entreprise *avant = tags; int nb = nbTags, *tr = trouves, sans = 0; WCHAR c[MAX_PATH], choisi[128] = L""; if (entreprise >= 0) { lstrcpyW(choisi, avant[entreprise].tag); sans = avant[entreprise].sans; }
        tags = 0; trouves = 0; nbTags = 0; cheminListe(c); lireTags(c);
        if (!nbTags) { free(tags); tags = avant; nbTags = nb; trouves = tr; majCode = MAJ_INTERNET; }
        else
        {
            majNeuves = 0; for (int i = 0; i < nbTags; i++) { int j = 0; while (j < nb && lstrcmpW(avant[j].tag, tags[i].tag)) j++; majNeuves += j == nb; }
            if (choisi[0]) { int j = 0; while (j < nbTags && lstrcmpW(tags[j].tag, choisi)) j++; if (j < nbTags) choisirClient(tags[j].sans == sans ? client : tags[j].sans ? 1 : 2, j); else choisirClient(0, -1); }
            free(avant); free(tr);
        }
        chercher();
    }
    dessiner(120);
}
static void agir(int id)
{
    if (id == B_RAFRAICHIR) { rafraichir(); return; }
    if (feuille == 3 && id == B_OUI && !nbTrouves) { rafraichir(); return; }       // Entree sans resultat
    if (feuille == 3 && (id == B_OUI || id >= B_TAG))
    {
        if (id >= B_TAG) vise = id - B_TAG;
        if (vise >= nbTrouves) return;
        choisirClient(tags[trouves[vise]].sans ? 1 : 2, trouves[vise]); fermerListe(); return;
    }
    if (id == B_CLIENT_PRO) { choisirClient(1, -1); horsListe = majCode == MAJ_OK ? 1 : 2; fermerListe(); return; }
    if (feuille == 4 && id == B_IGNORER) { champs[F_CLE].t[0] = 0; champs[F_CLE].n = champs[F_CLE].curseur = 0; erreurs[F_CLE][0] = 0; ouvrir(1); return; }
    if (feuille == 4 && id == B_OUI) { if (verifierOffice()) ouvrir(1); else { focus = F_CLE; dessiner(120); } return; }
    if (id >= 1 && id <= F_CLE) { focus = id; champs[id].curseur = champs[id].n; dessiner(0); return; }
    if (id == B_SECOURS) secours ^= 1;
    else if (id == B_PS) ps ^= 1;
    else if (id == B_TRANSFERT) transfert ^= 1;
    else if (id == B_PRO || id == B_CONTRAT) { int c = id == B_PRO ? 1 : 2; if (client != c) { int liste = listeClients(); if (liste && (entreprise < 0 || tags[entreprise].sans)) { ouvrir(3); return; } choisirClient(c, liste ? entreprise : -1); } }
    else if (id == B_RETIRER) { choisirClient(0, -1); focus = B_ENTREPRISE; }
    else if (id == B_ENTREPRISE) { ouvrir(3); return; }
    else if (id >= B_OFFICE && id < B_OFFICE + 4) office = id - B_OFFICE;
    else if (id >= B_APP && id < B_APP + nbApps) apps[id - B_APP].oui ^= 1;
    else if (id >= B_DISQUE && id < B_DISQUE + nbDisques) disque = id - B_DISQUE;
    else if (id == B_INSTALLER) { int f = verifier(); if (!f) { ouvrir(avecCle() ? 4 : 1); return; } focus = f == E_CLIENT ? (nbTags ? B_ENTREPRISE : B_PRO) : f; }
    else if (id == B_ETEINDRE) { ouvrir(2); return; }
    else if (id == B_ANNULER) { if (feuille == 4) erreurs[F_CLE][0] = 0; focus = feuille == 1 || feuille == 4 ? B_INSTALLER : feuille == 3 ? B_ENTREPRISE : F_USER; feuille = 0; survol = -1; dessiner(220); return; }
    else if (id == B_EFFACER) { if (disque >= 0) quitter(ecrire() ? 0 : 3); }
    else if (id == B_OUI) quitter(4);
    else if (id == B_TEXTE) quitter(2);
    dessiner(120);
}
static int sous(LPARAM p) { float x = ((short)LOWORD(p) - ox) / e, y = ((short)HIWORD(p) - oy) / e; for (int i = nbZones - 1; i >= 0; i--) { R4 r = zones[i].r; if (x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h) return zones[i].id; } return -1; }

static LRESULT CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l)
{
    switch (m)
    {
        case WM_ERASEBKGND: return 1;
        case WM_PAINT: { PAINTSTRUCT p; HDC dc = BeginPaint(h, &p); if (vue.p) { RECT z = zoneClip; zoneClip = p.rcPaint; pousser(dc); zoneClip = z; } EndPaint(h, &p); return 0; }
        case WM_LISTE: finMaj((int)w); return 0;
        case WM_TIMER: if (w == 2) { if (feuille == 3) dessiner(0); return 0; } if ((!feuille && focus >= 1 && focus <= F_PC) || (feuille == 3 && focus == F_TAG) || (feuille == 4 && focus == F_CLE)) dessiner(0); return 0;
        case WM_MOUSEMOVE: { int s = sous(l); if (s != survol) { survol = s; dessiner(90); } SetCursor(LoadCursorW(0, (LPCWSTR)(s > 0 && s <= F_CLE ? IDC_IBEAM : IDC_ARROW))); return 0; }
        case WM_LBUTTONDOWN: { int s = sous(l); if (s > 0) agir(s); return 0; }
        case WM_MOUSEWHEEL: if (feuille == 3 && nbTrouves > LIGNES_TAG) { defil = max(0, min(defil - (short)HIWORD(w) / 40, nbTrouves - LIGNES_TAG)); dessiner(0); } return 0;
        case WM_CLOSE: return 0;           // Alt+F4 : ignore, « Eteindre » est la pour cela
        case WM_KEYDOWN:
        {
            Champ *c = focus >= 1 && focus <= F_CLE ? &champs[focus] : 0;
            if (w == VK_F8) { quitter(2); }
            if (w == VK_ESCAPE) { if (feuille) agir(B_ANNULER); return 0; }
            if (w == VK_TAB) { avancer(GetKeyState(VK_SHIFT) < 0 ? -1 : 1); return 0; }
            if (feuille == 3 && c)
            {
                if (w == VK_DOWN || w == VK_UP) { viser(vise + (w == VK_DOWN ? 1 : -1)); return 0; }
                if (w == VK_NEXT || w == VK_PRIOR) { viser(vise + (w == VK_NEXT ? LIGNES_TAG : -LIGNES_TAG)); return 0; }
                if (w == VK_RETURN) { agir(B_OUI); return 0; }
            }
            if (feuille == 4 && c && w == VK_RETURN) { agir(B_OUI); return 0; }
            if (w == VK_DOWN) { avancer(1); return 0; }
            if (w == VK_UP) { avancer(-1); return 0; }
            if (w == VK_RETURN) { if (c) avancer(1); else if (focus > 0) agir(focus); return 0; }
            if (!c) { if (w == VK_LEFT) avancer(-1); else if (w == VK_RIGHT) avancer(1); else if (w == VK_SPACE && focus > 0) agir(focus); return 0; }
            if (w == VK_LEFT && c->curseur > 0) c->curseur--; else if (w == VK_RIGHT && c->curseur < c->n) c->curseur++;
            else if (w == VK_HOME) c->curseur = 0; else if (w == VK_END) c->curseur = c->n;
            else if (w == VK_DELETE && c->curseur < c->n) { if (focus == F_CLE && c->t[c->curseur] == L'-') c->curseur++; memmove(c->t + c->curseur, c->t + c->curseur + 1, (c->n - c->curseur) * sizeof(WCHAR)); c->n--; if (focus == F_CLE) grouper(c); if (focus == F_TAG) chercher(); }
            else return 0;
            dessiner(0); return 0;
        }
        case WM_CHAR:
        {
            if (!feuille && focus == B_ENTREPRISE && w > 32 && w != 127) ouvrir(3);      // on tape directement le nom
            if (focus < 1 || focus > F_CLE || (feuille && focus < F_TAG)) return 0;
            Champ *c = &champs[focus]; WCHAR x = (WCHAR)w;
            if (x == 8) { if (focus == F_CLE && c->curseur && c->t[c->curseur - 1] == L'-') c->curseur--; if (c->curseur) { memmove(c->t + c->curseur - 1, c->t + c->curseur, (c->n - c->curseur + 1) * sizeof(WCHAR)); c->curseur--; c->n--; } if (focus == F_CLE) grouper(c); }
            else if (x < 32 || x == 127) return 0;
            else if (focus == F_CLE && (x == L'-' || x == L' ')) return 0;
            else if (!permis(focus, x)) lstrcpyW(erreurs[focus], focus == F_CLE ? L"Lettres et chiffres seulement." : focus == F_PC ? L"Lettres, chiffres et tiret seulement." : L"Sans accent : lettres, chiffres, . - _");
            else if (c->n >= c->max) { if (focus != F_CLE) _snwprintf(erreurs[focus], 89, L"%d caractères au maximum.", c->max); }
            else { if ((focus == F_PC || focus == F_CLE) && x >= L'a' && x <= L'z') x -= 32; memmove(c->t + c->curseur + 1, c->t + c->curseur, (c->n - c->curseur + 1) * sizeof(WCHAR)); c->t[c->curseur++] = x; c->n++; erreurs[focus][0] = 0; if (focus == F_CLE) grouper(c); }
            if (x == 8) erreurs[focus][0] = 0;
            if (focus == F_TAG) { erreurs[F_TAG][0] = 0; chercher(); }
            dessiner(0); return 0;
        }
    }
    return DefWindowProcW(h, m, w, l);
}

// ------------------------------------------------------------------ Avancement de l'installation
static const WCHAR *nomsEtapes[5] = { L"Préparation du disque", L"Installation de Windows", L"Pilotes de ce PC", L"Démarrage du disque", L"Copie des logiciels" };
static const float bornes[7] = { 0, 2, 76, 86, 88, 99, 100 };       // pourcentage au debut de chaque etape
// Dernier pourcentage ecrit par dism dans son journal ; -1 s'il n'y en a pas
static float pourcentDism(const WCHAR *f)
{
    HANDLE h = CreateFileW(f, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, 0, OPEN_EXISTING, 0, 0); if (h == INVALID_HANDLE_VALUE) return -1;
    char b[1025]; DWORD lu = 0, t = GetFileSize(h, 0); if (t > 1024) SetFilePointer(h, (LONG)(t - 1024), 0, FILE_BEGIN);
    ReadFile(h, b, 1024, &lu, 0); CloseHandle(h);
    for (int i = (int)lu - 1; i > 0; i--) if (b[i] == '%') { int d = i; while (d > 0 && ((b[d - 1] >= '0' && b[d - 1] <= '9') || b[d - 1] == '.' || b[d - 1] == ',')) d--; b[i] = 0; for (int k = d; k < i; k++) if (b[k] == ',') b[k] = '.'; if (d < i) return (float)atof(b + d); }
    return -1;
}
static void suivi(const WCHAR *fichier)
{
    WCHAR dism[MAX_PATH]; lstrcpyW(dism, fichier); WCHAR *p = wcsrchr(dism, L'\\'); lstrcpyW(p ? p + 1 : dism, L"dism.txt");
    int etape = 0, avant = -1, trop = 0; double debut = secondes(), lu = -9; float vu = 0; R4 g = r4(28, 100, 600, 508), d = r4(644, 100, 308, 508); MSG m;
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
    decor(); plaque(g, 32, 0, 0, .41f, 1); plaque(d, 32, 0, 0, .41f, 1); GdiFlush(); copier(&base, &toile);
    for (;;)
    {
        while (PeekMessageW(&m, 0, 0, 0, PM_REMOVE)) { TranslateMessage(&m); DispatchMessageW(&m); }
        double t = secondes();
        if (t - lu > .4)
        {
            lu = t; FILE *f = _wfopen(fichier, L"rb"); int c = f ? fgetc(f) : -1; if (f) fclose(f);
            if (c == 'F') quitter(0);
            if (c >= '1' && c <= '5' && c - '1' != etape) { etape = c - '1'; debut = t; }
            if (c == '9' && etape != 5) { etape = 5; debut = t; }
            if (c == 'R' && !trop) { etape = 5; trop = 1; avant = -1; }      // la cle n'a pas ete retiree a temps : le PC redemarre avec elle
        }
        float f = (float)(.9 * (1 - exp(-(t - debut) / (etape == 1 ? 260.0 : etape == 2 ? 70.0 : etape == 4 ? 60.0 : 15.0))));
        if (etape == 1)
        {   // avancement reel : celui de dism, sinon la place deja prise sur le disque (Windows installe : environ 17 Go)
            // si dism n'ecrit rien ou ecrit en retard, la place prise fait quand meme avancer la barre
            float q = pourcentDism(dism) / 100, u = -1; ULARGE_INTEGER tot, lib;
            if (GetDiskFreeSpaceExW(L"W:\\", 0, &tot, &lib)) u = (float)((tot.QuadPart - lib.QuadPart) / (q < 0 ? 17e9 : 22e9));
            q = max(q, min(u, .95f));
            if (q >= 0) f = min(.98f, q);
        }
        float but = etape == 5 ? 100 : bornes[etape] + (bornes[etape + 1] - bornes[etape]) * f; if (but > vu) vu = min(but, vu + max(.05f, (but - vu) * .08f));
        // tout la premiere fois et a chaque etape, sinon seulement la carte qui bouge
        if (etape != avant) tout(); else { zoneClip.left = (int)(ox + 50 * e); zoneClip.right = (int)(ox + 900 * e); zoneClip.top = (int)(oy + 160 * e); zoneClip.bottom = (int)(oy + 520 * e); if (zoneClip.right > LE) zoneClip.right = LE; }
        copier(&toile, &base); HRGN rg = CreateRectRgnIndirect(&zoneClip); SelectClipRgn(dcToile, rg); DeleteObject(rg);
        texte(L"Installation de Windows", r4(224, 14, 600, 36), 'g', 27, TEXTE, -1, 0); texte(L"Tout est automatique. N'éteignez pas le PC.", r4(225, 52, 700, 24), 'n', 14.5f, SECOND, -1, 0);
        float x = g.x + 36, w = g.w - 72; WCHAR b[16]; _snwprintf(b, 16, L"%d", (int)vu);
        texte(b, r4(x - 4, 164, 260, 124), 'n', 104, TEXTE, -1, 0); texte(L"%", r4(x + 8 + mesure(b, -1, 'n', 104), 176, 80, 60), 'n', 40, SECOND, -1, 0);
        R4 q = r4(x, 316, w, 22); remplir(q, 11, COUL(4, 8, 24), COUL(4, 8, 24), .38f, .38f);
        R4 k = r4(q.x + 3, q.y + 3, max(16.f, (q.w - 6) * vu / 100), 16);
        { float passage = (float)fmod(t * .42, 1); POUR_FORME(k, 8, 0) float c = borne(.5f - D, 0, 1); if (c <= 0) continue; float u = borne((x + .5f - (ox + q.x * e)) / (q.w * e), 0, 1), v = (y - Y0) / H0, s = 1 - fabsf((x - X0 + 90 * e) - (W0 + 180 * e) * passage) / (80 * e);
            DWORD n = COUL((int)(70 - 10 * u), (int)(120 + 106 * u), (int)(255 - 15 * u)); if (s > 0) meler(&n, 255, 255, 255, .58f * s); if (v < .45f) meler(&n, 255, 255, 255, .5f * (1 - v / .45f)); melerC(P, n, c); FIN_FORME }
        bord(q, 11, .6f);
        texte(etape == 5 ? (trop ? L"C'est prêt, le PC redémarre" : L"C'est prêt, retirez la clé USB") : nomsEtapes[etape], r4(x, 360, w, 32), 'g', 21, TEXTE, -1, 0);
        const WCHAR *det = etape == 5 ? (trop ? L"La suite est automatique." : L"Le PC redémarre dès qu'elle est retirée, ou seul dans 20 secondes.") : etape == 1 ? L"C'est l'étape la plus longue." : etape == 2 ? L"Carte graphique, réseau, Wi-Fi..." : etape == 4 ? L"Copie des logiciels choisis sur le disque." : L"";
        texte(det, r4(x, 394, w, 26), 'n', 15, SECOND, -1, 0);
        // Certains PC redemarrent d'abord sur la cle : la retirer a ce moment donne l'erreur 0xc000000f. « Préparation » ne vient que du disque
        if (etape < 5 || trop) texte(etape < 5 ? L"Ne retirez pas la clé USB." : L"Ne retirez plus la clé USB avant que « Préparation » s'affiche.", r4(x, 546, w, 24), 'n', 14, ORANGE, -1, 0);
        texte(L"Étapes", r4(d.x + 28, 124, 200, 28), 'g', 17, TEXTE, -1, 0);
        for (int i = 0; i < 5; i++)
        {
            R4 o = r4(d.x + 28, 172 + 58.f * i, 24, 24);
            if (i < 4) trait(o.x + 12, o.y + 30, o.x + 12, o.y + 52, i < etape ? COUL(120, 130, 160) : COUL(64, 72, 104), 1.6f);
            if (i < etape) { remplir(o, 12, VERT, VERT, 1, 1); coche(r4(o.x + 5, o.y + 5, 14, 14), BLANC, 2.3f); } else if (i == etape) roue(r4(o.x + 2, o.y + 2, 20, 20), t); else contour(r4(o.x + 3, o.y + 3, 18, 18), 9, BLANC, .3f, 1.6f);
            texte(nomsEtapes[i], r4(d.x + 64, o.y - 1, d.w - 76, 26), i == etape ? 'g' : 'n', 14.5f, i > etape ? TIERS : TEXTE, -1, 0);
        }
        SelectClipRgn(dcToile, 0); GdiFlush();
        if (etape != avant) { avant = etape; afficher(260); }
        else { HDC dc = GetDC(fen); copier(&vue, &toile); pousser(dc); ReleaseDC(fen, dc); }
        Sleep(60);      // dism a besoin du processeur
    }
}

// ------------------------------------------------------------------ Demarrage
static DWORD WINAPI garde(void *x) { (void)x; Sleep(20000); if (!affiche) ExitProcess(3); return 0; }     // rien d'affiche en 20 s : Ask.cmd repasse en mode texte
static LONG WINAPI panne(EXCEPTION_POINTERS *x) { (void)x; ExitProcess(3); return 0; }

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE a, LPWSTR b, int c)
{
    (void)a; (void)b; (void)c; int n; LPWSTR *v = 0; WCHAR *arg[8]; WCHAR ligne[1024]; wcsncpy(ligne, GetCommandLineW(), 1023); ligne[1023] = 0;
    // decoupage simple de la ligne de commande (shell32 n'est pas garanti dans WinPE)
    (void)v; n = 0; for (WCHAR *p = ligne; *p && n < 8; ) { while (*p == L' ') p++; if (!*p) break; if (*p == L'"') { arg[n++] = ++p; while (*p && *p != L'"') p++; } else { arg[n++] = p; while (*p && *p != L' ') p++; } if (*p) *p++ = 0; }
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX); SetUnhandledExceptionFilter(panne); CreateThread(0, 0, garde, 0, 0, 0);
    int q = n >= 6 && !wcscmp(arg[1], L"questions"), s = n >= 4 && !wcscmp(arg[1], L"suivi"); if (!q && !s) return 1;
    SetProcessDPIAware();
    HRSRC r = FindResourceW(inst, L"LOGO", (LPCWSTR)RT_RCDATA); if (!r) return 3; img = (const BYTE *)LockResource(LoadResource(inst, r));
    int w = GetSystemMetrics(SM_CXSCREEN), h = GetSystemMetrics(SM_CYSCREEN); if (w < 640 || h < 480) return 3;
    preparerDessin(w, h, L, H); allouer(&vue, w, h); if (!vue.p || !toile.p || !fond.p || !flou.p || !base.p) return 3;
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER); bmi.bmiHeader.biWidth = w; bmi.bmiHeader.biHeight = -h; bmi.bmiHeader.biPlanes = 1; bmi.bmiHeader.biBitCount = 32;
    WNDCLASSW k = { 0 }; k.lpfnWndProc = proc; k.hInstance = inst; k.lpszClassName = L"MCIE-Demarrage"; k.hCursor = LoadCursorW(0, (LPCWSTR)IDC_ARROW); k.hIcon = LoadIconW(inst, (LPCWSTR)MAKEINTRESOURCEW(1)); RegisterClassW(&k);
    if (q)
    {
        wcsncpy(dossier, arg[2], MAX_PATH - 1); wcsncpy(sortie, arg[3], MAX_PATH - 1); lireDonnees(arg[4]); if (!nbDisques) return 3;
        decor(); plaque(r4(28, 100, 456, 430), 30, 0, 0, .41f, 1); plaque(r4(500, 100, 452, 430), 30, 0, 0, .41f, 1); GdiFlush(); copier(&base, &toile); focus = listeClients() ? B_ENTREPRISE : F_USER;
    }
    copier(&vue, &fond);
    fen = CreateWindowExW(WS_EX_TOPMOST, k.lpszClassName, L"MCIE - Installation de Windows", WS_POPUP | WS_VISIBLE, 0, 0, w, h, 0, 0, inst, 0); if (!fen) return 3;
    SetForegroundWindow(fen); SetFocus(fen);
    if (s) { suivi(arg[2]); return 0; }
    dessiner(260); SetTimer(fen, 1, 530, 0);
    MSG m; while (GetMessageW(&m, 0, 0, 0) > 0) { TranslateMessage(&m); DispatchMessageW(&m); }
    return 0;
}
