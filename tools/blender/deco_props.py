# Blender 2.93 script: stylized deco for the hangar (lamps, drums, pallets, wall things).
# Run: blender -b -P tools/blender/deco_props.py -- <out_dir>
# Blender axes: X width, -Y is the front (Godot +Z), Z up. Origin on the floor / wall.

import bpy, sys, os, math, random
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from kit import reset, mat, box, cyl, sphere, cone, torus
import kit

out_dir = sys.argv[sys.argv.index("--") + 1]
random.seed(3)


def export(name):
    kit.export(name, out_dir)


def suspension():
    reset()
    enamel = mat("email", (0.15, 0.55, 0.45, 1), rough=0.25)
    inner = mat("blanc", (0.98, 0.96, 0.9, 1), rough=0.4)
    cord = mat("noir", (0.05, 0.05, 0.05, 1), rough=0.5)
    cone("abat_jour", 0.3, 0.06, 0.28, (0, 0, -0.14), enamel)
    cone("interieur", 0.285, 0.05, 0.27, (0, 0, -0.15), inner)
    cyl("douille", 0.05, 0.08, (0, 0, 0.02), cord)
    cyl("fil", 0.008, 1.2, (0, 0, 0.6), cord)
    sphere("ampoule", 0.07, (0, 0, -0.27), mat("ampoule", (1, 0.9, 0.7, 1), emit=(1, 0.85, 0.6, 1)))
    export("suspension")


def extincteur():
    reset()
    red = mat("rouge", (0.9, 0.12, 0.1, 1), rough=0.3)
    black = mat("noir", (0.08, 0.08, 0.08, 1), rough=0.5)
    cyl("corps", 0.09, 0.5, (0, 0, 0.3), red, verts=24)
    sphere("dome", 0.09, (0, 0, 0.55), red, scale=(1, 1, 0.6))
    cyl("tete", 0.03, 0.08, (0, 0, 0.63), black)
    box("poignee", (0.14, 0.03, 0.02), (0.03, 0, 0.67), black, 0.008)
    cyl("tuyau", 0.012, 0.3, (0.1, -0.02, 0.48), black, rot=(0, 0.2, 0))
    box("etiquette", (0.1, 0.005, 0.14), (0, -0.09, 0.32), mat("blanc", (0.97, 0.95, 0.9, 1)))
    box("support", (0.12, 0.04, 0.06), (0, 0.09, 0.45), black, 0.01)
    export("extincteur")


def horloge():
    reset()
    frame = mat("cadre", (0.15, 0.3, 0.6, 1), rough=0.3)
    face = mat("cadran", (0.98, 0.96, 0.9, 1), rough=0.5)
    black = mat("noir", (0.05, 0.05, 0.05, 1))
    torus("cadre", 0.2, 0.03, (0, 0, 0), frame, rot=(math.pi / 2, 0, 0))
    cyl("cadran", 0.2, 0.02, (0, 0.01, 0), face, rot=(math.pi / 2, 0, 0), verts=32)
    for i in range(12):
        a = i * math.pi / 6
        o = box("h%d" % i, (0.015, 0.01, 0.035 if i % 3 == 0 else 0.02), (math.sin(a) * 0.16, -0.005, math.cos(a) * 0.16), black)
        o.rotation_euler = (0, -a, 0)
    box("petite", (0.018, 0.008, 0.1), (0.035, -0.01, 0.03), black).rotation_euler = (0, -1.0, 0)
    box("grande", (0.012, 0.008, 0.15), (-0.03, -0.015, 0.055), black).rotation_euler = (0, 0.5, 0)
    export("horloge")


def ardoise():
    reset()
    wood = mat("bois", (0.7, 0.42, 0.2, 1), rough=0.5)
    slate = mat("ardoise", (0.12, 0.16, 0.15, 1), rough=0.9)
    for s in (-1, 1):
        box("pied%d" % s, (0.05, 0.04, 1.3), (s * 0.3, 0.0, 0.62), wood, 0.012)
    box("cadre", (0.7, 0.05, 0.9), (0, 0, 0.85), wood, 0.02, 3)
    box("ardoise", (0.6, 0.06, 0.8), (0, -0.002, 0.85), slate)
    box("haut", (0.74, 0.07, 0.06), (0, 0, 1.32), wood, 0.02, 3)
    export("ardoise")


