# Blender 5.x: puts the base body (with its mouth) and its clothes on the game's skeleton.
#
# Run: blender -b --factory-startup -P tools/blender/rig_character.py -- \
#          <kenney_rig.glb> <base_mouth.glb> <tshirt.glb> <out.glb> [<preview_prefix>]
#
# - The skeleton and its animations come from a Kenney Mini Character (7 bones). Its bones
#   are only moved (never turned) to the base's shoulders, hips and neck, so every
#   animation still plays.
# - The body is weighted by zones with soft blends (automatic weights squash the belly).
# - Clothes take their weights from the skin right under them, so they follow it.
# - Mouth shapes (shape keys) on the face, the tongue and the tooth:
#     "ferme"  the lips meet, the mouth is shut
#     "oh"     a round "oh": narrower and taller
#   The game mixes them (talking flaps "ferme", surprise uses "oh").

import bpy, sys, os
from math import radians, sin, cos
from mathutils import Vector
from mathutils.kdtree import KDTree

a = sys.argv[sys.argv.index("--") + 1:]
RIG, BASE, SHIRT, OUT = a[0], a[1], a[2], a[3]
SHOTS = a[4] if len(a) > 4 else None
HEIGHT = 0.50


def ss(a_, b_, x):
    t = max(0.0, min(1.0, (x - a_) / (b_ - a_)))
    return t * t * (3 - 2 * t)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=RIG)
arm = None
for o in list(bpy.context.scene.objects):
    if o.type == "ARMATURE":
        arm = o
    elif o.type == "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
arm.name = "pote"
bpy.ops.import_scene.gltf(filepath=BASE)
bpy.ops.import_scene.gltf(filepath=SHIRT)
meshes = {o.name.split(".")[0]: o for o in bpy.context.scene.objects if o.type == "MESH"}
body, tongue, tooth = meshes["base"], meshes["tongue"], meshes["tooth"]
shirt = next(o for n, o in meshes.items() if n.startswith("top__"))
parts = [body, tongue, tooth, shirt]
for o in parts:
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# --- one scale for everything: feet on the floor, HEIGHT tall, centred front to back
zs = [v.co.z for v in body.data.vertices]
zmin, zmax = min(zs), max(zs)
k = HEIGHT / (zmax - zmin)
cy = sum(v.co.y for v in body.data.vertices) / len(body.data.vertices)
for o in parts:
    for v in o.data.vertices:
        v.co = Vector((v.co.x * k, (v.co.y - cy) * k, (v.co.z - zmin) * k))
vs = [v.co.copy() for v in body.data.vertices]


def slab(z, dz=0.006):
    return [v for v in vs if abs(v.z - z) < dz]


# --- landmarks
xmax = max(v.x for v in vs)
armv = [v for v in vs if v.x > xmax * 0.75]
arm_z = sum(v.z for v in armv) / len(armv)
arm_r = (max(v.z for v in armv) - min(v.z for v in armv)) / 2
arm_y = sum(v.y for v in armv) / len(armv)
body_w = max(v.x for v in slab(arm_z - arm_r * 1.6))
crotch = 0.0
for i in range(200):
    z = HEIGHT * i / 200
    if [v for v in slab(z, 0.004) if abs(v.x) < 0.01]:
        crotch = z
        break
legv = [v for v in vs if v.z < crotch * 0.8 and v.x > 0]
leg_x = sum(v.x for v in legv) / len(legv)
leg_y = sum(v.y for v in legv) / len(legv)
# No neck on this blob: the head is everything above the collar line (low in front, up on
# the shoulders, as the t-shirt's crew neck), and it turns about a point just above it.
S_ = HEIGHT / (zmax - zmin)


def collar_z(x, y):
    xb, yb = x / S_, y / S_
    return S_ * (0.136 + 0.07 * yb + 0.045 * min(1.0, (xb / 0.14) ** 2) - zmin)


neck = collar_z(0, 0) + 0.008
print("LAND arm_z %.3f arm_r %.3f body_w %.3f crotch %.3f leg_x %.3f neck %.3f" % (arm_z, arm_r, body_w, crotch, leg_x, neck))

targets = {
    "root": Vector((0, 0, 0)),
    "torso": Vector((0, leg_y, crotch)),
    "leg-left": Vector((leg_x, leg_y, crotch)),
    "leg-right": Vector((-leg_x, leg_y, crotch)),
    "arm-left": Vector((body_w - arm_r * 0.6, arm_y, arm_z)),
    "arm-right": Vector((-(body_w - arm_r * 0.6), arm_y, arm_z)),
    "head": Vector((0, arm_y, neck)),
}
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
inv = arm.matrix_world.inverted()
for eb in arm.data.edit_bones:
    if eb.name in targets:
        d = inv @ targets[eb.name] - eb.head
        eb.tail += d
        eb.head += d
