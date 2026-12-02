# Blender 5.x: a t-shirt for the base body (tools/blender/base/base_clean.glb, T-pose).
# A garment, not paint: its own mesh, a little off the skin, with cloth thickness, a
# rolled hem at the bottom and on the short sleeves, and a ribbed crew collar.
#
# Run: blender -b --factory-startup -P tools/blender/garment_tshirt.py -- <base.glb> <out.glb> [<preview_prefix>]
#
# Units are the base's own (about 0.85 tall, feet at -0.427, -Y is the front).

import bpy, bmesh, sys, os
from math import radians, sin, cos, pi
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
BASE, OUT = a[0], a[1]
SHOTS = a[2] if len(a) > 2 else None

EASE = 0.011          # how far the cloth sits off the skin
CLOTH = 0.0045        # cloth thickness
HEM_Z = -0.215        # bottom hem, a bit above the crotch: covers the belly
SLEEVE_X = 0.29       # short sleeves stop half way to the elbow
NECK = (0.136, 0.07)  # neckline: z = NECK[0] + NECK[1] * y (a touch lower at the front)
NECK_HALF = 0.15      # the neck opening is within this |x|
NECK_SIDE = 0.14      # ...but hugs the neck closer on the sides than front and back
NECK_LIFT = 0.045     # a crew neck rides up on the shoulders: higher on the sides
RIB = 0.0055          # radius of the rolled hems and the collar rib


def neck_z(x, y):
    return NECK[0] + NECK[1] * y + NECK_LIFT * min(1.0, (x / NECK_SIDE) ** 2)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=BASE)
body = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
body.name = "base"

bm = bmesh.new()
bm.from_mesh(body.data)
bm.normal_update()
# 1. off the skin: every point pushed out along the skin's normal
for v in bm.verts:
    v.co += v.normal * EASE
# 2. clean cuts for the bottom hem and the sleeve ends
def cut(co, no):
    g = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=g, plane_co=co, plane_no=no, clear_outer=True)
cut((0, 0, HEM_Z), (0, 0, -1))
cut((SLEEVE_X, 0, 0), (1, 0, 0))
cut((-SLEEVE_X, 0, 0), (-1, 0, 0))
# 3. the head out, through a neckline lower at the front
bm.faces.ensure_lookup_table()
kill = []
for f in bm.faces:
    c = f.calc_center_median()
    in_neck = (c.x / NECK_SIDE) ** 2 + ((c.y - 0.005) / (NECK_HALF * 1.1)) ** 2 < 1.0
    climbs = abs(c.x) < NECK_HALF + 0.015 and c.z > neck_z(c.x, c.y) + 0.012   # cloth going up the head
    if c.z > 0.215 or climbs or (in_neck and c.z > neck_z(c.x, c.y)):
        kill.append(f)