def reverbere():
    reset()
    green = mat("vert", (0.12, 0.3, 0.25, 1), metal=0.4, rough=0.4)
    glass = mat("lanterne", (1, 0.9, 0.65, 1), emit=(1, 0.8, 0.5, 1))
    cyl("socle", 0.14, 0.4, (0, 0, 0.2), green, verts=8)
    cyl("mat", 0.06, 3.6, (0, 0, 2.0), green, verts=12)
    torus("bague", 0.08, 0.025, (0, 0, 0.6), green)
    box("crosse", (0.05, 0.6, 0.05), (0, -0.28, 3.75), green, 0.015)
    cone("chapeau", 0.24, 0.05, 0.2, (0, -0.55, 3.72), green, verts=6)
    cyl("lanterne", 0.13, 0.28, (0, -0.55, 3.48), glass, verts=6)
    export("reverbere")


def tableau():
    reset()
    grey = mat("gris", (0.75, 0.78, 0.8, 1), rough=0.4)
    black = mat("noir", (0.05, 0.05, 0.05, 1))
    box("boite", (0.5, 0.18, 0.65), (0, 0, 0), grey, 0.02, 3)
    box("porte", (0.44, 0.02, 0.58), (0, -0.095, 0), grey, 0.01)
    bpy.ops.mesh.primitive_cone_add(vertices=3, radius1=0.08, depth=0.01, location=(0, -0.11, 0.12), rotation=(math.pi / 2, 0, 0))
    bpy.context.active_object.data.materials.append(mat("jaune", (1.0, 0.8, 0.1, 1)))
    box("eclair", (0.015, 0.005, 0.06), (0, -0.118, 0.11), black).rotation_euler = (0, 0.4, 0)
    cyl("cable", 0.03, 1.5, (0.15, 0, 1.0), black)
    export("tableau_elec")


def bidon(name, color):
    reset()
    c = mat("peinture", color, rough=0.35, metal=0.2)
    cyl("corps", 0.3, 0.88, (0, 0, 0.44), c, verts=28)
    for z in (0.25, 0.6):
        torus("cercle", 0.3, 0.018, (0, 0, z), c)
    cyl("couvercle", 0.27, 0.02, (0, 0, 0.885), mat("dessus", (0.6, 0.6, 0.62, 1), metal=0.5, rough=0.4))
    cyl("bouchon", 0.04, 0.03, (0.15, 0, 0.9), mat("noir", (0.05, 0.05, 0.05, 1)))
    export(name)


def palette():
    reset()
    wood = mat("bois", (0.82, 0.6, 0.35, 1), rough=0.7)
    for i in range(5):
        box("lame%d" % i, (1.2, 0.16, 0.025), (0, -0.4 + i * 0.2, 0.135), wood, 0.006)
    for i in range(3):
        box("traverse%d" % i, (1.2, 0.1, 0.03), (0, -0.4 + i * 0.4, 0.105), wood, 0.006)
        for j in range(3):
            box("plot", (0.1, 0.1, 0.09), (-0.55 + j * 0.55, -0.4 + i * 0.4, 0.045), wood, 0.006)
    export("palette")


def bache(name, color):
    reset()
    c = mat("bache", color, rough=0.6)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.45))
    o = bpy.context.active_object
    o.scale = (1.5, 1.2, 0.9)
    bpy.ops.object.transform_apply(scale=True)
    m = o.modifiers.new("s", "SUBSURF")
    m.levels = 2
    bpy.ops.object.modifier_apply(modifier="s")
    for v in o.data.vertices:
        if v.co.z > 0.1:
            v.co.x += random.uniform(-0.05, 0.05)
            v.co.y += random.uniform(-0.05, 0.05)
            v.co.z += random.uniform(-0.06, 0.06)
        else:
            v.co.z = max(v.co.z, 0.0)
    o.data.materials.append(c)
    bpy.ops.object.shade_smooth()
    o.name = "bache"
    export(name)


