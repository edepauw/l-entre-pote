# Haircuts for the potes, on the character base, rigged to the Mixamo skeleton.
#
# Run (it saves the .blend; Blender keeps the previous one as .blend1):
#   blender -b tools/blender/base/mixamo/personnage_metal.blend -P tools/blender/base_cheveux.py [-- <preview folder>]
# Then export again with base_anims.py. In the game (scripts/world/pote_body.gd) each pote
# shows one of them, or none, and gives it (and his brows) a colour of its own.
#
# What it makes: one object "cheveux_<name>" per haircut, under the armature, skinned like
# the skin it lies on (head, a little neck at the nape). Material "cheveux" (the game
# recolours it), sometimes "elastique" (the ponytail's band).
# - The bulk of each cut is a shell over the skull: a fine icosphere round the head's middle,
#   each vertex pushed out along its direction onto the outermost surface there (skin, eyes,
#   brows, t-shirt), plus the cut's own thickness at that direction. Where the cut has no
#   hair, the vertex goes just under the skin and those faces are dropped: the hair's edge
#   dives into the skin cleanly, never through the skull (it is very round).
# - Spikes, dreads and the ponytail are tubes along a path, kept out of the body.
# Run it again and it starts over: the old "cheveux_*" go.

import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

C = Vector((0.0, 0.021, 0.713))    # the head's middle (front is -y, up +z)
UNDER = 0.005                      # where there is no hair, the shell this far under the skin
SUBDIV = 6                         # icosphere subdivisions of the shell
HEAD = "mixamorig:Head"
NECK = "mixamorig:Neck"

out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else ""

arm = bpy.data.objects["pote"]
base = bpy.data.objects["base"]

# --- start over -------------------------------------------------------------------------
if bpy.context.object and bpy.context.object.mode != "OBJECT":
    bpy.ops.object.mode_set(mode="OBJECT")
for o in list(bpy.data.objects):
    if o.name.startswith("cheveux_"):
        bpy.data.objects.remove(o, do_unlink=True)
for m in list(bpy.data.meshes):
    if m.name.startswith("cheveux_") and m.users == 0:
        bpy.data.meshes.remove(m)


def material(name, color, rough):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Specular"].default_value = 0.35
    m.diffuse_color = (*color, 1.0)
    return m


HAIR_MAT = material("cheveux", (0.12, 0.06, 0.03), 0.55)
BAND_MAT = material("elastique", (0.85, 0.08, 0.25), 0.4)

# --- what the hair lies on ---------------------------------------------------------------
verts, polys = [], []
for name in ("base", "yeux", "top__metal"):
    o = bpy.data.objects.get(name)
    if o is None:
        continue
    me = o.data
    off = len(verts)
    verts += [o.matrix_world @ v.co for v in me.vertices]
    polys += [[off + i for i in p.vertices] for p in me.polygons]
body = BVHTree.FromPolygons(verts, polys)

# Skin weights: the base's own (head and neck only), from its nearest vertex.
gi = {base.vertex_groups[n].index: n for n in (HEAD, NECK)}
kd = KDTree(len(base.data.vertices))
wts = []
for v in base.data.vertices:
    w = {gi[g.group]: g.weight for g in v.groups if g.group in gi and g.weight > 0.0}
    wts.append(w)
    kd.insert(v.co, v.index)
kd.balance()


def weights_at(p):
    _co, i, _d = kd.find(p)
    w = dict(wts[i])
    s = sum(w.values())
    if s <= 1e-6:
        return {HEAD: 1.0}
    return {n: x / s for n, x in w.items()}


def scalp(d):
    """Distance from the head's middle to the outermost surface along d (the first one met
    going out, then any further one close behind it: eyes over the lids, a collar over the
    neck); None where there is nothing."""
    loc, _n, _i, dist = body.ray_cast(C, d, 0.4)
    if loc is None:
        return None
    best = dist
    while True:
        loc, _n, _i, dd = body.ray_cast(C + d * (best + 1e-4), d, 0.08)
        if loc is None:
            return best
        best += 1e-4 + dd


def push_out(p, r):
    """p moved out of the body, r clear of it."""
    for _ in range(3):
        loc, n, _i, dist = body.find_nearest(p, 0.5)
        if loc is None:
            return p
        inside = (p - loc).dot(n) < 0.0
        if inside or dist < r:
            p = loc + n * (r + 0.002)
        else:
            return p
    return p


