# Blender 5.x: an open, happy mouth on the base body: a banana-shaped hollow carved into
# the face (a wide grin, thick in the middle, tips curving up), dark inside, a pink tongue at the bottom and one front
# tooth hanging from the top lip.
#
# Run: blender -b --factory-startup -P tools/blender/face_mouth.py -- <base.glb> <out.glb> [<tshirt.glb> <preview_prefix>]
#
# Units are the base's own (about 0.85 tall, -Y is the front). The face is most forward
# around z 0.18-0.22 and the t-shirt collar sits at z 0.126 in front.

import bpy, bmesh, sys
from math import radians, sin, cos, pi
from mathutils import Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
BASE, OUT = a[0], a[1]
SHIRT = a[2] if len(a) > 2 else None
SHOTS = a[3] if len(a) > 3 else None

MOUTH_LOW = 0.162     # bottom of the grin, in the middle
MOUTH_UP = 0.207      # upper lip, in the middle
MOUTH_END = 0.228     # where the two lips meet, at the tips
MOUTH_HALF = 0.072    # half width
MOUTH_TOP = MOUTH_END # (highest point, for the cutter's centre)


TIP_R = 0.013         # the corners stay open and round, like the photo's


def lip(x, mid):
    """Height of a lip at x: both lips curve up towards the corners, where they stay
    2 * TIP_R apart and are joined by a half circle."""
    end = MOUTH_END + (TIP_R if mid > MOUTH_LOW else -TIP_R)
    return mid + (end - mid) * (x / MOUTH_HALF) ** 2
DEPTH = 0.055         # how deep the hollow goes behind the face
LIP_H = 0.0065       # how far the lips swell out of the face
LIP_W = 0.0065        # how wide the swelling is (it fades into the skin)


def mat(name, rgb, rough=0.6):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb, 1)
    p.inputs["Roughness"].default_value = rough
    return m


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=BASE)
body = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
body.name = "base"
body.data.materials.clear()
body.data.materials.append(mat("skin", (0.62, 0.36, 0.24)))
m_in = mat("mouth", (0.06, 0.012, 0.012), 0.5)


def front_y(z):
    """Where the face is, at height z, on the middle line."""
    s = [v.co.y for v in body.data.vertices if abs(v.co.z - z) < 0.008 and abs(v.co.x) < 0.03]
    return min(s)


# --- the cutter: the grin outline, pushed straight back into the head
# The grin is a curved stroke: a centre line bending up to the corners, thick in the
# middle and thinner at the ends, finished by round caps that follow the curve.
n = 32
MID = (MOUTH_UP + MOUTH_LOW) / 2
K = (MOUTH_END - MID) / MOUTH_HALF ** 2


def stroke(x):
    """Centre, unit normal (pointing up) and half thickness at x."""
    t = Vector((1.0, 2 * K * x)).normalized()
    nrm = Vector((-t.y, t.x))
    r = TIP_R + ((MOUTH_UP - MOUTH_LOW) / 2 - TIP_R) * (1 - (x / MOUTH_HALF) ** 2)
    return Vector((x, MID + K * x * x)), nrm, t, r


outline = []
for i in range(n + 1):           # lower lip, left to right
    c, nrm, t, r = stroke(-MOUTH_HALF + 2 * MOUTH_HALF * i / n)
    outline.append(tuple(c - nrm * r))
c, nrm, t, r = stroke(MOUTH_HALF)
for k in range(1, 10):           # right cap, turning from below to above along the curve
    a = -pi / 2 + pi * k / 10
    outline.append(tuple(c + (t * cos(a) + nrm * sin(a)) * r))
for i in range(n, -1, -1):       # upper lip, right to left
    c, nrm, t, r = stroke(-MOUTH_HALF + 2 * MOUTH_HALF * i / n)
    outline.append(tuple(c + nrm * r))
c, nrm, t, r = stroke(-MOUTH_HALF)
for k in range(1, 10):           # left cap
    a = pi / 2 + pi * k / 10
    outline.append(tuple(c + (t * cos(a) + nrm * sin(a)) * r))
# soften the outline a touch (corner-cutting)
for r_ in range(1):
    m_ = len(outline)
    outline = [p for i in range(m_) for p in (
        (0.75 * outline[i][0] + 0.25 * outline[(i + 1) % m_][0], 0.75 * outline[i][1] + 0.25 * outline[(i + 1) % m_][1]),
        (0.25 * outline[i][0] + 0.75 * outline[(i + 1) % m_][0], 0.25 * outline[i][1] + 0.75 * outline[(i + 1) % m_][1]))]
yf = front_y((MOUTH_UP + MOUTH_LOW) / 2)   # measured before the face is carved
y0 = yf - 0.03
bm = bmesh.new()
layers = []
# straight back, same outline all the way (shrinking a banana folds its corners over)
for k, (dy, s) in enumerate(((0.0, 1.0), (0.03 + DEPTH, 1.0))):
    cz = (MOUTH_UP + MOUTH_LOW) / 2
    layers.append([bm.verts.new((x * s, y0 + dy, cz + (z - cz) * s)) for x, z in outline])
for la, lb in zip(layers, layers[1:]):
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        bm.faces.new((la[i], la[j], lb[j], lb[i]))
bm.faces.new(list(reversed(layers[0])))
bm.faces.new(layers[-1])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
cm = bpy.data.meshes.new("cutter")
bm.to_mesh(cm)
bm.free()
cutter = bpy.data.objects.new("cutter", cm)
bpy.context.scene.collection.objects.link(cutter)
cm.materials.append(m_in)

