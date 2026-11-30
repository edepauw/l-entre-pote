# Blender 2.93 script: builds the bar props and exports them as glTF.
# Run: blender -b -P tools/blender/bar_props.py -- <out_dir>
# Chunky, bevelled, flat saturated colours (the game is stylized, not realistic).
# Blender axes: X width, -Y is the front (Godot +Z), Z up.

import bpy, bmesh, sys, os, random, math

out_dir = sys.argv[sys.argv.index("--") + 1]
random.seed(7)


sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from kit import reset, mat, box, cyl, join
import kit


def export(name):
    kit.export(name, out_dir)


# ------------------------------------------------------------------ comptoir

def comptoir():
    reset()
    wood = mat("bois", (0.6, 0.3, 0.13, 1), rough=0.45)
    dark = mat("noir", (0.04, 0.035, 0.03, 1), rough=0.6)
    zinc = mat("zinc", (0.82, 0.85, 0.88, 1), metal=0.6, rough=0.3)
    brass = mat("laiton", (1.0, 0.72, 0.25, 1), metal=0.8, rough=0.3)
    W = 3.5
    box("corps", (W, 0.72, 0.9), (0, 0.04, 0.55), wood, 0.04, 3)
    box("plinthe", (W - 0.04, 0.66, 0.1), (0, 0.07, 0.05), dark)
    # Raised panels on the front.
    n = 5
    pw = (W - 0.3) / n
    for i in range(n):
        x = -W / 2 + 0.15 + pw * (i + 0.5)
        box("cadre%d" % i, (pw - 0.08, 0.04, 0.62), (x, -0.33, 0.55), mat("bois_clair", (0.75, 0.42, 0.2, 1), rough=0.45), 0.02, 3)
        box("panneau%d" % i, (pw - 0.22, 0.04, 0.46), (x, -0.36, 0.55), wood, 0.04, 4)
    # Moulding under the top.
    box("moulure", (W + 0.04, 0.78, 0.05), (0, 0.04, 0.975), wood, 0.015)
    # Zinc top with a rounded nose.
    box("zinc", (W + 0.2, 0.9, 0.06), (0, 0.0, 1.02), zinc, 0.025, 3)
    cyl("nez", 0.04, W + 0.2, (0, -0.45, 1.01), zinc, rot=(0, math.pi / 2, 0))
    # Brass foot rail with brackets.
    cyl("repose_pied", 0.035, W - 0.1, (0, -0.52, 0.2), brass, rot=(0, math.pi / 2, 0))
    for i in range(5):
        x = -W / 2 + 0.1 + i * (W - 0.2) / 4
        cyl("patte%d" % i, 0.012, 0.2, (x, -0.43, 0.2), brass, rot=(math.pi / 2, 0, 0))
    # Beer tap tower.
    cyl("colonne", 0.035, 0.36, (-0.3, 0.1, 1.22), brass)
    cyl("traverse", 0.03, 0.5, (-0.3, 0.1, 1.4), brass, rot=(0, math.pi / 2, 0))
    for i, c in enumerate([(0.8, 0.1, 0.1, 1), (0.1, 0.3, 0.8, 1), (0.9, 0.7, 0.1, 1)]):
        x = -0.48 + i * 0.18
        cyl("bec%d" % i, 0.012, 0.08, (x, 0.04, 1.36), brass)
        cyl("manette%d" % i, 0.016, 0.16, (x, 0.08, 1.5), dark)
        cyl("pastille%d" % i, 0.022, 0.03, (x, 0.08, 1.59), mat("tap%d" % i, c, rough=0.4))
    # Drip tray.
    box("egouttoir", (0.6, 0.14, 0.02), (-0.3, -0.05, 1.05), zinc, 0.004)
    # Bartender side: two shelves.
    box("etagere1", (W - 0.2, 0.3, 0.025), (0, 0.27, 0.5), wood)
    box("etagere2", (W - 0.2, 0.3, 0.025), (0, 0.27, 0.15), wood)
    export("comptoir")


# ------------------------------------------------------------------ vitrine tabac