# --- helpers for the cuts ---------------------------------------------------------------
def dirv(az, el):
    """Direction from the head's middle: az degrees round from the front towards his left
    (+x), el degrees up."""
    a, e = math.radians(az), math.radians(el)
    return Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))


def ss(e0, e1, x):
    if e0 == e1:
        return 1.0 if x >= e1 else 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def interp(pts, x):
    """Piecewise linear through (x, y) points, smoothed at the joins."""
    if x <= pts[0][0]:
        return pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x <= x1:
            return lerp(y0, y1, ss(0.0, 1.0, (x - x0) / (x1 - x0)) * 0.5 + (x - x0) / (x1 - x0) * 0.5)
    return pts[-1][1]


def angle(d, c):
    return math.degrees(d.angle(c))


def lat(d):
    """Degrees across the head from the line front-top-back (+ to his left)."""
    return math.degrees(math.asin(max(-1.0, min(1.0, d.x))))


# The usual hairline: how low the hair comes, by az (0 the front, 180 the back).
HAIRLINE = [(0, 47), (40, 37), (70, 18), (95, 6), (130, -14), (180, -30)]


def hairline(az, pts=HAIRLINE):
    return interp(pts, abs(az))


def edge(el, low, soft=3.0):
    """0 below the line, 1 a little above it."""
    return ss(low, low + soft, el)


def shell(h, t):
    """Height over the skin from a cut's mask (0..1) and thickness: the thickness inside,
    under the skin outside, tapering at the edge."""
    return t * h if h > 0.02 else -UNDER


def strands(d, k=40.0, amp=0.0015):
    """Combed lines running front to back."""
    return amp * math.sin(math.radians(lat(d) * k / 4.0) * 4.0)


def curls(d, k=14.0, amp=0.01):
    return amp * noise.noise(d * k)


# --- the cuts: each gives the hair's height at a direction (az, el, d) ---------------------
def cut_mulet(az, el, d):
    # Business in front, party at the back.
    a = abs(az)
    top = edge(el, hairline(az, [(0, 47), (40, 38), (70, 24), (100, 14), (125, 0), (180, -10)]))
    t = 0.012 * (1.0 - 0.45 * ss(55, 100, a) * (1.0 - ss(110, 140, a)))
    h = shell(top, t) + strands(d)
    wave = 3.0 * math.sin(math.radians(az * 9.0))
    back = edge(el, -40.0 + wave, 4.0) * ss(122, 140, a)
    if back > 0.02:
        tb = lerp(0.012, 0.045, ss(10, -38, el))
        h = max(h, tb * back + 0.002 * math.sin(math.radians(az * 30.0)))
    return h


def cut_crete(az, el, d):
    # A strip from the forehead to the nape, the spikes stand on it (tubes).
    a = abs(az)
    along = edge(el, 46.0 if a < 90 else -18.0, 4.0)
    across = ss(11.0, 8.0, abs(lat(d)))
    return shell(along * across, 0.012)


def crete_spikes():
    out = []
    n = 8
    for i in range(n):
        s = i / (n - 1)
        # Along the top: from the front (el 52) over the top to the back (el -5).
        ang = lerp(52.0, 185.0, s)      # angle from the front, in the head's middle plane
        d = Vector((0.0, -math.cos(math.radians(ang)), math.sin(math.radians(ang)))).normalized()
        length = lerp(0.065, 0.1, math.sin(s * math.pi)) - 0.015 * (1.0 - s)
        out.append((d, length, 0.021, d))
    return out


def cut_couronne(az, el, d):
    # The top is bald: a ring round the back, a big tuft over each ear (clown).
    a = abs(az)
    ring = edge(el, lerp(-12.0, -28.0, ss(120, 180, a)), 4.0) * ss(34.0, 28.0, el) * ss(60, 78, a)
    puff = 0.0
    for sx in (1.0, -1.0):
        puff = max(puff, math.exp(-(angle(d, dirv(98 * sx, 12)) / 26.0) ** 2))
    t = 0.01 + 0.05 * puff
    return shell(max(ring, ss(0.3, 0.6, puff) * ss(40.0, 30.0, el)), t) + curls(d, 18.0, 0.008 * (0.3 + puff))


def cut_banane(az, el, d):
    a = abs(az)
    m = edge(el, hairline(az))
    t = 0.011 + strands(d, 36.0, 0.0015)
    # The quiff: high at the front of the top, swept up and forward.
    q = math.exp(-((lat(d)) / 26.0) ** 2) * math.exp(-((el - 54.0) / 20.0) ** 2) * (1.0 - ss(60, 120, a))
    t += 0.085 * q
    return shell(m, t)