# finer skin around the mouth, so the lips can swell smoothly
bmf = bmesh.new()
bmf.from_mesh(body.data)
zone = [f for f in bmf.faces if f.calc_center_median().y < 0 and abs(f.calc_center_median().x) < MOUTH_HALF + 0.045
        and MOUTH_LOW - 0.035 < f.calc_center_median().z < MOUTH_END + 0.035]
edges = list({e for f in zone for e in f.edges})
bmesh.ops.subdivide_edges(bmf, edges=edges, cuts=3, use_grid_fill=True, smooth=0.6)
bmesh.ops.triangulate(bmf, faces=bmf.faces[:])
bmf.to_mesh(body.data)
bmf.free()
# the face as it is before carving, to sit the lip on it
face = BVHTree.FromPolygons([v.co.copy() for v in body.data.vertices], [tuple(p.vertices) for p in body.data.polygons])
bpy.context.view_layer.objects.active = body
bo = body.modifiers.new("mouth", "BOOLEAN")
bo.operation = "DIFFERENCE"
bo.solver = "EXACT"
bo.object = cutter
bo.material_mode = "TRANSFER"
bpy.ops.object.modifier_apply(modifier="mouth")
bpy.data.objects.remove(cutter, do_unlink=True)
print("MOUTH faces inside:", sum(1 for p in body.data.polygons if body.data.materials[p.material_index].name.startswith("mouth")))


def blob(name, c, r, m, n=20, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=n, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = Vector((c[0] + v.co.x * r[0], c[1] + v.co.y * r[1], c[2] + v.co.z * r[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = True
    return o


# lips: the skin itself swells along the mouth's edge and fades back into the face (no
# separate piece, so no seam)
pts = []
for x, z in outline:
    hit, nrm, idx, dist = face.ray_cast(Vector((x, yf - 0.2, z)), Vector((0, 1, 0)))
    if hit is not None:
        pts.append(hit)
body.data.update()
skin_i = [i for i, m_ in enumerate(body.data.materials) if not m_.name.startswith("mouth")]
on_skin = set()
for p in body.data.polygons:
    if p.material_index in skin_i:
        on_skin.update(p.vertices)
moved = []
for v in body.data.vertices:
    if v.index not in on_skin or v.co.y > 0 or abs(v.co.x) > MOUTH_HALF + 0.04:
        continue
    d = min((v.co - p).length for p in pts)
    if d < LIP_W * 2.5:
        k = 2.718281828 ** (-(d / LIP_W) ** 2)
        # out along the uncarved face (the rim's own normals lean into the hollow)
        loc, nrm, idx, dist = face.find_nearest(v.co)
        v.co += nrm.normalized() * LIP_H * k
        moved.append(v.index)
bmf = bmesh.new()
bmf.from_mesh(body.data)
bmf.verts.ensure_lookup_table()
soft = [bmf.verts[i] for i in moved if all(f.material_index in skin_i for f in bmf.verts[i].link_faces)]
for i in range(3):
    bmesh.ops.smooth_vert(bmf, verts=soft, factor=0.4, use_axis_x=True, use_axis_y=True, use_axis_z=True)
bmf.to_mesh(body.data)
bmf.free()
print("LIP", len(pts), "edge points,", len(moved), "skin points swollen")
# tongue: a soft pink mound filling the bottom of the mouth, with a groove down the middle
tongue = blob("tongue", (0, yf + 0.03, MOUTH_LOW + 0.012), (0.036, 0.03, 0.014), mat("tongue", (0.75, 0.25, 0.3), 0.45))
for v in tongue.data.vertices:
    if v.co.z > MOUTH_LOW + 0.012:
        v.co.z -= 0.004 * max(0.0, 1 - abs(v.co.x) / 0.008)
# one front tooth, slightly off centre, hanging from the upper lip
# (a rounded block: soft bottom corners, its top hidden in the lip)
tooth = blob("tooth", (0.013, yf + 0.012, lip(0.013, MOUTH_UP) - 0.008), (0.0135, 0.006, 0.016), mat("tooth", (0.92, 0.9, 0.85), 0.3), n=24, rings=16)
for v in tooth.data.vertices:
    # squarer than an egg: push the sides out towards a box
    d = v.co - Vector((0.013, yf + 0.012, lip(0.013, MOUTH_UP) - 0.008))
    k = 1.0 + 0.25 * (1 - abs(d.z) / 0.016)
    v.co.x = 0.013 + d.x * k
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.shade_smooth()
for o in (body, tongue, tooth):
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True)

if SHOTS:
    if SHIRT:
        bpy.ops.import_scene.gltf(filepath=SHIRT)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 700, 700
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.85, 1)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"
    for nm, rot, e in (("key", (radians(55), 0, radians(35)), 3.0), ("fill", (radians(70), 0, radians(-120)), 1.0)):
        L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN")); sc.collection.objects.link(L)
        L.rotation_euler = rot; L.data.energy = e
    for tag, az, el, scale, t in (("face", 0, 4, 1.25, (0, 0, 0)), ("tete", 0, 4, 0.45, (0, 0, 0.25)), ("tete_34", 35, 10, 0.45, (0, 0, 0.25)), ("tete_bas", 0, -25, 0.45, (0, 0, 0.22))):
        cam.data.ortho_scale = scale
        tv = Vector(t)
        d = Vector((sin(radians(az)) * cos(radians(el)), -cos(radians(az)) * cos(radians(el)), sin(radians(el))))
        cam.location = tv + d * 3
        cam.rotation_euler = (tv - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = SHOTS + "_" + tag + ".png"
        bpy.ops.render.render(write_still=True)
print("DONE")
