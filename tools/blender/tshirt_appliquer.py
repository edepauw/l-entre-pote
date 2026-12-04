# Puts a drawing on a t-shirt.
#
#   python tools/blender/tshirt_appliquer.py <drawing.png> <name>
#
# The drawing is a 2048 x 1024 picture drawn on tshirt_base.png (or tshirt_base_imprime.png):
# whatever is see-through in it becomes the shirt's black cloth. It becomes a t-shirt of the
# game, models/potes/tshirts/<name>.png: each pote puts on one of those at random (PoteBody).
# "metal" is also the one in the character's model (tshirt_motifs.png: export again with
# base_anims.py after changing it).

import os
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(HERE, "base", "textures")
GAME = os.path.normpath(os.path.join(HERE, "..", "..", "models", "potes", "tshirts"))
name = sys.argv[2] if len(sys.argv) > 2 else "metal"
OUT = os.path.join(GAME, name + ".png")

src = Image.open(sys.argv[1]).convert("RGBA")
if src.size != (2048, 1024):
    print("attention : le dessin fait %d x %d, mis à 2048 x 1024" % src.size)
    src = src.resize((2048, 1024), Image.LANCZOS)
cloth = Image.open(os.path.join(TEX, "tshirt_base.png")).convert("RGBA")
color = next((p for p in cloth.getdata() if p[3] == 255), (8, 8, 9, 255))
out = Image.alpha_composite(Image.new("RGBA", (2048, 1024), color), src)
os.makedirs(GAME, exist_ok=True)
out.convert("RGB").save(OUT)
if name == "metal":
    out.convert("RGB").save(os.path.join(TEX, "tshirt_motifs.png"))
print("t-shirt :", OUT)
