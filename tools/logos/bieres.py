# The bar's beers: parodies of the world's best-known ones. Names changed, everything drawn
# again here (shapes, colours, the feel of the typography), nothing taken from the real
# labels.
#
#   python tools/logos/bieres.py
#
# Writes models/bar/bieres/<id>_logo.png (512 x 512, see-through around the label: on the
# glass, the tap handle, the order bubble, the phone), <id>_bande.png (1024 x 256, the band
# round the keg: the brand's colour with the label twice) and planche.png (all of them).
# The ids are those of Catalog.DRINKS.

import math
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "models", "bar", "bieres"))
F = "C:/Windows/Fonts/"
S = 2048                # drawn this big, then scaled down to 512
C = S // 2


def font(name, size):
    return ImageFont.truetype(F + name, int(size))


def fit(d, text, name, max_w, max_h, start=None):
    """The biggest size of `name` that fits text in max_w x max_h."""
    size = start or max_h
    while size > 8:
        f = font(name, size)
        b = d.textbbox((0, 0), text, font=f)
        if b[2] - b[0] <= max_w and b[3] - b[1] <= max_h:
            return f
        size *= 0.94
    return font(name, 8)


def text(d, xy, s, name, max_w, max_h, fill, stroke=0, stroke_fill=None, anchor="mm"):
    f = fit(d, s, name, max_w, max_h)
    d.text(xy, s, font=f, fill=fill, anchor=anchor, stroke_width=int(stroke), stroke_fill=stroke_fill)


def star(d, cx, cy, r, fill, points=5, inner=0.42, rot=-90):
    pts = []
    for i in range(points * 2):
        a = math.radians(rot + i * 180 / points)
        rr = r if i % 2 == 0 else r * inner
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=fill)


def crown(d, cx, cy, w, fill, horns=False):
    h = w * 0.55
    x0, x1 = cx - w / 2, cx + w / 2
    pts = [(x0, cy + h / 2), (x0, cy - h * 0.1), (cx - w * 0.25, cy + h * 0.15), (cx, cy - h / 2),
           (cx + w * 0.25, cy + h * 0.15), (x1, cy - h * 0.1), (x1, cy + h / 2)]
    d.polygon(pts, fill=fill)
    for x in (x0, cx, x1):
        d.ellipse([x - w * 0.06, cy - h * 0.62 + (0 if x == cx else h * 0.42), x + w * 0.06, cy - h * 0.5 + (0 if x == cx else h * 0.42)], fill=fill)
    if horns:
        # two horns curling up and out of the sides, thick at the base, thin at the tip
        for sx in (-1, 1):
            for k in range(24):
                t = k / 23
                x = cx + sx * (w * 0.45 + w * 0.42 * t)
                y = cy - h * 0.05 - h * 1.25 * math.sin(t * math.pi * 0.62)
                r = w * (0.09 * (1 - t) + 0.015)
                d.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def rounded(d, box, r, fill, outline=None, width=0):
    d.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=int(width))


def canvas():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


# --- each beer: returns (picture 2048x2048, brand colour for the keg) --------------------

def kro():
    img, d = canvas()
    red, white = (200, 22, 36), (255, 255, 255)
    # heraldic shield, red, a white chevron and checks
    top, bot = 260, 1500
    shield = [(560, top), (1488, top), (1488, 900)]
    for k in range(1, 21):
        t = k / 20
        shield.append((1488 - 464 * t + 0 * t, 900 + (bot - 900) * math.sin(t * math.pi / 2)))
    for k in range(20, -1, -1):
        t = k / 20
        shield.append((560 + 464 * t, 900 + (bot - 900) * math.sin(t * math.pi / 2)))
    d.polygon(shield, fill=red, outline=white, width=26)
    for i in range(4):
        for j in range(2):
            if (i + j) % 2 == 0:
                d.rectangle([620 + i * 202, 320 + j * 150, 620 + i * 202 + 202, 320 + j * 150 + 150], fill=white)
    d.polygon([(640, 1000), (C, 720), (1408, 1000), (1408, 1110), (C, 840), (640, 1110)], fill=white)
    # ribbon
    d.polygon([(180, 1330), (1868, 1330), (1800, 1480), (1868, 1630), (180, 1630), (248, 1480)], fill=red)
    d.rectangle([300, 1360, 1748, 1600], fill=red, outline=white, width=10)
    text(d, (C, 1478), "KRONENBOURRE", "timesbd.ttf", 1380, 190, white)
    text(d, (C, 1760), "bourré depuis 16h04", "georgiai.ttf", 1100, 110, red, 8, white)
    return img, red


