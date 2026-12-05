# The modular beer tower (tools/blender/base/tireuse-modulaire.blend): as many spouts as
# asked, one beer per spout, chrome and all, rendered.
#
# Run (it does not touch the .blend):
#   blender -b tools/blender/base/tireuse-modulaire.blend -P tools/blender/tireuse_rendu.py -- <out.png> <beer,beer,...>
#   e.g. -- rendu.png kro,guin,leche   (3 spouts: Kronenbourre, Guignasse, Leche)
# For the game, a .glb instead of a .png (models/bar/tireuse.glb, the counter's three taps):
#   ... -- models/bar/tireuse.glb kro,kro,kro
#   In metres, on the counter's frame (props: bar/comptoir): each spout's tip right where the
#   Bar pours (x = Bar.tap_x(i), 1.30 m up, 4 cm towards the bartender), the medallions
#   facing the clients (and the bartender: both faces wear the logo). Each lever is a mesh
#   "levier<i>" whose origin is its pivot, axes as the counter's (Bar turns it about x);
#   the medallions' faces are "medaillon<i>" (Tireuse puts the keg's logo on them).
#
# The module, one spout's worth: a column ("pilier") under a horizontal bar ("cylindre")
# closed by two caps ("BOUCHON G", "bouchon D"); on the bar, per spout, the spout ("BEC"),
# its lever ("Sphere") and the brand's medallion (its frame "cadran", its face "sphere
# marque biere"). The front is +x, the bar runs along y.
# For n spouts: the bar is stretched to n medallions side by side, the caps move out to its
# ends, the spout group is copied along it; from 4 spouts the bar stands on two columns.
# - Chrome: column, bar, caps, spouts, frames.
# - Each lever is glazed in its beer's colour (the strongest colour of its logo).
# - Each medallion wears its beer's logo (models/bar/bieres/<id>_logo.png) on a cream face.

import bpy
import math
import os
import sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(args[0]) if args else os.path.abspath("tireuse.png")
BEERS = args[1].split(",") if len(args) > 1 else ["kro"]
N = len(BEERS)
ROOT = os.path.abspath(os.path.join(os.path.dirname(bpy.data.filepath), "..", "..", ".."))
LOGOS = os.path.join(ROOT, "models", "bar", "bieres")

EXPORT = OUT.endswith(".glb")
SPACING = 2.9 if EXPORT else 1.95     # from one spout to the next, along the bar
SCALE = 0.062           # tower units to metres in the game: the spout's tip 25 cm over the zinc
TAP_X = [-0.48 + i * 0.18 for i in range(3)]     # Bar.tap_x
TIP = (0.04, 1.30)      # Blender y (towards the bartender), height of the spouts' tips
GROUP = ["BEC", "Sphere", "cadran", "sphere marque biere"]

ob = bpy.data.objects
sc = bpy.context.scene


def bbox(o):
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)])


