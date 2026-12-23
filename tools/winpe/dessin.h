// Dessin « Liquid Glass » pour l'ecran de demarrage de la cle (WinPE) : memes couleurs et memes formes que MCIE\Scripts\Verre.cs.
// WinPE n'a ni .NET ni GDI+ garanti : tout est calcule en memoire, seul le texte passe par GDI (gdi32, user32).
// Coordonnees en unites logiques ; e = echelle, ox / oy = position du cadre centre dans l'ecran.
#ifndef DESSIN_H
#define DESSIN_H
#include <windows.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct { int w, h; DWORD *p; } Img;
typedef struct { float x, y, w, h; } R4;
static R4 r4(float x, float y, float w, float h) { R4 r = { x, y, w, h }; return r; }

static int LE, HE;                  // ecran en pixels
static float e = 1, ox, oy;
static Img fond, flou, base, toile; // fond, fond floute, decor de la page, image en cours
static HDC dcToile;
static RECT zoneClip;               // pixels a redessiner

#define COUL(r, g, b) ((DWORD)(((r) << 16) | ((g) << 8) | (b)))
#define TEXTE  COUL(248, 250, 255)
#define SECOND COUL(196, 206, 226)
#define TIERS  COUL(150, 162, 188)
#define BLEU   COUL(64, 156, 255)
#define VERT   COUL(62, 214, 110)
#define ORANGE COUL(255, 176, 64)
#define ROUGE  COUL(255, 92, 84)
#define ROSE   COUL(255, 150, 144)
#define BLANC  COUL(255, 255, 255)
#define CHAMP  COUL(24, 32, 62)

static float borne(float v, float a, float b) { return v < a ? a : v > b ? b : v; }
static float doux(float a, float b, float v) { v = borne((v - a) / (b - a), 0, 1); return v * v * (3 - 2 * v); }
static void allouer(Img *i, int w, int h) { i->w = w; i->h = h; i->p = (DWORD *)calloc((size_t)w * h, 4); }
static void tout(void) { zoneClip.left = zoneClip.top = 0; zoneClip.right = LE; zoneClip.bottom = HE; }

static inline void meler(DWORD *d, float r, float g, float b, float a)
{
    if (a <= 0.002f) return;
    if (a > 1) a = 1;
    DWORD v = *d; float q = 1 - a;
    int R = (int)(((v >> 16) & 255) * q + r * a + .5f), G = (int)(((v >> 8) & 255) * q + g * a + .5f), B = (int)((v & 255) * q + b * a + .5f);
    *d = COUL(R > 255 ? 255 : R, G > 255 ? 255 : G, B > 255 ? 255 : B);
}
static inline void melerC(DWORD *d, DWORD c, float a) { meler(d, (float)((c >> 16) & 255), (float)((c >> 8) & 255), (float)(c & 255), a); }