def carl():
    img, d = canvas()
    green, white = (0, 112, 60), (255, 255, 255)
    rounded(d, [120, 420, 1928, 1628], 220, green, white, 30)
    crown(d, C, 620, 320, white)
    # a hop leaf
    d.ellipse([1500, 520, 1640, 700], fill=(150, 200, 90))
    text(d, (C, 1030), "Carlsberk", "segoescb.ttf", 1600, 480, white)
    text(d, (C, 1430), "Probablement la pire bière du monde", "georgiai.ttf", 1500, 110, white)
    return img, green


def hein():
    img, d = canvas()
    green, black, red, white = (0, 128, 62), (16, 16, 16), (225, 30, 40), (245, 245, 240)
    d.ellipse([160, 360, 1888, 1690], fill=white)
    d.ellipse([210, 410, 1838, 1640], fill=green)
    d.ellipse([260, 460, 1788, 1590], outline=(210, 220, 210), width=14)
    star(d, C, 640, 150, red)
    d.rectangle([160, 860, 1888, 1190], fill=black)
    d.line([(160, 875), (1888, 875)], fill=(200, 200, 200), width=10)
    d.line([(160, 1175), (1888, 1175)], fill=(200, 200, 200), width=10)
    text(d, (C, 1015), "heinekon", "arialbd.ttf", 1450, 300, white)
    text(d, (C, 1340), "PREMIUM QUALITÉ DOUTEUSE", "arialbd.ttf", 1100, 90, white)
    return img, green


def seize():
    img, d = canvas()
    navy, gold, red, white = (18, 38, 92), (212, 170, 70), (200, 30, 40), (250, 250, 250)
    rounded(d, [260, 220, 1788, 1828], 120, navy, gold, 28)
    d.rectangle([330, 1130, 1718, 1150], fill=gold)
    d.rectangle([330, 1175, 1718, 1190], fill=red)
    text(d, (C, 820), "1669", "georgia.ttf", 1300, 640, white)
    text(d, (C, 1380), "SEIZE CENT SOIXANTE-NEUF", "georgiab.ttf", 1300, 120, gold)
    text(d, (C, 1560), "bière de luxe (presque)", "georgiai.ttf", 1000, 100, white)
    crown(d, C, 370, 220, gold)
    return img, navy


def stella():
    img, d = canvas()
    red, gold, white = (196, 20, 40), (200, 160, 60), (252, 250, 244)
    # cartouche with cut corners
    def cart(m):
        x0, y0, x1, y1 = 140 + m, 500 + m, 1908 - m, 1548 - m
        k = 120 - m * 0.5
        return [(x0 + k, y0), (x1 - k, y0), (x1, y0 + k), (x1, y1 - k), (x1 - k, y1), (x0 + k, y1), (x0, y1 - k), (x0, y0 + k)]
    d.polygon(cart(0), fill=red)
    d.polygon(cart(26), fill=gold)
    d.polygon(cart(46), fill=white)
    star(d, C, 330, 170, red)
    # the hunting horn (it has become something else)
    d.arc([C - 260, 560, C + 260, 900], 200, 340, fill=gold, width=40)
    d.polygon([(C + 230, 640), (C + 330, 560), (C + 330, 760)], fill=gold)
    text(d, (C, 1060), "STELLA", "timesbd.ttf", 1450, 300, red)
    text(d, (C, 1320), "PARTOUZE", "timesbd.ttf", 1300, 220, red)
    text(d, (C, 1700), "ANNO MCMLXIX", "timesbd.ttf", 900, 110, gold)
    return img, red


