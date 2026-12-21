// MCIE-Demarrage.exe : ecran du debut de l'installation, lance par MCIE\WinPE\Ask.cmd dans WinPE.
//   MCIE-Demarrage.exe questions <dossier MCIE de la cle> <dossier de sortie> <disques, ex. 0,1> <UEFI|BIOS>
//       Ecrit <sortie>\mcie-choix.txt (lu par Ask.cmd, caracteres simples) et <sortie>\mcie-reponses.ini (answers.ini du PC, UTF-8).
//       Codes : 0 installer, 2 passer aux questions en mode texte, 3 affichage impossible, 4 eteindre le PC.
//   MCIE-Demarrage.exe suivi <fichier de suivi> <UEFI|BIOS>
//       Affiche l'avancement : Ask.cmd ecrit le numero de l'etape dans le fichier, « 9 » a la fin, « F » pour fermer.
// Ce programme n'efface rien et n'installe rien : il pose les questions et affiche. Ask.cmd fait le travail.
// C, sans autre bibliotheque que kernel32, user32, gdi32 et msvcrt, toutes dans WinPE. Construit par tools\app\construire.sh.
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
enum { F_USER = 1, F_PASS, F_PC, B_VOIR, B_PRO, B_CONTRAT, B_OFFICE = 10, B_APP = 20, B_DISQUE = 40, B_INSTALLER = 60, B_ANNULER, B_EFFACER, B_ETEINDRE, B_TEXTE, B_OUI };
typedef struct { WCHAR t[72]; int n, curseur, max; } Champ;
static Champ champs[4] = { { {0}, 0, 0, 0 }, { {0}, 0, 0, 20 }, { {0}, 0, 0, 64 }, { {0}, 0, 0, 15 } };
static int client, office = 0, voir, famille, aide, bios, feuille;      // feuille : 0 page, 1 disque a effacer, 2 eteindre
static struct { int num; WCHAR nom[48]; int oui; } apps[12]; static int nbApps;
static struct { int num; WCHAR nom[90], taille[24]; } disques[8]; static int nbDisques, disque = -1;
static WCHAR reserves[24]; static WCHAR dossier[MAX_PATH], sortie[MAX_PATH];
static WCHAR erreurs[5][90];       // 1 a 3 : champs, 4 : client
static const WCHAR *offices[4] = { L"Microsoft 365", L"Office 2021", L"LibreOffice", L"Aucune" };
static const char *codesOffice[4] = { "365", "2021", "LIBRE", "AUCUN" };

static int lireLigne(FILE *f, WCHAR *l, int n)
{
    char b[1024]; if (!fgets(b, sizeof b, f)) return 0;
    b[strcspn(b, "\r\n")] = 0; char *d = b; if ((BYTE)d[0] == 0xEF && (BYTE)d[1] == 0xBB) d += 3;
    MultiByteToWideChar(CP_UTF8, 0, d, -1, l, n); l[n - 1] = 0; return 1;
}
static void lireDonnees(WCHAR *listeDisques)
{
    WCHAR c[MAX_PATH], l[1024]; FILE *f;
    _snwprintf(c, MAX_PATH, L"%ls\\config.ini", dossier);
    if ((f = _wfopen(c, L"rb"))) { while (lireLigne(f, l, 1024)) { if (!_wcsnicmp(l, L"EDITION=Famille", 15)) famille = 1; if (!_wcsnicmp(l, L"COMPTE_ADMIN2=", 14)) wcsncpy(reserves, l + 14, 23); } fclose(f); }
    _snwprintf(c, MAX_PATH, L"%ls\\Aide\\MCIE-Aide.exe", dossier); aide = GetFileAttributesW(c) != INVALID_FILE_ATTRIBUTES;
    _snwprintf(c, MAX_PATH, L"%ls\\apps.txt", dossier);
    if ((f = _wfopen(c, L"rb")))
    {
        while (nbApps < 10 && lireLigne(f, l, 1024))
        {
            WCHAR *p = wcschr(l, L';'); if (!p || l[0] == L'#') continue;
            WCHAR *q = wcschr(++p, L';'); if (q) *q = 0;
            apps[nbApps].num = _wtoi(l); wcsncpy(apps[nbApps].nom, p, 47); apps[nbApps++].oui = 1;
        }
        fclose(f);
    }
    for (WCHAR *p = listeDisques; *p && nbDisques < 8; )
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
        }
        DISK_GEOMETRY_EX g; 
        if (DeviceIoControl(h, IOCTL_DISK_GET_DRIVE_GEOMETRY_EX, 0, 0, &g, sizeof g, &lu, 0))
        { double go = g.DiskSize.QuadPart / 1e9; if (go >= 995) _snwprintf(disques[i].taille, 23, L"%.1f To", go / 1000); else _snwprintf(disques[i].taille, 23, L"%.0f Go", go); for (WCHAR *s = disques[i].taille; *s; s++) if (*s == L'.') *s = L','; }
        CloseHandle(h);
    }
    if (nbDisques == 1) disque = 0;
}

