# Blender 2.93+: trousers for the A-pose base body, a garment of its own like the t-shirt.
#
# Run: blender -b <personnage_edit.blend> -P tools/blender/garment_pants.py -- <out.blend> [<preview_prefix>]
#
# The open .blend must hold the body ("base", A-pose, feet at z=0, -Y is the front) and
# may hold the t-shirt ("top__tshirt"). Writes a copy with "bottom__pants" added: cloth a
# little off the skin, from under the t-shirt down to the ankles, with thickness, a
# waistband and rolled-up hems. Where the t-shirt covers them, the trousers are kept under
# it, so the shirt hangs over the waistband instead of being pierced by it.

import bpy, bmesh, sys, os
from math import radians, sin, cos, pi
from mathutils import Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]
SHOTS = a[1] if len(a) > 1 else None

WAIST_Z = 0.255       # top of the trousers: under the t-shirt (its hem is at about 0.21)
ANKLE_Z = 0.072       # bottom of the legs, just above the feet
EASE_TOP = 0.006      # off the skin at the waist (tight, under the shirt)...
EASE_LEG = 0.014      # ...and on the legs (trousers hang a little loose)
CLOTH = 0.0045        # cloth thickness
UNDER_SHIRT = 0.005   # gap kept between the trousers and the t-shirt above them
BAND = 0.007          # waistband half-height
CUFF = 0.0065         # radius of the rolled hems

body = bpy.data.objects["base"]
shirt = bpy.data.objects.get("top__tshirt")


def smooth01(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


bm = bmesh.new()
bm.from_mesh(body.data)
bm.transform(body.matrix_world)
bm.normal_update()

# 1. off the skin: looser down the legs than at the waist
for v in bm.verts:
    ease = EASE_LEG + (EASE_TOP - EASE_LEG) * smooth01(0.16, WAIST_Z, v.co.z)
    v.co += v.normal * ease


# 2. clean cuts at the waist and at the ankles; the hands (hanging lower than the waist)
#    are cut off from the body, so only the big piece is kept
def cut(z, keep_below):
    g = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=g, plane_co=(0, 0, z), plane_no=(0, 0, 1 if keep_below else -1),
                           clear_outer=True)


cut(WAIST_Z, True)
cut(ANKLE_Z, False)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
# The cuts leave slivers (points a hair apart along the edge): merge them, or the hem
# band built along the edge shoots off in a spike there.
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0015)
bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0015)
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
print("PANTS pieces", len(pieces), "kept", len(pieces[0]), "faces")

# 3. cloth, not skin: smooth the bumps, keep the cut edges in place; then the crotch
#    gets extra smoothing (cloth bridges it instead of following the skin into the fold)
inner = [v for v in bm.verts if not v.is_boundary]
for i in range(14):
    bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