bpy.ops.object.mode_set(mode="OBJECT")

BONES = ["torso", "leg-left", "leg-right", "arm-left", "arm-right", "head"]


def zone_weights(c):
    wa = ss(body_w - arm_r * 0.9, body_w + arm_r * 0.6, abs(c.x)) * ss(arm_z - arm_r * 2.2, arm_z - arm_r * 0.8, c.z)
    wl = (1 - ss(crotch - 0.012, crotch + 0.02, c.z)) * (1 - wa)
    cz = collar_z(c.x, c.y)
    wh = ss(cz - 0.008, cz + 0.012, c.z) * (1 - wa)
    wt = max(0.0, 1 - wa - wl - wh)
    side = "left" if c.x > 0 else "right"
    return {"arm-" + side: wa, "leg-" + side: wl, "head": wh, "torso": wt}


def bind(o, weights_of):
    o.vertex_groups.clear()
    G = {n: o.vertex_groups.new(name=n) for n in BONES}
    for v in o.data.vertices:
        for n, w in weights_of(v).items():
            if w > 0.001:
                G[n].add([v.index], w, "REPLACE")
    o.parent = arm
    md = o.modifiers.new("rig", "ARMATURE")
    md.object = arm


body_w_of = {}
for v in body.data.vertices:
    body_w_of[v.index] = zone_weights(v.co)
bind(body, lambda v: body_w_of[v.index])
# clothes: the weights of the skin right under, averaged over the few closest points
kd = KDTree(len(body.data.vertices))
for v in body.data.vertices:
    kd.insert(v.co, v.index)
kd.balance()


def from_skin(v):
    acc, tot = {}, 0.0
    for co, idx, dist in kd.find_n(v.co, 4):
        f = 1.0 / max(dist, 1e-4)
        tot += f
        for n, w in body_w_of[idx].items():
            acc[n] = acc.get(n, 0.0) + w * f
    return {n: w / tot for n, w in acc.items()}


bind(shirt, from_skin)
bind(tongue, lambda v: {"head": 1.0})
bind(tooth, lambda v: {"head": 1.0})

# --- mouth shapes. The mouth's edge is read off the mesh: where skin meets the inside.
mouth_m = {i for i, m in enumerate(body.data.materials) if m.name.startswith("mouth")}
inside_v, skin_v = set(), set()
for p in body.data.polygons:
    (inside_v if p.material_index in mouth_m else skin_v).update(p.vertices)
# (glTF splits the vertices where the materials change: match them by position)
key_ = lambda c: (round(c.x, 5), round(c.y, 5), round(c.z, 5))
skin_at = {key_(body.data.vertices[i].co) for i in skin_v}
rim = [body.data.vertices[i].co.copy() for i in inside_v if key_(body.data.vertices[i].co) in skin_at]
mx = max(abs(c.x) for c in rim)
mz = sum(c.z for c in rim) / len(rim)
front = min(c.y for c in rim)
BINS = 24


def bin_of(x):
    return min(BINS - 1, max(0, int((x / mx * 0.5 + 0.5) * BINS)))


ups, lows = [[] for _ in range(BINS)], [[] for _ in range(BINS)]
for c in rim:
    b = bin_of(c.x)
    ups[b].append(c.z)
    lows[b].append(c.z)
up_z = [max(u) if u else None for u in ups]
low_z = [min(l) if l else None for l in lows]
for arr in (up_z, low_z):          # fill holes from neighbours
    for i in range(BINS):
        if arr[i] is None:
            j = min((j for j in range(BINS) if arr[j] is not None), key=lambda j: abs(j - i))
            arr[i] = arr[j]


for arr in (up_z, low_z):          # and smooth them: a noisy edge makes a crumpled mouth
    for r_ in range(3):
        arr[:] = [(arr[max(0, i - 1)] + 2 * arr[i] + arr[min(BINS - 1, i + 1)]) / 4 for i in range(BINS)]


def lips(x):
    f = (x / mx * 0.5 + 0.5) * BINS - 0.5
    i = max(0, min(BINS - 2, int(f)))
    t = max(0.0, min(1.0, f - i))
    return up_z[i] * (1 - t) + up_z[i + 1] * t, low_z[i] * (1 - t) + low_z[i + 1] * t


s = HEIGHT / 0.854                 # base units -> these units
FALL = 0.022 * s                   # how far around the mouth the skin follows the lips


