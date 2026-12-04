# The t-shirt's working files, to draw motifs on (after base_tshirt.py).
#
#   python tools/blender/tshirt_patron.py
#
# Writes, in tools/blender/base/textures/ (all 2048 x 1024, the shirt's own picture: what is
# drawn at a place lands at that place on the shirt):
# - tshirt_base.png: the shirt's pieces, front on the left (seen from in front), back on the
#   right (seen from behind), plain black cloth, see-through everywhere else. Draw on it.
# - tshirt_base_imprime.png: the same with the print the shirt has now.
# - tshirt_guides.png: a see-through layer to lay over it while drawing (outlines, the middle
#   of each piece, the sides in faint orange where a motif comes out stretched). Not part of
#   the shirt.
# Then: python tools/blender/tshirt_appliquer.py <your drawing.png>

import json
import os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(HERE, "base", "textures")
data = json.load(open(os.path.join(TEX, "tshirt_faces.json"), encoding="utf-8"))
W, H = data["largeur"], data["hauteur"]


def pt(uv):
    return (uv[0] * W, (1.0 - uv[1]) * H)


# Where the shirt is in the picture.
mask = Image.new("L", (W, H), 0)
md = ImageDraw.Draw(mask)
for f in data["faces"]:
    md.polygon([pt(p) for p in f["uv"]], fill=255)

now = Image.open(os.path.join(TEX, "tshirt_motifs.png")).convert("RGBA")
cloth = now.getpixel((2, 2))
plain = Image.new("RGBA", (W, H), cloth)
clear = Image.new("RGBA", (W, H), (0, 0, 0, 0))
Image.composite(plain, clear, mask).save(os.path.join(TEX, "tshirt_base.png"))
Image.composite(now, clear, mask).save(os.path.join(TEX, "tshirt_base_imprime.png"))

# The guides.
g = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(g)
for f in data["faces"]:
    if f["etire"] > 1.8:
        d.polygon([pt(p) for p in f["uv"]], fill=(255, 150, 60, 70))
count = {}
for f in data["faces"]:
    ps = [tuple(round(c, 5) for c in p) for p in f["uv"]]
    for i in range(len(ps)):
        e = tuple(sorted((ps[i], ps[(i + 1) % len(ps)])))
        count[e] = count.get(e, 0) + 1
for (a, b), n in count.items():
    if n == 1:
        d.line([pt(a), pt(b)], fill=(90, 200, 255, 200), width=2)
for x in (W * 0.25, W * 0.75):
    for y in range(0, H, 24):
        d.line([(x, y), (x, y + 12)], fill=(90, 200, 255, 160), width=2)
g.save(os.path.join(TEX, "tshirt_guides.png"))
print("dans", TEX, ": tshirt_base.png, tshirt_base_imprime.png, tshirt_guides.png")
