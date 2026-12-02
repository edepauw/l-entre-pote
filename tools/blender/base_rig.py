import bpy, bmesh, sys, os
from math import radians, sin, cos
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
RIG, BASE, OUT = a[0], a[1], a[2]
HEIGHT = 0.50

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=RIG)
arm = None
for o in list(bpy.context.scene.objects):
    if o.type == "ARMATURE":
        arm = o
    elif o.type == "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.import_scene.gltf(filepath=BASE)
body = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# --- scale: feet on the floor, HEIGHT tall, centred
vs = [v.co.copy() for v in body.data.vertices]
zmin = min(v.z for v in vs); zmax = max(v.z for v in vs)
k = HEIGHT / (zmax - zmin)
for v in body.data.vertices:
    v.co = Vector((v.co.x * k, v.co.y * k, (v.co.z - zmin) * k))
vs = [v.co.copy() for v in body.data.vertices]
cy = sum(v.y for v in vs) / len(vs)
for v in body.data.vertices:
    v.co.y -= cy
vs = [v.co.copy() for v in body.data.vertices]

def slab(z, dz=0.006):
    return [v for v in vs if abs(v.z - z) < dz]

# --- landmarks
xmax = max(v.x for v in vs)
armv = [v for v in vs if v.x > xmax * 0.75]
arm_z = sum(v.z for v in armv) / len(armv)
arm_r = (max(v.z for v in armv) - min(v.z for v in armv)) / 2
arm_y = sum(v.y for v in armv) / len(armv)
# body half width just under the armpit
under = slab(arm_z - arm_r * 1.6)
body_w = max(v.x for v in under)
# crotch: going up from the floor, first height where the centre line is inside the body
crotch = 0.0
for i in range(200):
    z = HEIGHT * i / 200
    s = [v for v in slab(z, 0.004) if abs(v.x) < 0.01]
    if s:
        crotch = z
        break
legv = [v for v in vs if v.z < crotch * 0.8 and v.x > 0]
leg_x = sum(v.x for v in legv) / len(legv)
leg_y = sum(v.y for v in legv) / len(legv)
# no neck on this blob: the head turns about the top of the shoulders
neck = arm_z + arm_r * 1.3
print("LAND arm_z %.3f arm_r %.3f body_w %.3f crotch %.3f leg_x %.3f neck %.3f" % (arm_z, arm_r, body_w, crotch, leg_x, neck))

# --- move the bones (translation only: the animations turn them about their own axes)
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
mw = arm.matrix_world
inv = mw.inverted()
for eb in arm.data.edit_bones:
    print("BONE", eb.name, tuple(round(x, 3) for x in (mw @ eb.head)), "parent", eb.parent.name if eb.parent else None)
for eb in arm.data.edit_bones:
    if eb.name in targets:
        d = inv @ targets[eb.name] - eb.head
        eb.tail += d
        eb.head += d
bpy.ops.object.mode_set(mode="OBJECT")

# --- regions -> material slots the game recolours
def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1)
    return m

slots = {"skin": (0.75, 0.42, 0.28), "shirt": (0.6, 0.05, 0.03), "pants": (0.03, 0.05, 0.12), "shoes": (0.1, 0.05, 0.02)}
body.data.materials.clear()
for n, c in slots.items():
    body.data.materials.append(mat(n, c))
names = list(slots)
belt = crotch + (arm_z - crotch) * 0.28
wrist = body_w + (xmax - body_w) * 0.62
ankle = crotch * 0.32
collar = arm_z + arm_r * 0.95
# cut the mesh exactly on the region borders, so the colours meet on clean lines
bm = bmesh.new(); bm.from_mesh(body.data)
for co, no in (((0, 0, ankle), (0, 0, 1)), ((0, 0, belt), (0, 0, 1)), ((0, 0, collar), (0, 0, 1)), ((wrist, 0, 0), (1, 0, 0)), ((-wrist, 0, 0), (1, 0, 0))):
    g = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=g, plane_co=co, plane_no=no)
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
bm.to_mesh(body.data); bm.free()
for p in body.data.polygons:
    c = p.center
    if c.z < ankle and abs(c.x) > 0.01:
        n = "shoes"
    elif c.z < belt:
        n = "pants"
    elif abs(c.x) > wrist or c.z > collar and abs(c.x) < body_w * 1.1:
        n = "skin"
    else:
        n = "shirt"
    p.material_index = names.index(n)
    p.use_smooth = True

# --- skin with automatic weights
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type="ARMATURE_NAME")
def ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)
G = {n: body.vertex_groups.get(n) or body.vertex_groups.new(name=n) for n in ["torso", "leg-left", "leg-right", "arm-left", "arm-right", "head"]}
for v in body.data.vertices:
    c = v.co
    wa = ss(body_w - arm_r * 0.9, body_w + arm_r * 0.6, abs(c.x)) * ss(arm_z - arm_r * 2.2, arm_z - arm_r * 0.8, c.z)
    wl = (1 - ss(crotch - 0.012, crotch + 0.02, c.z)) * (1 - wa)
    wh = ss(neck - 0.015, neck + 0.02, c.z) * (1 - wa)
    wt = max(0.0, 1 - wa - wl - wh)
    side = "left" if c.x > 0 else "right"
    for n, wv in (("arm-" + side, wa), ("leg-" + side, wl), ("head", wh), ("torso", wt)):
        if wv > 0.001:
            G[n].add([v.index], wv, "REPLACE")
print("GROUPS", [g.name for g in body.vertex_groups])
body.name = "pote_base"
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=True)

# --- preview: T-pose, idle and walk
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 600, 600
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.85, 1)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 110
L = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sc.collection.objects.link(L)
L.rotation_euler = (radians(50), 0, radians(30)); L.data.energy = 3
t = Vector((0, 0, HEIGHT * 0.5))
acts = {ac.name: ac for ac in bpy.data.actions}
print("ACTIONS", sorted(acts))
shots = [("rest", None, 0, 20), ("idle", "idle", 5, 20), ("walk", "walk", 4, 30), ("walk2", "walk", 12, 30), ("holding", "holding-right", 5, 25)]
for tag, act, frame, az in shots:
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0)
    if act:
        name = next((n for n in acts if n.startswith(act)), None)
        if name:
            arm.animation_data.action = acts[name]
            slot_ = getattr(arm.animation_data, "action_slot", None)
            if hasattr(acts[name], "slots") and len(acts[name].slots):
                arm.animation_data.action_slot = acts[name].slots[0]
    sc.frame_set(frame)
    d = Vector((sin(radians(az)), -cos(radians(az)), 0.15)).normalized()
    cam.location = t + d * 2.4
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(os.path.dirname(OUT), "rig_" + tag + ".png")
    bpy.ops.render.render(write_still=True)
print("RIG DONE")
