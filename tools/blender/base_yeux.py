# Eyes, eyelids and eyebrows on the character base, rigged to the Mixamo skeleton.
#
# Run (it saves the .blend; Blender keeps the previous one as .blend1):
#   blender -b tools/blender/base/mixamo/personnage_metal.blend -P tools/blender/base_yeux.py [-- <preview folder>]
# Then export again with base_anims.py (it exports the shape keys).
#
# What it makes:
# - The eyelids are the face's own skin: round each eye, the face is cut open in an almond
#   and its skin grows from the cut, ring after ring, onto the eyeball, ending in a lid edge
#   with some thickness. One piece with the face (same mesh, "base"), no join. The area is
#   subdivided first so the lids are smooth.
# - Blinking is shape keys on "base": mi_g / ferme_g (left eye half shut / shut), mi_d /
#   ferme_d. Each vertex of the lid turns round the eye's middle by its own angle, so the
#   lid's edge slides over the eyeball, never through it (more at the middle of the lid,
#   none at the corners; the skin further out follows less and less).
# - One object "yeux": the eyeballs (white, brown iris, black pupil; turned EYE_TURN degrees
#   outwards) on mixamorig:LeftEye / RightEye, and the eyebrows on mixamorig:LeftBrow /
#   RightBrow, all under mixamorig:Head.
# Run it again and it starts over: the face goes back to how it was ("base_origine", kept
# in the file), the old "yeux" and its bones go.

import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

EYE_X = 0.042           # from the middle of the face
EYE_Z = 0.727           # height of the eyes' centres
EYE_R = 0.034
EYE_OUT = 0.012         # how far the eyeball stands out of the face
EYE_TURN = 10.0         # degrees each eye is turned outwards
LID_GAP = 0.0012        # lid's inner skin over the eyeball
LID_THICK = 0.004       # thickness of the lid's edge
FILLET = 0.006          # where the skin over the eyeball meets the face, rounded over this
OPEN_W = 50.0           # degrees: the opening's corners, round from the eye's front
OPEN_IN = 40.0          # the inner corner (by the nose) less far round: further, it sank under the face
OPEN_UP = 24.0          # degrees: the upper lid's edge above the middle, open
OPEN_DOWN = 26.0        # degrees: the lower lid's edge below the middle
LOW_RISE = 0.25         # share of OPEN_DOWN the lower lid comes up as the eye shuts
HOLE = (0.038, 0.034)   # half width, half height of the face cut open round each eye
RINGS = 6               # rings of skin between the lid's edge and the face
SUBDIV = 2              # cuts in each edge of the face round the eyes
PUPIL_RINGS = 2         # of 16 rings, pole to pole
IRIS_RINGS = 3
BROW_X = 0.05
BROW_Z = 0.79
BROW_SIZE = (0.03, 0.0075, 0.0065)     # half length, half depth, half thickness

out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ""

arm = bpy.data.objects["pote"]
base = bpy.data.objects["base"]
HEAD = "mixamorig:Head"
BONES = ["mixamorig:LeftEye", "mixamorig:RightEye", "mixamorig:LeftBrow", "mixamorig:RightBrow"]
OLD_BONES = BONES + ["mixamorig:LeftUpperLid", "mixamorig:RightUpperLid"]
LIDS = ["mixamorig:LeftUpperLid", "mixamorig:RightUpperLid"]

# --- start over -------------------------------------------------------------------------
if bpy.context.object and bpy.context.object.mode != "OBJECT":
    bpy.ops.object.mode_set(mode="OBJECT")
old = bpy.data.objects.get("yeux")
if old:
    bpy.data.objects.remove(old, do_unlink=True)
for m in list(bpy.data.meshes):
    if m.name.startswith("yeux") and m.users == 0:
        bpy.data.meshes.remove(m)
orig = bpy.data.meshes.get("base_origine")
if orig is None:
    orig = base.data.copy()
    orig.name = "base_origine"
    orig.use_fake_user = True
else:
    was = base.data
    if was.shape_keys:
        base.shape_key_clear()
    base.data = orig.copy()
    if was.users == 0:
        bpy.data.meshes.remove(was)
