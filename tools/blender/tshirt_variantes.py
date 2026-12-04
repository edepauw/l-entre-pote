# Colour variants of the game's t-shirts: the same motif on other cloth, in other ink.
#
#   python tools/blender/tshirt_variantes.py
#
# Reads models/potes/tshirts/<name>.png and writes <name>_<variant>.png next to it (each pote
# picks any of them at random, see PoteBody). Three kinds:
# - a motif in one ink on plain cloth (adiass, northfuck, lacock, dick, cumwhite): how far each
#   pixel is from the cloth towards the ink (by brightness) says how much ink it has; the new
#   shirt is the new cloth with the new ink in the same amount (edges stay smooth);
# - a print in its own colours on black (sperm, metal): what stands out of the black is the
#   print, kept as it is; the black becomes the new cloth;
# - goofy: drawn again (the text in the new ink, the stripe as it is).

import os
from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, "..", "..", "models", "potes", "tshirts"))
TEX = os.path.join(HERE, "base", "textures")
mask = Image.open(os.path.join(TEX, "tshirt_base.png")).split()[3]
SIZE = mask.size

WHITE = (245, 245, 242)
INK = (18, 18, 19)

# name: (cloth now, ink now), [(variant, new cloth, new ink)]
ONE_INK = {
    "adiass": ((8, 8, 9), WHITE, [("marine", (30, 38, 70), WHITE), ("rouge", (170, 28, 34), WHITE),
                                  ("blanc", (236, 236, 232), INK)]),
    "northfuck": ((230, 230, 227), (17, 17, 17), [("noir", (14, 14, 15), (240, 240, 236)),
                                                  ("rouge", (180, 36, 36), WHITE),
                                                  ("jaune", (236, 186, 40), INK),
                                                  ("vert", (28, 80, 52), (240, 240, 236))]),
    "lacock": ((228, 187, 187), (250, 248, 246), [("marine", (30, 40, 72), WHITE),
                                                  ("vert", (40, 120, 76), WHITE),
                                                  ("ciel", (150, 190, 225), (255, 255, 255)),
                                                  ("blanc", (236, 236, 232), (34, 110, 70))]),
    "dick": ((8, 8, 9), WHITE, [("blanc", (236, 236, 232), INK), ("rouge", (176, 30, 36), WHITE),
                                ("gris", (140, 140, 142), INK), ("bleu", (40, 90, 170), WHITE)]),
    "cumwhite": ((238, 234, 220), (44, 41, 38), [("noir", (16, 16, 17), (236, 234, 224)),
                                                 ("gris", (120, 120, 122), (240, 240, 236)),
                                                 ("orange", (232, 120, 40), INK)]),
}
ON_BLACK = {
    "sperm": [("blanc", (236, 236, 232)), ("gris", (130, 130, 132)), ("marine", (28, 36, 66))],
    "metal": [("anthracite", (52, 52, 56))],
}
GOOFY = [("noir", (16, 16, 17), (236, 232, 220)), ("creme", (232, 224, 200), (30, 24, 20)),
         ("vert", (24, 84, 52), (240, 236, 224))]


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def on_cloth(img, cloth):
    """The shirt's pieces over the cloth colour (outside them it does not matter)."""
    out = Image.new("RGB", SIZE, cloth)
    out.paste(img, (0, 0), mask)
    return out


made = []
for name, (cloth, ink, variants) in ONE_INK.items():
    src = Image.open(os.path.join(GAME, name + ".png")).convert("RGB")
    lc, li = lum(cloth), lum(ink)
    amount = src.convert("L").point(lambda v: max(0, min(255, int((v - lc) / (li - lc) * 255))))
    for var, new_cloth, new_ink in variants:
        out = Image.composite(Image.new("RGB", SIZE, new_ink), Image.new("RGB", SIZE, new_cloth), amount)
        on_cloth(out, new_cloth).save(os.path.join(GAME, "%s_%s.png" % (name, var)))
        made.append("%s_%s" % (name, var))

for name, variants in ON_BLACK.items():
    src = Image.open(os.path.join(GAME, name + ".png")).convert("RGB")
    r, g, b = src.split()
    brightest = ImageChops.lighter(ImageChops.lighter(r, g), b)
    printed = brightest.point(lambda v: max(0, min(255, int((v - 22) * 255 / 36))))
    for var, new_cloth in variants:
        out = Image.composite(src, Image.new("RGB", SIZE, new_cloth), printed)
        on_cloth(out, new_cloth).save(os.path.join(GAME, "%s_%s.png" % (name, var)))
        made.append("%s_%s" % (name, var))

# Goofy, drawn again.
S = 4
W_ = 390
f = ImageFont.truetype("georgiab.ttf", 100 * S)
t = Image.new("L", (800 * S, 200 * S), 0)
ImageDraw.Draw(t).text((20, 20), "GOOFY", font=f, fill=255)
t = t.crop(t.getbbox())
th = round(W_ * t.height / t.width)
t = t.resize((W_, th), Image.LANCZOS)
green, red = (24, 104, 62), (178, 28, 38)
sh = 30
stripe = Image.new("RGBA", (W_, sh), green + (255,))
ImageDraw.Draw(stripe).rectangle([0, sh // 3, W_, 2 * sh // 3], fill=red + (255,))
top = 181 + round(0.24 * (888 - 181))
for var, cloth, ink in GOOFY:
    out = Image.new("RGBA", SIZE, cloth + (255,))
    ti = Image.new("RGBA", (W_, th), ink + (255,))
    ti.putalpha(t)
    out.alpha_composite(ti, (512 - W_ // 2, top))
    out.alpha_composite(stripe, (512 - W_ // 2, top + th + 18))
    on_cloth(out.convert("RGB"), cloth).save(os.path.join(GAME, "goofy_%s.png" % var))
    made.append("goofy_" + var)

print(len(made), "variantes :", ", ".join(made))