// Memes regles que Ask.cmd
static int permis(int c, WCHAR x) { int an = (x >= L'0' && x <= L'9') || (x >= L'a' && x <= L'z') || (x >= L'A' && x <= L'Z'); return c == F_PASS ? x >= 32 : c == F_PC ? an || x == L'-' : an || x == L' ' || x == L'.' || x == L'-' || x == L'_'; }
static void rogner(Champ *c) { while (c->n && c->t[c->n - 1] == L' ') c->t[--c->n] = 0; int d = 0; while (c->t[d] == L' ') d++; if (d) { memmove(c->t, c->t + d, (c->n - d + 1) * sizeof(WCHAR)); c->n -= d; } if (c->curseur > c->n) c->curseur = c->n; }
static int verifier(void)
{
    static const WCHAR *pris[] = { L"administrateur", L"administrator", L"invite", L"guest", L"defaultaccount", L"defaultuser0", L"wdagutilityaccount", L"system" };
    Champ *u = &champs[F_USER], *p = &champs[F_PC], *m = &champs[F_PASS]; memset(erreurs, 0, sizeof erreurs); rogner(u);
    if (!u->n) lstrcpyW(erreurs[1], L"Indiquez un nom d'utilisateur.");
    else if (u->t[u->n - 1] == L'.') lstrcpyW(erreurs[1], L"Le nom ne peut pas finir par un point.");
    else { int r = reserves[0] && !_wcsicmp(u->t, reserves); for (int i = 0; i < 8; i++) r |= !_wcsicmp(u->t, pris[i]); if (r) lstrcpyW(erreurs[1], L"Ce nom est déjà pris par Windows ou MCIE."); }
    if (m->n && (m->t[0] == L' ' || m->t[m->n - 1] == L' ')) lstrcpyW(erreurs[2], L"Pas d'espace au début ni à la fin.");
    int ch = 1; for (int i = 0; i < p->n; i++) if (p->t[i] < L'0' || p->t[i] > L'9') ch = 0;
    if (!p->n) lstrcpyW(erreurs[3], L"Indiquez un nom de PC.");
    else if (ch) lstrcpyW(erreurs[3], L"Ajoutez au moins une lettre.");
    else if (!_wcsicmp(p->t, u->t)) lstrcpyW(erreurs[3], L"Il doit être différent du nom d'utilisateur.");
    if (aide && !client) lstrcpyW(erreurs[4], L"Choisissez Pro ou Contrat.");
    for (int i = 1; i <= 4; i++) if (erreurs[i][0]) return i;
    return 0;
}
static int ecrire(void)
{
    WCHAR c[MAX_PATH]; char b[400]; FILE *f; Champ *u = &champs[F_USER], *p = &champs[F_PC], *m = &champs[F_PASS]; char liste[80] = "";
    for (int i = 0; i < nbApps; i++) if (apps[i].oui) sprintf(liste + strlen(liste), "%s%d", liste[0] ? " " : "", apps[i].num);
    const char *cl = client == 1 ? "PRO" : client == 2 ? "CONTRAT" : "";
    _snwprintf(c, MAX_PATH, L"%ls\\mcie-reponses.ini", sortie); if (!(f = _wfopen(c, L"wb"))) return 0;
    WideCharToMultiByte(CP_UTF8, 0, m->t, -1, b, sizeof b, 0, 0);
    fprintf(f, "\xEF\xBB\xBFUTILISATEUR=%ls\r\nMOTDEPASSE=%s\r\nNOMPC=%ls\r\n", u->t, b, p->t); if (cl[0]) fprintf(f, "CLIENT=%s\r\n", cl);
    fprintf(f, "OFFICE=%s\r\nAPPS=%s\r\n", codesOffice[office], liste); int ok = !ferror(f); fclose(f);
    _snwprintf(c, MAX_PATH, L"%ls\\mcie-choix.txt", sortie); if (!(f = _wfopen(c, L"wb"))) return 0;
    fprintf(f, "USERNAME_MCIE=%ls\r\nPC_MCIE=%ls\r\nCLIENT=%s\r\nOFFICE=%s\r\nAPPS_MCIE=%s\r\nCIBLE=%d\r\n", u->t, p->t, cl, codesOffice[office], liste, disques[disque].num);
    ok &= !ferror(f); fclose(f); return ok;
}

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
    if (id == F_PASS && !voir) for (int i = 0; i < c->n; i++) t[i] = 0x2022;
    remplir(r, 15, CHAMP, CHAMP, 1, 1); bord(r, 15, .5f);
    if (erreurs[id][0]) contour(r, 15, ROUGE, 1, 1.8f); else if (focus == id) contour(r, 15, COUL(90, 170, 255), .9f, 1.8f);
    if (!c->n && focus != id) texte(id == F_USER ? L"Ex. : Jean Dupont" : id == F_PC ? L"Ex. : PC-ACCUEIL" : L"Facultatif", r4(r.x + 16, r.y - 1, r.w - 32, r.h), 'n', 15.5f, COUL(104, 116, 146), -1, 0);
    texte(t, r4(r.x + 16, r.y - 1, r.w - (id == F_PASS ? 110 : 32), r.h), 'n', 15.5f, BLANC, -1, 0);
    if (focus == id && !feuille && fmod(secondes(), 1.06) < .6) { float x = r.x + 16 + mesure(t, c->curseur, 'n', 15.5f); if (x < r.x + r.w - 12) trait(x + .5f, r.y + 13, x + .5f, r.y + r.h - 13, BLANC, 1.4f); }
}
// Carte a cocher ou a choisir
static void tuile(int id, R4 r, const WCHAR *t, int oui, int rond)
{
    int s = survol == id; zone(id, r);
    if (oui) remplir(r, 15, COUL(64, 146, 255), COUL(30, 110, 240), .55f, .45f); else remplir(r, 15, BLANC, BLANC, s ? .17f : .09f, s ? .17f : .09f);
    bord(r, 15, oui ? .7f : .4f); cadreFocus(id, r, 15);
    R4 o = r4(r.x + 14, r.y + (r.h - 20) / 2, 20, 20);
    if (oui) { remplir(o, rond ? 10 : 6, BLANC, BLANC, 1, 1); if (rond) remplir(r4(o.x + 6, o.y + 6, 8, 8), 4, COUL(30, 110, 240), COUL(30, 110, 240), 1, 1); else coche(r4(o.x + 3, o.y + 3, 14, 14), COUL(30, 110, 240), 2.4f); }
    else contour(r4(o.x + 1, o.y + 1, 18, 18), rond ? 9 : 5, BLANC, .4f, 1.6f);
    texte(t, r4(r.x + 44, r.y - 1, r.w - 52, r.h), 'g', 14.5f, oui ? TEXTE : SECOND, -1, 0);
}