base.data.name = "base_peau"
for n in LIDS:
    g = base.vertex_groups.get(n)
    if g:
        base.vertex_groups.remove(g)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for n in OLD_BONES:
    eb = arm.data.edit_bones.get(n)
    if eb:
        arm.data.edit_bones.remove(eb)
bpy.ops.object.mode_set(mode="OBJECT")


# --- where the face is -------------------------------------------------------------------
def face_y(x, z):
    """The face's surface (y, the front is -y) at x, z: a ray from in front of the head."""
    ok, loc, _n, _i = base.ray_cast(Vector((x, -1.0, z)), Vector((0.0, 1.0, 0.0)))
    if not ok:
        raise RuntimeError("no face at %.3f %.3f" % (x, z))
    return loc.y


# One depth for both sides (the face is not quite symmetrical): left and right are mirrors.
eye_y = (face_y(EYE_X, EYE_Z) + face_y(-EYE_X, EYE_Z)) * 0.5 + EYE_R - EYE_OUT
brow_y = (face_y(BROW_X, BROW_Z) + face_y(-BROW_X, BROW_Z)) * 0.5


class Eye:
    """An eye's frame: its middle c, ahead f, out (away from the nose) s, up u."""

    def __init__(self, sx):
        rot = Matrix.Rotation(math.radians(EYE_TURN * sx), 3, "Z")
        self.sx = sx
        self.c = Vector((EYE_X * sx, eye_y, EYE_Z))
        self.f = rot @ Vector((0.0, -1.0, 0.0))
        self.s = rot @ Vector((sx, 0.0, 0.0))
        self.u = Vector((0.0, 0.0, 1.0))
        self.k = self.u.cross(self.f).normalized()      # turning about it moves the front down

    def dir(self, a, e):
        """Direction from the middle: a degrees out, e degrees up."""
        a = math.radians(a)
        e = math.radians(e)
        return (self.f * (math.cos(a) * math.cos(e)) + self.s * (math.sin(a) * math.cos(e))
                + self.u * math.sin(e)).normalized()

    def flat(self, p):
        q = p - self.c
        return q.dot(self.s), q.dot(self.u), q.dot(self.f)

    def in_hole(self, p, scale=1.0):
        x, z, depth = self.flat(p)
        return depth > 0.0 and (x / (HOLE[0] * scale)) ** 2 + (z / (HOLE[1] * scale)) ** 2 < 1.0


eyes = {"Left": Eye(1.0), "Right": Eye(-1.0)}


def opening(alpha, grow=1.0):
    """The almond's edge at alpha (0 the outer corner, pi/2 the top): (a, e) degrees."""
    a = (OPEN_W if math.cos(alpha) >= 0.0 else OPEN_IN) * math.cos(alpha) * grow
    e = (OPEN_UP if math.sin(alpha) >= 0.0 else OPEN_DOWN) * math.sin(alpha) * grow
    return a, e


def smooth(t):
    return t * t * (3.0 - 2.0 * t)


def smooth_max(a, b, k):
    """max(a, b), rounded off over k where they meet (exactly the max further apart)."""
    h = max(k - abs(a - b), 0.0) / k
    return max(a, b) + h * h * k * 0.25


def cover(x, z):
    """Height (along f, from the eye's middle) of the eyeball's surface under the skin at x, z
    across it, the lid's thickness added; far below where x, z is off the eyeball."""
    r = EYE_R + LID_GAP + LID_THICK
    d2 = x * x + z * z
    return math.sqrt(r * r - d2) if d2 < r * r else -1.0


# --- the lids, in the face's own skin ----------------------------------------------------
bm = bmesh.new()
bm.from_mesh(base.data)
face_tree = BVHTree.FromBMesh(bm)
dl = bm.verts.layers.deform.active or bm.verts.layers.deform.new()
gi_head = base.vertex_groups[HEAD].index
# Lid vertices are known by a number kept on the mesh (bmesh ops may move vertices about in
# memory, so references to them do not last from one eye to the other).
lid_id = bm.verts.layers.int.new("lid_id")
next_id = [1]
keys = {}               # shape key name -> [(lid id, position)]

