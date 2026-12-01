# Blender 2.93 script: builds the bar props and exports them as glTF.
# Run: blender -b -P tools/blender/bar_props.py -- <out_dir>
# Chunky, bevelled, flat saturated colours (the game is stylized, not realistic).
# Blender axes: X width, -Y is the front (Godot +Z), Z up.

import bpy, bmesh, sys, os, random, math

out_dir = sys.argv[sys.argv.index("--") + 1]
random.seed(7)


sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from kit import reset, mat, box, cyl, join, sphere
import kit


def export(name):
    kit.export(name, out_dir)


# ------------------------------------------------------------------ comptoir

def comptoir():
    reset()
    wood = mat("bois", (0.6, 0.3, 0.13, 1), rough=0.45)
    wood2 = mat("bois_clair", (0.75, 0.42, 0.2, 1), rough=0.45)
    dark = mat("noir", (0.04, 0.035, 0.03, 1), rough=0.6)
    zinc = mat("zinc", (0.82, 0.85, 0.88, 1), metal=0.6, rough=0.3)
    inox = mat("inox", (0.7, 0.72, 0.75, 1), metal=0.8, rough=0.25)
    brass = mat("laiton", (1.0, 0.72, 0.25, 1), metal=0.8, rough=0.3)
    W = 3.5
    # Front wall, two sides: the back is open, kegs live in there (bartender side, +Y).
    box("facade", (W, 0.12, 0.9), (0, -0.26, 0.55), wood, 0.03, 3)
    for sx in (-1, 1):
        box("flanc", (0.08, 0.72, 0.9), (sx * (W / 2 - 0.04), 0.04, 0.55), wood, 0.02, 3)
    box("fond_bas", (W - 0.1, 0.58, 0.06), (0, 0.1, 0.07), dark)
    box("plinthe", (W - 0.04, 0.12, 0.1), (0, -0.25, 0.05), dark)
    box("traverse_dos", (W - 0.1, 0.06, 0.1), (0, 0.37, 0.92), wood2, 0.01)
    # A shelf for spare glasses above the kegs, on the back half.
    box("etagere_verres", (W - 0.2, 0.28, 0.03), (0, 0.2, 0.74), wood2, 0.006)
    # Raised panels on the front.
    n = 5
    pw = (W - 0.3) / n
    for i in range(n):
        x = -W / 2 + 0.15 + pw * (i + 0.5)
        box("cadre%d" % i, (pw - 0.08, 0.04, 0.62), (x, -0.33, 0.55), wood2, 0.02, 3)
        box("panneau%d" % i, (pw - 0.22, 0.04, 0.46), (x, -0.36, 0.55), wood, 0.04, 4)
    box("moulure", (W + 0.04, 0.78, 0.05), (0, 0.04, 0.975), wood, 0.015)
    # Zinc top with a rounded nose.
    box("zinc", (W + 0.2, 0.9, 0.06), (0, 0.0, 1.02), zinc, 0.025, 3)
    cyl("nez", 0.04, W + 0.2, (0, -0.45, 1.01), zinc, rot=(0, math.pi / 2, 0))
    # Brass foot rail with brackets.
    cyl("repose_pied", 0.035, W - 0.1, (0, -0.52, 0.2), brass, rot=(0, math.pi / 2, 0))
    for i in range(5):
        x = -W / 2 + 0.1 + i * (W - 0.2) / 4
        cyl("patte%d" % i, 0.012, 0.2, (x, -0.43, 0.2), brass, rot=(math.pi / 2, 0, 0))
    # Beer tap tower: the column stands on the client side (-Y), each faucet comes out of it
    # towards the bartender (+Y), spout pointing down, lever on top. Each lever (manette +
    # pastille) is its own object with its pivot at its base, so the game can pull it.
    TY = -0.12
    cyl("colonne", 0.035, 0.36, (-0.3, TY, 1.22), brass)
    cyl("traverse", 0.03, 0.5, (-0.3, TY, 1.4), brass, rot=(0, math.pi / 2, 0))
    for i, c in enumerate([(0.8, 0.1, 0.1, 1), (0.1, 0.3, 0.8, 1), (0.9, 0.7, 0.1, 1)]):
        x = -0.48 + i * 0.18
        cyl("corps_robinet%d" % i, 0.022, 0.16, (x, -0.04, 1.4), brass, rot=(math.pi / 2, 0, 0))
        cyl("bec%d" % i, 0.014, 0.1, (x, 0.04, 1.35), brass)
        cyl("nez_robinet%d" % i, 0.024, 0.03, (x, 0.04, 1.405), brass)
        lever = cyl("manette%d" % i, 0.02, 0.2, (x, 0.02, 1.52), dark)
        knob = cyl("pastille%d" % i, 0.028, 0.05, (x, 0.02, 1.63), mat("tap%d" % i, c, rough=0.4))
        lever = join([lever, knob], "levier%d" % i)
        bpy.context.scene.cursor.location = (x, 0.02, 1.42)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    # Drip tray right under the spouts.
    box("egouttoir", (0.6, 0.16, 0.02), (-0.3, 0.04, 1.055), inox, 0.004)
    for i in range(7):
        box("grille", (0.58, 0.008, 0.006), (-0.3, -0.03 + i * 0.022, 1.068), dark)
    # Sink (la plonge) on the left end, on the bartender side.
    box("plonge", (0.46, 0.4, 0.05), (-1.38, 0.12, 1.07), inox, 0.01)
    box("eau", (0.38, 0.32, 0.01), (-1.38, 0.12, 1.095), mat("eau", (0.45, 0.7, 0.8, 1), metal=0.2, rough=0.05))
    cyl("robinet", 0.016, 0.24, (-1.38, 0.34, 1.2), inox)
    cyl("col_robinet", 0.014, 0.16, (-1.38, 0.27, 1.32), inox, rot=(math.pi / 2, 0, 0))
    # Rubber mat where clean glasses wait, upside down (spawned by the game).
    box("tapis_verres", (0.62, 0.3, 0.012), (0.55, 0.22, 1.056), mat("caoutchouc", (0.15, 0.4, 0.3, 1), rough=0.8))
    export("comptoir")


