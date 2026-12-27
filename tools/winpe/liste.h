// Bouton « Rafraîchir » : relit la liste des entreprises dans le depot prive, par Internet, puis la remet aussi sur la cle.
// MCIE\GLPI\acces.ini (fait par CREER-CLE, jamais copie sur les PC) donne l'adresse du fichier et le token en lecture seule.
// Rien ne part sans un clic sur le bouton. Les bibliotheques du reseau sont chargees a ce moment-la : s'il en manque une, l'ecran marche quand meme.
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <winhttp.h>
#include <wincrypt.h>

enum { MAJ_OK, MAJ_ACCES, MAJ_CARTE, MAJ_CABLE, MAJ_ADRESSE, MAJ_INTERNET, MAJ_REFUS };
static const WCHAR *messagesMaj[] = { L"", L"Cette clé ne sait pas le faire : mettez-la à jour avec MCIE-CLE.", L"Carte réseau non reconnue : essayez un adaptateur USB-Ethernet.",
    L"Pas de réseau : branchez un câble Ethernet, puis réessayez.", L"Le câble est branché, mais le réseau ne répond pas.", L"Pas de réponse d'Internet. Réessayez.", L"Accès refusé à la liste : mettez la clé à jour avec MCIE-CLE." };

static void noter(const char *t, int a, int b)       // dans le journal de l'installeur, sans nom d'entreprise
{
    WCHAR c[MAX_PATH]; _snwprintf(c, MAX_PATH, L"%ls\\mcie-winpe.log", sortie); FILE *f = _wfopen(c, L"ab"); if (!f) return;
    fprintf(f, t, a, b); fprintf(f, "\r\n"); fclose(f);
}

// ------------------------------------------------------------------ Reseau
// 0 : aucune carte Ethernet, 1 : cable debranche, 2 : pas encore d'adresse, 3 : pret
static int reseau(void)
{
    typedef ULONG (WINAPI *Lire)(ULONG, ULONG, PVOID, PIP_ADAPTER_ADDRESSES, PULONG);
    HMODULE m = LoadLibraryW(L"iphlpapi.dll"); Lire lire = m ? (Lire)(void *)GetProcAddress(m, "GetAdaptersAddresses") : 0; if (!lire) return 3;
    ULONG t = 128 * 1024; IP_ADAPTER_ADDRESSES *l = (IP_ADAPTER_ADDRESSES *)malloc(t); int r = 0; if (!l) return 3;
    if (!lire(AF_UNSPEC, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER, 0, l, &t)) for (IP_ADAPTER_ADDRESSES *a = l; a; a = a->Next)
    {
        if (a->IfType != IF_TYPE_ETHERNET_CSMACD || (a->Description && wcsstr(a->Description, L"Kernel Debug"))) continue;
        int etat = a->OperStatus == IfOperStatusUp ? 2 : 1;
        if (etat == 2) for (IP_ADAPTER_UNICAST_ADDRESS *u = a->FirstUnicastAddress; u; u = u->Next) if (u->Address.lpSockaddr->sa_family == AF_INET)
        { const BYTE *b = (const BYTE *)&((struct sockaddr_in *)u->Address.lpSockaddr)->sin_addr; if (b[0] && (b[0] != 169 || b[1] != 254)) etat = 3; }      // 169.254 : adresse prise seule, sans reponse du reseau
        r = max(r, etat);
    }
    free(l); return r;
}
// Carte Ethernet inconnue de l'installeur : ses pilotes sont peut-etre sur la cle
static void pilotesReseau(void)
{
    WCHAR l[600]; STARTUPINFOW s = { sizeof s }; PROCESS_INFORMATION p; _snwprintf(l, 599, L"cmd.exe /c \"\"%ls\\WinPE\\Reseau.cmd\"\"", dossier); l[599] = 0;
    if (!CreateProcessW(0, l, 0, 0, 0, CREATE_NO_WINDOW, 0, 0, &s, &p)) return;
    WaitForSingleObject(p.hProcess, 120000); CloseHandle(p.hThread); CloseHandle(p.hProcess);
}

