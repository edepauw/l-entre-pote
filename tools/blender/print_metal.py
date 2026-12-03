# Draws the chest print of the metal t-shirt (system Python with Pillow, not Blender).
#
# Run: python tools/blender/print_metal.py <out.png>
#
# An invented band, in the usual look: the name in pointed blackletter, a horned skull
# with crossed lightning bolts, flames behind, bone white and blood red on black. The
# background is the shirt's own black, so the edge of the print never shows.

import sys
from math import sin, cos, pi
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = sys.argv[1]
N = 1024
BLACK = (10, 10, 12)
BONE = (232, 226, 205)
RED = (178, 24, 20)
ORANGE = (235, 110, 25)
SHADOW = (60, 55, 50)

img = Image.new("RGB", (N, N), BLACK)
d = ImageDraw.Draw(img)

# --- flames behind the skull: uneven tongues of fire, a yellow heart in the red
import random
rnd = random.Random(7)


def tongue(cx, base, h, w, lean, fill):
    pts_l, pts_r = [], []
    for k in range(25):
        t = k / 24
        y = base - h * t
        sway = sin(t * pi * 1.6 + cx * 0.05) * 22 * t + lean * t * t
        half = w * (1 - t) ** 0.8
        pts_l.append((cx + sway - half, y))
        pts_r.append((cx + sway + half, y))
    fd.polygon(pts_l + pts_r[::-1], fill=fill)


fire = Image.new("RGB", (N, N), BLACK)
fd = ImageDraw.Draw(fire)
for layer, (col, scale) in enumerate(((RED, 1.0), (ORANGE, 0.72), ((250, 200, 60), 0.42))):
    for i in range(11):
        cx = 170 + i * 68 + rnd.uniform(-15, 15)
        mid = 1.0 - abs(cx - 512) / 420
        h = (260 + 260 * mid + rnd.uniform(-50, 50)) * scale
        tongue(cx, 930, h, 62 * (0.6 + 0.4 * scale), rnd.uniform(-40, 40), col)
fire = fire.filter(ImageFilter.GaussianBlur(2))
# the bottom of the fire fades into the black
fade = Image.new("L", (N, N), 255)
fdd = ImageDraw.Draw(fade)
for y in range(840, N):
    fdd.line((0, y, N, y), fill=int(255 * max(0.0, 1 - (y - 840) / 90)))
img.paste(fire, (0, 0), fade)
d = ImageDraw.Draw(img)


# --- two lightning bolts crossed behind the skull
def bolt(x0, y0, x1, y1, width):
    n = 6
    pts = [(x0, y0)]
    for k in range(1, n):
        t = k / n
        off = 55 if k % 2 else -55
        pts.append((x0 + (x1 - x0) * t + off, y0 + (y1 - y0) * t))
    pts.append((x1, y1))
    for a_, b_ in zip(pts, pts[1:]):
        d.line((a_, b_), fill=SHADOW, width=width + 10)
    for a_, b_ in zip(pts, pts[1:]):
        d.line((a_, b_), fill=(250, 230, 120), width=width)


bolt(215, 330, 800, 900, 26)
bolt(809, 330, 224, 900, 26)


# --- horns: crescents curling up and out from the temples
def bez(p0, p1, p2, n=30):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]) for t in [k / n for k in range(n + 1)]]


def horn(side):
    bx = 512 + side * 120
    tip = (512 + side * 330, 250)
    outer = bez((bx + side * 10, 520), (512 + side * 330, 520), tip)
    inner = bez(tip, (512 + side * 250, 470), (bx - side * 25, 450))
    d.polygon(outer + inner, fill=BONE, outline=SHADOW)
    # rings on the horn
    for t in (0.35, 0.55, 0.72):
        a_ = outer[int(t * 30)]
        b_ = inner[30 - int(t * 30)]
        d.line((a_, b_), fill=SHADOW, width=4)


horn(1)
horn(-1)

# --- the skull
d.ellipse((352, 370, 672, 680), fill=BONE, outline=SHADOW, width=6)       # cranium
d.polygon([(372, 600), (652, 600), (620, 700), (404, 700)], fill=BONE)    # cheekbones
d.rounded_rectangle((420, 660, 604, 800), radius=36, fill=BONE, outline=SHADOW, width=6)  # jaw
d.polygon([(372, 600), (404, 700), (420, 700)], fill=SHADOW)
d.polygon([(652, 600), (620, 700), (604, 700)], fill=SHADOW)
d.ellipse((398, 515, 498, 625), fill=BLACK)   # eye sockets
d.ellipse((526, 515, 626, 625), fill=BLACK)
d.ellipse((434, 556, 462, 586), fill=RED)     # a red glow in the eyes
d.ellipse((562, 556, 590, 586), fill=RED)
d.polygon([(512, 630), (484, 688), (512, 680), (540, 688)], fill=BLACK)   # nose
for k in range(6):                                                         # teeth
    x = 438 + k * 25
    d.rounded_rectangle((x, 716, x + 21, 770), radius=8, fill=BONE, outline=SHADOW, width=4)
d.line((442, 743, 584, 743), fill=SHADOW, width=4)
d.line((470, 385, 452, 450), fill=SHADOW, width=5)   # a crack
d.line((452, 450, 478, 488), fill=SHADOW, width=5)

# --- the band name, pointed blackletter with a red shadow
try:
    font = ImageFont.truetype("C:/Windows/Fonts/swgothe.ttf", 150)
except OSError:
    font = ImageFont.load_default()
name = "Tonnerre Noir"
bb = d.textbbox((0, 0), name, font=font)
tw, th = bb[2] - bb[0], bb[3] - bb[1]
if tw > N - 60:
    font = ImageFont.truetype("C:/Windows/Fonts/swgothe.ttf", int(150 * (N - 60) / tw))
    bb = d.textbbox((0, 0), name, font=font)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
x = (N - tw) // 2 - bb[0]
y = 70 - bb[1]
for dx, dy in ((6, 6), (8, 8)):
    d.text((x + dx, y + dy), name, font=font, fill=RED)
d.text((x, y), name, font=font, fill=BONE, stroke_width=3, stroke_fill=SHADOW)
# thorns under the name
for k in range(13):
    cx = 140 + k * 62
    d.polygon([(cx - 14, 70 + th + 40), (cx + 14, 70 + th + 40), (cx, 70 + th + 40 + (40 if k % 2 else 22))], fill=BONE)
d.line((120, 70 + th + 40, 904, 70 + th + 40), fill=BONE, width=8)

img.save(OUT)
print("PRINT", OUT)