for side, e in eyes.items():
    # Finer skin round the eye.
    mine = lambda p: p.x * e.sx > -0.001     # this eye's half of the face only
    faces = [f for f in bm.faces if all(e.in_hole(v.co, 1.6) and mine(v.co) for v in f.verts)]
    edges = list({ed for f in faces for ed in f.edges})
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=SUBDIV, use_grid_fill=True)
    # Cut it open.
    gone = [f for f in bm.faces if e.in_hole(f.calc_center_median()) and mine(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    # The cut's edge, in order round the eye.
    border = [ed for ed in bm.edges if ed.is_boundary
              and all(e.in_hole(v.co, 1.8) and v.co.x * e.sx > -0.001 for v in ed.verts)]    # not the other eye's
    nbr = {}
    for ed in border:
        a, b = ed.verts
        nbr.setdefault(a, []).append(b)
        nbr.setdefault(b, []).append(a)
    bad = [v for v, n in nbr.items() if len(n) != 2]
    if bad:
        raise RuntimeError("%s: the cut is not one clean loop (%d odd verts)" % (side, len(bad)))
    loop = [next(iter(nbr))]
    prev = None
    while True:
        n = [w for w in nbr[loop[-1]] if w is not prev]
        prev = loop[-1]
        if n[0] is loop[0]:
            break
        loop.append(n[0])
    if len(loop) != len(nbr):
        raise RuntimeError("%s: the cut is in pieces" % side)
    # A smooth cut: each of its points onto the ellipse, back on the face's surface.
    for v in loop:
        x, z, _d = e.flat(v.co)
        k = 1.0 / max(1e-6, math.sqrt((x / HOLE[0]) ** 2 + (z / HOLE[1]) ** 2))
        p = e.c + e.s * (x * k) + e.u * (z * k)
        hit = face_tree.ray_cast(p + e.f * 0.08, -e.f)
        if hit[0] is not None:
            v.co = hit[0]
    pts = [e.flat(v.co)[:2] for v in loop]
    area = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
    if area < 0.0:
        loop.reverse()
        pts.reverse()
    # Where each of its points is round the eye: by length along the cut, the top at pi/2.
    n = len(loop)
    run = [0.0]
    for i in range(1, n):
        run.append(run[-1] + math.dist(pts[i], pts[i - 1]))
    total = run[-1] + math.dist(pts[0], pts[-1])
    top = max(range(n), key=lambda i: pts[i][1])
    alphas = [math.pi * 0.5 + 2.0 * math.pi * (run[i] - run[top]) / total for i in range(n)]
    # The rings, from the lid's edge out to the cut.
    rings = []
    for j in range(RINGS + 1):
        row = []
        for i in range(n):
            al = alphas[i]
            if j == 0:
                p = e.c + e.dir(*opening(al)) * (EYE_R + LID_GAP)
            elif j == 1:
                p = e.c + e.dir(*opening(al)) * (EYE_R + LID_GAP + LID_THICK)
            else:
                # Out from the lid's edge to the cut: across, a straight run in the face's
                # plane; up, the height over the face dies away smoothly (flat into the face,
                # no crease where it joins).
                t = (j - 1) / RINGS
                on_eye = e.c + e.dir(*opening(al, 1.0 + 0.5 * t)) * (EYE_R + LID_GAP + LID_THICK)
                ex, ez, _d = e.flat(on_eye)
                bx, bz, _d = e.flat(loop[i].co)
                w = smooth(t)
                x = ex + (bx - ex) * w
                z = ez + (bz - ez) * w
                hit = face_tree.ray_cast(e.c + e.s * x + e.u * z + e.f * 0.08, -e.f)
                ground = hit[0] if hit[0] is not None else on_eye
                # The skin's height (along f) is the higher of the face and the eyeball under
                # its lid's thickness, blended smoothly where they meet: a hard max leaves a
                # crease round the socket, and a notch at the inner corner where the skin
                # drops from the eyeball to the face.
                h = smooth_max((ground - e.c).dot(e.f), cover(x, z), FILLET)
                p = e.c + e.s * x + e.u * z + e.f * (h + 0.0003)
            v = bm.verts.new(p)
            v[dl][gi_head] = 1.0
            v[lid_id] = next_id[0]
            next_id[0] += 1
            row.append(v)
        rings.append(row)
    rings.append(loop)
    # The new skin is wound like the face it joins (the cut's edge runs the other way in
    # the face next to it), all of it the same way.
    l0 = next((l for l in loop[0].link_loops if l.link_loop_next.vert is loop[1]), None)
    flip = l0 is None
    for j in range(len(rings) - 1):
        for i in range(n):
            a, b = rings[j], rings[j + 1]
            quad = (a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])
            f = bm.faces.new(tuple(reversed(quad)) if flip else quad)
            f.smooth = True
            f.material_index = 0
    # Blinking: each vertex of the lids turns about the eye's middle by its own angle.
    sfx = "g" if side == "Left" else "d"
    for name, share in (("mi_" + sfx, 0.5), ("ferme_" + sfx, 1.0)):
        moved = []
        for j in range(RINGS + 1):
            follow = 1.0 if j <= 1 else (1.0 - smooth((j - 1) / RINGS)) ** 1.5
            for i in range(n):
                sa = math.sin(alphas[i])
                if sa >= 0.0:
                    ang = (OPEN_UP + OPEN_DOWN * (1.0 - LOW_RISE)) * sa
                else:
                    ang = -OPEN_DOWN * LOW_RISE * (-sa)
                ang *= share * follow * (1.08 if share >= 1.0 else 1.0)    # shut: a little overlap
                if abs(ang) < 1e-4:
                    continue
                v = rings[j][i]
                p = e.c + Matrix.Rotation(math.radians(ang), 3, e.k) @ (v.co - e.c)
                moved.append((v[lid_id], p))
        keys[name] = moved

bm.verts.index_update()
where = {v[lid_id]: v.index for v in bm.verts if v[lid_id] > 0}
keys = {k: [(where[i], p) for i, p in lst] for k, lst in keys.items()}
bm.verts.layers.int.remove(lid_id)
bm.to_mesh(base.data)
bm.free()
base.data.update()
base.shape_key_add(name="Basis", from_mix=False)
for name in ("mi_g", "ferme_g", "mi_d", "ferme_d"):
    kb = base.shape_key_add(name=name, from_mix=False)
    for idx, p in keys[name]:
        kb.data[idx].co = p
    kb.value = 0.0


# --- the eyeballs and the brows ----------------------------------------------------------
def material(name, color, rough=0.4):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    m.diffuse_color = (*color, 1.0)
    return m


mats = [
    material("eye_white", (0.92, 0.9, 0.86), 0.25),
    material("eye_iris", (0.16, 0.08, 0.035), 0.2),
    material("eye_pupil", (0.01, 0.01, 0.01), 0.1),
    material("brow", (0.07, 0.045, 0.03), 0.7),
]
WHITE, IRIS, PUPIL, BROW = range(4)

bm = bmesh.new()
deform = bm.verts.layers.deform.new()
bone_gi = {n: i for i, n in enumerate(BONES + [HEAD])}


def sphere(r, segs=32, rings=16):
    """A UV sphere at the origin, poles along -y (front) and +y."""
    res = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, diameter=r)    # 2.93: "diameter" is the radius
    verts = res["verts"]
    bmesh.ops.rotate(bm, verts=verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    return verts


def faces_of(verts):
    vs = set(verts)
    return list({f for v in verts for f in v.link_faces if all(w in vs for w in f.verts)})


centres = {}
for side, e in eyes.items():
    centres[side] = e.c
    ev = sphere(EYE_R)
    step = math.pi / 16
    for f in faces_of(ev):
        d = f.calc_center_median().normalized()
        a = math.acos(max(-1.0, min(1.0, -d.y)))
        f.material_index = PUPIL if a < step * PUPIL_RINGS else (IRIS if a < step * IRIS_RINGS else WHITE)
        f.smooth = True
    bmesh.ops.rotate(bm, verts=ev, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(EYE_TURN * e.sx), 3, "Z"))
    bmesh.ops.translate(bm, verts=ev, vec=e.c)
    for v in ev:
        v[deform][bone_gi["mixamorig:%sEye" % side]] = 1.0
    # The eyebrow: a flat bar lying on the brow, following the curve of the head.
    bx = BROW_X * e.sx
    bv = sphere(1.0, 16, 8)
    bmesh.ops.scale(bm, verts=bv, vec=Vector(BROW_SIZE))
    bmesh.ops.rotate(bm, verts=bv, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(-7.0 * e.sx), 3, "Y"))
    bmesh.ops.rotate(bm, verts=bv, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(-20.0 * e.sx), 3, "Z"))
    for f in faces_of(bv):
        f.material_index = BROW
        f.smooth = True
    bmesh.ops.translate(bm, verts=bv, vec=Vector((bx, brow_y + BROW_SIZE[1] * 0.35, BROW_Z)))
    for v in bv:
        v[deform][bone_gi["mixamorig:%sBrow" % side]] = 1.0
    centres[side + "Brow"] = Vector((bx, brow_y, BROW_Z))