// ------------------------------------------------------------------ HTTPS
// L'installeur a peu de certificats racines : ceux de GitHub (tools\winpe\racines.crt) sont ajoutes, dans sa memoire seulement
static void racines(void)
{
    typedef HCERTSTORE (WINAPI *Ouvrir)(LPCSTR, DWORD, HCRYPTPROV_LEGACY, DWORD, const void *);
    typedef BOOL (WINAPI *Ajouter)(HCERTSTORE, DWORD, const BYTE *, DWORD, DWORD, PCCERT_CONTEXT *);
    typedef BOOL (WINAPI *Decoder)(LPCSTR, DWORD, DWORD, BYTE *, DWORD *, DWORD *, DWORD *);
    HMODULE m = LoadLibraryW(L"crypt32.dll"); if (!m) return;
    Ouvrir ouvre = (Ouvrir)(void *)GetProcAddress(m, "CertOpenStore"); Ajouter ajoute = (Ajouter)(void *)GetProcAddress(m, "CertAddEncodedCertificateToStore"); Decoder decode = (Decoder)(void *)GetProcAddress(m, "CryptStringToBinaryA");
    HRSRC r = FindResourceW(0, L"RACINES", (LPCWSTR)RT_RCDATA); if (!ouvre || !ajoute || !decode || !r) return;
    DWORD n = SizeofResource(0, r); char *t = (char *)calloc(n + 1, 1); if (!t) return;
    memcpy(t, LockResource(LoadResource(0, r)), n);
    HCERTSTORE s = ouvre((LPCSTR)CERT_STORE_PROV_SYSTEM_W, 0, 0, CERT_SYSTEM_STORE_LOCAL_MACHINE, L"ROOT");
    if (s) for (char *p = t, *f; (p = strstr(p, "-----BEGIN")) && (f = strstr(p, "-----END")); p = f + 8)
    { BYTE b[4096]; DWORD k = sizeof b; if (decode(p, (DWORD)(f - p) + 25, CRYPT_STRING_BASE64HEADER, b, &k, 0, 0)) ajoute(s, X509_ASN_ENCODING, b, k, CERT_STORE_ADD_USE_EXISTING, 0); }
    free(t);       // le magasin reste ouvert : le programme se termine peu apres
}