def cut_bol(az, el, d):
    # The bowl: a straight cut all round, just over the brows in front.
    a = abs(az)
    low = interp([(0, 39), (35, 34), (80, 10), (130, -4), (180, -8)], a)
    m = ss(low, low + 2.5, el)
    if m <= 0.0:
        return -UNDER
    return 0.024 * math.sqrt(m) + 0.0015 * math.sin(math.radians(az * 60.0))


def cut_dreads(az, el, d):
    m = edge(el, hairline(az))
    return shell(m, 0.013) + curls(d, 22.0, 0.003)


def dreads_tubes():
    out = []
    for el, n, a0 in ((22.0, 12, 55.0), (2.0, 10, 80.0), (40.0, 8, 85.0)):
        for i in range(n):
            s = i / (n - 1)
            az = lerp(a0, 360.0 - a0, s)
            az += 5.0 * math.sin(i * 2.3)
            out.append((az, el + 4.0 * math.sin(i * 1.7)))
    return out


def cut_catogan(az, el, d):
    m = edge(el, hairline(az, [(0, 47), (40, 37), (70, 18), (95, 6), (130, -6), (180, -16)]))
    # Slicked back: thin, combed lines towards the tie.
    return shell(m, 0.008 + strands(d, 48.0, 0.0012))


def cut_emo(az, el, d):
    a = abs(az)
    m = edge(el, hairline(az, [(0, 47), (40, 37), (70, 18), (95, 4), (130, -12), (180, -22)]))
    h = shell(m, 0.017)
    # Long jagged ends at the back.
    h += 0.004 * ss(100, 160, a) * abs(math.sin(math.radians(az * 8.0)))
    # The fringe: swept from his left to his right, over his right eye.
    if -55.0 < az < 50.0:
        s = (az + 55.0) / 105.0                  # 0 by his right ear, 1 by his left temple
        low = lerp(-30.0, 42.0, s ** 0.8) + 6.0 * abs(math.sin(math.radians(az * 7.0)))
        f = ss(low, low + 4.0, el) * ss(-55.0, -40.0, az) * ss(50.0, 38.0, az)
        if f > 0.02:
            over_face = ss(47.0, 30.0, el)
            h = max(h, (0.018 + 0.014 * over_face) * f + 0.002 * math.sin(math.radians((az + el) * 20.0)))
    return h


def cut_annees80(az, el, d):
    # The perm: a lot of hair, all curls, out at the sides.
    a = abs(az)
    m = edge(el, hairline(az, [(0, 46), (40, 36), (70, 10), (100, -14), (140, -36), (180, -42)]), 5.0)
    side = math.exp(-((a - 100.0) / 45.0) ** 2) * ss(-30.0, 10.0, el)
    t = 0.04 + 0.03 * side + 0.01 * ss(40, 80, el)
    t *= ss(47.0, 58.0, el) * 0.5 + 0.5 if a < 40 else 1.0
    return shell(m, t + curls(d, 16.0, 0.014))


def cut_moumoute(az, el, d):
    # A toupee, put on askew. Under it, bald; round the back, a thin band of his own.
    x, y = d.x, -d.y
    r = math.radians(24.0)
    u = x * math.cos(r) - y * math.sin(r) - 0.12
    v = x * math.sin(r) + y * math.cos(r) - 0.08
    patch = ss(0.52, 0.48, abs(u)) * ss(0.58, 0.54, abs(v)) * ss(0.4, 0.6, d.z)
    own = edge(el, lerp(-12.0, -26.0, ss(120, 180, abs(az))), 3.0) * ss(8.0, 3.0, el) * ss(70, 90, abs(az))
    h = shell(own, 0.008)
    if patch > 0.02:
        h = max(h, 0.02 * math.sqrt(patch) + 0.0015 * math.sin(v * 90.0) + 0.004)
    return h


def cut_pics(az, el, d):
    m = edge(el, hairline(az, [(0, 46), (40, 36), (70, 20), (95, 10), (130, -8), (180, -20)]))
    return shell(m, 0.012)


def pics_spikes():
    out = []
    # (el, how many, a0): a row round the head at el, leaving out the front within a0.
    rows = ((72.0, 1, 0.0), (58.0, 5, -1.0), (42.0, 8, 50.0), (24.0, 8, 85.0))
    for el, n, a0 in rows:
        for i in range(n):
            if n == 1:
                az = 0.0
            elif a0 < 0.0:
                az = lerp(-60.0, 60.0, i / (n - 1))
            else:
                az = lerp(a0, 360.0 - a0, (i + 0.5) / n)
            d = dirv(az, el)
            aim = (d + Vector((0.0, 0.35, 0.25))).normalized()     # swept back and up a little
            length = 0.05 + 0.02 * ((i * 7) % 3) / 2.0
            out.append((d, length, 0.017, aim))
    return out


