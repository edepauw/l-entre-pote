# Blender 2.93+: gets the base character ready for Mixamo's auto-rigger.
#
# Run: blender -b -P tools/blender/base_apose.py -- <personnage.glb> <out_dir>
#
# - The generated mittens are lumpy (a thumb up, another one back, a ridge on top) and
#   don't survive any reshaping: they are cut off at the wrist and replaced by clean
#   mittens, palm down with one thumb pointing forward (how a relaxed hand hangs).
# - The body and its new hands are melted into one smooth skin (voxel remesh), then
#   brought back to a light mesh: no seam at the wrist, no spikes, an even mesh that the
#   auto-rigger and the skinning like.
# - Arms go from T-pose to A-pose (ARM_DROP degrees): half the swing for the rig, so the
#   flank under the arm is much less pulled. Around the shoulder each point turns by a
#   share of the angle that fades from the arm to the flank, so the armpit folds instead
#   of the arm sinking into the belly. Body and t-shirt use the same field: they stay
#   together.
# - Writes <out_dir>/personnage_apose.glb (body + t-shirt) and
#   <out_dir>/personnage_mixamo.fbx (body alone, for the auto-rigger).

import bpy, bmesh, sys, os
from math import radians, atan2, degrees, sin, cos
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
ARM_DROP = 40.0
# Measured on personnage.glb (glTF import, centred on z), right side (+x):
PIVOT = (0.165, 0.15)            # (x, z) top of the shoulder, where the arm leaves the torso
ARM_AXIS = (0.009, 0.095)        # (y, z) middle of the forearm
ARM_UNDER = 0.03                 # z of the underside of the arm
CUT_X = 0.37                    # wrist: the old hand starts here
VOXEL = 0.0045
FACES = 9000


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in list(bpy.context.scene.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in meshes:
    mw = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = mw
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
body = bpy.data.objects["base"]
shirt = bpy.data.objects["top__tshirt"]
skin_mat = body.data.materials[0] if body.data.materials else None

# --- 1. off with the old hands
bm = bmesh.new()
bm.from_mesh(body.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if abs(v.co.x) > CUT_X], context="VERTS")
# Close the wrists: the remesh needs a closed volume.
bmesh.ops.holes_fill(bm, edges=bm.edges, sides=0)
bm.to_mesh(body.data)
bm.free()


# --- 2. new mittens: a flat rounded palm, a short thumb forward, a wrist that overlaps
#        the arm so the remesh joins them
def ellipsoid(name, center, radii, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, location=center, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = radii
    return o


parts = []
for s in (1, -1):
    y0, z0 = ARM_AXIS
    parts.append(ellipsoid("wrist", (s * 0.375, y0, z0), (0.05, 0.062, 0.058)))
    parts.append(ellipsoid("palm", (s * 0.44, y0 + 0.004, z0 - 0.004), (0.085, 0.07, 0.052)))
    parts.append(ellipsoid("tip", (s * 0.50, y0 + 0.004, z0 - 0.012), (0.04, 0.06, 0.04)))
    parts.append(ellipsoid("thumb", (s * 0.425, y0 - 0.072, z0 + 0.004), (0.026, 0.042, 0.024), (0, 0, s * radians(-35))))
bpy.ops.object.select_all(action="DESELECT")
for p in parts:
    p.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()

# --- 3. one skin: voxel remesh, a light smooth, then back to a game-sized mesh
activate(body)
m = body.modifiers.new("remesh", "REMESH")
m.mode = "VOXEL"
m.voxel_size = VOXEL
m.use_smooth_shade = True
bpy.ops.object.modifier_apply(modifier="remesh")
m = body.modifiers.new("smooth", "SMOOTH")
m.factor = 0.5
m.iterations = 4
bpy.ops.object.modifier_apply(modifier="smooth")
m = body.modifiers.new("decimate", "DECIMATE")
m.ratio = min(1.0, FACES / max(1, len(body.data.polygons)))
bpy.ops.object.modifier_apply(modifier="decimate")
# The wrist and the mitten's parts still show where they met: relax the whole hand.
bm = bmesh.new()
bm.from_mesh(body.data)
hand = [v for v in bm.verts if abs(v.co.x) > 0.32]
for it in range(25):
    new = {}
    for v in hand:
        w = smooth(0.32, 0.36, abs(v.co.x)) * 0.5
        ns = [e.other_vert(v).co for e in v.link_edges]
        new[v] = v.co.lerp(sum(ns, Vector()) / len(ns), w)
    for v, c in new.items():
        v.co = c
bm.to_mesh(body.data)
bm.free()
body.data.materials.clear()
if skin_mat:
    body.data.materials.append(skin_mat)
print("BODY faces", len(body.data.polygons))


# --- 4. A-pose: the share of the drop each point takes, by its angle around the shoulder
def drop_share(x, z):
    ax = abs(x)
    gate = smooth(PIVOT[0] - 0.04, PIVOT[0] + 0.08, ax)
    th = degrees(atan2(z - PIVOT[1], ax - PIVOT[0]))
    if th >= 0.0:
        return gate
    # Below the shoulder only the arm and the armpit move: the flank and the hips under
    # the arm (lower than ARM_UNDER) stay put, or the shirt and the skin there get
    # squeezed together and the skin shows through.
    return smooth(-115.0, -50.0, th) * gate * smooth(ARM_UNDER - 0.06, ARM_UNDER, z)


for o in (body, shirt):
    for v in o.data.vertices:
        w = drop_share(v.co.x, v.co.z)
        if w <= 0.0:
            continue
        sgn = 1.0 if v.co.x >= 0 else -1.0
        t = radians(ARM_DROP) * w
        dx, dz = abs(v.co.x) - PIVOT[0], v.co.z - PIVOT[1]
        v.co.x = sgn * (PIVOT[0] + dx * cos(t) + dz * sin(t))
        v.co.z = PIVOT[1] - dx * sin(t) + dz * cos(t)
    o.data.update()

# --- the skin under the shirt sinks a few millimetres: touching it, the two surfaces
#     flicker through each other on screen (and the skin pokes out once it bends)
from mathutils.bvhtree import BVHTree
CLEAR = 0.008
tree = BVHTree.FromObject(shirt, bpy.context.evaluated_depsgraph_get())
body.data.update()
moved = 0
for v in body.data.vertices:
    hit = tree.find_nearest(v.co, CLEAR)
    if hit[0] is None:
        continue
    v.co -= v.normal * (CLEAR - hit[3]) * 0.8
    moved += 1
body.data.update()
print("SKIN sunk under the shirt:", moved, "verts")

# --- feet on the floor, centred
P = [v.co for o in (body, shirt) for v in o.data.vertices]
zmin = min(p.z for p in P)
cx = (min(p.x for p in P) + max(p.x for p in P)) / 2
cy = (min(p.y for p in P) + max(p.y for p in P)) / 2
for o in (body, shirt):
    for v in o.data.vertices:
        v.co -= Vector((cx, cy, zmin))
    o.data.update()
    activate(o)
    # The normals that came with the file still point the T-pose way: recompute them.
    if o.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.shade_smooth()

os.makedirs(OUT, exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
shirt.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "personnage_apose.glb"), export_format="GLB", use_selection=True)
activate(body)
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "personnage_mixamo.fbx"), use_selection=True, object_types={"MESH"},
    apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y", path_mode="COPY", embed_textures=True,
    add_leaf_bones=False)
print("DONE")