static struct
{
    HINTERNET (WINAPI *open)(LPCWSTR, DWORD, LPCWSTR, LPCWSTR, DWORD); BOOL (WINAPI *timeouts)(HINTERNET, int, int, int, int); BOOL (WINAPI *option)(HINTERNET, DWORD, LPVOID, DWORD);
    HINTERNET (WINAPI *connect)(HINTERNET, LPCWSTR, INTERNET_PORT, DWORD); HINTERNET (WINAPI *request)(HINTERNET, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR *, DWORD);
    BOOL (WINAPI *send)(HINTERNET, LPCWSTR, DWORD, LPVOID, DWORD, DWORD, DWORD_PTR); BOOL (WINAPI *receive)(HINTERNET, LPVOID); BOOL (WINAPI *headers)(HINTERNET, DWORD, LPCWSTR, LPVOID, LPDWORD, LPDWORD);
    BOOL (WINAPI *read)(HINTERNET, LPVOID, DWORD, LPDWORD); BOOL (WINAPI *close)(HINTERNET); BOOL (WINAPI *crack)(LPCWSTR, DWORD, DWORD, LPURL_COMPONENTS);
} web;
static int chargerWeb(void)
{
    static const char *noms[] = { "WinHttpOpen", "WinHttpSetTimeouts", "WinHttpSetOption", "WinHttpConnect", "WinHttpOpenRequest", "WinHttpSendRequest", "WinHttpReceiveResponse", "WinHttpQueryHeaders", "WinHttpReadData", "WinHttpCloseHandle", "WinHttpCrackUrl" };
    HMODULE m = LoadLibraryW(L"winhttp.dll"); FARPROC *f = (FARPROC *)&web; if (!m) return 0;
    for (int i = 0; i < 11; i++) if (!(f[i] = GetProcAddress(m, noms[i]))) return 0;
    return 1;
}
// Rend le code de GitHub (200, 401...), ou l'erreur de Windows en negatif. heure : seulement la date donnee par le serveur, sans token ni chiffrement
static int lireWeb(const WCHAR *url, const WCHAR *token, BYTE **donnees, DWORD *taille, SYSTEMTIME *heure)
{
    WCHAR hote[200] = L"", chemin[600] = L"", suite[200] = L"", entetes[2200] = L""; URL_COMPONENTS u = { sizeof u }; int r = 0; DWORD n = sizeof(DWORD), v = 0;
    u.lpszHostName = hote; u.dwHostNameLength = 199; u.lpszUrlPath = chemin; u.dwUrlPathLength = 399; u.lpszExtraInfo = suite; u.dwExtraInfoLength = 199;
    if (!web.crack(url, 0, 0, &u)) return -(int)GetLastError();
    lstrcatW(chemin, suite);       // ce qui suit un « ? »
    HINTERNET s = web.open(L"MCIE-CLE", WINHTTP_ACCESS_TYPE_NO_PROXY, 0, 0, 0), c = 0, q = 0; if (!s) return -(int)GetLastError();
    DWORD tls = 0x800 | 0x2000; if (!web.option(s, WINHTTP_OPTION_SECURE_PROTOCOLS, &tls, sizeof tls)) { tls = 0x800; web.option(s, WINHTTP_OPTION_SECURE_PROTOCOLS, &tls, sizeof tls); }       // TLS 1.2 et 1.3
    web.timeouts(s, 8000, 8000, 10000, 15000); int sur = u.nScheme == INTERNET_SCHEME_HTTPS && !heure;
    if (!heure) _snwprintf(entetes, 2199, L"Authorization: Bearer %ls\r\nAccept: application/vnd.github.raw+json", token);
    if ((c = web.connect(s, hote, heure ? 80 : u.nPort, 0)) && (q = web.request(c, L"GET", heure ? L"/" : chemin, 0, 0, 0, sur ? WINHTTP_FLAG_SECURE : 0)))
    {
        DWORD jamais = WINHTTP_OPTION_REDIRECT_POLICY_NEVER; web.option(q, WINHTTP_OPTION_REDIRECT_POLICY, &jamais, sizeof jamais);       // le token ne va qu'a GitHub
        if (web.send(q, entetes[0] ? entetes : 0, (DWORD)-1, 0, 0, 0, 0) && web.receive(q, 0) && web.headers(q, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, 0, &v, &n, 0)) r = (int)v;
        if (r && heure) { n = sizeof *heure; if (!web.headers(q, WINHTTP_QUERY_DATE | WINHTTP_QUERY_FLAG_SYSTEMTIME, 0, heure, &n, 0)) r = 0; }
        else if (r == 200)
        {
            DWORD place = 4 << 20, lu = 0; *taille = 0; *donnees = (BYTE *)malloc(place);
            while (*donnees && *taille < place) { if (!web.read(q, *donnees + *taille, place - *taille, &lu)) { r = 0; break; } if (!lu) break; *taille += lu; }
            if (!*donnees) r = 0;
        }
    }
    if (!r) r = -(int)max(1, GetLastError());
    if (q) web.close(q);
    if (c) web.close(c);
    web.close(s); return r;
}
// Pile de la carte mere vide : a une date fausse, aucun site securise n'est accepte. Le PC est remis a l'heure s'il a plus de 12 h d'ecart
static int remettreHeure(const WCHAR *url)
{
    SYSTEMTIME s; ULARGE_INTEGER a, b; FILETIME f; if (lireWeb(url, 0, 0, 0, &s) <= 0 || !SystemTimeToFileTime(&s, &f)) return 0;
    a.LowPart = f.dwLowDateTime; a.HighPart = f.dwHighDateTime; GetSystemTimeAsFileTime(&f); b.LowPart = f.dwLowDateTime; b.HighPart = f.dwHighDateTime;
    double ecart = ((double)a.QuadPart - (double)b.QuadPart) / 36e9; if (fabs(ecart) < 12) return 0;
    noter("Horloge du PC corrigee de %d h", (int)ecart, 0); return SetSystemTime(&s);
}