me = bpy.data.meshes.new("yeux")
bm.to_mesh(me)
bm.free()
for m in mats:
    me.materials.append(m)
ob = bpy.data.objects.new("yeux", me)
bpy.context.scene.collection.objects.link(ob)
for n in BONES + [HEAD]:
    ob.vertex_groups.new(name=n)
ob.parent = arm
mod = ob.modifiers.new("Armature", "ARMATURE")
mod.object = arm

# --- the bones ---------------------------------------------------------------------------
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
head = arm.data.edit_bones[HEAD]
for side, e in eyes.items():
    for kind, at in (("Eye", centres[side]), ("Brow", centres[side + "Brow"])):
        eb = arm.data.edit_bones.new("mixamorig:%s%s" % (side, kind))
        eb.head = at
        eb.tail = at + (e.f * 0.03 if kind == "Eye" else Vector((0.0, -0.03, 0.0)))
        eb.roll = 0.0
        eb.parent = head
        eb.use_deform = True
bpy.ops.object.mode_set(mode="OBJECT")
print("YEUX", {k: tuple(round(x, 4) for x in v) for k, v in centres.items()},
      "peau", len(base.data.vertices), "sommets")


# --- a look at the face ------------------------------------------------------------------
def render(path, shut=0.0, look=(0.0, 0.0)):
    sc = bpy.context.scene
    kb = base.data.shape_keys.key_blocks
    for sfx in ("g", "d"):
        kb["mi_" + sfx].value = 1.0 - abs(shut * 2.0 - 1.0) if shut < 1.0 else 0.0
        kb["ferme_" + sfx].value = max(0.0, shut * 2.0 - 1.0)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for side in ("Left", "Right"):
        pe = arm.pose.bones["mixamorig:%sEye" % side]
        pe.rotation_mode = "XYZ"
        pe.rotation_euler = (math.radians(look[1]), 0.0, math.radians(look[0]))
    bpy.ops.object.mode_set(mode="OBJECT")
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.render.resolution_x = 640
    sc.render.resolution_y = 640
    cam = bpy.data.objects.get("cam_yeux")
    if cam is None:
        cam = bpy.data.objects.new("cam_yeux", bpy.data.cameras.new("cam_yeux"))
        sc.collection.objects.link(cam)
    cam.data.lens = 85
    cam.location = (0.32, -1.0, 0.8)
    d = Vector((0.0, 0.0, 0.73)) - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


if out_dir:
    render(os.path.join(out_dir, "yeux_ouverts.png"))
    render(os.path.join(out_dir, "yeux_mi_clos.png"), shut=0.5, look=(20.0, 0.0))
    render(os.path.join(out_dir, "yeux_fermes.png"), shut=1.0)
    render(os.path.join(out_dir, "yeux_regard.png"), look=(-25.0, 12.0))
    render(os.path.join(out_dir, "yeux_ouverts.png"))      # rest again before saving
    cam = bpy.data.objects.get("cam_yeux")
    if cam:
        bpy.data.objects.remove(cam, do_unlink=True)

bpy.ops.wm.save_mainfile()