# ------------------------------------------------------------------ fut

def fut():
    reset()
    steel = mat("acier", (0.78, 0.8, 0.83, 1), metal=0.85, rough=0.3)
    band = mat("bande", (0.95, 0.75, 0.15, 1), rough=0.4)
    dark = mat("noir", (0.05, 0.05, 0.05, 1), rough=0.5)
    cyl("corps", 0.18, 0.5, (0, 0, 0.27), steel, verts=28)
    for z in (0.04, 0.5):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.18, minor_radius=0.025, location=(0, 0, z), major_segments=28, minor_segments=8)
        o = bpy.context.active_object
        o.data.materials.append(steel)
        bpy.ops.object.shade_smooth()
    cyl("bande", 0.183, 0.1, (0, 0, 0.3), band, verts=28)
    cyl("tete", 0.05, 0.05, (0, 0, 0.545), dark)
    box("poignee", (0.12, 0.03, 0.02), (0, 0, 0.58), dark, 0.006)
    cyl("tuyau", 0.012, 0.25, (0.08, 0, 0.62), dark, rot=(0, 0.9, 0))
    export("fut")


# ------------------------------------------------------------------ etagere (back bar)

def bottle(x, y, z, m, kind, objs):
    """One stylized bottle standing at (x, y, z); pieces are collected per material in objs."""
    if kind == 0:   # wine / spirits: tall body, long neck
        r, h, nr, nh = 0.045, 0.2, 0.016, 0.1
    elif kind == 1:   # square whisky
        r, h, nr, nh = 0.05, 0.16, 0.018, 0.06
    else:   # squat liqueur
        r, h, nr, nh = 0.055, 0.12, 0.02, 0.05
    if kind == 1:
        b = box("b", (r * 2, r * 1.6, h), (x, y, z + h / 2), m, 0.012)
        sh = box("bs", (r * 1.6, r * 1.2, 0.03), (x, y, z + h + 0.015), m, 0.01)
    else:
        b = cyl("b", r, h, (x, y, z + h / 2), m, verts=14)
        sh = sphere("bs", r, (x, y, z + h), m, scale=(1, 1, 0.55), segs=14)
    nk = cyl("bn", nr, nh, (x, y, z + h + nh / 2), m, verts=10)
    objs.setdefault(m.name, []).extend([b, sh, nk])
    return z + h + nh


