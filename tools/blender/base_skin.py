# Blender 2.93+: puts the A-pose character on the Mixamo skeleton, with the t-shirt.
#
# Run: blender -b <personnage_edit.blend> -P tools/blender/base_skin.py -- <mixamo_rig.fbx> <out_dir>
#
# - The skeleton comes from Mixamo's auto-rigger (bones named mixamorig:*, so every
#   Mixamo animation fits). Mixamo hands it over in T-pose; the body is in A-pose, so the
#   arm chains are turned down onto the arms before binding: the rest pose IS the A-pose
#   (less pulling under the arms; Godot's retargeting copes with A- or T-pose rests).
# - Body skin: Blender's bone heat weights, then the flank and the belly are given back
#   to the spine: only the arm itself may follow the arm bones (no "wings" when the arms
#   go up).
# - Garments: no weights of their own, they copy the skin right under them, so both bend
#   the same way; then a top's hem is taken off the legs and its front put on two flap
#   bones, HemFront_L/R (children of the hips, not Mixamo's: no animation moves them, the
#   game turns them from the thighs). The skin hidden under the clothes is removed.
# - Writes <out_dir>/personnage_rigged.blend and <out_dir>/personnage_rigged.glb.

import bpy, bmesh, sys, os
from math import atan2, cos, sin, degrees
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
RIG, OUT = a[0], a[1]
os.makedirs(OUT, exist_ok=True)

body = bpy.data.objects["base"]
# Every garment in the file: tops ("top__*"), trousers ("bottom__*")...
garments = [o for o in bpy.data.objects if o.type == "MESH" and "__" in o.name and not o.hide_render]   # hidden ones are spare outfits
for o in list(bpy.data.objects):
    if o is not body and o not in garments:
        bpy.data.objects.remove(o, do_unlink=True)
print("GARMENTS", [g.name for g in garments])

bpy.ops.import_scene.fbx(filepath=RIG, automatic_bone_orientation=True)
arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
arm.name = "pote"
for act in list(bpy.data.actions):
    bpy.data.actions.remove(act)
arm.animation_data_clear()
# The file's one frame of animation is still sitting in the pose: back to rest, or the
# body gets bound to a twisted skeleton.
for pbone in arm.pose.bones:
    pbone.matrix_basis = Matrix()
bpy.context.view_layer.update()


def activate(o, mode="OBJECT"):
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for x in bpy.context.view_layer.objects:
        x.select_set(x == o)
    bpy.context.view_layer.objects.active = o
    if mode != "OBJECT":
        bpy.ops.object.mode_set(mode=mode)


# Bake the import's rotation/scale into the armature so it lives in plain world space.
activate(arm)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# --- 1. arm chains down onto the body's arms (A-pose rest)
P = [body.matrix_world @ v.co for v in body.data.vertices]


def arm_angle(sgn, root):
    """Least-squares slope of the arm's middle line, from its cross-sections."""
    pts = []
    for i in range(6):
        x0 = root.x + sgn * (0.03 + i * 0.025)
        S = [p for p in P if abs(p.x - x0) < 0.006 and p.z > 0.3]
        if not S:
            continue
        top = max(p.z for p in S)
        A = [p for p in S if p.z > top - 0.14]
        pts.append((abs(x0 - root.x), (min(p.z for p in A) + top) / 2 - root.z))
    n = len(pts)
    sx = sum(p[0] for p in pts); sz = sum(p[1] for p in pts)
    sxx = sum(p[0] ** 2 for p in pts); sxz = sum(p[0] * p[1] for p in pts)
    slope = (n * sxz - sx * sz) / (n * sxx - sx * sx)
    return atan2(-slope, 1.0)


activate(arm, "EDIT")
eb = arm.data.edit_bones
for side, sgn in (("Left", 1.0), ("Right", -1.0)):
    root_b = eb["mixamorig:%sArm" % side]
    pivot = root_b.head.copy()
    ang = arm_angle(sgn, pivot)
    print("ARM %s down %.1f deg" % (side, degrees(ang)))
    # Turn about the forward axis (y): +x side goes down with a positive angle.
    rot = Matrix.Rotation(ang * sgn, 4, "Y")
    chain = [b for b in eb if b.name.startswith("mixamorig:%s" % side) and ("Arm" in b.name or "Hand" in b.name)]
    # Connected bones share their joints: moving one end moves the other bone's too, so
    # every new position is worked out from the untouched ones first.
    new = {b.name: (pivot + (rot @ (b.head - pivot)), pivot + (rot @ (b.tail - pivot))) for b in chain}
    for b in chain:
        b.head, b.tail = new[b.name]
    for b in chain:
        b.head, b.tail = new[b.name]
