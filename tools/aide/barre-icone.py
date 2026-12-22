# Dessine barre.ico, l'icone de l'Aide MCIE a cote de l'heure (Python 3 et Pillow) : un M blanc sur fond bleu, lisible des 16 pixels.
# Images non compressees (BMP), comprises par toutes les versions de .NET. A relancer depuis la racine du depot si le dessin change.
import struct
from PIL import Image, ImageDraw

def dessin(s):
    k = 8; S = s * k
    fond = Image.new('RGBA', (S, S)); d = ImageDraw.Draw(fond)
    for y in range(S):
        t = y / (S - 1); d.line((0, y, S, y), fill=(int(70 - 46 * t), int(150 - 60 * t), 255, 255))
    forme = Image.new('L', (S, S), 0); ImageDraw.Draw(forme).rounded_rectangle((0, 0, S - 1, S - 1), radius=int(S * .24), fill=255)
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0)); im.paste(fond, (0, 0), forme); d = ImageDraw.Draw(im)
    a = int(S * (.21 if s < 24 else .24)); b = S - a; w = int(max(2 * k, S * .125)); haut, bas, m, v = int(S * .25), int(S * .76), S // 2, int(S * .6)
    d.rectangle((a, haut, a + w, bas), fill='white'); d.rectangle((b - w, haut, b, bas), fill='white')
    d.polygon([(a, haut), (a + w * 1.25, haut), (m, v - w * .95), (b - w * 1.25, haut), (b, haut), (m + w * .45, v + w * .25), (m - w * .45, v + w * .25)], fill='white')
    return im.resize((s, s), Image.LANCZOS)

def bmp(im):
    s = im.width; r, g, b, a = im.transpose(Image.FLIP_TOP_BOTTOM).split()
    pixels = Image.merge('RGBA', (b, g, r, a)).tobytes(); ligne = (s + 31) // 32 * 4; alpha = a.load(); masque = bytearray(ligne * s)
    for y in range(s):
        for x in range(s):
            if alpha[x, y] < 128: masque[y * ligne + x // 8] |= 128 >> x % 8
    return struct.pack('<IiiHHIIiiII', 40, s, s * 2, 1, 32, 0, len(pixels) + len(masque), 0, 0, 0, 0) + pixels + bytes(masque)

tailles = [16, 20, 24, 28, 32, 40, 48, 64]; images = [bmp(dessin(s)) for s in tailles]
entete = struct.pack('<HHH', 0, 1, len(tailles)); place = 6 + 16 * len(tailles)
for s, i in zip(tailles, images): entete += struct.pack('<BBBBHHII', s, s, 0, 0, 1, 32, len(i), place); place += len(i)
open('tools/aide/barre.ico', 'wb').write(entete + b''.join(images))