def cut_raie(az, el, d):
    # Curtains: a middle parting, two wings over the forehead down to the temples.
    a = abs(az)
    low = interp([(0, 52), (14, 40), (30, 27), (50, 26), (80, 16), (110, 0), (180, -22)], a)
    m = ss(low, low + 3.0, el)
    part = ss(1.2, 3.5, abs(lat(d))) if el > 35.0 and a < 90 else 1.0
    t = 0.016 + 0.006 * ss(60, 20, a) * ss(60, 35, el)
    return shell(m * part, t + 0.0015 * math.sin(math.radians((el + a) * 14.0)))


# --- building ---------------------------------------------------------------------------
class Hair:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.dl = self.bm.verts.layers.deform.new()
        self.groups = [HEAD, NECK]

    def weigh(self, v, w):
        for n, x in w.items():
            v[self.dl][self.groups.index(n)] = x

    def shell(self, fn):
        bm = self.bm
        res = bmesh.ops.create_icosphere(bm, subdivisions=SUBDIV, diameter=1.0)
        sv = res["verts"]
        bare = set()
        gone = set()
        for v in sv:
            d = v.co.normalized()
            el = math.degrees(math.asin(max(-1.0, min(1.0, d.z))))
            az = math.degrees(math.atan2(d.x, -d.y))
            h = fn(az, el, d) if el > -80.0 else -UNDER
            r = scalp(d)
            if r is None:
                gone.add(v)
                continue
            if h <= 0.0:
                bare.add(v)
            v.co = C + d * (r + max(h, -UNDER))
        faces = list({f for v in sv for f in v.link_faces})
        drop = [f for f in faces if all(v in bare or v in gone for v in f.verts) or any(v in gone for v in f.verts)]
        bmesh.ops.delete(bm, geom=drop, context="FACES")
        loose = [v for v in sv if v.is_valid and not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        for v in sv:
            if v.is_valid:
                self.weigh(v, weights_at(v.co))
        for f in bm.faces:
            f.smooth = True

    def tube(self, path, radii, segs=10, mat=0, w=None):
        """A tube along path (points), radius radii[i] at each, closed at both ends."""
        bm = self.bm
        w = w or weights_at(path[0])
        n = len(path)
        rings = []
        normal = None
        for i, p in enumerate(path):
            t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
            if normal is None:
                normal = t.orthogonal().normalized()
            normal = (normal - t * normal.dot(t)).normalized()
            bi = t.cross(normal)
            ring = []
            for k in range(segs):
                a = 2.0 * math.pi * k / segs
                v = bm.verts.new(p + (normal * math.cos(a) + bi * math.sin(a)) * radii[i])
                self.weigh(v, w)
                ring.append(v)
            rings.append(ring)
        for i in range(n - 1):
            for k in range(segs):
                a, b = rings[i], rings[i + 1]
                f = bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
                f.smooth = True
                f.material_index = mat
        for ring, tip, flip in ((rings[0], path[0] - (path[1] - path[0]).normalized() * radii[0] * 0.5, True),
                                (rings[-1], path[-1] + (path[-1] - path[-2]).normalized() * radii[-1] * 0.8, False)):
            c = bm.verts.new(tip)
            self.weigh(c, w)
            for k in range(segs):
                q = (ring[(k + 1) % segs], ring[k], c) if not flip else (ring[k], ring[(k + 1) % segs], c)
                f = bm.faces.new(q[::-1] if flip else q)
                f.smooth = True
                f.material_index = mat

    def spike(self, d, length, r0, aim):
        """A cone standing on the scalp at direction d, pointing along aim."""
        root = C + d * (scalp(d) - 0.004)
        pts, rad = [], []
        n = 6
        for i in range(n + 1):
            s = i / n
            pts.append(root + aim * (length * s))
            rad.append(max(0.0015, r0 * (1.0 - s) ** 1.2))
        self.tube(pts, rad, segs=8)

    def done(self, mats=(HAIR_MAT,)):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new("cheveux_" + self.name)
        # UVs round the head (Godot wants some to make tangents; nothing is painted on).
        uv = self.bm.loops.layers.uv.new("UVMap")
        for f in self.bm.faces:
            for lp in f.loops:
                d = (lp.vert.co - C).normalized()
                lp[uv].uv = (0.5 + math.atan2(d.x, -d.y) / (2.0 * math.pi), 0.5 + math.asin(max(-1.0, min(1.0, d.z))) / math.pi)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in mats:
            me.materials.append(m)
        ob = bpy.data.objects.new("cheveux_" + self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        for n in self.groups:
            ob.vertex_groups.new(name=n)
        ob.parent = arm
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
        print("CHEVEUX", ob.name, len(me.vertices), "sommets")
        return ob


def hanging(root_d, length, out=0.03, sway=0.0, steps=10, r=0.012):
    """A path from the scalp at root_d, out a little, then down, kept clear of the body."""
    p = C + root_d * (scalp(root_d) - 0.003)
    flat = Vector((root_d.x, root_d.y, 0.0))
    flat = flat.normalized() if flat.length > 1e-4 else Vector((0.0, 1.0, 0.0))
    pts = [p]
    p = p + root_d * out
    pts.append(push_out(p, r))
    for i in range(steps):
        s = (i + 1) / steps
        p = p + Vector((0.0, 0.0, -length / steps)) + flat * (0.006 * (1.0 - s)) + Vector((sway, 0.0, 0.0)) / steps
        p = push_out(p, r)
        pts.append(p)
    return pts


made = []

for name, fn in (("mulet", cut_mulet), ("couronne", cut_couronne), ("banane", cut_banane),
                 ("bol", cut_bol), ("emo", cut_emo), ("annees80", cut_annees80),
                 ("moumoute", cut_moumoute), ("raie", cut_raie)):
    hr = Hair(name)
    hr.shell(fn)
    made.append(hr.done())

hr = Hair("crete")
hr.shell(cut_crete)
for d, length, r0, aim in crete_spikes():
    hr.spike(d, length, r0, aim)
made.append(hr.done())

hr = Hair("pics")
hr.shell(cut_pics)
for d, length, r0, aim in pics_spikes():
    hr.spike(d, length, r0, aim)
made.append(hr.done())

hr = Hair("dreads")
hr.shell(cut_dreads)
for i, (az, el) in enumerate(dreads_tubes()):
    d = dirv(az, el)
    length = 0.1 + 0.04 * ((i * 5) % 4) / 3.0
    path = hanging(d, length, out=0.012, r=0.011)
    rad = [0.011] + [lerp(0.011, 0.008, k / (len(path) - 2)) for k in range(len(path) - 1)]
    hr.tube(path, rad, segs=8)
made.append(hr.done())

hr = Hair("catogan")
hr.shell(cut_catogan)
knot = dirv(180.0, 2.0)
kp = C + knot * (scalp(knot) + 0.012)
# The band round the root of the tail.
hr.tube([kp - knot * 0.006, kp + knot * 0.012], [0.024, 0.024], segs=14, mat=1)
path = [kp + knot * 0.012]
p = path[0]
for i in range(9):
    s = (i + 1) / 9
    p = p + knot * (0.022 * (1.0 - s)) + Vector((0.0, 0.0, -0.022))
    p = push_out(p, 0.02)
    path.append(p)
rad = [0.022, 0.028, 0.03, 0.028, 0.025, 0.021, 0.017, 0.013, 0.009, 0.005]
hr.tube(path, rad, segs=12)
made.append(hr.done((HAIR_MAT, BAND_MAT)))

print("COUPES", len(made), [o.name for o in made])


# --- a look at them ----------------------------------------------------------------------
def render_all(folder):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.render.resolution_x = 420
    sc.render.resolution_y = 420
    cam = bpy.data.objects.new("cam_cheveux", bpy.data.cameras.new("cam_cheveux"))
    sc.collection.objects.link(cam)
    cam.data.lens = 70
    sc.camera = cam
    for ob in made:
        for o in made:
            o.hide_render = o is not ob
        for tag, at in (("a", (0.55, -0.95, 0.85)), ("b", (-0.7, 0.85, 0.82)), ("c", (-0.3, -1.05, 0.8))):
            cam.location = at
            dd = Vector((0.0, 0.02, 0.72)) - cam.location
            cam.rotation_euler = dd.to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(folder, "%s_%s.png" % (ob.name, tag))
            bpy.ops.render.render(write_still=True)
    for o in made:
        o.hide_render = False
    bpy.data.objects.remove(cam, do_unlink=True)


if out_dir:
    render_all(out_dir)

bpy.ops.wm.save_mainfile()