def caisse():
    reset()
    body = mat("caisse", (0.25, 0.3, 0.38, 1), rough=0.4)
    keys = mat("touches", (0.95, 0.95, 0.9, 1), rough=0.5)
    screen = mat("ecran", (0.3, 0.9, 0.5, 1), emit=(0.2, 0.8, 0.4, 1))
    box("base", (0.4, 0.36, 0.12), (0, 0, 0.06), body, 0.02, 3)
    o = box("clavier", (0.36, 0.2, 0.06), (0, -0.06, 0.14), body, 0.015, 3)
    o.rotation_euler = (math.radians(-18), 0, 0)
    for i in range(3):
        for j in range(4):
            box("t", (0.05, 0.035, 0.02), (-0.105 + j * 0.07, -0.12 + i * 0.05, 0.16 + i * 0.016), keys, 0.006)
    box("tete", (0.24, 0.08, 0.12), (0, 0.1, 0.26), body, 0.02, 3)
    box("ecran", (0.18, 0.01, 0.06), (0, 0.055, 0.27), screen)
    box("tiroir", (0.38, 0.02, 0.08), (0, -0.18, 0.06), mat("tiroir", (0.85, 0.85, 0.88, 1), metal=0.4, rough=0.35), 0.01)
    # Customer display on a little pole, facing the room (+Y, the back of the till).
    cyl("pied_afficheur", 0.012, 0.16, (0.12, 0.13, 0.36), body)
    box("afficheur", (0.16, 0.04, 0.07), (0.12, 0.13, 0.46), body, 0.01)
    box("ecran_client", (0.13, 0.005, 0.045), (0.12, 0.152, 0.46), screen)
    export("caisse")


def mange_debout():
    reset()
    top = mat("plateau", (0.62, 0.36, 0.18, 1), rough=0.4)
    edge = mat("chant", (0.45, 0.25, 0.12, 1), rough=0.5)
    metal = mat("pied", (0.12, 0.12, 0.13, 1), metal=0.7, rough=0.35)
    cyl("plateau", 0.38, 0.045, (0, 0, 1.08), top, verts=32)
    cyl("chant", 0.385, 0.02, (0, 0, 1.05), edge, verts=32)
    cyl("colonne", 0.035, 1.04, (0, 0, 0.54), metal, verts=16)
    cyl("base", 0.24, 0.03, (0, 0, 0.015), metal, verts=24)
    cyl("repose", 0.18, 0.012, (0, 0, 0.32), metal, verts=24)
    export("mange_debout")


def cartons():
    reset()
    kraft = mat("kraft", (0.78, 0.6, 0.38, 1), rough=0.85)
    tape = mat("scotch", (0.9, 0.82, 0.55, 1), rough=0.5)
    layout = [((0, 0, 0), (0.6, 0.45, 0.4), 0.1), ((0.62, 0.05, 0), (0.5, 0.5, 0.45), -0.2), ((0.3, -0.5, 0), (0.55, 0.45, 0.5), 0.3),
              ((0.1, 0.0, 0.4), (0.5, 0.4, 0.35), 0.4), ((0.6, -0.1, 0.45), (0.4, 0.4, 0.3), -0.1), ((0.35, -0.2, 0.78), (0.45, 0.35, 0.3), 0.2),
              ((-0.55, -0.3, 0), (0.45, 0.6, 0.35), 0.6)]
    for (x, y, z), (sx, sy, sz), r in layout:
        b = box("carton", (sx, sy, sz), (x, y, z + sz / 2), kraft, 0.01)
        b.rotation_euler = (0, 0, r)
        t = box("scotch", (sx + 0.004, 0.08, sz + 0.004), (x, y, z + sz / 2), tape)
        t.rotation_euler = (0, 0, r)
    export("cartons")


mange_debout()
cartons()
suspension()
extincteur()
horloge()
ardoise()
reverbere()
tableau()
bidon("bidon_rouge", (0.9, 0.2, 0.15, 1))
bidon("bidon_bleu", (0.15, 0.4, 0.85, 1))
bidon("bidon_jaune", (1.0, 0.75, 0.1, 1))
palette()
bache("bache_bleue", (0.15, 0.45, 0.9, 1))
bache("bache_verte", (0.3, 0.6, 0.3, 1))
caisse()
print("DECO PROPS DONE")