bpy.ops.object.mode_set(mode="OBJECT")

# --- 2. body: bone heat weights
activate(body)
body.select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
print("BODY groups", len(body.vertex_groups))

# --- 2b. two flap bones for the front of a top's hem (the body has no weight on them)
# Cloth resting on a lap is pushed up by the thigh; it does not turn with it. So the hem
# does not follow the leg bones: its front hangs on two bones hinged under the belly, which
# the game turns by a share of each thigh's forward swing (they carry no animation, a
# Mixamo clip leaves them at rest). Their x axis is the hinge: a positive turn about it
# lifts the hem forward.
HEM_HINGE = Vector((0.085, -0.150, 0.300))    # the hinge, in the fold under the belly (left one)
HEM_TIP = Vector((0.085, -0.205, 0.185))      # down to the hem
HEM_FRONT = (40.0, 100.0)                     # degrees from the front: full pull up to the first, none past the second
HEM_SPLIT = 28.0                              # degrees each side of the middle shared by both bones


def ramp(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


activate(arm, "EDIT")
eb = arm.data.edit_bones
for tag, sgn in (("L", 1.0), ("R", -1.0)):
    b = eb.new("HemFront_" + tag)
    b.head = Vector((HEM_HINGE.x * sgn, HEM_HINGE.y, HEM_HINGE.z))
    b.tail = Vector((HEM_TIP.x * sgn, HEM_TIP.y, HEM_TIP.z))
    b.parent = eb["mixamorig:Hips"]
    b.use_connect = False
    b.use_deform = True
    b.align_roll(Vector((1, 0, 0)).cross(b.tail - b.head))   # z = x cross y: the x axis is the hinge
bpy.ops.object.mode_set(mode="OBJECT")
for tag in ("L", "R"):
    print("HEM bone", tag, [round(x, 3) for x in arm.data.bones["HemFront_" + tag].x_axis])

# --- 3. the flank and belly belong to the spine, not to the arm
ARM_BONES = [g.name for g in body.vertex_groups if any(k in g.name for k in ("Arm", "Hand", "Shoulder"))]
gi = {g.name: g.index for g in body.vertex_groups}
spine = body.vertex_groups.get("mixamorig:Spine2") or body.vertex_groups.new(name="mixamorig:Spine2")
spine1 = body.vertex_groups.get("mixamorig:Spine1") or body.vertex_groups.new(name="mixamorig:Spine1")
bones = arm.data.bones


def seg_dist(p, b):
    h, t = b.head_local, b.tail_local
    d = t - h
    k = max(0.0, min(1.0, (p - h).dot(d) / max(d.length_squared, 1e-9)))
    return (p - (h + d * k)).length


# The arm hangs right next to the round belly: by distance alone the belly looks like
# arm. But on the mesh the arm only joins the body at the shoulder, so the arm is what
# can be reached from the hand by walking over the skin while staying inside a tube
# around the arm bones. Arm weights are then kept only on that skin, fading out over a
# few centimetres of skin past it (the armpit), and given to the spine everywhere else.
import heapq

TUBE = 0.095
FADE = 0.045
bm = bmesh.new(); bm.from_mesh(body.data); bm.verts.ensure_lookup_table()
share = [0.0] * len(bm.verts)
for side in ("Left", "Right"):
    chain = [bones["mixamorig:%s%s" % (side, n)] for n in ("Arm", "ForeArm", "Hand")]
    hand = bones["mixamorig:%sHand" % side]
    tip = bones["mixamorig:%sHandIndex4" % side].tail_local
    def in_tube(p):
        return min(seg_dist(p, b) for b in chain) < TUBE
    seeds = [v for v in bm.verts if (v.co - tip).length < 0.09 or seg_dist(v.co, hand) < 0.05]
    arm_set = set(seeds)
    stack = list(seeds)
    while stack:
        v = stack.pop()
        for e in v.link_edges:
            o = e.other_vert(v)
            if o not in arm_set and in_tube(o.co):
                arm_set.add(o)
                stack.append(o)
    # Geodesic distance from the arm skin, for the fade.
    dist = {v: 0.0 for v in arm_set}
    heap = [(0.0, v.index) for v in arm_set]
    heapq.heapify(heap)
    while heap:
        d, i = heapq.heappop(heap)
        v = bm.verts[i]
        if d > dist.get(v, 1e9) or d > FADE:
            continue
        for e in v.link_edges:
            o = e.other_vert(v)
            nd = d + e.calc_length()
            if nd < dist.get(o, 1e9) and nd <= FADE:
                dist[o] = nd
                heapq.heappush(heap, (nd, o.index))
    for v, d in dist.items():
        k = 1.0 - d / FADE
        share[v.index] = max(share[v.index], k * k * (3 - 2 * k))
    print("ARM skin %s: %d verts, %d with a share" % (side, len(arm_set), len(dist)))
bm.free()

moved = 0
for v in body.data.vertices:
    keep = share[v.index]
    out = 0.0
    for g in v.groups:
        name = body.vertex_groups[g.group].name
        if name in ARM_BONES and "Shoulder" not in name:
            give = g.weight * (1.0 - keep)
            if give > 0.0:
                g.weight -= give
                out += give
    if out > 1e-4:
        target = spine if v.co.z > 0.45 else spine1
        cur = 0.0
        for g in v.groups:
            if g.group == target.index:
                cur = g.weight
        target.add([v.index], cur + out, "REPLACE")
        moved += 1
print("FLANK verts given back to the spine", moved)
activate(body)
bpy.ops.object.vertex_group_normalize_all(lock_active=False)

# --- 4. garments: same skeleton, weights copied from the skin under them
for gar in garments:
    activate(gar)
    for g in body.vertex_groups:
        gar.vertex_groups.new(name=g.name)
    dt = gar.modifiers.new("skin", "DATA_TRANSFER")
    dt.object = body
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    bpy.ops.object.datalayout_transfer(modifier="skin")
    bpy.ops.object.modifier_apply(modifier="skin")
    if gar.name.startswith("top__"):
        # A top hangs from the shoulders, not from the legs. Copied as is from the skin,
        # its hem follows the thighs: sitting down, it wraps round the buttocks. So all
        # that the legs pull goes to the hips...
        hips = gar.vertex_groups.get("mixamorig:Hips") or gar.vertex_groups.new(name="mixamorig:Hips")
        legs = {g.index for g in gar.vertex_groups if "UpLeg" in g.name or g.name.endswith("Leg")}
        n_leg = 0
        for v in gar.data.vertices:
            out = 0.0
            for g in v.groups:
                if g.group in legs and g.weight > 0.0:
                    out += g.weight
                    g.weight = 0.0
            if out > 0.0:
                cur = next((g.weight for g in v.groups if g.group == hips.index), 0.0)
                hips.add([v.index], cur + out, "REPLACE")
                n_leg += 1
        # ...and the front of the hem hangs on its two flap bones (HemFront_L/R, see
        # above): hinged under the belly, nothing above the hinge, everything at the hem;
        # full at the front, fading out over the hips, none at the back. Left and right
        # share the middle, so one knee coming up lifts its own side and half the middle.
        z_hinge = HEM_HINGE.z + 0.012
        z_hem = min(v.co.z for v in gar.data.vertices) + 0.012
        flaps = [gar.vertex_groups.new(name="HemFront_L"), gar.vertex_groups.new(name="HemFront_R")]
        n_flap = 0
        for v in gar.data.vertices:
            h = ramp(z_hinge, z_hem, v.co.z)
            if h <= 0.0:
                continue
            th = degrees(atan2(v.co.x, -v.co.y))          # 0 at the front, +90 on his left hip
            h *= 1.0 - ramp(HEM_FRONT[0], HEM_FRONT[1], abs(th))
            if h <= 0.0:
                continue
            left = ramp(-HEM_SPLIT, HEM_SPLIT, th)
            for g in v.groups:
                g.weight *= 1.0 - h
            for grp, k in ((flaps[0], left), (flaps[1], 1.0 - left)):
                if h * k > 1e-4:
                    grp.add([v.index], h * k, "REPLACE")
            n_flap += 1
        print("GARMENT", gar.name, "hem taken off the legs:", n_leg, "verts; on the flap bones:", n_flap)
    if gar.name.startswith("bottom__"):
        # The seat and the waist of trousers ride on the hips; only from the crotch down
        # do they follow the thighs. Copied as is from the skin, the seat follows the
        # thigh and tears open when he sits.
        hips = gar.vertex_groups.get("mixamorig:Hips") or gar.vertex_groups.new(name="mixamorig:Hips")
        legs = {g.index for g in gar.vertex_groups if "UpLeg" in g.name}
        z_crotch = arm.data.bones["mixamorig:LeftUpLeg"].head_local.z - 0.06
        z_waist = arm.data.bones["mixamorig:Hips"].head_local.z
        n_seat = 0
        for v in gar.data.vertices:
            t = max(0.0, min(1.0, (v.co.z - z_crotch) / (z_waist - z_crotch)))
            f = t * t * (3 - 2 * t)
            if f <= 0.0:
                continue
            out = 0.0
            for g in v.groups:
                if g.group in legs and g.weight > 0.0:
                    give = g.weight * f
                    g.weight -= give
                    out += give
            if out > 0.0:
                cur = next((g.weight for g in v.groups if g.group == hips.index), 0.0)
                hips.add([v.index], cur + out, "REPLACE")
                n_seat += 1
        print("GARMENT", gar.name, "seat moved to the hips:", n_seat, "verts")
    # At most 4 bones per point (what the game's skinning takes), summing to 1.
    activate(gar)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    gar.parent = arm
    am = gar.modifiers.new("Armature", "ARMATURE")
    am.object = arm
    print("GARMENT", gar.name, "groups", len(gar.vertex_groups))

# --- 4b. sitting: a top's front creases on the knees ("sit_L" / "sit_R" shape keys)
# Bones alone leave the front hanging like a curtain before the lap. With a thigh up, the
# cloth is held up by the knee instead: it rides up, bunches in two soft rolls between the
# belly and the knee, the hem rests on the knee and sags between the two. That shape is
# worked out here with both thighs up (SIT_FLEX) and the flap bones where the game puts
# them then (SIT_FLAP), kept clear of the trousers, and stored as what must be added to
# the rest shape, one key per side. The game fades the keys in with each thigh's swing.
from math import exp, pi, radians
SIT_KEYS = False       # off: the user preferred the plain curtain (no knee creases)
SIT_FLEX = 80.0        # degrees of thigh swing the keys are shaped for
SIT_FLAP = 20.0        # degrees the flap bones are turned by then (0.25 x SIT_FLEX)
SIT_TOP = 0.305        # the cloth creases from here down
SIT_LIFT = 0.055       # how far the hem rides up over a knee
SIT_MID = 0.5          # ...and how much of that between the knees (it sags there)
SIT_ROLL = 0.008       # depth of the rolls of bunched cloth
SIT_BULGE = 0.005      # the cloth rounds out over the knee
SIT_TUCK = 0.014       # the hem comes back in to rest on the knee
SIT_SAG = 0.014        # between the knees the hem sinks in
SIT_CLEAR = 0.007      # kept between the cloth and the trousers
SIT_PUSH = 0.012       # ...moving the cloth out by this much at most
KNEE_X = arm.data.bones["mixamorig:LeftUpLeg"].head_local.x

tops = [g for g in garments if g.name.startswith("top__")]
if tops and SIT_KEYS:
    pbones = arm.pose.bones

    def turn(name, deg):
        b = pbones[name]
        bpy.context.view_layer.update()
        h = b.head.copy()
        b.matrix = Matrix.Translation(h) @ Matrix.Rotation(radians(deg), 4, "X") @ Matrix.Translation(-h) @ b.matrix
        bpy.context.view_layer.update()

    for side in ("Left", "Right"):
        turn("mixamorig:%sUpLeg" % side, -SIT_FLEX)
        turn("mixamorig:%sLeg" % side, SIT_FLEX)
    dg = bpy.context.evaluated_depsgraph_get()
    under = [BVHTree.FromObject(g, dg) for g in garments if g.name.startswith("bottom__")]
    for pbone in pbones:
        pbone.matrix_basis = Matrix()
    bpy.context.view_layer.update()
    # What the flap bones do to a point at SIT_FLAP (both hinge on the same line).
    hinge = Matrix.Translation(HEM_HINGE) @ Matrix.Rotation(radians(-SIT_FLAP), 4, "X") @ Matrix.Translation(-HEM_HINGE)
    one = Matrix.Identity(4)
    for gar in tops:
        me = gar.data
        z_hem = min(v.co.z for v in me.vertices) + 0.012
        fl = [gar.vertex_groups["HemFront_L"].index, gar.vertex_groups["HemFront_R"].index]
        gar.shape_key_add(name="Basis")
        keys = [gar.shape_key_add(name="sit_L"), gar.shape_key_add(name="sit_R")]
        # Pass 1: the crease itself, a smooth function of where the point is.
        shape = {}
        for v in me.vertices:
            p = v.co
            u = max(0.0, min(1.0, (SIT_TOP - p.z) / (SIT_TOP - z_hem)))
            r = (p.x * p.x + p.y * p.y) ** 0.5
            if u <= 0.0 or r < 1e-6:
                continue
            th = degrees(atan2(p.x, -p.y))
            amt = (1.0 - ramp(40.0, 90.0, abs(th))) * (SIT_MID + (1.0 - SIT_MID) * exp(-((abs(p.x) - KNEE_X) / 0.06) ** 2))
            if amt <= 1e-4:
                continue
            out = amt * (SIT_BULGE * sin(pi * u) + SIT_ROLL * sin(3 * pi * u) * (1.0 - 0.6 * u) - SIT_TUCK * u * u)
            out -= SIT_SAG * u * u * exp(-(p.x / 0.045) ** 2)
            rad = Vector((p.x / r, p.y / r, 0.0))
            shape[v.index] = (p + rad * out + Vector((0, 0, SIT_LIFT * amt * u)), rad, th, u)
        # Pass 2: never into the trousers (as they are with the thighs up). How far each
        # point must move out is put on a grid round the body (angle x height), spread and
        # evened out, and every point takes its push from the grid: the cloth's two sides
        # and the hem's roll move together, and the hem stays a clean line.
        NA, NU, A0, A1 = 60, 16, -120.0, 120.0
        grid = [[0.0] * (NU + 1) for i in range(NA + 1)]

        def cell(th, u):
            return (th - A0) / (A1 - A0) * NA, u * NU

        for i, (t, rad, th, u) in shape.items():
            need = 0.0
            for tree in under:
                q = t.copy()
                for it in range(4):
                    hit = tree.find_nearest(q, 0.05)
                    if hit[0] is None:
                        break
                    d = (q - hit[0]).dot(hit[1])
                    if d >= SIT_CLEAR:
                        break
                    step = (SIT_CLEAR - d) / max(0.35, hit[1].dot(rad))
                    q += rad * step
                    need += step
            if need > 0.0:
                ca, cu = cell(th, u)
                ia, iu = int(round(ca)), int(round(cu))
                if 0 <= ia <= NA:
                    grid[ia][iu] = max(grid[ia][iu], min(need, SIT_PUSH))
        for it in range(2):       # spread to the neighbours, then even out
            grid = [[max(grid[a_][u_] for a_ in range(max(0, i - 1), min(NA, i + 1) + 1) for u_ in range(max(0, j - 1), min(NU, j + 1) + 1))
                     if it == 0 else
                     sum(grid[a_][u_] for a_ in range(max(0, i - 1), min(NA, i + 1) + 1) for u_ in range(max(0, j - 1), min(NU, j + 1) + 1)) /
                     ((min(NA, i + 1) - max(0, i - 1) + 1) * (min(NU, j + 1) - max(0, j - 1) + 1))
                     for j in range(NU + 1)] for i in range(NA + 1)]
            if it == 0:
                top = [row[:] for row in grid]
        grid = [[max(grid[i][j], 0.7 * top[i][j]) for j in range(NU + 1)] for i in range(NA + 1)]
        target = {}
        for i, (t, rad, th, u) in shape.items():
            ca, cu = cell(th, u)
            ca = max(0.0, min(NA - 1e-6, ca)); cu = max(0.0, min(NU - 1e-6, cu))
            ia, iu = int(ca), int(cu)
            fa, fu = ca - ia, cu - iu
            push = (grid[ia][iu] * (1 - fa) + grid[ia + 1][iu] * fa) * (1 - fu) + (grid[ia][iu + 1] * (1 - fa) + grid[ia + 1][iu + 1] * fa) * fu
            push *= 1.0 - ramp(62.0, 88.0, abs(th))      # fades out where the crease does
            target[i] = t + rad * push - me.vertices[i].co
        n_key = len(target)
        for i, d in target.items():
            v = me.vertices[i]
            p = v.co
            # the flap bones move the point after the key: undo their part
            h = sum(g.weight for g in v.groups if g.group in fl)
            m = one * (1.0 - h) + hinge * h
            delta = m.inverted() @ (p + d) - p
            left = ramp(-0.03, 0.03, p.x)
            keys[0].data[i].co = p + delta * left
            keys[1].data[i].co = p + delta * (1.0 - left)
        print("GARMENT", gar.name, "sitting crease on", n_key, "verts")

# --- 5. skin hidden under the clothes goes: a face whose corners all have cloth over
#        them, well away from the openings (collar, sleeves, hems, waist)
from mathutils.kdtree import KDTree
covers = []
for gar in garments:
    tree = BVHTree.FromObject(gar, bpy.context.evaluated_depsgraph_get())
    sbm = bmesh.new(); sbm.from_mesh(gar.data)
    rim_pts = [((e.verts[0].co + e.verts[1].co) / 2) for e in sbm.edges if e.is_boundary]
    sbm.free()
    rim_tree = None
    if rim_pts:
        rim_tree = KDTree(len(rim_pts))
        for i, q in enumerate(rim_pts):
            rim_tree.insert(q, i)
        rim_tree.balance()
    covers.append((tree, rim_tree, gar.name.startswith("top__")))


# Hidden means: looking out from the skin straight AND at a slant all around, you see
# cloth. Near an opening (the garments are closed by their thickness, so they have no
# open edge to measure from) some slanted look escapes, and that skin stays.
from math import radians as _rad
SLANT = _rad(42)


def looks(n):
    t = n.orthogonal().normalized()
    u = n.cross(t).normalized()
    out = [n]
    for k in range(8):
        ang = k * 3.14159265 / 4
        d = t * cos(ang) + u * sin(ang)
        out.append((n * cos(SLANT) + d * sin(SLANT)).normalized())
    return out


# The front of a top's hem lifts (sitting, the flap bones push it up and forward): the
# skin it hides just above the trousers is kept there, or a hole would show under the
# lifted hem. Only at the front: on the sides and the back the hem stays put, and skin
# kept there follows the thighs and comes out through the seat of the trousers.
bottoms = [g for g in garments if g.name.startswith("bottom__")]
Z_KEEP = max((max(v.co.z for v in g.data.vertices) for g in bottoms), default=-1.0) + 0.03


def covered(v):
    for tree, rim_tree, is_top in covers:
        if is_top and v.co.z < Z_KEEP and v.co.y < -0.06:
            continue
        if all(tree.ray_cast(v.co + v.normal * 0.001, d, 0.07)[0] is not None for d in looks(v.normal)):
            return True
    return False


bm = bmesh.new(); bm.from_mesh(body.data)
bm.verts.ensure_lookup_table()
body.data.calc_normals() if hasattr(body.data, "calc_normals") else None
cov = [covered(v) for v in body.data.vertices]
gone = [f for f in bm.faces if all(cov[v.index] for v in f.verts)]
print("SKIN faces hidden under the clothes removed", len(gone), "of", len(bm.faces))
bmesh.ops.delete(bm, geom=gone, context="FACES_ONLY")
loose = [v for v in bm.verts if not v.link_faces]
bmesh.ops.delete(bm, geom=loose, context="VERTS")
bm.to_mesh(body.data); bm.free(); body.data.update()

# --- save
activate(arm)
NAME = a[2] if len(a) > 2 else "personnage_rigged"
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, NAME + ".blend"))
for o in bpy.context.view_layer.objects:
    o.select_set(o is arm or o is body or o in garments)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True,
    export_skins=True, export_animations=False)
print("DONE")
