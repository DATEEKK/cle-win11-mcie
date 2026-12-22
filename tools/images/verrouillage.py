# Dessine l'ecran de verrouillage (MCIE/Assets/verrouillage-mcie.jpg, 3840 x 2160) : le logo de l'image fournie par MCIE, et le reflet du haut
# en verre liquide, dans les memes gris. Python 3, Pillow, numpy, scipy. 
# Usage, depuis la racine du depot : python3 tools/images/verrouillage.py tools/images/verrouillage-origine.jpg MCIE/Assets/verrouillage-mcie.jpg
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

K = 2; L, H = 1920 * K, 1080 * K
X, Y = np.meshgrid(np.arange(L, dtype=np.float32) / K, np.arange(H, dtype=np.float32) / K)
x = X[0]

def flou(a, s):                       # flou large, calcule en quart de taille
    p = a[::4, ::4]; p = gaussian_filter(p, s * K / 4, mode='nearest')
    return np.asarray(Image.fromarray(p).resize((L, H), Image.BICUBIC))

def arc(points):                      # courbe reguliere passant par trois points
    return np.polyval(np.polyfit(*zip(*points), 2), x)

# Bords des nappes de verre, de l'arriere vers l'avant. La premiere suit la courbe de l'image d'origine.
nappes = [
    dict(bord=arc([(0, 694), (1010, 468), (1920, 0)]), epais=150, corps=27, reflet=1.0, eclat=720),
    dict(bord=arc([(0, 455), (900, 372), (1740, 0)]) + 26 * np.sin(x / 300 + .6), epais=128, corps=11, reflet=.8, eclat=430),
    dict(bord=arc([(0, 262), (640, 168), (1230, 0)]) + 20 * np.sin(x / 210 + 2.2), epais=108, corps=9, reflet=.7, eclat=260),
]
im = np.zeros((H, L), np.float32)
lumiere = np.exp(-((X / 1500) ** 2 + (Y / 620) ** 2))                       # la lumiere vient du coin en haut a gauche, comme sur l'original
for n in nappes:
    f = n['bord'].astype(np.float32); pente = np.gradient(f, x).astype(np.float32); norme = np.sqrt(1 + pente ** 2)
    d = (f - Y) / norme                                                     # distance au bord, positive dans le verre
    dedans = np.clip(d * K + .5, 0, 1)
    t = np.clip(d / n['epais'], 0, 1); bombe = np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1)); pli = 1 - bombe      # tranche arrondie : 1 au bord, 0 au plat
    # refraction : ce qui est derriere glisse vers le bord dans l'arrondi
    dec = pli ** 1.4 * 150 * K
    nx, ny = -pente / norme, 1 / norme
    derriere = map_coordinates(im, [Y * K - ny * dec, X * K - nx * dec], order=1, mode='nearest')
    corps = n['corps'] * (.25 + .95 * lumiere) * (.55 + .45 * np.clip(d / 420, 0, 1))
    # le long du bord, la lumiere varie doucement : forte a gauche et au milieu, eteinte aux extremites
    long = (.22 + .62 * np.exp(-((X - n['eclat']) / 330) ** 2) + .30 * np.exp(-((X - n['eclat'] - 760) / 260) ** 2)) * np.clip((1920 - X) / 420, 0, 1) ** .7
    fil = (np.exp(-((d - 1.8) / 1.5) ** 2) * 135 + np.exp(-((d - 3) / 9) ** 2) * 26) * long            # filet de lumiere sur l'arete, et son eclat
    tranche = (pli ** 1.7 * 40 + np.exp(-((t - .50) / .20) ** 2) * 15) * long                      # lumiere prise dans l'epaisseur, puis reflet interieur
    creux = np.exp(-((t - .17) / .10) ** 2) * 13                                                  # ombre fine entre les deux
    verre = derriere * (1.0 + .25 * pli) + corps + n['reflet'] * (fil + tranche) - creux * long
    halo = flou(dedans, 34) * (1 - dedans) * 15 * long                        # lueur sous le verre
    ombre = 1 - .30 * flou(dedans, 16) * (1 - dedans)
    im = np.where(dedans > 0, verre * dedans + im * (1 - dedans), im * ombre + halo); im = np.clip(im, 0, 255)

# Voile de lumiere tres doux en haut a gauche
im += 5 * np.exp(-(((X - 120) / 560) ** 2 + ((Y + 40) / 260) ** 2))
im += np.random.default_rng(7).normal(0, .55, im.shape)                      # grain invisible : pas de marches dans les degrades

source = Image.open(sys.argv[1]).convert('RGB'); logo = Image.new('RGB', source.size); zone = (1150, 625, 1830, 1000)
logo.paste(source.crop(zone), (zone[0] - 70, zone[1] - 50))              # un peu rentre : entier aussi sur les ecrans 3:2 et 21:9, ou Windows rogne les bords
logo = np.asarray(logo.resize((L, H), Image.LANCZOS)).astype(np.float32)
logo = np.where(logo.max(2, keepdims=True) < 14, 0, logo)
rvb = np.maximum(np.repeat(np.clip(im, 0, 255)[..., None], 3, 2), logo)
Image.fromarray(rvb.round().astype(np.uint8)).save(sys.argv[2], quality=93, subsampling=0)