// ------------------------------------------------------------------ Pages
static void decor(void)
{
    copier(&toile, &fond); logo(24, 14, 66, img, LOGO_L, LOGO_H);
}
static float yApp(int i, float *h) { int l = (nbApps + 1) / 2; *h = l > 3 ? 38 : 46; return 328 + (i / 2) * (*h + 8); }
static void page(void)
{
    WCHAR b[160];
    texte(L"Préparer ce PC", r4(224, 14, 500, 36), 'g', 27, TEXTE, -1, 0);
    _snwprintf(b, 159, L"Répondez ici, puis Windows 11 %ls s'installe tout seul.", famille ? L"Famille" : L"Pro"); texte(b, r4(225, 52, 720, 24), 'n', 14.5f, SECOND, -1, 0);
    R4 g = r4(28, 100, 456, 430), d = r4(500, 100, 452, 430); float x = g.x + 26, w = g.w - 52;
    titre(L"Nom d'utilisateur", x, 122, erreurs[1], w); champ(F_USER, r4(x, 146, w, 46));
    titre(L"Mot de passe", x, 212, erreurs[2], w); champ(F_PASS, r4(x, 236, w, 46));
    bouton(B_VOIR, r4(x + w - 88, 244, 80, 30), voir ? L"Cacher" : L"Afficher", 'v', 1, 12.5f);
    titre(L"Nom du PC", x, 302, erreurs[3], w); champ(F_PC, r4(x, 326, w, 46));
    if (aide)
    {
        titre(L"Client", x, 392, erreurs[4], w); float m = (w - 10) / 2;
        tuile(B_PRO, r4(x, 416, m, 50), L"Pro", client == 1, 1); tuile(B_CONTRAT, r4(x + m + 10, 416, m, 50), L"Contrat", client == 2, 1);
        if (erreurs[4][0]) { contour(r4(x, 416, m, 50), 15, ROUGE, 1, 1.8f); contour(r4(x + m + 10, 416, m, 50), 15, ROUGE, 1, 1.8f); }
        texte(L"Choisit l'adresse qui reçoit les demandes d'aide de ce PC.", r4(x + 2, 476, w, 20), 'n', 12.5f, TIERS, -1, 0);
    }
    if (focus == F_PASS && (GetKeyState(VK_CAPITAL) & 1)) texte(L"Majuscules verrouillées", r4(x + 2, 212, w - 4, 20), 'g', 12.5f, ORANGE, 1, 0);
    float X = d.x + 26, W = d.w - 52, m = (W - 10) / 2;
    titre(L"Bureautique", X, 122, 0, W);
    for (int i = 0; i < 4; i++) tuile(B_OFFICE + i, r4(X + (i % 2) * (m + 10), 146 + (i / 2) * 56.f, m, 48), offices[i], office == i, 1);
    int n = 0; for (int i = 0; i < nbApps; i++) n += apps[i].oui;
    titre(L"Logiciels", X, 304, 0, W); _snwprintf(b, 159, L"%d sur %d", n, nbApps); texte(b, r4(X, 304, W - 4, 20), 'n', 12.5f, TIERS, 1, 0);
    for (int i = 0; i < nbApps; i++) { float h, y = yApp(i, &h); tuile(B_APP + i, r4(X + (i % 2) * (m + 10), y, m, h), apps[i].nom, apps[i].oui, 0); }
    texte(famille ? L"AnyDesk et les mises à jour sont ajoutés d'office." : L"AnyDesk, Bitdefender et les mises à jour sont ajoutés d'office.", r4(X + 2, 500, W, 20), 'n', 12.5f, TIERS, -1, 0);
    bouton(B_INSTALLER, r4(d.x, 552, d.w, 56), L"Continuer", 'a', 1, 17);
    bouton(B_ETEINDRE, r4(g.x, 559, 150, 42), L"Éteindre le PC", 'v', 1, 14);
    // discret : questions en mode texte, si cet ecran pose probleme
    R4 t = r4(g.x + 166, 559, 160, 42); zone(B_TEXTE, t); texte(L"Mode texte (F8)", t, 'n', 12.5f, survol == B_TEXTE || focus == B_TEXTE ? TEXTE : TIERS, -1, 0);
}
static void feuilleDisque(void)
{
    float h = 306 + 62.f * nbDisques; R4 r = r4((L - 560) / 2.f, (H - h) / 2, 560, h); float x = r.x + 30, w = r.w - 60, y = r.y + 88; WCHAR b[200], l[200];
    plaque(r, 30, BLANC, .10f, .5f, 1);
    texte(nbDisques > 1 ? L"Quel disque effacer ?" : L"Ce disque va être effacé", r4(x, r.y + 24, w, 30), 'g', 21, TEXTE, -1, 0);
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
    b[0] = 0; for (int i = 0; i < nbApps; i++) if (apps[i].oui) { if (b[0]) lstrcatW(b, L", "); wcsncat(b, apps[i].nom, 199 - lstrlenW(b) - 3); }
    const WCHAR *noms[3] = { L"PC", L"Compte", L"Logiciels" };
    for (int i = 0; i < 3; i++)
    {
        if (i == 0) _snwprintf(l, 199, L"%ls%ls", champs[F_PC].t, client == 1 ? L"   ·   Pro" : client == 2 ? L"   ·   Contrat" : L"");
        else if (i == 1) _snwprintf(l, 199, L"%ls   ·   %ls", champs[F_USER].t, champs[F_PASS].n ? L"avec mot de passe" : L"sans mot de passe");
        else _snwprintf(l, 199, L"%ls%ls%ls", office < 3 ? offices[office] : b[0] ? L"" : L"aucun", office < 3 && b[0] ? L", " : L"", b);
        l[199] = 0; texte(noms[i], r4(x, y + 26 * i, 90, 24), 'n', 13.5f, TIERS, -1, 0); texte(l, r4(x + 92, y + 26 * i, w - 92, 24), 'g', 13.5f, TEXTE, -1, 0);
    }
    bouton(B_ANNULER, r4(x, r.y + r.h - 72, 160, 46), L"Retour", 'v', 1, 15);
    bouton(B_EFFACER, r4(x + 172, r.y + r.h - 72, w - 172, 46), L"Effacer et installer Windows", 'r', disque >= 0, 15);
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
    if (feuille) { copier(&toile, &pageFloue); if (feuille == 1) feuilleDisque(); else feuilleEteindre(); }
    else { copier(&toile, &base); page(); }
    afficher(fondu);
}
static void ouvrir(int f)
{
    survol = -1; focus = 0; feuille = 0; tout(); copier(&toile, &base); page(); GdiFlush();
    if (!pageFloue.p) allouer(&pageFloue, LE, HE);
    flouter(&toile, &pageFloue, 15 * e, .66f, .01f);
    feuille = f; focus = f == 1 ? (nbDisques > 1 && disque < 0 ? B_DISQUE : B_ANNULER) : B_ANNULER; dessiner(220);
}
static void quitter(int code) { ExitProcess(code); }