bmesh.ops.delete(bm, geom=kill, context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
# Faces cut a zigzag: first drop the thin slivers left hanging on the edge, then slide the
# neckline along itself until it runs smooth.
for i in range(3):
    lone = [f for f in bm.faces if sum(1 for e in f.edges if e.is_boundary) >= 2 and f.calc_center_median().z > 0.06]
    bmesh.ops.delete(bm, geom=lone, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
# stray bits of cloth left on the head: only the big piece is the t-shirt
seen, pieces = set(), []
for f0 in bm.faces:
    if f0 in seen:
        continue
    piece, stack = [], [f0]
    seen.add(f0)
    while stack:
        f = stack.pop()
        piece.append(f)
        for e in f.edges:
            for g in e.link_faces:
                if g not in seen:
                    seen.add(g)
                    stack.append(g)
    pieces.append(piece)
pieces.sort(key=len, reverse=True)
bmesh.ops.delete(bm, geom=[f for p in pieces[1:] for f in p], context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
neck = [v for v in bm.verts if v.is_boundary and v.co.z > 0.06 and abs(v.co.x) < NECK_HALF + 0.04]
nb = {v: [e.other_vert(v) for e in v.link_edges if e.is_boundary] for v in neck}
for i in range(20):
    new = {}
    for v, ns in nb.items():
        if len(ns) == 2:
            new[v] = v.co * 0.5 + (ns[0].co + ns[1].co) * 0.25
    for v, p in new.items():
        v.co = p
    # and the neckline sits on its own curve (smooth by construction), not on the cut
    for v in neck:
        v.co.z = neck_z(v.co.x, v.co.y)
ring_ = set(neck)
for k in range(3):
    for v in list(ring_):
        for e in v.link_edges:
            ring_.add(e.other_vert(v))
for i in range(12):
    bmesh.ops.smooth_vert(bm, verts=[v for v in ring_ if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
# 4. cloth, not skin: smooth out the navel and the small bumps, keep the edges where they are
inner = [v for v in bm.verts if not v.is_boundary]
for i in range(12):
    bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
# a t-shirt hangs: the lower part flares out a little from the belly
for v in bm.verts:
    t = max(0.0, min(1.0, (-0.12 - v.co.z) / (-0.12 - HEM_Z)))
    if t > 0:
        d = Vector((v.co.x, v.co.y, 0))
        if d.length > 1e-6:
            v.co += d.normalized() * 0.006 * t * t
bm.normal_update()


def loops(bm):
    """Boundary loops, each an ordered list of vertex positions."""
    edges = [e for e in bm.edges if e.is_boundary]
    left = set(edges)
    out = []
    while left:
        e = left.pop()
        start, cur = e.verts[0], e.verts[1]
        loop = [start.co.copy()]
        prev = e
        while cur is not start:
            loop.append(cur.co.copy())
            nxt = next((x for x in cur.link_edges if x.is_boundary and x is not prev and x in left), None)
            if nxt is None:
                break
            left.discard(nxt)
            prev = nxt
            cur = nxt.other_vert(cur)
        if len(loop) > 8:
            out.append(loop)
    return out


edges_ = loops(bm)
me = bpy.data.meshes.new("top__tshirt")
bm.to_mesh(me)
bm.free()
shirt = bpy.data.objects.new("top__tshirt", me)
bpy.context.scene.collection.objects.link(shirt)
bpy.context.view_layer.objects.active = shirt
# 5. cloth thickness, with the cut edges closed
so = shirt.modifiers.new("cloth", "SOLIDIFY")
so.thickness = CLOTH
so.offset = 1.0
so.use_rim = True
so.use_even_offset = True
bpy.ops.object.modifier_apply(modifier="cloth")


# 6. rolled hems and the collar rib: a round band along every edge of the cloth
def band(loop, r, n=8):
    """A closed tube along `loop`, centred a little outside the cloth."""
    bmb = bmesh.new()
    m = len(loop)
    # resample evenly
    rings = []
    for i in range(m):
        p0, p1, p2 = loop[i - 1], loop[i], loop[(i + 1) % m]
        t = (p2 - p0).normalized()
        # outward = away from the body's vertical axis (and from the arm's axis on sleeves)
        if abs(p1.x) > SLEEVE_X - 0.02:
            out = Vector((0, p1.y, p1.z - 0.11)).normalized()
        else:
            out = Vector((p1.x, p1.y, 0)).normalized()
        out = (out - t * out.dot(t)).normalized()
        up = t.cross(out).normalized()
        c = p1 + out * (CLOTH * 0.5)
        rings.append([bmb.verts.new(c + (out * cos(2 * pi * k / n) + up * sin(2 * pi * k / n)) * r) for k in range(n)])
    for i in range(m):
        a_, b_ = rings[i], rings[(i + 1) % m]
        for k in range(n):
            bmb.faces.new((a_[k], a_[(k + 1) % n], b_[(k + 1) % n], b_[k]))
    return bmb


bpy.ops.object.select_all(action="DESELECT")
for lp in edges_:
    is_neck = sum(p.z for p in lp) / len(lp) > 0.06 and max(abs(p.x) for p in lp) < NECK_HALF + 0.05
    bmb = band(lp, RIB * (1.25 if is_neck else 1.0))
    mb = bpy.data.meshes.new("rib")
    bmb.to_mesh(mb)
    bmb.free()
    ob = bpy.data.objects.new("rib", mb)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
shirt.select_set(True)
bpy.context.view_layer.objects.active = shirt
bpy.ops.object.join()
bpy.ops.object.shade_smooth()


def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    return m


shirt.data.materials.clear()
shirt.data.materials.append(mat("shirt", (0.55, 0.05, 0.03)))
body.data.materials.clear()
body.data.materials.append(mat("skin", (0.62, 0.36, 0.24)))
print("TSHIRT", len(shirt.data.vertices), "verts", len(edges_), "edges", [len(l) for l in edges_])

bpy.ops.object.select_all(action="DESELECT")
shirt.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True)

if SHOTS:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 700, 700
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.85, 1)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.25
    for nm, rot, e in (("key", (radians(55), 0, radians(35)), 3.0), ("fill", (radians(70), 0, radians(-120)), 1.0)):
        L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN")); sc.collection.objects.link(L)
        L.rotation_euler = rot; L.data.energy = e
    t = Vector((0, 0, 0))
    for tag, az, el in (("face", 0, 5), ("trois_quarts", 35, 12), ("profil", 90, 5), ("dos", 180, 8), ("dessus", 20, 50)):
        d = Vector((sin(radians(az)) * cos(radians(el)), -cos(radians(az)) * cos(radians(el)), sin(radians(el))))
        cam.location = t + d * 3
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = SHOTS + "_" + tag + ".png"
        bpy.ops.render.render(write_still=True)
print("DONE")