// Distance au bord d'un rectangle arrondi, en pixels (negative a l'interieur)
static inline float dist(float px, float py, float cx, float cy, float hw, float hh, float r)
{
    float qx = fabsf(px - cx) - hw + r, qy = fabsf(py - cy) - hh + r, ax = qx > 0 ? qx : 0, ay = qy > 0 ? qy : 0, m = qx > qy ? qx : qy;
    return sqrtf(ax * ax + ay * ay) + (m < 0 ? m : 0) - r;
}
// Boucle sur les pixels du rectangle r agrandi de m : donne x, y, le pixel P et la distance D au bord
#define POUR_FORME(r, rayon, m) \
    float X0 = ox + (r).x * e, Y0 = oy + (r).y * e, W0 = (r).w * e, H0 = (r).h * e, CX = X0 + W0 / 2, CY = Y0 + H0 / 2, RR = (rayon) * e; \
    RR = min(RR, min(W0, H0) / 2); \
    int xa = max(zoneClip.left, (int)floorf(X0 - (m) * e) - 1), xb = min(zoneClip.right, (int)ceilf(X0 + W0 + (m) * e) + 1); \
    int ya = max(zoneClip.top, (int)floorf(Y0 - (m) * e) - 1), yb = min(zoneClip.bottom, (int)ceilf(Y0 + H0 + (m) * e) + 1); \
    for (int y = ya; y < yb; y++) for (int x = xa; x < xb; x++) { DWORD *P = toile.p + (size_t)y * LE + x; float D = dist(x + .5f, y + .5f, CX, CY, W0 / 2, H0 / 2, RR);
#define FIN_FORME }

// ------------------------------------------------------------------ Fond
static void halo(Img *i, float cx, float cy, float r, int R, int G, int B, float a)
{
    int ya = max(0, (int)(cy - r)), yb = min(i->h, (int)(cy + r) + 1), xa = max(0, (int)(cx - r)), xb = min(i->w, (int)(cx + r) + 1);
    static const float pos[5] = { 0, .25f, .5f, .78f, 1 }, val[5] = { 0, .12f, .45f, .82f, 1 };
    for (int y = ya; y < yb; y++) for (int x = xa; x < xb; x++)
    {
        float t = 1 - sqrtf((x - cx) * (x - cx) + (y - cy) * (y - cy)) / r; if (t <= 0) continue;
        int k = 0; while (k < 3 && t > pos[k + 1]) k++;
        meler(i->p + (size_t)y * i->w + x, (float)R, (float)G, (float)B, a * (val[k] + (val[k + 1] - val[k]) * (t - pos[k]) / (pos[k + 1] - pos[k])));
    }
}
static float bez(float a, float b, float c, float d, float t) { float u = 1 - t; return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d; }
// Ruban de lumiere entre deux courbes : hauteur de chaque courbe pour chaque colonne
static void ruban(Img *i, float y, float pente, float ep, int r1, int g1, int b1, float a1, int r2, int g2, int b2, float a2)
{
    int w = i->w, h = i->h; float a = h * y, k = h * pente, E = h * ep;
    float *haut = (float *)malloc(sizeof(float) * w), *bas = (float *)malloc(sizeof(float) * w);
    for (int x = 0; x < w; x++)
    {
        float lo = 0, hi = 1; for (int n = 0; n < 18; n++) { float t = (lo + hi) / 2; if (bez(-10, w * .32f, w * .62f, w + 10.f, t) < x) lo = t; else hi = t; }
        haut[x] = bez(a, a + k * 1.5f, a - k, a + k * .4f, lo);
        lo = 0; hi = 1; for (int n = 0; n < 18; n++) { float t = (lo + hi) / 2; if (bez(-10, w * .30f, w * .64f, w + 10.f, t) < x) lo = t; else hi = t; }
        bas[x] = bez(a + E * 1.5f, a + k * 1.5f + E * .9f, a - k + E * 1.9f, a + k * .4f + E * .5f, lo);
    }
    for (int yy = 0; yy < h; yy++) for (int x = 0; x < w; x++)
    {
        float c = borne(yy + 1 - haut[x], 0, 1) * borne(bas[x] - yy, 0, 1); if (c <= 0) continue;
        float t = (float)x / w;
        meler(i->p + (size_t)yy * w + x, r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t, c * (a1 + (a2 - a1) * t));
    }
    free(haut); free(bas);
}
static void dessinerFond(Img *i)
{
    int w = i->w, h = i->h; float ca = cosf(1.0821f), sa = sinf(1.0821f), L = w * ca + h * sa;
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
    { float t = (x * ca + y * sa) / L; i->p[(size_t)y * w + x] = COUL((int)(28 - 18 * t), (int)(44 - 34 * t), (int)(96 - 66 * t)); }
    halo(i, w * .16f, h * .20f, w * .46f, 36, 110, 255, .78f); halo(i, w * .86f, h * .06f, w * .42f, 120, 70, 255, .67f);
    halo(i, w * .98f, h * .78f, w * .44f, 0, 190, 220, .59f); halo(i, w * .36f, h * 1.02f, w * .44f, 214, 60, 160, .59f);
    ruban(i, .10f, .34f, .12f, 130, 200, 255, .47f, 90, 90, 255, .04f);
    ruban(i, .44f, -.26f, .16f, 255, 120, 200, .10f, 170, 120, 255, .47f);
    ruban(i, .80f, .22f, .12f, 40, 210, 230, .43f, 60, 120, 255, .04f);
}
// Flou : reduction, trois moyennes glissantes, agrandissement
static void passe(float *a, float *b, int n, int lignes, int ligne, int pas, int r)
{
    for (int l = 0; l < lignes; l++) for (int c = 0; c < 3; c++)
    {
        size_t o = (size_t)l * ligne + c; float s = 0, t = 2.f * r + 1;
        for (int i = -r; i <= r; i++) s += a[o + (size_t)max(0, min(n - 1, i)) * pas];
        for (int i = 0; i < n; i++) { b[o + (size_t)i * pas] = s / t; s += a[o + (size_t)min(n - 1, i + r + 1) * pas] - a[o + (size_t)max(0, i - r) * pas]; }
    }
}
static void flouter(const Img *src, Img *dst, float rayon, float eclat, float leger)
{
    int k = max(2, (int)(rayon / 4)), w = max(2, src->w / k), h = max(2, src->h / k), r = max(1, (int)(rayon / k));
    float *a = (float *)calloc((size_t)w * h * 3, 4), *b = (float *)calloc((size_t)w * h * 3, 4);
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
    {
        float s[3] = { 0, 0, 0 };
        for (int j = 0; j < k; j++) for (int i = 0; i < k; i++) { DWORD v = src->p[(size_t)min(src->h - 1, y * k + j) * src->w + min(src->w - 1, x * k + i)]; s[0] += (v >> 16) & 255; s[1] += (v >> 8) & 255; s[2] += v & 255; }
        for (int c = 0; c < 3; c++) a[((size_t)y * w + x) * 3 + c] = s[c] / (k * k);
    }
    for (int n = 0; n < 3; n++) { passe(a, b, w, h, w * 3, 3, r); passe(b, a, h, w, 3, w * 3, r); }
    for (int y = 0; y < dst->h; y++)
    {
        float fy = borne((y + .5f) / k - .5f, 0, h - 1.001f); int y0 = (int)fy; float ty = fy - y0; int y1 = min(h - 1, y0 + 1);
        for (int x = 0; x < dst->w; x++)
        {
            float fx = borne((x + .5f) / k - .5f, 0, w - 1.001f); int x0 = (int)fx; float tx = fx - x0; int x1 = min(w - 1, x0 + 1); int v[3];
            float *p = a + ((size_t)y0 * w + x0) * 3, *q = a + ((size_t)y0 * w + x1) * 3, *s = a + ((size_t)y1 * w + x0) * 3, *t = a + ((size_t)y1 * w + x1) * 3;
            for (int c = 0; c < 3; c++) v[c] = (int)borne(((p[c] * (1 - tx) + q[c] * tx) * (1 - ty) + (s[c] * (1 - tx) + t[c] * tx) * ty) * eclat + leger * 255 + .5f, 0, 255);
            dst->p[(size_t)y * dst->w + x] = COUL(v[0], v[1], v[2]);
        }
    }
    free(a); free(b);
}

// ------------------------------------------------------------------ Formes
// Degrade vertical c1 -> c2, opacite a1 -> a2
static void remplir(R4 r, float rayon, DWORD c1, DWORD c2, float a1, float a2)
{
    POUR_FORME(r, rayon, 0)
        float c = borne(.5f - D, 0, 1); if (c <= 0) continue;
        float t = borne((y - Y0) / H0, 0, 1), u = 1 - t;
        meler(P, ((c1 >> 16) & 255) * u + ((c2 >> 16) & 255) * t, ((c1 >> 8) & 255) * u + ((c2 >> 8) & 255) * t, (c1 & 255) * u + (c2 & 255) * t, c * (a1 * u + a2 * t));
    FIN_FORME
}
static void contour(R4 r, float rayon, DWORD coul, float a, float trait)
{
    POUR_FORME(r, rayon, trait) float c = borne(trait * e / 2 + .5f - fabsf(D), 0, 1); if (c > 0) melerC(P, coul, a * c); FIN_FORME
}
// Tranche du verre : reflet vif en haut a gauche et en bas a droite, presque rien entre les deux
static float reflet(float x, float y, float X0, float Y0, float W0, float H0)
{
    static const float pos[5] = { 0, .22f, .5f, .8f, 1 }, val[5] = { .82f, .27f, .12f, .21f, .59f };
    float t = borne(((x - X0) * .6157f + (y - Y0) * .788f) / (W0 * .6157f + H0 * .788f), 0, 1); int k = 0; while (k < 3 && t > pos[k + 1]) k++;
    return val[k] + (val[k + 1] - val[k]) * (t - pos[k]) / (pos[k + 1] - pos[k]);
}
static void bord(R4 r, float rayon, float force)
{
    POUR_FORME(r, rayon, 0)
        if (D > .5f || D < -5 * e) continue;
        float c = borne(.58f * e + .5f - fabsf(D + .6f * e), 0, 1) * reflet((float)x, (float)y, X0, Y0, W0, H0), i = doux(-4.5f * e, -e, D) * borne(.5f - D, 0, 1) * .07f;
        meler(P, 255, 255, 255, force * (c + i));
    FIN_FORME
}
static void plaque(R4 r, float rayon, DWORD teinte, float a1, float fonce, int ombre)
{
    if (ombre) { R4 o = r4(r.x + 2, r.y + 11, r.w - 4, r.h - 4); POUR_FORME(o, rayon, 24) meler(P, 2, 4, 16, .47f * (1 - doux(-22 * e, 22 * e, D))); FIN_FORME }
    {
        POUR_FORME(r, rayon, 0)
            float c = borne(.5f - D, 0, 1); if (c <= 0) continue;
            int sx = (int)borne(CX + (x - CX) / 1.06f, 0, LE - 1.f), sy = (int)borne(CY + (y - CY) / 1.06f, 0, HE - 1.f);
            DWORD v = flou.p[(size_t)sy * LE + sx], n = v; float t = borne((y - Y0) / H0, 0, 1), d = borne(((x - X0) * .42f + (y - Y0) * .91f) / (W0 * .42f + H0 * .91f), 0, 1);
            meler(&n, 9, 14, 32, fonce);
            if (a1 > 0) melerC(&n, teinte, a1 * (1 - .55f * d));
            meler(&n, 255, 255, 255, t < .28f ? .17f + (.04f - .17f) * t / .28f : t < .7f ? .04f * (.7f - t) / .42f : .055f * (t - .7f) / .3f);
            melerC(P, n, c);
        FIN_FORME
    }
    bord(r, rayon, 1);
}
static void trait(float x1, float y1, float x2, float y2, DWORD c, float ep)
{
    float ax = ox + x1 * e, ay = oy + y1 * e, bx = ox + x2 * e, by = oy + y2 * e, h = ep * e / 2, dx = bx - ax, dy = by - ay, l = dx * dx + dy * dy;
    int xa = max(zoneClip.left, (int)(min(ax, bx) - h) - 1), xb = min(zoneClip.right, (int)(max(ax, bx) + h) + 2), ya = max(zoneClip.top, (int)(min(ay, by) - h) - 1), yb = min(zoneClip.bottom, (int)(max(ay, by) + h) + 2);
    for (int y = ya; y < yb; y++) for (int x = xa; x < xb; x++)
    {
        float px = x + .5f - ax, py = y + .5f - ay, t = l > 0 ? borne((px * dx + py * dy) / l, 0, 1) : 0, qx = px - t * dx, qy = py - t * dy;
        float a = borne(h + .5f - sqrtf(qx * qx + qy * qy), 0, 1); if (a > 0) melerC(toile.p + (size_t)y * LE + x, c, a);
    }
}
static void coche(R4 r, DWORD c, float ep) { trait(r.x + r.w * .18f, r.y + r.h * .54f, r.x + r.w * .41f, r.y + r.h * .76f, c, ep); trait(r.x + r.w * .41f, r.y + r.h * .76f, r.x + r.w * .83f, r.y + r.h * .27f, c, ep); }
// Roue qui tourne
static void roue(R4 r, double temps)
{
    float debut = (float)fmod(temps * 5.2, 6.2832);
    contour(r, r.w / 2, BLANC, .2f, 3);
    POUR_FORME(r, r.w / 2, 2)
        float c = borne(1.5f * e + .5f - fabsf(D), 0, 1), a = atan2f(y + .5f - CY, x + .5f - CX) - debut; while (a < 0) a += 6.2832f;
        if (c > 0 && a < 1.75f) melerC(P, BLEU, c);
    FIN_FORME
}

// ------------------------------------------------------------------ Texte
static int demi, leger, droite, milegere;     // polices « Segoe UI Semibold », « Light », normale et « Semilight » presentes ou non dans WinPE
static int CALLBACK trouve(const LOGFONTW *a, const TEXTMETRICW *b, DWORD t, LPARAM p) { (void)a; (void)b; (void)t; *(int *)p = 1; return 0; }
// Microsoft a retire la « Segoe UI » normale de l'image de demarrage, pas son italique : tout le texte courant sortait penche
static int CALLBACK trouveDroite(const LOGFONTW *a, const TEXTMETRICW *b, DWORD t, LPARAM p) { (void)b; (void)t; if (!a->lfItalic && a->lfWeight <= FW_MEDIUM) *(int *)p = 1; return 1; }
static HFONT police(char style, float taille)    // n normal, g gras, l leger
{
    static struct { char s; int t; HFONT f; } c[40]; static int n;
    int t = (int)(taille * e * 4 + .5f);
    for (int i = 0; i < n; i++) if (c[i].s == style && c[i].t == t) return c[i].f;
    HFONT f = CreateFontW(-(int)(taille * e + .5f), 0, 0, 0, style == 'g' ? (demi ? FW_NORMAL : FW_SEMIBOLD) : FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY, VARIABLE_PITCH | FF_SWISS,
                          style == 'g' && demi ? L"Segoe UI Semibold" : style == 'l' && leger ? L"Segoe UI Light" : style != 'g' && !droite && milegere ? L"Segoe UI Semilight" : L"Segoe UI");
    if (n < 40) { c[n].s = style; c[n].t = t; c[n++].f = f; }
    return f;
}
static float mesure(const WCHAR *t, int n, char style, float taille) { SIZE s; SelectObject(dcToile, police(style, taille)); GetTextExtentPoint32W(dcToile, t, n < 0 ? lstrlenW(t) : n, &s); return s.cx / e; }
// h : -1 gauche, 0 centre, 1 droite ; lignes : retour a la ligne, sinon une seule ligne centree en hauteur
static void texte(const WCHAR *t, R4 r, char style, float taille, DWORD c, int h, int lignes)
{
    RECT q = { (int)(ox + r.x * e + .5f), (int)(oy + r.y * e + .5f), (int)(ox + (r.x + r.w) * e + .5f), (int)(oy + (r.y + r.h) * e + .5f) };
    SelectObject(dcToile, police(style, taille)); SetTextColor(dcToile, RGB((c >> 16) & 255, (c >> 8) & 255, c & 255));
    DrawTextW(dcToile, t, -1, &q, DT_NOPREFIX | (h < 0 ? DT_LEFT : h ? DT_RIGHT : DT_CENTER) | (lignes ? DT_WORDBREAK : DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS));
}
static void logo(float x, float y, float haut, const BYTE *a, int w, int h)
{
    float k = haut * e / h; int W = (int)(w * k), H = (int)(h * k), X = (int)(ox + x * e), Y = (int)(oy + y * e);
    for (int j = 0; j < H; j++) for (int i = 0; i < W; i++)
    {
        if (X + i < zoneClip.left || X + i >= zoneClip.right || Y + j < zoneClip.top || Y + j >= zoneClip.bottom) continue;
        // moyenne des points d'origine couverts par ce pixel (ou interpolation si l'image est agrandie)
        float u = (i + .5f) / k, v = (j + .5f) / k, d = max(.5f, .5f / k), s = 0; int n = 0;
        for (float b = v - d; b < v + d; b += .5f) for (float c = u - d; c < u + d; c += .5f) { int p = (int)c, q = (int)b; if (p >= 0 && q >= 0 && p < w && q < h) s += a[q * w + p]; n++; }
        meler(toile.p + (size_t)(Y + j) * LE + X + i, 255, 255, 255, s / n / 255);
    }
}

// ------------------------------------------------------------------ Preparation
static void preparerDessin(int l, int h, float largeur, float hauteur)
{
    LE = l; HE = h; e = min(l / (largeur + 44), h / (hauteur + 40)); if (e > 3) e = 3;
    ox = floorf((l - largeur * e) / 2); oy = floorf((h - hauteur * e) / 2);
    BITMAPINFO b = { { sizeof(BITMAPINFOHEADER), l, -h, 1, 32, BI_RGB, 0, 0, 0, 0, 0 } }; void *bits = 0;
    dcToile = CreateCompatibleDC(0); SelectObject(dcToile, CreateDIBSection(dcToile, &b, DIB_RGB_COLORS, &bits, 0, 0)); SetBkMode(dcToile, TRANSPARENT);
    toile.w = l; toile.h = h; toile.p = (DWORD *)bits;
    LOGFONTW f = { 0 }; f.lfCharSet = DEFAULT_CHARSET;
    lstrcpyW(f.lfFaceName, L"Segoe UI Semibold"); EnumFontFamiliesExW(dcToile, &f, (FONTENUMPROCW)trouve, (LPARAM)&demi, 0);
    lstrcpyW(f.lfFaceName, L"Segoe UI Light"); EnumFontFamiliesExW(dcToile, &f, (FONTENUMPROCW)trouve, (LPARAM)&leger, 0);
    lstrcpyW(f.lfFaceName, L"Segoe UI"); EnumFontFamiliesExW(dcToile, &f, (FONTENUMPROCW)trouveDroite, (LPARAM)&droite, 0);
    lstrcpyW(f.lfFaceName, L"Segoe UI Semilight"); EnumFontFamiliesExW(dcToile, &f, (FONTENUMPROCW)trouve, (LPARAM)&milegere, 0);
    allouer(&fond, l, h); allouer(&flou, l, h); allouer(&base, l, h);
    dessinerFond(&fond); flouter(&fond, &flou, 16 * e, 1.12f, .03f); tout();
}
static void copier(Img *d, const Img *s)
{
    for (int y = zoneClip.top; y < zoneClip.bottom; y++) memcpy(d->p + (size_t)y * LE + zoneClip.left, s->p + (size_t)y * LE + zoneClip.left, (size_t)(zoneClip.right - zoneClip.left) * 4);
}
#endif