static void avancer(int pas)
{
    int i = 0; while (i < nbZones && zones[i].id != focus) i++;
    if (i == nbZones) i = pas > 0 ? -1 : 0;
    // l'ordre de lecture : le bouton « Afficher » et le mode texte se sautent pour aller plus vite
    do { i = (i + pas + nbZones) % nbZones; } while (zones[i].id == B_VOIR || zones[i].id == B_TEXTE);
    focus = zones[i].id;
    if (focus <= F_PC) champs[focus].curseur = champs[focus].n;
    dessiner(0);
}
static void agir(int id)
{
    if (id >= 1 && id <= F_PC) { focus = id; champs[id].curseur = champs[id].n; dessiner(0); return; }
    if (id == B_VOIR) { voir = !voir; focus = F_PASS; }
    else if (id == B_PRO || id == B_CONTRAT) { client = id == B_PRO ? 1 : 2; erreurs[4][0] = 0; }
    else if (id >= B_OFFICE && id < B_OFFICE + 4) office = id - B_OFFICE;
    else if (id >= B_APP && id < B_APP + nbApps) apps[id - B_APP].oui ^= 1;
    else if (id >= B_DISQUE && id < B_DISQUE + nbDisques) disque = id - B_DISQUE;
    else if (id == B_INSTALLER) { int f = verifier(); if (!f) { ouvrir(1); return; } focus = f == 4 ? B_PRO : f; }
    else if (id == B_ETEINDRE) { ouvrir(2); return; }
    else if (id == B_ANNULER) { focus = feuille == 1 ? B_INSTALLER : F_USER; feuille = 0; survol = -1; dessiner(220); return; }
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
        case WM_TIMER: if (!feuille && focus >= 1 && focus <= F_PC) dessiner(0); return 0;
        case WM_MOUSEMOVE: { int s = sous(l); if (s != survol) { survol = s; dessiner(90); } SetCursor(LoadCursorW(0, (LPCWSTR)(s > 0 && s <= F_PC ? IDC_IBEAM : IDC_ARROW))); return 0; }
        case WM_LBUTTONDOWN: { int s = sous(l); if (s > 0) agir(s); return 0; }
        case WM_CLOSE: return 0;           // Alt+F4 : ignore, « Eteindre » est la pour cela
        case WM_KEYDOWN:
        {
            Champ *c = focus >= 1 && focus <= F_PC ? &champs[focus] : 0;
            if (w == VK_F8) { quitter(2); }
            if (w == VK_ESCAPE) { if (feuille) agir(B_ANNULER); return 0; }
            if (w == VK_TAB) { avancer(GetKeyState(VK_SHIFT) < 0 ? -1 : 1); return 0; }
            if (w == VK_DOWN) { avancer(1); return 0; }
            if (w == VK_UP) { avancer(-1); return 0; }
            if (w == VK_RETURN) { if (c) avancer(1); else if (focus > 0) agir(focus); return 0; }
            if (!c) { if (w == VK_LEFT) avancer(-1); else if (w == VK_RIGHT) avancer(1); else if (w == VK_SPACE && focus > 0) agir(focus); return 0; }
            if (w == VK_LEFT && c->curseur > 0) c->curseur--; else if (w == VK_RIGHT && c->curseur < c->n) c->curseur++;
            else if (w == VK_HOME) c->curseur = 0; else if (w == VK_END) c->curseur = c->n;
            else if (w == VK_DELETE && c->curseur < c->n) { memmove(c->t + c->curseur, c->t + c->curseur + 1, (c->n - c->curseur) * sizeof(WCHAR)); c->n--; }
            else if (w != VK_CAPITAL) return 0;
            dessiner(0); return 0;
        }
        case WM_CHAR:
        {
            if (focus < 1 || focus > F_PC || feuille) return 0;
            Champ *c = &champs[focus]; WCHAR x = (WCHAR)w;
            if (x == 8) { if (c->curseur) { memmove(c->t + c->curseur - 1, c->t + c->curseur, (c->n - c->curseur + 1) * sizeof(WCHAR)); c->curseur--; c->n--; } }
            else if (x < 32 || x == 127) return 0;
            else if (!permis(focus, x)) lstrcpyW(erreurs[focus], focus == F_PC ? L"Lettres, chiffres et tiret seulement." : L"Sans accent : lettres, chiffres, . - _");
            else if (c->n >= c->max) _snwprintf(erreurs[focus], 89, L"%d caractères au maximum.", c->max);
            else { if (focus == F_PC && x >= L'a' && x <= L'z') x -= 32; memmove(c->t + c->curseur + 1, c->t + c->curseur, (c->n - c->curseur + 1) * sizeof(WCHAR)); c->t[c->curseur++] = x; c->n++; erreurs[focus][0] = 0; }
            if (x == 8) erreurs[focus][0] = 0;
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
    int etape = 0, avant = -1; double debut = secondes(), lu = -9; float vu = 0; R4 g = r4(28, 100, 600, 508), d = r4(644, 100, 308, 508); MSG m;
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
        }
        float f = (float)(.9 * (1 - exp(-(t - debut) / (etape == 1 ? 260.0 : etape == 4 ? 60.0 : 15.0))));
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
        texte(etape == 5 ? L"C'est prêt, le PC redémarre" : nomsEtapes[etape], r4(x, 360, w, 32), 'g', 21, TEXTE, -1, 0);
        const WCHAR *det = etape == 5 ? (bios ? L"Retirez la clé USB maintenant. La suite est automatique." : L"Vous pouvez retirer la clé USB. La suite est automatique.") : etape == 1 ? L"C'est l'étape la plus longue." : etape == 2 ? L"Carte graphique, réseau, Wi-Fi..." : etape == 4 ? L"Copie des logiciels choisis sur le disque." : L"";
        texte(det, r4(x, 394, w, 26), 'n', 15, SECOND, -1, 0);
        if (etape < 5) texte(L"Ne retirez pas la clé USB.", r4(x, 546, w, 24), 'n', 14, ORANGE, -1, 0);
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
    SetProcessDPIAware(); bios = !_wcsicmp(arg[n - 1], L"BIOS");
    HRSRC r = FindResourceW(inst, L"LOGO", (LPCWSTR)RT_RCDATA); if (!r) return 3; img = (const BYTE *)LockResource(LoadResource(inst, r));
    int w = GetSystemMetrics(SM_CXSCREEN), h = GetSystemMetrics(SM_CYSCREEN); if (w < 640 || h < 480) return 3;
    preparerDessin(w, h, L, H); allouer(&vue, w, h); if (!vue.p || !toile.p || !fond.p || !flou.p || !base.p) return 3;
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER); bmi.bmiHeader.biWidth = w; bmi.bmiHeader.biHeight = -h; bmi.bmiHeader.biPlanes = 1; bmi.bmiHeader.biBitCount = 32;
    WNDCLASSW k = { 0 }; k.lpfnWndProc = proc; k.hInstance = inst; k.lpszClassName = L"MCIE-Demarrage"; k.hCursor = LoadCursorW(0, (LPCWSTR)IDC_ARROW); k.hIcon = LoadIconW(inst, (LPCWSTR)MAKEINTRESOURCEW(1)); RegisterClassW(&k);
    if (q)
    {
        wcsncpy(dossier, arg[2], MAX_PATH - 1); wcsncpy(sortie, arg[3], MAX_PATH - 1); lireDonnees(arg[4]); if (!nbDisques) return 3;
        decor(); plaque(r4(28, 100, 456, 430), 30, 0, 0, .41f, 1); plaque(r4(500, 100, 452, 430), 30, 0, 0, .41f, 1); GdiFlush(); copier(&base, &toile); focus = F_USER;
    }
    copier(&vue, &fond);
    fen = CreateWindowExW(q ? WS_EX_TOPMOST : WS_EX_TOPMOST, k.lpszClassName, L"MCIE - Installation de Windows", WS_POPUP | WS_VISIBLE, 0, 0, w, h, 0, 0, inst, 0); if (!fen) return 3;
    SetForegroundWindow(fen); SetFocus(fen);
    if (s) { suivi(arg[2]); return 0; }
    dessiner(260); SetTimer(fen, 1, 530, 0);
    MSG m; while (GetMessageW(&m, 0, 0, 0) > 0) { TranslateMessage(&m); DispatchMessageW(&m); }
    return 0;
}