def mouth_shift(c, key):
    """Where vertex c goes for a mouth shape, as an offset."""
    if c.y > front + 0.08 * s:
        return Vector()
    side = 1 - ss(mx, mx + FALL, abs(c.x))
    if side <= 0:
        return Vector()
    u, l = lips(max(-mx, min(mx, c.x)))
    mid = (u + l) / 2
    gap = u - l
    if key == "ferme":
        if l <= c.z <= u:              # between the lips (and the inside): onto the middle
            return Vector((0, 0, (mid - c.z) * side))
        if c.z < l:
            return Vector((0, 0, (mid - l) * ss(l - FALL, l, c.z) * side))
        return Vector((0, 0, -(u - mid) * (1 - ss(u, u + FALL, c.z)) * side))
    if key == "oh":
        # narrower, and the lower lip drops: a round "oh"
        near = (1 - ss(gap * 0.5, gap * 0.5 + FALL * 1.5, abs(c.z - mid))) * side
        dz = -0.35 * gap * (1 - ss(l, mid, c.z)) * near * ss(l - FALL, l, c.z) if c.z < mid else 0.15 * gap * near * (1 - ss(u, u + FALL, c.z))
        return Vector((-c.x * 0.42 * near, 0, dz))
    return Vector()


def add_keys(o, offset_of):
    o.shape_key_add(name="Basis", from_mix=False)
    for key in ("ferme", "oh"):
        sk = o.shape_key_add(name=key, from_mix=False)
        for v in o.data.vertices:
            sk.data[v.index].co = v.co + offset_of(v.co, key)


add_keys(body, mouth_shift)


def tongue_shift(c, key):
    if key == "ferme":
        return Vector((0, 0.03 * s, 0.006 * s))      # tucked in behind the shut lips
    return Vector((-c.x * 0.3, 0.004 * s, -0.004 * s))


def tooth_shift(c, key):
    u, l = lips(0.013 * s)
    if key == "ferme":
        return Vector((0, 0.008 * s, (u - l) * 0.5))  # rides up behind the upper lip
    return Vector((-c.x * 0.4 + 0.004 * s, 0, 0))


add_keys(tongue, tongue_shift)
add_keys(tooth, tooth_shift)
print("RIM", len(rim), "points, half width %.3f, mouth z %.3f" % (mx, mz))

bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
for o in parts:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=True, export_morph=True)
print("EXPORTED", OUT)

if SHOTS:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 600, 600
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.85, 1)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"
    for nm, rot, e in (("key", (radians(55), 0, radians(35)), 3.0), ("fill", (radians(70), 0, radians(-120)), 1.0)):
        L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN")); sc.collection.objects.link(L)
        L.rotation_euler = rot; L.data.energy = e
    acts = {ac.name: ac for ac in bpy.data.actions}

    def pose(act, frame):
        if arm.animation_data is None:
            arm.animation_data_create()
        arm.animation_data.action = None
        for pb in arm.pose.bones:
            pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0)
        if act:
            name = next((n for n in acts if n.startswith(act)), None)
            arm.animation_data.action = acts[name]
            if hasattr(acts[name], "slots") and len(acts[name].slots):
                arm.animation_data.action_slot = acts[name].slots[0]
        sc.frame_set(frame)

    def keys(ferme, oh):
        for o in (body, tongue, tooth):
            o.data.shape_keys.key_blocks["ferme"].value = ferme
            o.data.shape_keys.key_blocks["oh"].value = oh

    def shoot(tag, az, el, scale, target):
        cam.data.ortho_scale = scale
        t = Vector(target)
        d = Vector((sin(radians(az)) * cos(radians(el)), -cos(radians(az)) * cos(radians(el)), sin(radians(el))))
        cam.location = t + d * 3
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = SHOTS + "_" + tag + ".png"
        bpy.ops.render.render(write_still=True)

    keys(0, 0)
    for tag, act, frame in (("repos", None, 0), ("idle", "idle", 5), ("marche1", "walk", 4), ("marche2", "walk", 12), ("tient", "holding-right", 5)):
        pose(act, frame)
        shoot(tag, 25, 8, 0.75, (0, 0, HEIGHT * 0.5))
    pose(None, 0)
    hb = arm.pose.bones["head"]
    hb.rotation_mode = "XYZ"
    for tag, rot in (("tete_tourne", (0, radians(35), 0)), ("tete_penche", (radians(25), 0, 0))):
        hb.rotation_euler = rot
        sc.frame_set(0)
        shoot(tag, 0, 6, 0.45, (0, 0, HEIGHT * 0.72))
    hb.rotation_euler = (0, 0, 0)
    pose("idle", 5)
    head_t = (0, 0, mz + 0.03 * s)
    for tag, f_, o_ in (("bouche_ouverte", 0, 0), ("bouche_fermee", 1, 0), ("bouche_mi", 0.5, 0), ("bouche_oh", 0, 1)):
        keys(f_, o_)
        shoot(tag, 0, 4, 0.16, head_t)
    keys(0, 0)
    print("SHOTS DONE")
