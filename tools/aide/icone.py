# Dessine le logo de l'Aide MCIE : un M en verre liquide sur fond noir. Python 3, Pillow, numpy, scipy. A lancer depuis la racine du depot :
#   python3 tools/aide/icone.py
# Produit tools/aide/aide.ico (logiciel, raccourcis, installateur), barre.ico (a cote de l'heure) et icone-1024.png.
# Les petites tailles ont un M plus gras et plus clair, sinon le verre devient gris et illisible.
import io, struct
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates

N = 1024                                                                    # chaque taille est dessinee en grand, puis reduite

LUEURS = [(.22, .20, .36, .34, (190, 228, 255)), (.80, .84, .34, .34, (120, 150, 255)), (.52, .60, .26, .22, (150, 225, 255)), (.80, .22, .24, .26, (205, 190, 255)), (.20, .84, .24, .22, (110, 215, 255))]

def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def segment(X, Y, a, b):                                                    # distance a un trait
    dx, dy = b[0] - a[0], b[1] - a[1]; t = np.clip(((X - a[0]) * dx + (Y - a[1]) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(X - a[0] - t * dx, Y - a[1] - t * dy)

def flou(a, s):
    p = gaussian_filter(a[::4, ::4], s / 4, mode='nearest'); return np.asarray(Image.fromarray(p.astype(np.float32)).resize((N, N), Image.BICUBIC))

def dessin(petit):                                                          # petit : 0 (grandes tailles) a 1 (16 pixels)
    Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / N; X += .5 / N; Y += .5 / N
    # tuile noire
    r = .225; qx, qy = np.abs(X - .5) - (.5 - r), np.abs(Y - .5) - (.5 - r)
    dt = -(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r)      # distance au bord, positive dedans
    tuile = np.clip(dt * N + .5, 0, 1)
    rgb = np.zeros((N, N, 3), np.float32) + np.array([4, 5, 8], np.float32)
    rgb += (18 * np.exp(-(((X - .30) / .55) ** 2 + ((Y + .02) / .34) ** 2)))[..., None] * np.array([.80, .90, 1.10])             # lumiere douce en haut
    ang = (X + Y - 1)
    fil = np.exp(-((dt - .0025) / .0042) ** 2)                               # arete de verre de la tuile : la separe d'un fond d'ecran noir
    rgb += (fil * (26 + 120 * lisse(.15, .85, -ang) + 60 * lisse(.35, .9, ang)) * (1 - .35 * petit))[..., None]
    # le M
    e = .068 + .016 * petit; g, d, h, b, m = .240 - .015 * petit, .760 + .015 * petit, .275 - .015 * petit, .725 + .015 * petit, .610 + .01 * petit
    traits = [segment(X, Y, *t) for t in [((g, b), (g, h)), ((g, h), (.5, m)), ((.5, m), (d, h)), ((d, h), (d, b))]]
    s = np.minimum.reduce(traits) - e
    k = .017 * (1 - petit) + .003                                           # creux arrondis : le verre coule dans les angles, sans epaissir les traits
    s = distance_transform_edt(s < k) / N - k; s = np.where(s > -k + 1 / N, s, -1)
    dehors = distance_transform_edt(s <= 0) / N; s = np.where(s > 0, s, -dehors).astype(np.float32); s = gaussian_filter(s, 1.2)
    dedans = np.clip(s * N + .5, 0, 1)
    # lueur et ombre du verre sur le fond
    rgb *= (1 - .55 * flou(np.roll(dedans, int(.022 * N), 0), 26) * (1 - dedans))[..., None]
    rgb += (flou(dedans, 60) * (1 - dedans) * 40 * (1 - petit))[..., None] * np.array([.35, .62, 1.0])
    # surface bombee
    t = np.clip(s / e, 0, 1); z = np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1)); relief = gaussian_filter(z * dedans, 9)
    gy, gx = np.gradient(gaussian_filter(s, 7)); n = np.hypot(gx, gy) + 1e-9; ux, uy = -gx / n, -gy / n                   # vers l'exterieur du trait
    ry, rx = np.gradient(relief); nx, ny = -rx * N * .055, -ry * N * .055; q = np.sqrt(1 + nx ** 2 + ny ** 2); nx, ny = nx / q, ny / q
    # refraction de lueurs placees derriere le verre, decalee selon la couleur : irisation sur les aretes
    lueur = np.zeros((N, N, 3), np.float32)
    for cx, cy, lx, ly, c in LUEURS: lueur += np.exp(-(((X - cx) / lx) ** 2 + ((Y - cy) / ly) ** 2))[..., None] * np.array(c, np.float32)
    verre = np.empty_like(rgb)
    for i, f in enumerate((.15, .21, .27)):
        dec = (1 - z) ** .7 * f * N
        verre[..., i] = map_coordinates(lueur[..., i], [Y * N + uy * dec, X * N + ux * dec], order=1, mode='nearest')
    verre = verre * (.64 + .08 * petit) + 26 + 84 * petit
    # reflets : grande lumiere en haut a gauche, petite en bas a droite, filet sur l'arete
    haut = np.clip(-(nx * .50 + ny * .87), 0, 1); bas = np.clip(nx * .55 + ny * .83, 0, 1)
    v = lisse(.10, .75, haut) * 120 + lisse(.25, .85, bas) * 70
    arete = np.exp(-((s - .0045) / .0042) ** 2) * (38 + 200 * np.clip(-(ux * .5 + uy * .87), 0, 1) + 150 * np.clip(ux * .55 + uy * .83, 0, 1))
    creux = np.exp(-((t - .34) / .15) ** 2) * 30 * (1 - petit)
    verre = verre + (v * (1 - .3 * petit) + arete - creux)[..., None] * np.array([.97, 1.0, 1.03])
    rgb = rgb * (1 - dedans[..., None]) + np.clip(verre, 0, 255) * dedans[..., None]
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), tuile * 255]).round().astype(np.uint8), 'RGBA')