def vitrine():
    reset()
    wood = mat("bois", (0.6, 0.3, 0.13, 1), rough=0.45)
    dark = mat("noir", (0.04, 0.035, 0.03, 1), rough=0.6)
    back = mat("fond", (0.98, 0.93, 0.8, 1), rough=0.8)
    W, D, H = 2.4, 0.4, 2.3
    box("cote_g", (0.06, D, H), (-W / 2 + 0.03, 0, H / 2), wood, 0.008)
    box("cote_d", (0.06, D, H), (W / 2 - 0.03, 0, H / 2), wood, 0.008)
    box("dessus", (W + 0.06, D + 0.04, 0.08), (0, -0.01, H - 0.04), wood, 0.012)
    box("fond", (W - 0.1, 0.02, H - 0.9), (0, D / 2 - 0.02, 0.85 + (H - 0.9) / 2), back)
    # Lower cabinet with drawers.
    box("bas", (W - 0.06, D, 0.8), (0, 0, 0.42), wood, 0.008)
    for i in range(3):
        x = -W / 2 + 0.05 + (W - 0.1) * (i + 0.5) / 3
        box("tiroir%d" % i, ((W - 0.1) / 3 - 0.05, 0.03, 0.62), (x, -D / 2 - 0.01, 0.44), wood, 0.012)
        cyl("poignee%d" % i, 0.012, 0.18, (x, -D / 2 - 0.04, 0.68), mat("laiton", (0.85, 0.62, 0.3, 1), 1.0, 0.25), rot=(0, math.pi / 2, 0))
    box("plinthe", (W - 0.06, D - 0.04, 0.06), (0, 0.01, 0.03), dark)
    # Shelves full of anonymous packs.
    palettes = [
        ((0.98, 0.98, 0.95, 1), "blanc"), ((0.95, 0.2, 0.2, 1), "rouge"), ((0.2, 0.45, 0.95, 1), "bleu"),
        ((0.15, 0.15, 0.2, 1), "noir_p"), ((1.0, 0.78, 0.2, 1), "or"), ((0.2, 0.75, 0.4, 1), "vert"),
        ((0.95, 0.5, 0.15, 1), "orange"), ((0.7, 0.3, 0.85, 1), "violet"),
    ]
    pmats = [mat("paquet_" + n, c, 0.3 if n in ("or", "argent") else 0.0, 0.45) for c, n in palettes]
    packs = {m.name: [] for m in pmats}
    shelf_z = [0.9 + i * 0.235 for i in range(6)]
    for z in shelf_z:
        box("tablette", (W - 0.12, D - 0.06, 0.02), (0, 0.01, z), wood)
        x = -W / 2 + 0.1
        run = 0
        m = random.choice(pmats)
        while x < W / 2 - 0.1:
            if run <= 0:
                m = random.choice(pmats)
                run = random.randint(3, 7)
            for row in range(1):
                o = box("p", (0.07, 0.03, 0.11), (x, -0.08 + row * 0.04, z + 0.065), m, 0.008)
                o.rotation_euler = (math.radians(-8), 0, 0)
                packs[m.name].append(o)
            x += 0.078
            run -= 1
    for name, objs in packs.items():
        if objs:
            join(objs, name)
    # Glass doors over the shelves.
    glass = mat("vitre", (0.85, 0.9, 0.95, 0.12), rough=0.05)
    for sx in (-1, 1):
        box("porte%d" % sx, ((W - 0.12) / 2 - 0.01, 0.012, H - 0.95), (sx * (W - 0.12) / 4, -D / 2 + 0.01, 0.86 + (H - 0.95) / 2), glass)
        box("montant%d" % sx, (0.03, 0.02, H - 0.95), (sx * 0.015, -D / 2 + 0.005, 0.86 + (H - 0.95) / 2), wood)
    # Light strip under the top.
    box("lumiere", (W - 0.2, 0.03, 0.02), (0, -0.08, H - 0.1), mat("led", (1, 0.9, 0.7, 1), emit=(1, 0.85, 0.6, 1)))
    export("vitrine_tabac")