def etagere():
    reset()
    wood = mat("bois", (0.6, 0.3, 0.13, 1), rough=0.45)
    wood2 = mat("bois_clair", (0.75, 0.42, 0.2, 1), rough=0.45)
    dark = mat("noir", (0.04, 0.035, 0.03, 1), rough=0.6)
    brass = mat("laiton", (1.0, 0.72, 0.25, 1), metal=0.8, rough=0.3)
    mirror = mat("miroir", (0.75, 0.82, 0.85, 1), metal=1.0, rough=0.08)
    W, D, H = 2.4, 0.4, 2.3
    box("cote_g", (0.08, D, H), (-W / 2 + 0.04, 0, H / 2), wood, 0.01)
    box("cote_d", (0.08, D, H), (W / 2 - 0.04, 0, H / 2), wood, 0.01)
    box("dessus", (W + 0.1, D + 0.06, 0.1), (0, -0.01, H - 0.05), wood, 0.015)
    box("corniche", (W + 0.16, D + 0.1, 0.05), (0, -0.01, H + 0.02), wood2, 0.01)
    # Mirror back with a middle post.
    mh = H - 1.0
    box("miroir", (W - 0.16, 0.02, mh), (0, D / 2 - 0.03, 0.9 + mh / 2), mirror)
    box("montant", (0.06, 0.05, mh), (0, D / 2 - 0.05, 0.9 + mh / 2), wood2, 0.01)
    # Lower cabinet: four doors with brass knobs.
    box("bas", (W - 0.1, D, 0.85), (0, 0, 0.45), wood, 0.01)
    for i in range(4):
        x = -W / 2 + 0.06 + (W - 0.12) * (i + 0.5) / 4
        box("porte%d" % i, ((W - 0.12) / 4 - 0.05, 0.03, 0.66), (x, -D / 2 - 0.01, 0.46), wood2, 0.015, 3)
        box("panneau%d" % i, ((W - 0.12) / 4 - 0.17, 0.03, 0.5), (x, -D / 2 - 0.025, 0.46), wood, 0.02, 3)
        sphere("bouton%d" % i, 0.022, (x + (0.2 if i % 2 == 0 else -0.2), -D / 2 - 0.045, 0.5), brass, segs=12)
    box("plinthe", (W - 0.1, D - 0.04, 0.06), (0, 0.01, 0.03), dark)
    box("plan", (W - 0.04, D + 0.04, 0.05), (0, -0.02, 0.9), wood2, 0.01)
    # Shelves crowded with colourful bottles.
    glass_cols = [
        ("verre_vert", (0.15, 0.55, 0.25, 1)), ("verre_ambre", (0.85, 0.45, 0.08, 1)),
        ("verre_rouge", (0.8, 0.1, 0.15, 1)), ("verre_bleu", (0.15, 0.35, 0.85, 1)),
        ("verre_jaune", (0.95, 0.8, 0.15, 1)), ("verre_clair", (0.8, 0.88, 0.85, 1)),
        ("verre_violet", (0.55, 0.2, 0.7, 1)),
    ]
    bmats = [mat(n, c, rough=0.15) for n, c in glass_cols]
    caps = mat("bouchon", (0.95, 0.85, 0.5, 1), metal=0.6, rough=0.3)
    label = mat("etiquette", (0.98, 0.95, 0.85, 1), rough=0.6)
    objs = {}
    shelf_z = [1.35, 1.8]
    for z in shelf_z:
        box("tablette", (W - 0.16, D - 0.1, 0.03), (0, 0.02, z), wood2, 0.006)
        cyl("tringle", 0.01, W - 0.2, (0, -D / 2 + 0.08, z + 0.06), brass, rot=(0, math.pi / 2, 0))
    for z in [0.925] + [sz + 0.015 for sz in shelf_z]:
        x = -W / 2 + 0.17
        while x < W / 2 - 0.17:
            m = random.choice(bmats)
            kind = random.choice([0, 0, 1, 2])
            top = bottle(x, 0.04, z, m, kind, objs)
            objs.setdefault("bouchon", []).append(cyl("c", 0.02, 0.025, (x, 0.04, top + 0.012), caps, verts=10))
            depth = 0.041 if kind == 1 else (0.046 if kind == 0 else 0.056)
            objs.setdefault("etiquette", []).append(box("e", (0.06, 0.01, 0.055), (x, 0.04 - depth, z + 0.075), label))
            x += random.uniform(0.12, 0.16)
    for name, lst in objs.items():
        join(lst, name)
    # Warm light strips under the top and under each shelf.
    led = mat("led", (1, 0.9, 0.7, 1), emit=(1, 0.85, 0.6, 1))
    box("lumiere", (W - 0.24, 0.03, 0.02), (0, -0.08, H - 0.12), led)
    for z in shelf_z:
        box("lumiere_t", (W - 0.24, 0.02, 0.015), (0, -0.08, z - 0.025), led)
    export("etagere_bar")


# ------------------------------------------------------------------ enseigne neon

def enseigne():
    reset()
    frame = mat("cadre_neon", (0.1, 0.07, 0.16, 1), rough=0.4)
    tube = mat("neon_rose", (1.0, 0.3, 0.65, 1), emit=(1.0, 0.25, 0.6, 1))
    metal = mat("support", (0.15, 0.15, 0.16, 1), 0.8, 0.4)
    box("panneau", (1.3, 0.08, 0.5), (0, 0, 0), frame, 0.03, 3)
    # Neon outline around the board (the letters are a Label3D in the game).
    for z in (-0.2, 0.2):
        cyl("tube_h", 0.014, 1.16, (0, -0.05, z), tube, rot=(0, math.pi / 2, 0), verts=8)
    for x in (-0.58, 0.58):
        cyl("tube_v", 0.014, 0.4, (x, -0.05, 0), tube, verts=8)
    for x in (-0.45, 0.45):
        cyl("tige", 0.012, 0.3, (x, 0, 0.4), metal)
    export("enseigne_bar")