def bmp(im):                                                                # image non compressee, comprise par toutes les versions de .NET
    s = im.width; r, g, b, a = im.transpose(Image.FLIP_TOP_BOTTOM).split()
    pixels = Image.merge('RGBA', (b, g, r, a)).tobytes(); ligne = (s + 31) // 32 * 4; alpha = a.load(); masque = bytearray(ligne * s)
    for y in range(s):
        for x in range(s):
            if alpha[x, y] < 128: masque[y * ligne + x // 8] |= 128 >> x % 8
    return struct.pack('<IiiHHIIiiII', 40, s, s * 2, 1, 32, 0, len(pixels) + len(masque), 0, 0, 0, 0) + pixels + bytes(masque)

def png(im):
    f = io.BytesIO(); im.save(f, 'PNG'); return f.getvalue()

def ico(chemin, images):
    entete = struct.pack('<HHH', 0, 1, len(images)); place = 6 + 16 * len(images); suite = b''
    for im in images:
        o = png(im) if im.width >= 256 else bmp(im); c = im.width % 256
        entete += struct.pack('<BBBBHHII', c, c, 0, 0, 1, 32, len(o), place + len(suite)); suite += o
    open(chemin, 'wb').write(entete + suite)

def image(s):
    petit = float(np.clip((80 - s) / 52, 0, 1)); cle = round(petit, 2)
    if cle not in faits: faits[cle] = dessin(cle)
    return faits[cle].resize((s, s), Image.LANCZOS)

if __name__ == '__main__':
    faits = {}
    ico('tools/aide/aide.ico', [image(s) for s in (16, 20, 24, 28, 32, 40, 48, 64, 72, 96, 128, 256)])
    ico('tools/aide/barre.ico', [image(s) for s in (16, 20, 24, 28, 32, 40, 48, 64)])
    dessin(0).save('tools/aide/icone-1024.png')