crotch = [v for v in inner if abs(v.co.x) < 0.07 and 0.1 < v.co.z < 0.2]
for i in range(20):
    bmesh.ops.smooth_vert(bm, verts=crotch, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
# trouser legs hang straight: the bottom flares a touch
for v in bm.verts:
    t = smooth01(0.13, ANKLE_Z, v.co.z)
    if t > 0:
        c = Vector((0.095 if v.co.x > 0 else -0.095, 0.006, 0))
        d = Vector((v.co.x, v.co.y, 0)) - c
        if d.length > 1e-6:
            v.co += d.normalized() * 0.004 * t
bm.normal_update()

# 4. under the t-shirt: where the shirt is right over the trousers, the trousers go in
if shirt:
    tree = BVHTree.FromObject(shirt, bpy.context.evaluated_depsgraph_get())
    pushed = 0
    for it in range(3):
        bm.normal_update()
        for v in bm.verts:
            if v.co.z < 0.17:
                continue
            hit = tree.ray_cast(v.co - v.normal * 0.03, v.normal, 0.03 + UNDER_SHIRT + CLOTH)
            if hit[0] is None:
                continue
            # distance from the trousers' outside (after thickness) to the shirt's inside
            gap = hit[3] - 0.03 - CLOTH
            if gap < UNDER_SHIRT:
                v.co -= v.normal * (UNDER_SHIRT - gap)
                pushed += 1
    print("PANTS pushed under the shirt", pushed)


def loops(bm):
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


rims = loops(bm)
me = bpy.data.meshes.new("bottom__pants")
bm.to_mesh(me)
bm.free()
pants = bpy.data.objects.new("bottom__pants", me)
bpy.context.scene.collection.objects.link(pants)
for o in bpy.context.view_layer.objects:
    o.select_set(o == pants)
bpy.context.view_layer.objects.active = pants
so = pants.modifiers.new("cloth", "SOLIDIFY")
so.thickness = CLOTH
so.offset = 1.0
so.use_rim = True
so.use_even_offset = True
bpy.ops.object.modifier_apply(modifier="cloth")


# 5. a waistband and rolled hems: round bands along the edges
def band(loop, r_out, r_up, n=8):
    # evenly spaced points along the edge (no two on top of each other)
    even = [loop[0]]
    for p in loop[1:]:
        if (p - even[-1]).length > 0.003:
            even.append(p)
    loop = even
    bmb = bmesh.new()
    m = len(loop)
    cx = sum((p.x for p in loop), 0.0) / m
    cy = sum((p.y for p in loop), 0.0) / m
    rings = []
    for i in range(m):
        p0, p1, p2 = loop[i - 1], loop[i], loop[(i + 1) % m]
        t = (p2 - p0).normalized()
        out = Vector((p1.x - cx, p1.y - cy, 0)).normalized()
        out = (out - t * out.dot(t)).normalized()
        up = t.cross(out).normalized()
        if up.z < 0:
            up = -up
        c = p1 + out * (CLOTH * 0.5)
        rings.append([bmb.verts.new(c + out * cos(2 * pi * k / n) * r_out + up * sin(2 * pi * k / n) * r_up) for k in range(n)])
    for i in range(m):
        a_, b_ = rings[i], rings[(i + 1) % m]
        for k in range(n):
            bmb.faces.new((a_[k], a_[(k + 1) % n], b_[(k + 1) % n], b_[k]))
    return bmb


for lp in rims:
    top = sum(p.z for p in lp) / len(lp) > 0.15
    bmb = band(lp, CLOTH * 0.8 if top else CUFF, BAND if top else CUFF)
    mb = bpy.data.meshes.new("rim")
    bmb.to_mesh(mb)
    bmb.free()
    ob = bpy.data.objects.new("rim", mb)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
pants.select_set(True)
bpy.context.view_layer.objects.active = pants
bpy.ops.object.join()
bpy.ops.object.shade_smooth()
m = bpy.data.materials.new("pants")
m.use_nodes = True
m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.16, 0.36, 1)
m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
pants.data.materials.clear()
pants.data.materials.append(m)
print("PANTS", len(pants.data.vertices), "verts", len(rims), "edges", [len(l) for l in rims])
bpy.ops.wm.save_as_mainfile(filepath=OUT)

if SHOTS:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 500, 500
    w = bpy.data.worlds.new("w"); sc.world = w; w.color = (0.45, 0.45, 0.47)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 0.62
    for nm, rot, e in (("key", (radians(55), 0, radians(35)), 3.0), ("fill", (radians(70), 0, radians(-120)), 1.0)):
        L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN")); sc.collection.objects.link(L)
        L.rotation_euler = rot; L.data.energy = e
    t = Vector((0, 0, 0.2))
    for tag, az, el in (("face", 0, 5), ("trois_quarts", 35, 12), ("profil", 90, 5), ("dos", 180, 8), ("dessous", 20, -30)):
        d = Vector((sin(radians(az)) * cos(radians(el)), -cos(radians(az)) * cos(radians(el)), sin(radians(el))))
        cam.location = t + d * 3
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = SHOTS + "_" + tag + ".png"
        bpy.ops.render.render(write_still=True)
print("DONE")
