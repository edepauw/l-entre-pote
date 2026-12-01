# Blender 2.93 script: the boss's smartphone, held in his right hand (first-person item).
# Run: blender -b -P tools/blender/phone.py -- <out_dir>
# The phone faces -Y (the camera). Its screen is a separate plane named "ecran" whose UVs
# cover the whole display, so the game can put a live SubViewport on it.

import bpy, sys, os, math
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from kit import reset, mat, box, cyl, sphere, join
import kit

out_dir = sys.argv[sys.argv.index("--") + 1]

W, H, T = 0.074, 0.156, 0.0095

reset()
case = mat("coque", (0.95, 0.45, 0.12, 1), rough=0.45)
bezel = mat("bord", (0.03, 0.03, 0.035, 1), rough=0.25)
metal = mat("alu", (0.75, 0.76, 0.8, 1), metal=0.9, rough=0.3)
glass = mat("objectif", (0.05, 0.06, 0.1, 1), metal=0.5, rough=0.05)
skin = mat("skin", (0.96, 0.72, 0.56, 1), rough=0.55)
sleeve = mat("manche", (0.95, 0.95, 0.92, 1), rough=0.7)
sticker = mat("sticker", (1.0, 0.85, 0.2, 1), rough=0.6)

# Body: a chunky orange case with very round corners, black front glass.
box("coque", (W + 0.006, T + 0.004, H + 0.006), (0, 0.001, 0), case, 0.009, 6)
box("facade", (W, 0.002, H), (0, -T / 2 - 0.0005, 0), bezel, 0.006, 5)
# Screen plane, slightly in front of the black glass.
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, -T / 2 - 0.0018, 0.0))
scr = bpy.context.active_object
scr.name = "ecran"
scr.rotation_euler = (math.pi / 2, 0, 0)
scr.scale = (W - 0.006, H - 0.008, 1)
bpy.ops.object.transform_apply(rotation=True, scale=True)
scr.data.materials.append(mat("ecran", (0.1, 0.1, 0.1, 1)))
# Side buttons and the camera bump on the back.
box("volume", (0.002, 0.004, 0.022), (-W / 2 - 0.0035, 0, 0.035), metal, 0.001)
box("power", (0.002, 0.004, 0.016), (W / 2 + 0.0035, 0, 0.04), metal, 0.001)
box("bloc_photo", (0.03, 0.004, 0.03), (-0.016, T / 2 + 0.003, 0.055), bezel, 0.006, 4)
for dx, dz in ((-0.024, 0.062), (-0.009, 0.062), (-0.024, 0.047)):
    cyl("objectif", 0.0055, 0.003, (dx, T / 2 + 0.0055, dz), glass, rot=(math.pi / 2, 0, 0), verts=16)
cyl("sticker", 0.012, 0.001, (0.012, T / 2 + 0.0035, -0.03), sticker, rot=(math.pi / 2, 0, 0), verts=20)

# The hand: chunky like our potes. Palm and fingers stay behind the phone and only peek
# out of its left edge; the thumb rests along the right edge, off the screen.
palm = box("paume", (0.066, 0.026, 0.075), (0.006, T / 2 + 0.016, -0.045), skin, 0.013, 4)
parts = [palm]
for i in range(3):
    parts.append(sphere("doigt%d" % i, 0.0105, (-W / 2 - 0.001, T / 2 + 0.002, -0.012 - i * 0.022), skin, scale=(1.25, 1.0, 0.95), segs=14))
th = sphere("pouce", 0.011, (W / 2 + 0.006, 0.0, -0.03), skin, scale=(0.9, 1.0, 2.4), segs=14)
th.rotation_euler = (0, -0.35, 0)
parts.append(th)
join(parts, "main")
cyl("poignet", 0.025, 0.12, (0.022, T / 2 + 0.03, -0.12), skin, rot=(0.3, -0.2, 0), verts=16)
cyl("manche", 0.034, 0.25, (0.05, T / 2 + 0.05, -0.26), sleeve, rot=(0.3, -0.2, 0), verts=16)

kit.export("phone", out_dir)
print("PHONE DONE")
