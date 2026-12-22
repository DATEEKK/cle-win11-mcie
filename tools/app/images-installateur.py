# Dessine les images des installateurs pour les ecrans regles a 125, 150 et 200 % (Python 3 et Pillow, police Inter).
# Les images a 100 % (installer/images/*.bmp) restent celles d'origine, sauf celles de l'Aide MCIE (*-aide*.bmp), qui a son propre logo (tools/aide/icone.py). A relancer seulement si le logo ou un texte change.
import sys
from PIL import Image, ImageDraw, ImageFont
POLICES = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/fonts/opentype/inter/"
S = 4   # dessin 4 fois plus grand, puis reduit : bords lisses

def degrade(l, h, haut, bas):
    im = Image.new("RGB", (1, h))
    for y in range(h): im.putpixel((0, y), tuple(round(a + (b - a) * y / max(1, h - 1)) for a, b in zip(haut, bas)))
    return im.resize((l, h))

def case(k, titre, texte, haut, bas, bord, choisie):
    z = k * S; l, h = round(216 * k), round(136 * k); im = Image.new("RGB", (l * S, h * S), (240, 240, 240))
    r = lambda *v: [x * z for x in v]
    d = ImageDraw.Draw(im); d.rounded_rectangle(r(2.7, 2.7, 213.3, 133.3), 16 * z, fill=bord)
    masque = Image.new("L", im.size, 0); ImageDraw.Draw(masque).rounded_rectangle(r(4.7, 4.7, 211.3, 131.3), 14 * z, fill=255)
    im.paste(degrade(im.width, im.height, haut, bas), (0, 0), masque)
    d = ImageDraw.Draw(im)
    d.text((20 * z, 77.5 * z), titre, font=ImageFont.truetype(POLICES + "Inter-SemiBold.otf", 30 * z), fill=(255, 255, 255) if choisie else (42, 51, 71), anchor="ls")
    d.text((21 * z, 104 * z), texte, font=ImageFont.truetype(POLICES + "Inter-Regular.otf", 12.6 * z), fill=(225, 233, 255) if choisie else (107, 116, 137), anchor="ls")
    if choisie:
        d.ellipse(r(170, 18, 196, 44), fill=(255, 255, 255)); p = [(177, 31.4), (181.4, 35.6), (189, 27)]
        d.line([(x * z, y * z) for x, y in p], fill=bord, width=round(3 * z), joint="curve")
        for x, y in p: d.ellipse(r(x - 1.5, y - 1.5, x + 1.5, y + 1.5), fill=bord)
    else: d.ellipse(r(170.4, 18.4, 195.6, 43.6), outline=(174, 182, 198), width=round(2 * z))
    return im.resize((l, h), Image.LANCZOS)

def poser(im, nom, x, y, l, k):
    a = Image.open(nom).convert("RGBA"); t = (round(l * k), round(l * k * a.height / a.width)); a = a.resize(t, Image.LANCZOS)
    im.paste(a, (round(x * k), round(y * k)), a)

LOGO = "MCIE/Assets/logo.png"
def bandeaux(k, icone, fin):             # images de cote et du haut de l'installateur
    cote = degrade(round(164 * k), round(314 * k), (22, 38, 68), (7, 11, 21)); poser(cote, icone, 34, 46, 96, k); poser(cote, LOGO, 14, 170, 134.5, k)
    barre = Image.new("L", (cote.width * S, cote.height * S), 0); ImageDraw.Draw(barre).rounded_rectangle([20 * k * S, 280 * k * S, 145 * k * S, 285 * k * S], 2.5 * k * S, fill=255)
    cote.paste((92, 168, 255), (0, 0), barre.resize(cote.size, Image.LANCZOS)); cote.save(f"installer/images/cote{fin}.bmp")
    entete = degrade(round(150 * k), round(57 * k), (22, 38, 68), (7, 11, 21)); poser(entete, LOGO, 6, 9, 88, k); poser(entete, icone, 98, 6, 45, k); entete.save(f"installer/images/entete{fin}.bmp")

bandeaux(1, "tools/aide/icone-1024.png", "-aide")
for pct in (125, 150, 200):
    k = pct / 100
    for nom, titre, texte, haut, bas, bord in (("pro", "Pro", "Pour un client sans contrat", (34, 120, 255), (15, 73, 214), (13, 72, 214)), ("contrat", "Contrat", "Pour un client sous contrat", (141, 74, 240), (92, 40, 190), (91, 38, 191))):
        case(k, titre, texte, haut, bas, bord, True).save(f"installer/images/choix-{nom}-1-{pct}.bmp")
        case(k, titre, texte, (255, 255, 255), (255, 255, 255), (195, 202, 214), False).save(f"installer/images/choix-{nom}-0-{pct}.bmp")
    bandeaux(k, "tools/app/icone-1024.png", f"-{pct}"); bandeaux(k, "tools/aide/icone-1024.png", f"-aide-{pct}")