# ------------------------------------------------------------------ jukebox

def jukebox():
    reset()
    body = mat("laque_rouge", (0.85, 0.12, 0.12, 1), rough=0.25)
    cream = mat("creme", (0.98, 0.93, 0.8, 1), rough=0.35)
    chrome = mat("chrome", (0.85, 0.86, 0.9, 1), 1.0, 0.15)
    dark = mat("noir", (0.04, 0.035, 0.03, 1), rough=0.5)
    W, D = 0.95, 0.6
    box("corps", (W, D, 1.05), (0, 0, 0.55), body, 0.04, 3)
    box("socle", (W + 0.06, D + 0.06, 0.08), (0, 0, 0.04), chrome, 0.015)
    # Rounded top: a half-buried cylinder, cream face and a neon arch over it.
    cyl("dome", W / 2, D, (0, 0, 1.08), body, rot=(math.pi / 2, 0, 0), verts=32)
    cyl("dome_face", W / 2 - 0.08, 0.02, (0, -D / 2 - 0.005, 1.08), cream, rot=(math.pi / 2, 0, 0), verts=32)
    bpy.ops.mesh.primitive_torus_add(major_radius=W / 2 - 0.04, minor_radius=0.025, location=(0, 0, 0), major_segments=40, minor_segments=8)
    arc = bpy.context.active_object
    arc.name = "arche"
    bm = bmesh.new()
    bm.from_mesh(arc.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < -0.02], context="VERTS")
    bm.to_mesh(arc.data)
    bm.free()
    arc.rotation_euler = (math.pi / 2, 0, 0)
    arc.location = (0, -D / 2 - 0.015, 1.08)
    bpy.ops.object.transform_apply(location=True, rotation=True)
    arc.data.materials.append(mat("neon_juke", (1.0, 0.75, 0.2, 1), emit=(1.0, 0.65, 0.15, 1)))
    # Record window with a few discs.
    box("vitre_cadre", (0.62, 0.03, 0.32), (0, -D / 2 - 0.01, 0.92), chrome, 0.01)
    box("fond_disques", (0.56, 0.02, 0.26), (0, -D / 2 - 0.02, 0.92), dark)
    recs = mat("vinyle", (0.06, 0.06, 0.07, 1), rough=0.3)
    gold = mat("macaron", (1.0, 0.8, 0.2, 1), rough=0.4)
    for i in range(4):
        x = -0.2 + i * 0.135
        cyl("disque", 0.06, 0.008, (x, -D / 2 - 0.035, 0.92), recs, rot=(math.pi / 2, 0, 0), verts=20)
        cyl("macaron", 0.02, 0.01, (x, -D / 2 - 0.04, 0.92), gold, rot=(math.pi / 2, 0, 0), verts=12)
    # Button row and coin slot.
    btn = [mat("bouton%d" % i, c, rough=0.3) for i, c in enumerate([(0.95, 0.95, 0.9, 1), (0.2, 0.5, 0.95, 1), (0.95, 0.8, 0.15, 1)])]
    box("clavier", (0.7, 0.08, 0.08), (0, -D / 2 - 0.02, 0.7), cream, 0.015)
    for i in range(8):
        box("touche", (0.06, 0.03, 0.04), (-0.28 + i * 0.08, -D / 2 - 0.07, 0.71), btn[i % 3], 0.008)
    box("fente", (0.05, 0.02, 0.1), (0.34, -D / 2 - 0.01, 0.58), chrome, 0.006)
    # Speaker grille with chrome bars, neon tubes on the sides.
    box("grille", (0.66, 0.02, 0.34), (0, -D / 2 - 0.005, 0.33), cream, 0.01)
    for i in range(6):
        cyl("barreau", 0.01, 0.3, (-0.25 + i * 0.1, -D / 2 - 0.02, 0.33), chrome, verts=8)
    side = mat("neon_cote", (0.3, 0.8, 1.0, 1), emit=(0.25, 0.7, 1.0, 1))
    for x in (-W / 2 - 0.005, W / 2 + 0.005):
        cyl("tube_cote", 0.025, 0.9, (x, -D / 2 + 0.06, 0.55), side, verts=10)
    export("jukebox")


comptoir()
fut()
etagere()
enseigne()
jukebox()
print("BAR PROPS DONE")
