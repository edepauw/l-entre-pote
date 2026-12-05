# The boss's hand in first person: a big cartoon fist and its bare forearm (the patron wears
# short sleeves), exported for the game.
#
# Run (from an empty scene):
#   blender -b --factory-startup -P tools/blender/main.py -- models/potes/main.glb
#
# A right hand. Origin in the middle of the fist; the knuckles towards Blender +y (Godot -z,
# away from the camera), the forearm back towards -y, the back of the hand up (+z), the thumb
# on the -x side. Material "peau": the game tints it with the boss's skin. The left hand is
# the same, mirrored by the game.
#
# Built from smooth pieces that overlap (a rounded block for the hand, a skinned chain per
# finger, the thumb and the forearm), so the four fingers stay apart with their joints showing.

import bpy
import bmesh
import os
import sys
from mathutils import Vector

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

parts = []


def apply_all(obj):
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.view_layer.objects:
        o.select_set(o == obj)
    for md in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)


def chain(name, pts, subdiv=2):
    """A smooth tube through pts = [(position, radius_x, radius_z)], rounded at both ends."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([p for p, _, _ in pts], [(i, i + 1) for i in range(len(pts) - 1)], [])
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    sk = obj.modifiers.new("skin", "SKIN")
    sk.use_smooth_shade = True
    sk.branch_smoothing = 0.0
    for i, (_, rx, rz) in enumerate(pts):
        sv = me.skin_vertices[0].data[i]
        sv.radius = (rx, rz)
        sv.use_root = i == 0
    ss = obj.modifiers.new("ss", "SUBSURF")
    ss.levels = subdiv
    ss.render_levels = subdiv
    apply_all(obj)
    parts.append(obj)
    return obj


def blob(name, at, size, subdiv=3, bevel=0.0):
    """A rounded box (a cube smoothed down to a pebble)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    obj.location = at
    if bevel > 0:
        bv = obj.modifiers.new("bv", "BEVEL")
        bv.width = bevel
        bv.segments = 3
    ss = obj.modifiers.new("ss", "SUBSURF")
    ss.levels = subdiv
    ss.render_levels = subdiv
    apply_all(obj)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    parts.append(obj)
    return obj


def ball(name, at, r, squash=(1, 1, 1), subdiv=2):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, diameter=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * squash[0] + at[0], v.co.y * squash[1] + at[1], v.co.z * squash[2] + at[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    parts.append(obj)
    return obj


# The hand itself: a fat rounded block, the back slightly domed, from the wrist to the knuckles.
blob("paume", (0.0, -0.014, -0.002), (0.158, 0.110, 0.092), subdiv=2, bevel=0.040)

# Four fingers curled into the fist, index (thumb side, -x) to little finger (+x). Each goes
# from its knuckle at the front top of the hand, down the front (the first bone), back under
# the hand (the second), and tucks its tip into the palm.
FINGERS = [
    # x, size, how far back (the little finger sits a bit lower and behind)
    (-0.057, 1.00, 0.000),
    (-0.019, 1.05, 0.004),
    (0.019, 1.00, 0.000),
    (0.056, 0.88, -0.010),
]
for i, (x, s, back) in enumerate(FINGERS):
    r = 0.0185 * s
    y0 = 0.038 + back
    z0 = 0.030 - (0.006 if i == 3 else 0.0)
    chain("doigt%d" % i, [
        (Vector((x, y0 - 0.022, z0 - 0.006)), r * 0.95, r * 0.9),                     # inside the hand
        (Vector((x, y0, z0)), r * 1.12, r * 1.05),                                    # knuckle
        (Vector((x, y0 + 0.036 * s, z0 - 0.040 * s)), r * 1.05, r * 1.05),           # middle joint
        (Vector((x, y0 + 0.014 * s, z0 - 0.078 * s)), r * 1.0, r * 0.95),            # last joint
        (Vector((x, y0 - 0.020 * s, z0 - 0.072 * s)), r * 0.85, r * 0.8),            # tip in the palm
    ])
    # The knuckle bump on the back of the hand, the bit that hits.
    ball("jointure%d" % i, (x, y0 - 0.008, z0 + 0.004), r * 1.0, (1.0, 1.25, 0.75))

# The thumb: from the base of the hand on the -x side, along it, then folded across the front
# of the index and middle fingers.
chain("pouce", [
    (Vector((-0.058, -0.036, -0.010)), 0.028, 0.026),
    (Vector((-0.084, -0.004, -0.016)), 0.025, 0.023),
    (Vector((-0.080, 0.042, -0.022)), 0.023, 0.021),
    (Vector((-0.050, 0.084, -0.020)), 0.021, 0.019),
    (Vector((-0.012, 0.094, -0.018)), 0.018, 0.016),
])

# The fleshy pad under the thumb, filling the inside of the fist.
ball("eminence", (-0.042, -0.034, -0.032), 0.042, (1.0, 1.2, 0.8))

# The wrist and the bare forearm, back towards the camera, getting thicker towards the elbow
# with a bit of muscle on top.
arm = [(Vector((0.0, -0.030, -0.003)), 0.066, 0.044)]       # the heel of the hand, inside the block
for k in range(7):
    t = k / 6.0
    y = -0.062 - t * 0.46
    rx = 0.048 + 0.018 * t ** 0.7 + 0.006 * (1 - t) ** 4
    rz = 0.037 + 0.013 * t ** 0.7
    arm.append((Vector((0.004 * t, y, -0.004 - 0.004 * t)), rx, rz))
chain("avant-bras", arm, subdiv=2)



def join(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


# The body (back of the hand, knuckle bumps, the pad, the forearm) melted into one surface, so
# the wrist and the knuckles blend in instead of being stuck on; fingers and thumb stay apart.
SEPARATE = ("doigt", "pouce")
body = join([o for o in parts if not o.name.startswith(SEPARATE)])
rm = body.modifiers.new("rm", "REMESH")
rm.mode = "VOXEL"
rm.voxel_size = 0.0035
sm = body.modifiers.new("sm", "SMOOTH")
sm.factor = 0.8
sm.iterations = 12
apply_all(body)
# The remesh is dense: bring it down to what the game needs.
dec = body.modifiers.new("dec", "DECIMATE")
dec.ratio = 2600 / sum(len(p.vertices) - 2 for p in body.data.polygons)
apply_all(body)

# The fingers and the thumb: halve their triangles too.
for o in [o for o in bpy.data.objects if o.name.startswith(SEPARATE)]:
    dec = o.modifiers.new("dec", "DECIMATE")
    dec.ratio = 0.5
    apply_all(o)

# One mesh, one material.
hand = join([body] + [o for o in bpy.data.objects if o.name.startswith(SEPARATE)])
hand.name = "main"
hand.data.name = "main"
for p in hand.data.polygons:
    p.use_smooth = True
for p in hand.data.polygons:
    p.use_smooth = True
bm = bmesh.new()
bm.from_mesh(hand.data)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(hand.data)
bm.free()

m = bpy.data.materials.new("peau")
m.use_nodes = True
b = m.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (0.96, 0.72, 0.56, 1.0)
b.inputs["Roughness"].default_value = 0.55
hand.data.materials.clear()
hand.data.materials.append(m)

lo = Vector([min(v.co[i] for v in hand.data.vertices) for i in range(3)])
hi = Vector([max(v.co[i] for v in hand.data.vertices) for i in range(3)])
tris = sum(len(p.vertices) - 2 for p in hand.data.polygons)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True)
print("main ->", OUT, tris, "tris", tuple(round(c, 3) for c in lo), tuple(round(c, 3) for c in hi))