def corn():
    img, d = canvas()
    navy, gold, white, lime = (22, 40, 110), (230, 180, 40), (250, 248, 238), (120, 190, 60)
    rounded(d, [160, 380, 1888, 1668], 300, white, gold, 22)
    crown(d, C, 640, 360, gold, horns=True)
    text(d, (C, 1080), "Cornard", "swgothe.ttf", 1500, 420, navy)
    text(d, (C, 1420), "EXTRA", "timesbd.ttf", 600, 160, gold, 6, navy)
    d.ellipse([1560, 1420, 1800, 1660], fill=lime, outline=(80, 140, 30), width=16)
    d.ellipse([1600, 1460, 1760, 1620], fill=(200, 230, 150))
    return img, white


def bit():
    img, d = canvas()
    red, white, navy = (200, 20, 38), (255, 255, 255), (20, 30, 70)
    # bowtie
    bow = [(140, 620), (C - 140, 860), (C + 140, 860), (1908, 620), (1908, 1430), (C + 140, 1190), (C - 140, 1190), (140, 1430)]
    d.polygon(bow, fill=white)
    inner = [(200, 700), (C - 140, 920), (C + 140, 920), (1848, 700), (1848, 1350), (C + 140, 1130), (C - 140, 1130), (200, 1350)]
    d.polygon(inner, fill=red)
    text(d, (C, 1020), "Bitweiser", "swscrps.ttf", 1560, 380, white, 10, navy)
    text(d, (C, 1600), "THE KING OF BITES", "arialbd.ttf", 1200, 120, red)
    return img, red


def desp():
    img, d = canvas()
    green, red, yellow, black = (0, 120, 70), (210, 30, 30), (250, 200, 30), (20, 20, 20)
    rounded(d, [140, 300, 1908, 1748], 160, green)
    # sun rays, inside the label only
    rays = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    for k in range(16):
        a = math.radians(k * 22.5)
        rd.polygon([(C, 760), (C + math.cos(a) * 1400, 760 + math.sin(a) * 1400), (C + math.cos(a + 0.12) * 1400, 760 + math.sin(a + 0.12) * 1400)], fill=(20, 140, 85, 255))
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle([140, 300, 1908, 1748], radius=160, fill=255)
    img.paste(rays, (0, 0), Image.composite(rays, Image.new("RGBA", (S, S)), m).split()[3])
    d = ImageDraw.Draw(img)
    d.ellipse([C - 260, 500, C + 260, 1020], fill=yellow)
    text(d, (C + 14, 1214), "DÉSESPÉRADOS", "ariblk.ttf", 1650, 300, black)
    text(d, (C, 1200), "DÉSESPÉRADOS", "ariblk.ttf", 1650, 300, red, 12, yellow)
    text(d, (C, 1520), "goût téquila et regrets", "georgiai.ttf", 1300, 120, yellow)
    return img, green


def leche():
    img, d = canvas()
    red, gold, cream, dark = (150, 20, 25), (215, 170, 70), (250, 236, 200), (90, 10, 15)
    # pointed arch window
    arch = [(360, 1800), (360, 900)]
    for k in range(1, 20):
        t = k / 20
        a = math.pi - t * math.pi / 2
        arch.append((1688 - 1328 + 1328 * (1 - math.cos(t * math.pi / 2)) * 0.5 + 0, 900 - 640 * math.sin(t * math.pi / 2)))
    arch = [(360, 1800), (360, 900), (C, 220), (1688, 900), (1688, 1800)]
    d.polygon(arch, fill=red, outline=gold, width=36)
    # leading of the stained glass
    for x in (700, 1024, 1348):
        d.line([(x, 520 if x == 1024 else 760), (x, 1760)], fill=dark, width=14)
    for y in (1000, 1500):
        d.line([(380, y), (1668, y)], fill=dark, width=14)
    d.rectangle([420, 1060, 1628, 1440], fill=dark)
    text(d, (C, 1240), "Lèche", "swgothe.ttf", 1150, 330, cream)
    text(d, (C, 1640), "BLONDE D'ABBAYE", "timesbd.ttf", 1100, 120, gold)
    # the leaning bell tower
    d.polygon([(C - 60, 820), (C + 80, 820), (C + 120, 520), (C + 20, 420), (C - 40, 540)], fill=gold)
    return img, red