# ------------------------------------------------------------------ carotte

def carotte():
    reset()
    red = mat("carotte", (0.85, 0.06, 0.05, 1), rough=0.35, emit=(0.9, 0.05, 0.03, 1))
    bpy.ops.mesh.primitive_cylinder_add(vertices=4, radius=0.35, depth=0.18, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
    o = bpy.context.active_object
    o.scale = (1.0, 1.0, 1.0)
    o.rotation_euler = (math.pi / 2, math.pi / 4, 0)
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    o.scale = (2.1, 1.0, 0.75)
    bpy.ops.object.transform_apply(scale=True)
    m = o.modifiers.new("b", "BEVEL")
    m.width = 0.03
    m.segments = 3
    bpy.ops.object.modifier_apply(modifier="b")
    o.data.materials.append(red)
    o.name = "losange"
    metal = mat("support", (0.15, 0.15, 0.16, 1), 0.8, 0.4)
    cyl("tige", 0.02, 0.6, (0, 0, 0.55), metal)
    export("carotte")


# ------------------------------------------------------------------ grattage

def grattage():
    reset()
    laque = mat("laque", (0.92, 0.92, 0.9, 1), rough=0.2)
    bleu = mat("bleu", (0.05, 0.16, 0.42, 1), rough=0.35)
    metal = mat("chrome", (0.8, 0.8, 0.82, 1), 1.0, 0.15)
    noir = mat("noir", (0.03, 0.03, 0.03, 1), rough=0.5)
    W, D = 0.95, 0.62
    # Base cabinet.
    box("socle", (W, D - 0.1, 0.92), (0, 0.05, 0.46), bleu, 0.01)
    box("plinthe", (W - 0.04, D - 0.14, 0.06), (0, 0.06, 0.03), noir)
    box("bandeau", (W + 0.01, 0.02, 0.08), (0, -D / 2 + 0.04, 0.8), laque, 0.004)
    # Slanted writing desk.
    o = box("pupitre", (W + 0.06, 0.42, 0.04), (0, -0.12, 1.0), laque, 0.008)
    o.rotation_euler = (math.radians(-14), 0, 0)
    box("rebord", (W + 0.06, 0.03, 0.03), (0, -0.33, 0.96), metal, 0.006)
    # Back panel with ticket dispensers.
    box("dos", (W, 0.06, 0.85), (0, D / 2 - 0.1, 1.45), laque, 0.01)
    plexi = mat("plexi", (0.9, 0.95, 1.0, 0.15), rough=0.05)
    tick = [mat("ticket%d" % i, c, rough=0.4) for i, c in enumerate([(0.95, 0.75, 0.1, 1), (0.2, 0.7, 0.3, 1), (0.9, 0.2, 0.35, 1), (0.25, 0.45, 0.95, 1), (0.95, 0.45, 0.1, 1), (0.6, 0.25, 0.8, 1)])]
    for r in range(3):
        for c in range(3):
            x = -0.3 + c * 0.3
            z = 1.18 + r * 0.25
            m = tick[(r * 3 + c) % len(tick)]
            box("rouleau", (0.2, 0.06, 0.16), (x, D / 2 - 0.17, z + 0.03), m, 0.004)
            box("languette", (0.18, 0.004, 0.09), (x, D / 2 - 0.205, z - 0.06), m)
            box("boite", (0.24, 0.1, 0.2), (x, D / 2 - 0.17, z + 0.02), plexi)
    # Lit header.
    box("fronton", (W + 0.04, 0.14, 0.22), (0, D / 2 - 0.12, 2.0), mat("fronton", (0.95, 0.8, 0.2, 1), rough=0.3, emit=(1.0, 0.75, 0.15, 1)), 0.01)
    # Pen on a little chain.
    cyl("stylo", 0.006, 0.14, (0.3, -0.18, 1.04), noir, rot=(0, math.pi / 2, 0.3))
    export("grattage")


comptoir()
vitrine()
carotte()
grattage()
print("BAR PROPS DONE")