# --- materials ---------------------------------------------------------------------------
def principled(name, color, metal, rough, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    b.inputs["Clearcoat"].default_value = coat
    return m


CHROME = principled("chrome", (0.95, 0.95, 0.97), 1.0, 0.07)
BRUSHED = principled("chrome_brosse", (0.9, 0.9, 0.92), 1.0, 0.22)


def logo_colour(img):
    """The beer's colour: the average of the logo's most saturated pixels."""
    px = list(img.pixels)
    best = []
    for i in range(0, len(px), 4 * 7):
        r, g, b, a = px[i:i + 4]
        if a < 0.5:
            continue
        mx, mn = max(r, g, b), min(r, g, b)
        sat = (mx - mn) / mx if mx > 0 else 0.0
        if sat > 0.35 and mx > 0.15:
            best.append((sat, r, g, b))
    if not best:
        return (0.02, 0.02, 0.02)
    best.sort(reverse=True)
    best = best[: max(1, len(best) // 3)]
    # The logo's pixels are sRGB, the shader wants linear.
    return tuple((sum(p[k] for p in best) / len(best)) ** 2.2 for k in (1, 2, 3))


def medallion_material(beer):
    path = os.path.join(LOGOS, beer + "_logo.png")
    img = bpy.data.images.load(path, check_existing=True)
    m = bpy.data.materials.new("medaillon_" + beer)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.25
    b.inputs["Clearcoat"].default_value = 1.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.extension = "CLIP"
    mix = nt.nodes.new("ShaderNodeMixRGB")
    mix.inputs["Color1"].default_value = (0.93, 0.89, 0.8, 1.0)      # cream enamel
    nt.links.new(tex.outputs["Alpha"], mix.inputs["Fac"])
    nt.links.new(tex.outputs["Color"], mix.inputs["Color2"])
    nt.links.new(mix.outputs["Color"], b.inputs["Base Color"])
    return m, logo_colour(img)


def lever_material(beer, col):
    return principled("levier_" + beer, col, 0.0, 0.18, 1.0)


def project_logo(o):
    """UVs for the medallion's face: the logo laid flat on it, seen from the front (+x)."""
    me = o.data
    uv = me.uv_layers.active or me.uv_layers.new()
    mn, mx = bbox(o)
    c = (mn + mx) * 0.5
    size = max(mx.y - mn.y, mx.z - mn.z) * 0.78      # the logo whole inside the round frame (a square in a circle)
    mw = o.matrix_world
    for poly in me.polygons:
        for li in poly.loop_indices:
            p = mw @ me.vertices[me.loops[li].vertex_index].co
            u = (p.y - c.y) / size + 0.5
            v = (p.z - c.z) / size + 0.5
            if p.x < c.x:
                u = 1.0 - u          # the back reads the right way round too
            uv.data[li].uv = (u, v)


# --- the tower ---------------------------------------------------------------------------
for name in ["pilier", "cylindre", "BOUCHON G", "bouchon D", "BEC", "cadran"]:
    o = ob[name]
    o.data.materials.clear()
    o.data.materials.append(BRUSHED if name == "pilier" else CHROME)
    for p in o.data.polygons:
        p.use_smooth = True

bar = ob["cylindre"]
mn, mx = bbox(bar)
length0 = mx.y - mn.y
length = max(length0, N * SPACING)
# The bar's own axis along world y: its largest scale.
axis = max(range(3), key=lambda i: abs(bar.matrix_world.to_3x3().col[i].y))
bar.scale[axis] *= length / length0
grow = (length - length0) * 0.5
ob["bouchon D"].location.y += grow
ob["BOUCHON G"].location.y -= grow

# The spout groups along the bar.
home = {name: ob[name].location.y for name in GROUP}
for i, beer in enumerate(BEERS):
    y = (i - (N - 1) * 0.5) * SPACING
    med, col = medallion_material(beer)
    for name in GROUP:
        src = ob[name]
        o = src if i == 0 else src.copy()
        if i > 0:
            o.data = src.data.copy()
            sc.collection.objects.link(o)
        o.location.y = home[name] + y
        if name == "sphere marque biere":
            o.data.materials.clear()
            o.data.materials.append(med)
            project_logo(o)
        elif name == "Sphere":
            o.data.materials.clear()
            o.data.materials.append(lever_material(beer, col))
        for p in o.data.polygons:
            p.use_smooth = True

# Long bars stand on two columns.
if N >= 4:
    col0 = ob["pilier"]
    leg = length * 0.5 - SPACING * 0.75
    col1 = col0.copy()
    sc.collection.objects.link(col1)
    col0.location.y = -leg
    col1.location.y = leg

# --- for the game ------------------------------------------------------------------------
def export_game():
    from mathutils import Matrix
    bpy.context.view_layer.update()      # the copies' matrix_world, after moving them
    parts = [o for o in ob if o.type == "MESH"]
    # Tower units to the counter's frame: scaled, the front (+x) turned to the bartender (+y).
    m = Matrix.Rotation(math.radians(90.0), 4, "Z") @ Matrix.Scale(SCALE, 4)
    for o in parts:
        o.data = o.data.copy()
        o.data.transform(m @ o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
    # Then moved so that the spouts' tips are where the Bar pours.
    spouts = [o for o in parts if o.name.startswith("BEC")]
    tips = []
    for o in spouts:
        low = min(v.co.z for v in o.data.vertices)
        vs = [v.co for v in o.data.vertices if v.co.z < low + 0.004]
        tips.append(sum(vs, Vector()) / len(vs))
    mid = sum(tips, Vector()) / len(tips)
    shift = Vector((sum(TAP_X) / len(TAP_X) - mid.x, TIP[0] - mid.y, TIP[1] - mid.z))
    for o in parts:
        o.data.transform(Matrix.Translation(shift))
    # Named by their place along the counter (left to right, as Bar counts its taps); from
    # the vertices, the objects' bounding boxes are stale until the scene updates.
    def order(name):
        return sorted([o for o in parts if o.name.startswith(name)], key=lambda o: min(v.co.x for v in o.data.vertices))
    for i, o in enumerate(order("BEC")):
        o.name = "bec_tireuse%d" % i
    for i, o in enumerate(order("cadran")):
        o.name = "cadran%d" % i
    for i, o in enumerate(order("sphere marque")):
        o.name = "medaillon%d" % i
        o.data.materials.clear()
        o.data.materials.append(bpy.data.materials.new("medaillon"))
    for i, o in enumerate(order("Sphere")):
        o.name = "levier%d" % i
        vs = [v.co for v in o.data.vertices]
        lo = Vector([min(v[k] for v in vs) for k in range(3)])
        hi = Vector([max(v[k] for v in vs) for k in range(3)])
        pivot = Vector(((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, lo.z))
        o.data.transform(Matrix.Translation(-pivot))
        o.location = pivot
        o.data.materials.clear()
        o.data.materials.append(bpy.data.materials.new("manche"))
    for o in list(ob):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True)
    print("EXPORT", OUT, [round(t.x + shift.x, 3) for t in tips])


if EXPORT:
    export_game()
else:
    # --- the scene ---------------------------------------------------------------------------
    # A zinc counter top under it.
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.5, 0.0, -0.25))
    top = bpy.context.object
    top.scale = (5.0, length + 6.0, 0.5)
    zinc = principled("zinc", (0.55, 0.56, 0.58), 1.0, 0.35)
    top.data.materials.append(zinc)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-6.0, 0.0, 6.0))
    wall = bpy.context.object
    wall.scale = (0.2, length + 30.0, 20.0)
    wall.data.materials.append(principled("mur", (0.035, 0.045, 0.04), 0.0, 0.85))

    world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
    sc.world = world
    world.use_nodes = True
    wn = world.node_tree
    env = wn.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(os.path.join(bpy.utils.resource_path("LOCAL"), "datafiles", "studiolights", "world", "interior.exr"))
    bg = wn.nodes["Background"]
    bg.inputs["Strength"].default_value = 1.1
    wn.links.new(env.outputs["Color"], bg.inputs["Color"])

    light = ob.get("Light")
    if light:
        light.data.energy = 900.0
        light.location = (6.0, -4.0 - length * 0.3, 10.0)

    cam = sc.camera
    h = 8.2
    dist = 11.0 + length * 1.25
    cam.location = (dist * 0.82, -dist * 0.5, 6.4)
    cam.data.lens = 50
    cam.rotation_euler = (Vector((0.4, 0.0, h * 0.5)) - cam.location).to_track_quat("-Z", "Y").to_euler()

    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.render.resolution_x = 900
    sc.render.resolution_y = 900
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Filmic"
    sc.view_settings.look = "Medium High Contrast"
    sc.render.filepath = OUT
    bpy.ops.render.render(write_still=True)
    print("RENDU", OUT, N, "becs", BEERS)