def guin():
    img, d = canvas()
    black, gold, cream = (18, 16, 14), (200, 160, 70), (240, 228, 200)
    rounded(d, [180, 220, 1868, 1828], 80, black, gold, 20)
    # the harp, with its strings gone slack
    d.line([(760, 1080), (760, 380)], fill=gold, width=46)
    d.arc([760 - 40, 300, 1360, 760], 180, 330, fill=gold, width=46)
    d.line([(760, 1080), (1290, 600)], fill=gold, width=36)
    for k in range(7):
        x = 830 + k * 66
        top = 430 + k * 22
        bot = 1000 - k * 60
        pts = [(x, top), (x + 18 * math.sin(1), (top + bot) / 2 + 20), (x, bot)]
        d.line(pts, fill=gold, width=10)
    text(d, (C, 1360), "GUIGNASSE", "GARABD.TTF", 1500, 300, cream)
    text(d, (C, 1620), "Good things come to those who wét", "georgiai.ttf", 1400, 100, gold)
    return img, black


def ducul():
    img, d = canvas()
    red, white = (200, 16, 30), (255, 255, 255)
    rounded(d, [180, 420, 1868, 1628], 60, white, red, 40)
    d.rectangle([260, 500, 1788, 520], fill=red)
    d.rectangle([260, 1528, 1788, 1548], fill=red)
    text(d, (C, 1000), "Ducul", "swgothe.ttf", 1450, 560, red)
    text(d, (C, 1400), "BIÈRE TRÈS FORTE · 8,5 %", "arialbd.ttf", 1300, 110, red)
    return img, white


def schwep():
    img, d = canvas()
    yellow, black, white = (250, 215, 50), (20, 20, 20), (255, 250, 220)
    rounded(d, [160, 460, 1888, 1588], 120, yellow, black, 14)
    for (x, y, r) in [(330, 600, 60), (420, 760, 34), (1700, 620, 50), (1620, 1450, 70), (1760, 1340, 34), (300, 1420, 40)]:
        d.ellipse([x - r, y - r, x + r, y + r], outline=white, width=14)
    text(d, (C, 1000), "Schwepètes", "timesbi.ttf", 1450, 360, black)
    text(d, (C, 1360), "INDIAN TONIQUE · DEPUIS 1783", "arialbd.ttf", 1200, 100, black)
    return img, yellow


BEERS = [("kro", kro), ("carl", carl), ("hein", hein), ("seize", seize), ("stella", stella), ("corn", corn),
         ("bit", bit), ("desp", desp), ("leche", leche), ("guin", guin), ("ducul", ducul), ("schwep", schwep)]


def main():
    os.makedirs(OUT, exist_ok=True)
    logos = []
    for bid, draw in BEERS:
        big, colour = draw()
        box = big.getbbox()
        big = big.crop(box)
        # square, centred, a little room round it
        side = int(max(big.size) * 1.06)
        sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        sq.paste(big, ((side - big.width) // 2, (side - big.height) // 2), big)
        logo = sq.resize((512, 512), Image.LANCZOS)
        logo.save(os.path.join(OUT, bid + "_logo.png"))
        band = Image.new("RGBA", (1024, 256), colour + (255,))
        small = logo.resize((232, 232), Image.LANCZOS)
        for x in (256, 768):
            band.alpha_composite(small, (x - 116, 12))
        band.convert("RGB").save(os.path.join(OUT, bid + "_bande.png"))
        logos.append(logo)
    sheet = Image.new("RGBA", (4 * 256, 3 * 256), (60, 56, 52, 255))
    for i, lg in enumerate(logos):
        sheet.alpha_composite(lg.resize((240, 240), Image.LANCZOS), ((i % 4) * 256 + 8, (i // 4) * 256 + 8))
    sheet.convert("RGB").save(os.path.join(OUT, "planche.png"))
    print(len(logos), "bières dans", OUT)


if __name__ == "__main__":
    main()
