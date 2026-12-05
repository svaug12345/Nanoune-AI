"""Logo Nanoune AI : N « scanlines » sarcelle + AI terminal, sur pluie Matrix."""
import random, sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

OUT = sys.argv[1]
S = 2048  # on dessine en 2x puis on réduit
k = S / 1024
random.seed(7)

def hexa(h, a=255):
    h = h.lstrip('#'); return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

def fond():
    img = Image.new('RGBA', (S, S))
    px = img.load()
    c0, c1 = hexa('#15403F'), hexa('#060F11')
    cx, cy = S / 2, S * 0.42
    import math
    for y in range(S):
        for x in range(0, S):
            d = min(1, math.hypot(x - cx, y - cy) / (S * 0.75))
            px[x, y] = tuple(int(c0[i] + (c1[i] - c0[i]) * d) for i in range(3)) + (255,)
    # pluie
    pluie = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(pluie)
    fs = int(56 * k)
    font = ImageFont.truetype('C:/Windows/Fonts/msgothic.ttc', fs)
    glyphes = 'ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉ0123456789'
    cols = S // fs
    for c in range(cols):
        tete = random.randint(2, S // fs + 4)
        long = random.randint(5, 16)
        for j in range(long):
            r = tete - j
            if r < 0: break
            a = 255 if j == 0 else int(200 * (1 - j / long))
            col = hexa('#C9FFF8', 230) if j == 0 else hexa('#20B2A6', a)
            d.text((c * fs, r * fs), random.choice(glyphes), font=font, fill=col)
    pluie = Image.blend(Image.new('RGBA', (S, S), (0, 0, 0, 0)), pluie, 0.42)
    img.alpha_composite(pluie.filter(ImageFilter.GaussianBlur(1.2 * k)))
    return img

def contenu(scale=1.0):
    """Le N + « AI▮ », sur fond transparent."""
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    def P(x, y):  # coordonnées 1024 -> canvas, avec échelle autour du centre
        return ((512 + (x - 512) * scale) * k, (512 + (y - 512) * scale) * k)

    # --- masque du N
    m = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(m)
    x0, x1, y0, y1, w = 326, 698, 214, 606, 88
    d.polygon([P(x0, y0), P(x0 + w, y0), P(x0 + w, y1), P(x0, y1)], fill=255)
    d.polygon([P(x1 - w, y0), P(x1, y0), P(x1, y1), P(x1 - w, y1)], fill=255)
    d.polygon([P(x0, y0), P(x0 + w + 6, y0), P(x1, y1), P(x1 - w - 6, y1)], fill=255)
    # scanlines : fines coupures horizontales, plus serrées vers le bas
    y = y0 + 40
    while y < y1:
        gap = 5 + (y - y0) / (y1 - y0) * 9
        d.rectangle([P(0, y), P(1024, y + gap)], fill=0)
        y += 34 - (y - y0) / (y1 - y0) * 12
    # --- dégradé vertical accent -> teal
    grad = Image.new('RGBA', (S, S))
    gd = ImageDraw.Draw(grad)
    top, bot = hexa('#7FF0E4'), hexa('#0F7C7B')
    for yy in range(S):
        t = min(1, max(0, (yy / k - 200) / 430))
        gd.line([(0, yy), (S, yy)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
    N = Image.new('RGBA', (S, S), (0, 0, 0, 0)); N.paste(grad, mask=m)

    # halo
    halo = Image.new('RGBA', (S, S), hexa('#3CC2B8', 0))
    halo.putalpha(m.filter(ImageFilter.GaussianBlur(34 * k)).point(lambda v: int(v * 0.9)))
    lay.alpha_composite(halo)
    # décalage « glitch » bleu
    ghost = Image.new('RGBA', (S, S), hexa('#6FB0DD', 0))
    ghost.putalpha(m.point(lambda v: int(v * 0.55)))
    lay.alpha_composite(ImageChops.offset(ghost, int(-11 * k * scale), int(3 * k * scale)))
    lay.alpha_composite(N)

    # --- AI + curseur
    f = ImageFont.truetype('C:/Windows/Fonts/consolab.ttf', int(150 * k * scale))
    txt = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    td = ImageDraw.Draw(txt)
    bb = td.textbbox((0, 0), 'AI', font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    cw = 62 * k * scale  # largeur curseur
    total = tw + 22 * k * scale + cw
    tx = S / 2 - total / 2
    ty = P(0, 668)[1]
    td.text((tx - bb[0], ty - bb[1]), 'AI', font=f, fill=hexa('#E6F1F1'))
    td.rectangle([tx + tw + 22 * k * scale, ty, tx + total, ty + th], fill=hexa('#5FE0D2'))
    glow = txt.filter(ImageFilter.GaussianBlur(14 * k * scale))
    glow = Image.composite(Image.new('RGBA', (S, S), hexa('#20B2A6')), Image.new('RGBA', (S, S), (0, 0, 0, 0)), glow.split()[3])
    lay.alpha_composite(glow)
    lay.alpha_composite(txt)
    return lay

os.makedirs(OUT, exist_ok=True)
bg = fond()
full = bg.copy(); full.alpha_composite(contenu(1.0))
fg = contenu(1.0)  # icône adaptative : contenu dans la zone sûre
r = lambda im, n: im.resize((n, n), Image.LANCZOS)
r(full, 1024).save(f'{OUT}/icon.png')
r(bg, 1024).save(f'{OUT}/icon-bg.png')
r(fg, 1024).save(f'{OUT}/icon-fg.png')
r(full, 512).save(f'{OUT}/logo.png')
print('ok')