// ------------------------------------------------------------------ La liste
static WCHAR *net(WCHAR *t) { while (*t == L' ' || *t == L'\t' || *t == 0xFEFF) t++; int n = lstrlenW(t); while (n && (t[n - 1] == L' ' || t[n - 1] == L'\t' || t[n - 1] == L'\r')) t[--n] = 0; return t; }
static int inutilise(const WCHAR *t) { while (*t == L' ' || *t == L'\t') t++; return !_wcsnicmp(t, L"non utilis", 10); }
// Memes regles que CREER-CLE (Read-TagsGlpi) : ecarte les lignes « Non utilise », les doublons et les TAG avec un guillemet. Rend le nombre d'entreprises
static int ecrireListe(const BYTE *d, DWORD taille, const WCHAR *cible)
{
    UINT page = CP_UTF8; int n = MultiByteToWideChar(page, MB_ERR_INVALID_CHARS, (LPCSTR)d, (int)taille, 0, 0), nb = 0; if (!n) { page = 1252; n = MultiByteToWideChar(page, 0, (LPCSTR)d, (int)taille, 0, 0); }
    WCHAR *t = n ? (WCHAR *)calloc(n + 1, sizeof(WCHAR)) : 0, **vus = t ? (WCHAR **)calloc(n / 2 + 2, sizeof *vus) : 0; if (!vus) { free(t); return 0; }
    MultiByteToWideChar(page, 0, (LPCSTR)d, (int)taille, t, n); FILE *f = _wfopen(cible, L"wb"); if (!f) { free(t); free(vus); return 0; }
    for (WCHAR *l = t, *suite; l; l = suite)
    {
        if ((suite = wcschr(l, L'\n'))) *suite++ = 0;
        l = net(l); if (!*l || *l == L'#') continue;
        int bon = !inutilise(l); for (WCHAR *p = l; *p; p++) if (*p == L';') bon &= !inutilise(p + 1);
        WCHAR *nom = wcschr(l, L';'); if (nom) { *nom++ = 0; nom = net(nom); }
        l = net(l); int k = lstrlenW(l); bon &= k && k <= 100; for (WCHAR *p = l; *p; p++) if (*p == L'"' || *p < 32 || *p == 127) bon = 0;
        for (int i = 0; bon && i < nb; i++) bon = _wcsicmp(vus[i], l) != 0;
        if (!bon) continue;
        WCHAR w[1000]; char b[4000]; _snwprintf(w, 999, nom && *nom ? L"%ls;%ls" : L"%ls", l, nom); w[999] = 0; WideCharToMultiByte(CP_UTF8, 0, w, -1, b, sizeof b, 0, 0); fprintf(f, "%s\r\n", b); vus[nb++] = l;
    }
    if (fclose(f)) nb = 0;
    free(t); free(vus); return nb;
}
static void cheminListe(WCHAR *c) { _snwprintf(c, MAX_PATH, L"%ls\\mcie-liste.txt", sortie); }
static int chercherListe(void)
{
    WCHAR c[MAX_PATH], sur[MAX_PATH], prov[MAX_PATH], l[2100], url[600] = L"", token[2000] = L""; BYTE *d = 0; DWORD t = 0; FILE *f;
    _snwprintf(c, MAX_PATH, L"%ls\\GLPI\\acces.ini", dossier); if (!(f = _wfopen(c, L"rb"))) return MAJ_ACCES;
    while (lireLigne(f, l, 2100)) { if (!_wcsnicmp(l, L"LISTE=", 6)) wcsncpy(url, l + 6, 599); if (!_wcsnicmp(l, L"TOKEN=", 6)) wcsncpy(token, l + 6, 1999); }
    fclose(f); if (!url[0] || !token[0] || !chargerWeb()) return MAJ_ACCES;

    int n = reseau(); if (!n) { pilotesReseau(); for (int i = 0; i < 16 && !(n = reseau()); i++) Sleep(500); }
    for (int i = 0; n && n < 3 && i < (n == 1 ? 10 : 44); i++) { Sleep(500); n = reseau(); }       // cable branche a l'instant : quelques secondes avant d'avoir une adresse
    if (n < 3) { noter("Liste des entreprises : reseau absent (%d)", n, 0); return n ? n == 1 ? MAJ_CABLE : MAJ_ADRESSE : MAJ_CARTE; }

    racines(); int r = lireWeb(url, token, &d, &t, 0);
    if (r <= 0) { if (r != -ERROR_WINHTTP_SECURE_FAILURE || !remettreHeure(url)) Sleep(3000); free(d); d = 0; r = lireWeb(url, token, &d, &t, 0); }
    if (r != 200) { free(d); noter("Liste des entreprises : echec, code %d", r, 0); return r >= 300 && r < 500 ? MAJ_REFUS : MAJ_INTERNET; }
    cheminListe(c); n = ecrireListe(d, t, c); free(d); noter("Liste des entreprises relue : %d", n, 0); if (!n) return MAJ_INTERNET;
    // Sur la cle aussi, pour les PC suivants. Copie puis echange : une cle retiree au mauvais moment garde l'ancienne liste
    _snwprintf(sur, MAX_PATH, L"%ls\\GLPI\\tags.txt", dossier); _snwprintf(prov, MAX_PATH, L"%ls\\GLPI\\tags.tmp", dossier);
    if (CopyFileW(c, prov, FALSE) && !MoveFileExW(prov, sur, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) DeleteFileW(prov);
    return MAJ_OK;
}
#define WM_LISTE (WM_APP + 1)
static DWORD WINAPI majListe(void *x) { (void)x; PostMessageW(fen, WM_LISTE, chercherListe(), 0); return 0; }
