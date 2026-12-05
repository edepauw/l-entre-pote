# Haircuts for the potes, on the character base, rigged to the Mixamo skeleton.
#
# Run (it saves the .blend; Blender keeps the previous one as .blend1):
#   blender -b tools/blender/base/mixamo/personnage_metal.blend -P tools/blender/base_cheveux.py [-- <preview folder> [cut ...]]
# (with cut names after the folder, only those are rendered; all are always built.)
# Then export again with base_anims.py. In the game (scripts/world/pote_body.gd) each pote
# shows one of them, or none, and gives it (and his brows) a colour of its own.
#
# What it makes: one object "cheveux_<name>" per haircut, under the armature, following the
# head (a little neck low at the nape). Material "cheveux" (the game recolours it),
# sometimes "elastique" (the ponytail's band).
#
# The hair is modelled in locks, cartoon fashion, not as a shell over the skull:
# - a lock is a flattened tube along a curve, fat in its middle, to a point or a round end.
#   Its curve is given by a few points, on the scalp (direction and height over the skin)
#   or free in the air, so a lock can overhang, fall and flick away from the head;
# - curls are balls, bunched;
# - under the locks a thin cap covers the skin between them. It is a grid from a pole down
#   to the hairline, its last row dives under the skin: the locks' tips hide its edge;
# - and under all that, a filling (Hair.fill): a shell from the head's middle out to just
#   under the locks, wherever they are within FILL_MAX of the skin. Locks falling by the
#   temples stand off the head: without it, the room shows through between them and the
#   skull. Where there is no lock its edge dives under the skin.
# Nothing goes through the skull: every point of a curve is pushed out of the body.
# Run it again and it starts over: the old "cheveux_*" go.

import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

C = Vector((0.0, 0.021, 0.713))    # the head's middle (front is -y, up +z)
UNDER = 0.005                      # the cap's edge, this far under the skin
FILL_MAX = 0.05                    # the filling reaches locks this far off the skin, no further
FILL_SUBDIV = 5                    # icosphere subdivisions of the filling
HEAD = "mixamorig:Head"
NECK = "mixamorig:Neck"
UP = Vector((0.0, 0.0, 1.0))
DOWN = Vector((0.0, 0.0, -1.0))
X = Vector((1.0, 0.0, 0.0))

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out_dir = args[0] if args else ""
only = args[1:]

arm = bpy.data.objects["pote"]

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


def scalp(d):
    """Distance from the head's middle to the outermost surface along d (the first one met
    going out, then any further one close behind it: eyes over the lids, a collar over the
    neck)."""
    loc, _n, _i, dist = body.ray_cast(C, d, 0.4)
    if loc is None:
        return 0.15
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
            p = loc + n * (r + 0.001)
        else:
            return p
    return p


# --- helpers ----------------------------------------------------------------------------
def dirv(az, el):
    """Direction from the head's middle: az degrees round from the front towards his left
    (+x), el degrees up."""
    a, e = math.radians(az), math.radians(el)
    return Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))


def az_el(d):
    d = d.normalized()
    return math.degrees(math.atan2(d.x, -d.y)), math.degrees(math.asin(max(-1.0, min(1.0, d.z))))


def mid(ang):
    """Direction in the head's middle plane, ang degrees from the front over the top."""
    a = math.radians(ang)
    return Vector((0.0, -math.cos(a), math.sin(a)))


def on(d, h=0.0):
    """The point h over the skin along d."""
    d = d.normalized()
    return C + d * (scalp(d) + h)


def sp(az, el, h=0.0):
    return on(dirv(az, el), h)


def flat(p):
    """Level direction away from the head's axis at p."""
    f = Vector((p.x - C.x, p.y - C.y, 0.0))
    return f.normalized() if f.length > 1e-4 else Vector((0.0, 1.0, 0.0))


def ss(e0, e1, x):
    if e0 == e1:
        return 1.0 if x >= e1 else 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def interp(pts, x):
    """Piecewise through (x, y) points, eased at the joins."""
    if x <= pts[0][0]:
        return pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x <= x1:
            u = (x - x0) / (x1 - x0)
            return lerp(y0, y1, ss(0.0, 1.0, u) * 0.5 + u * 0.5)
    return pts[-1][1]


def over(a, b, hs, k=4):
    """k + 1 points over the scalp from a to b ((az, el) or directions), by the shortest
    way, at the heights hs (spread evenly along it)."""
    da = dirv(*a) if isinstance(a, tuple) else a.normalized()
    db = dirv(*b) if isinstance(b, tuple) else b.normalized()
    out = []
    for i in range(k + 1):
        s = i / k
        u = s * (len(hs) - 1)
        j = min(int(u), len(hs) - 2)
        out.append(on(da.slerp(db, s), lerp(hs[j], hs[j + 1], u - j)))
    return out


def polar(P, theta, phi):
    """Direction theta degrees from the pole P, phi degrees round it (for P up, phi is az)."""
    P = P.normalized()
    e1 = Vector((0.0, -1.0, 0.0))
    e1 = (e1 - P * e1.dot(P)).normalized()
    e2 = e1.cross(P)
    if P.z > 0.999:
        e2 = X
    t, f = math.radians(theta), math.radians(phi)
    return P * math.cos(t) + (e1 * math.cos(f) + e2 * math.sin(f)) * math.sin(t)


def fib(n):
    """n directions spread evenly all round."""
    for i in range(n):
        z = 1.0 - 2.0 * (i + 0.5) / n
        r = math.sqrt(1.0 - z * z)
        a = i * 2.399963
        yield Vector((r * math.cos(a), r * math.sin(a), z))


def catmull(pts, n):
    P = [pts[0] * 2.0 - pts[1]] + list(pts) + [pts[-1] * 2.0 - pts[-2]]
    segs = len(pts) - 1
    out = []
    for i in range(n + 1):
        u = i / n * segs
        k = min(int(u), segs - 1)
        f = u - k
        p0, p1, p2, p3 = P[k], P[k + 1], P[k + 2], P[k + 3]
        out.append(0.5 * ((2.0 * p1) + (p2 - p0) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f
                          + (3.0 * p1 - p0 - 3.0 * p2 + p3) * f ** 3))
    return out


# The usual hairline: how low the hair comes, by az (0 the front, 180 the back).
HAIRLINE = [(0, 47), (40, 37), (70, 18), (95, 6), (130, -14), (180, -30)]


def hairline(az, pts=HAIRLINE):
    return interp(pts, abs(((az + 180.0) % 360.0) - 180.0))


def weights(p):
    nk = 0.4 * ss(0.635, 0.56, p.z)
    return {HEAD: 1.0 - nk, NECK: nk}


# --- building ---------------------------------------------------------------------------
class Hair:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.dl = self.bm.verts.layers.deform.new()
        self.groups = [HEAD, NECK]

    def vert(self, p):
        v = self.bm.verts.new(p)
        for n, x in weights(p).items():
            if x > 0.0:
                v[self.dl][self.groups.index(n)] = x
        return v

    def face(self, vs, mat=0):
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return
        f.smooth = True
        f.material_index = mat

    def cap(self, low, top=None, t=0.008, cols=40, rows=9, P=UP, a0=-180.0, a1=180.0):
        """The thin layer on the skin: round the pole P, from top(az) (the pole itself
        without one) down to low(az) (degrees up from P's equator), between a0 and a1 round
        it. Its edges dive under the skin."""
        whole = a1 - a0 >= 359.9
        phis = [lerp(a0, a1, j / cols) for j in range(cols + (0 if whole else 1))]
        if not whole:
            phis = [a0 - 4.0] + phis + [a1 + 4.0]
        grid = []
        pole = self.vert(on(P, t)) if top is None else None
        for j, phi in enumerate(phis):
            sunk = not whole and j in (0, len(phis) - 1)
            f = min(max(phi, a0), a1)
            t1 = 90.0 - low(f)
            t0 = 0.0 if top is None else 90.0 - top(f)
            col = []
            if top is not None:
                col.append(self.vert(on(polar(P, t0 - 4.0, phi), -UNDER)))
            for i in range(0 if top is not None else 1, rows + 1):
                col.append(self.vert(on(polar(P, lerp(t0, t1, i / rows), phi), -UNDER if sunk else t)))
            col.append(self.vert(on(polar(P, t1 + 4.0, phi), -UNDER)))
            grid.append(col)
        n = len(grid)
        for j in range(n if whole else n - 1):
            a, b = grid[j], grid[(j + 1) % n]
            if pole is not None:
                self.face((pole, a[0], b[0]))
            for i in range(len(a) - 1):
                self.face((a[i], a[i + 1], b[i + 1], b[i]))

    def lock(self, pts, w, t, root=0.6, tip=0.0, bulge=0.35, n=9, segs=8, wide=None, clear=None,
             mat=0, power=1.5, tk=0.8):
        """A lock along the curve through pts: w wide and t thick at its fattest (bulge, 0..1
        along it), root and tip times that at its ends (tip 0: a point; near 1: a round
        end). It lies flat on the head, or with its width along `wide`. Its curve is kept
        `clear` out of the body (a third of its thickness; negative: left as it is)."""
        dense = catmull(pts, n * 6)
        acc = [0.0]
        for a, b in zip(dense, dense[1:]):
            acc.append(acc[-1] + (b - a).length)
        path, j = [], 0
        for i in range(n + 1):                      # evenly spaced along it
            want = acc[-1] * i / n
            while j < len(dense) - 2 and acc[j + 1] < want:
                j += 1
            u = (want - acc[j]) / max(1e-9, acc[j + 1] - acc[j])
            path.append(dense[j].lerp(dense[j + 1], min(1.0, u)))
        if clear is None:
            clear = 0.3 * t
        if clear >= 0.0:
            path = [push_out(p, clear) for p in path]
        rings = []
        out = None
        side = None
        for i, p in enumerate(path):
            s = i / n
            tg = (path[min(i + 1, n)] - path[max(i - 1, 0)]).normalized()
            if wide is not None:
                sd = wide - tg * wide.dot(tg)
                if sd.length > 1e-3:
                    side = sd.normalized()
                out = tg.cross(side)
            else:
                o = (p - C) - tg * (p - C).dot(tg)
                if o.length > 0.02 or out is None:
                    o = o if o.length > 1e-4 else tg.orthogonal()
                    out = o.normalized()
                else:
                    out = (out - tg * out.dot(tg)).normalized()
                side = tg.cross(out)
            if s < bulge:
                k = lerp(root, 1.0, ss(0.0, 1.0, s / bulge) * 0.6 + 0.4 * s / bulge)
            else:
                k = lerp(1.0, tip, ((s - bulge) / (1.0 - bulge)) ** power)
            rw, rt = max(0.0012, 0.5 * w * k), max(0.0012, 0.5 * t * (k ** tk))
            ring = []
            for j in range(segs):
                a = 2.0 * math.pi * j / segs
                ring.append(self.vert(p + side * (math.cos(a) * rw) + out * (math.sin(a) * rt)))
            rings.append((ring, p, tg, side, out, rw, rt))
        # A round end: one more, smaller ring.
        if tip > 0.3:
            ring, p, tg, side, out, rw, rt = rings[-1]
            q = p + tg * (0.7 * rt)
            r2 = [self.vert(q + side * (math.cos(2.0 * math.pi * j / segs) * rw * 0.7)
                            + out * (math.sin(2.0 * math.pi * j / segs) * rt * 0.7)) for j in range(segs)]
            rings.append((r2, q, tg, side, out, rw * 0.7, rt * 0.7))
        for (a, *_r), (b, *_q) in zip(rings, rings[1:]):
            for j in range(segs):
                self.face((a[j], a[(j + 1) % segs], b[(j + 1) % segs], b[j]), mat)
        ring, p, tg, _s, _o, rw, rt = rings[0]
        c = self.vert(p - tg * (0.5 * rt))
        for j in range(segs):
            self.face((ring[(j + 1) % segs], ring[j], c), mat)
        ring, p, tg, _s, _o, rw, rt = rings[-1]
        c = self.vert(p + tg * (rt * (0.45 if tip > 0.3 else 1.5)))
        for j in range(segs):
            self.face((ring[j], ring[(j + 1) % segs], c), mat)

    def ball(self, p, r, sub=2, squash=None):
        """A curl: a ball at p; squash (direction, factor) flattens it along a direction."""
        m = Matrix.Translation(p)
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=sub, diameter=r, matrix=m)
        for v in res["verts"]:
            if squash is not None:
                d, k = squash
                v.co -= d * ((v.co - p).dot(d) * (1.0 - k))
            for n, x in weights(p).items():
                if x > 0.0:
                    v[self.dl][self.groups.index(n)] = x
            for f in v.link_faces:
                f.smooth = True

    def fill(self):
        """The filling under what is there so far (see the top)."""
        bm = self.bm
        hair = BVHTree.FromBMesh(bm)
        res = bmesh.ops.create_icosphere(bm, subdivisions=FILL_SUBDIV, diameter=1.0)
        sv = res["verts"]
        bare = set()
        dirs, base_r, h = {}, {}, {}
        for v in sv:
            d = v.co.normalized()
            az, el = az_el(d)
            r = scalp(d) if el > -50.0 else None
            dirs[v], base_r[v], h[v] = d, (r or 0.1), -UNDER
            if r is None or (abs(az) < 45.0 and el < 38.0):     # not over the face
                bare.add(v)
                continue
            # The nearest lock round this direction (a small cone: the gaps between locks
            # are filled too).
            side = d.orthogonal().normalized()
            up = d.cross(side)
            best = None
            for k in range(7):
                if k == 0:
                    dd = d
                else:
                    a = 2.0 * math.pi * k / 6.0
                    dd = (d + (side * math.cos(a) + up * math.sin(a)) * 0.07).normalized()
                loc, _n, _i, dist = hair.ray_cast(C + dd * (r - 0.01), dd, FILL_MAX + 0.01)
                if loc is not None:
                    hh = dist - 0.01
                    best = hh if best is None else min(best, hh)
            if best is None:
                bare.add(v)
                continue
            h[v] = max(0.002, best - 0.003)
        # Smooth heights, so the edge where the filling dives under the skin is a smooth
        # line, not the grid's steps: never higher than it was (under the locks), never out
        # of the skin where there is no lock.
        for _ in range(4):
            nh = {}
            for v in sv:
                nb = [e.other_vert(v) for e in v.link_edges]
                avg = sum(h[w] for w in nb) / max(1, len(nb))
                m = 0.5 * h[v] + 0.5 * avg
                nh[v] = min(-0.0008, m) if v in bare else min(h[v], m)
            h = nh
        for v in sv:
            v.co = C + dirs[v] * (base_r[v] + h[v])
        bare = {v for v in sv if h[v] < 0.0}
        for v in sv:
            w = weights(v.co)
            for n, x in w.items():
                if x > 0.0:
                    v[self.dl][self.groups.index(n)] = x
        faces = list({f for v in sv for f in v.link_faces})
        bmesh.ops.delete(bm, geom=[f for f in faces if all(v in bare for v in f.verts)], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in sv if v.is_valid and not v.link_faces], context="VERTS")
        for f in bm.faces:
            f.smooth = True
        self.filled = True

    def done(self, mats=(HAIR_MAT,), fill=True):
        if fill and not getattr(self, "filled", False):
            self.fill()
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


def fall(p, length, out=0.0, flick=0.03, sx=0.0):
    """From p, the rest of a lock that hangs: down by length, a little out, its end
    flicking away from the head."""
    f = flat(p)
    a = p + DOWN * (length * 0.55) + f * out + X * (sx * 0.5)
    b = p + DOWN * length + f * (out + flick) + X * sx + UP * (flick * 0.35)
    return [a, b]


def ring(hr, a0, top, low, n, rnd):
    """What a bald man has left: on each side n locks from a0 round to the nape, each from
    top degrees up slanting back and down to low(az), laid over the next like tiles."""
    for sx in (1.0, -1.0):
        for i in range(n):
            az = lerp(a0, 172.0, i / (n - 1.0))
            to = min(az + 24.0, 184.0)
            pts = over((sx * az, top + rnd.uniform(-2.0, 2.0)), (sx * to, low(to) - rnd.uniform(0.0, 5.0)), [0.0, 0.014, 0.017], 3)
            pts.append(on(pts[-1] - C, 0.028) + DOWN * 0.01)
            hr.lock(pts, 0.046, 0.022, root=0.45, bulge=0.45, n=8, segs=6)


made = []

# --- mulet: short and spiky on top, long at the back -----------------------------------------
rnd = random.Random(1)
hr = Hair("mulet")
hr.cap(lambda az: hairline(az, [(0, 47), (40, 38), (70, 24), (100, 14), (125, 0), (180, -24)]) - 2.0, t=0.007)
for i in range(9):                                  # short on top and at the sides, combed forward
    a = -116.0 + 29.0 * i
    e = hairline(a, [(0, 47), (40, 38), (70, 24), (100, 14), (125, 0)]) - 3.0
    pts = over((180, 76), (a, e), [0.008, 0.022, 0.028, 0.026], 4)
    pts.append(on(pts[-1] - C, 0.04) + DOWN * 0.012)
    hr.lock(pts, 0.085, 0.034, root=0.25, bulge=0.6, n=10, segs=8, power=1.8)
for i in range(9):                                  # the party at the back
    az = lerp(124.0, 236.0, i / 8.0)
    L = rnd.uniform(0.085, 0.115) * (1.0 - 0.25 * abs(i - 4) / 4.0)
    pts = [sp(180.0 + (az - 180.0) * 0.6, 48, 0.006), sp(180.0 + (az - 180.0) * 0.8, 22, 0.02), sp(az, -6, 0.028),
           sp(az, -26, 0.03)]
    pts += fall(pts[-1], L, out=0.0, flick=0.04, sx=0.012 * (i - 4) / 4.0)
    hr.lock(pts, 0.062, 0.03, root=0.4, bulge=0.5, n=11, segs=8, clear=0.016)
made.append(hr.done())

# --- crete: the mohawk, a saw of big blades from the forehead to the nape ---------------------
hr = Hair("crete")
hr.lock([on(mid(a), 0.002) for a in range(46, 206, 16)], 0.06, 0.03, root=0.7, tip=0.6, bulge=0.5, n=14, wide=X)
for i in range(8):
    s = i / 7.0
    ang = lerp(52.0, 196.0, s)
    d = mid(ang)
    back = mid(ang + 90.0)
    L = lerp(0.08, 0.135, math.sin(math.pi * s) ** 0.7)
    p = on(d, -0.006)
    hr.lock([p, p + d * (L * 0.5) + back * (L * 0.04), p + d * L + back * (L * 0.34)], 0.085, 0.036,
            root=1.0, bulge=0.25, n=7, segs=8, wide=back, clear=-1.0, power=1.5, tk=0.45)
made.append(hr.done())

# --- couronne: bald on top, curls round the back, a clown's tuft over each ear ----------------
rnd = random.Random(3)
hr = Hair("couronne")
for i in range(19):                                 # the ring
    az = lerp(66.0, 294.0, i / 18.0)
    a = abs(((az + 180.0) % 360.0) - 180.0)
    lo = lerp(-6.0, -24.0, ss(110, 180, a))
    for row in range(3):
        r = rnd.uniform(0.026, 0.04)
        hr.ball(sp(az + rnd.uniform(-5, 5), lo + 11.0 * row + rnd.uniform(-4, 4), r * rnd.uniform(0.1, 0.4)), r)
for sx in (1.0, -1.0):                              # the tufts
    for d in fib(26):
        if d.z < -0.25:
            continue
        r = rnd.uniform(0.03, 0.042)
        c = on(dirv(sx * 96.0, 10.0), 0.03) + Vector((sx * 0.012, 0.0, 0.0))
        hr.ball(push_out(c + Vector((d.x * 0.045, d.y * 0.05, d.z * 0.055)), r * 0.3), r)
hr.fill()
top = sp(0, 86, -0.002)                             # and one last hair
hr.lock([top, top + Vector((0.008, 0.0, 0.03)), top + Vector((0.0, -0.02, 0.052)), top + Vector((-0.006, -0.04, 0.04)),
         top + Vector((0.0, -0.036, 0.022))], 0.009, 0.009, root=1.0, tip=0.8, n=12, segs=6, clear=-1.0)
made.append(hr.done())

# --- banane: the rocker's quiff rolling over the forehead, the sides slicked to a duck tail ----
hr = Hair("banane")
hr.cap(lambda az: hairline(az) - 2.0, t=0.007)
for a in (-30.0, -15.0, 0.0, 15.0, 30.0):
    k = 1.0 - 0.22 * abs(a) / 30.0
    pts = [sp(a, 43, 0.0), sp(a, 49, 0.045 * k) + Vector((0.0, -0.035 * k, 0.0)), sp(a * 0.9, 62, 0.085 * k) + Vector((0.0, -0.03 * k, 0.0)),
           sp(a * 0.85, 80, 0.06 * k), sp(180.0 - a * 0.8, 76, 0.016)]
    hr.lock(pts, 0.064, 0.07 * k, root=0.6, tip=0.3, bulge=0.4, n=12, segs=8, power=1.4, tk=1.0)
for sx in (1.0, -1.0):
    for k, (a, e) in enumerate(((36, 47), (44, 37), (58, 29), (72, 20), (88, 11), (104, 2))):
        end = (sx * 158.0, lerp(42.0, -20.0, k / 5.0))
        pts = [sp(lerp(sx * a, end[0], u), lerp(e, end[1], u), h)          # round the head, not over it
               for u, h in ((0.0, 0.0), (0.25, 0.015), (0.5, 0.018), (0.75, 0.017), (1.0, 0.012))]
        hr.lock(pts, 0.06, 0.028, root=0.3, bulge=0.45, n=10, segs=8)
for a, e0, L in ((-24.0, 78, -22), (24.0, 78, -22), (0.0, 84, -27)):       # down the back, to a duck's tail
    pts = over((180.0 + a, e0), (180.0 + a * 0.4, L + 12), [0.004, 0.015, 0.017, 0.017], 3)
    pts.append(sp(180.0 + a * 0.2, L, 0.03))
    hr.lock(pts, 0.085, 0.034, root=0.4, bulge=0.5, n=9, segs=8)
made.append(hr.done())

# --- bol: the bowl, a mushroom of locks from the crown, cut straight over the brows -----------
hr = Hair("bol")
BOL = [(0, 35), (35, 31), (80, 10), (130, -5), (180, -9)]
hr.cap(lambda az: hairline(az, BOL) + 3.0, t=0.009)
n = 20
for i in range(n):
    az = -180.0 + 360.0 * (i + 0.5) / n
    e = hairline(az, BOL) + (1.5 if i % 2 else -1.5)
    pts = over((180, 76), (az, e), [0.006, 0.016, 0.026, 0.034], 4)
    pts.append(sp(az, e - 8.0, 0.02))
    w = 2.0 * math.pi * 0.2 * math.cos(math.radians(e)) / n * 1.3
    hr.lock(pts, w, 0.036, root=0.1, bulge=0.72, tip=0.75, n=10, segs=8)
made.append(hr.done())

# --- dreads: thick ropes from the top, falling round the head -------------------------------
rnd = random.Random(6)
hr = Hair("dreads")
hr.cap(lambda az: hairline(az) + 1.0, t=0.008)
for a in (-44.0, -22.0, 0.0, 22.0, 44.0):           # the front ones lie back over the top
    pts = [sp(a, 44, 0.004), sp(a, 62, 0.016), sp(a * 0.8, 88, 0.018), sp(180.0 - a * 0.9, 58, 0.03),
           sp(180.0 - a, 28, 0.036), sp(180.0 - a, 0, 0.04)]
    pts += fall(pts[-1], rnd.uniform(0.04, 0.07), flick=0.01)
    hr.lock(pts, 0.027, 0.027, root=0.8, tip=0.8, bulge=0.5, n=14, segs=7, clear=0.012)
for i in range(17):                                 # the others fall where they are
    az = lerp(62.0, 298.0, i / 16.0) + rnd.uniform(-3, 3)
    lo = hairline(az)
    pts = [sp(az, 72, 0.004), sp(az, 45, 0.016), sp(az, max(lo, -12.0) + 4.0, 0.022)]
    pts += fall(pts[-1], rnd.uniform(0.09, 0.15), out=0.012, flick=0.012, sx=rnd.uniform(-0.012, 0.012))
    hr.lock(pts, 0.027, 0.027, root=0.8, tip=0.8, bulge=0.5, n=12, segs=7, clear=0.014)
for i in range(8):                                  # a shorter layer over them
    az = lerp(76.0, 284.0, i / 7.0) + rnd.uniform(-4, 4)
    pts = [sp(az, 82, 0.012), sp(az, 58, 0.034), sp(az, 30, 0.044)]
    pts += fall(pts[-1], rnd.uniform(0.05, 0.08), out=0.01, flick=0.014, sx=rnd.uniform(-0.01, 0.01))
    hr.lock(pts, 0.027, 0.027, root=0.8, tip=0.8, bulge=0.5, n=10, segs=7, clear=0.014)
made.append(hr.done())

# --- catogan: all slicked back to an elastic, and the tail --------------------------------
hr = Hair("catogan")
CATO = [(0, 47), (40, 37), (70, 18), (95, 6), (130, -8), (180, -18)]
hr.cap(lambda az: hairline(az, CATO) - 2.0, t=0.006)
knot = dirv(180.0, 10.0)
n = 16
for i in range(n):
    az = -180.0 + 360.0 * (i + 0.5) / n
    pts = over((az, hairline(az, CATO) + 1.0), knot, [0.0, 0.012, 0.013, 0.008], 5)
    hr.lock(pts, 0.066, 0.022, root=0.25, tip=0.25, bulge=0.4, n=10, segs=8)
kp = on(knot, 0.012)
hr.lock([kp - knot * 0.004, kp + knot * 0.007, kp + knot * 0.018], 0.052, 0.052, root=1.0, tip=1.0, n=2, segs=12, mat=1, clear=-1.0)
p0 = kp + knot * 0.014
for sx, L in ((-1.0, 0.1), (1.0, 0.11), (0.0, 0.14)):
    pts = [p0, p0 + knot * 0.045 + Vector((sx * 0.006, 0.0, 0.004)), p0 + knot * 0.062 + Vector((sx * 0.014, 0.0, -L * 0.45)),
           p0 + knot * 0.05 + Vector((sx * 0.02, 0.0, -L * 0.8)), p0 + knot * 0.075 + Vector((sx * 0.03, 0.0, -L))]
    hr.lock(pts, 0.05, 0.04, root=0.6, bulge=0.4, n=11, segs=8, clear=0.018)
made.append(hr.done((HAIR_MAT, BAND_MAT)))

# --- emo: a long fringe swept from his left over his right eye, jagged everywhere else --------
rnd = random.Random(8)
hr = Hair("emo")
hr.cap(lambda az: hairline(az, [(0, 47), (40, 37), (70, 18), (95, 4), (130, -12), (180, -24)]) - 1.0, t=0.008)
FRINGE = (
    [(54, 58, 0.006), (46, 46, 0.026), (50, 26, 0.032), (55, 6, 0.03), (57, -8, 0.036)],            # down his left temple
    [(52, 62, 0.008), (30, 52, 0.032), (14, 42, 0.04), (6, 31, 0.042)],                              # short, over the left brow
    [(50, 60, 0.008), (20, 52, 0.034), (-8, 37, 0.042), (-20, 14, 0.034), (-25, -8, 0.03), (-27, -26, 0.03)],   # over the right eye
    [(48, 66, 0.008), (10, 60, 0.03), (-26, 43, 0.04), (-43, 20, 0.036), (-49, -2, 0.032), (-51, -18, 0.034)],
    [(45, 72, 0.008), (0, 70, 0.028), (-40, 53, 0.036), (-63, 28, 0.034), (-70, 6, 0.03), (-72, -10, 0.036)],
)
for f in FRINGE:
    hr.lock([sp(*q) for q in f], 0.07, 0.024, root=0.5, bulge=0.45, n=12, segs=8)
for i in range(15):                                 # the rest: layers of points
    az = lerp(78.0, 288.0, i / 14.0)
    lo = hairline(az, [(0, 47), (40, 37), (70, 18), (95, 4), (130, -12), (180, -24)])
    L = (0.05 if i % 2 else 0.025) + rnd.uniform(0.0, 0.015)
    pts = [sp(az + (55.0 - az) * 0.35, 66, 0.006), sp(az, 32, 0.022), sp(az, lo + 2.0, 0.026)]
    pts += fall(pts[-1], L, flick=0.026)
    hr.lock(pts, 0.066, 0.026, root=0.4, bulge=0.5, n=10, segs=6, clear=0.012)
made.append(hr.done())

# --- annees80: the perm, a cloud of curls, wide at the sides -------------------------------
rnd = random.Random(9)
hr = Hair("annees80")
PERM = [(0, 45), (40, 35), (70, 8), (100, -16), (140, -34), (180, -40)]
hr.cap(lambda az: hairline(az, PERM) + 6.0, t=0.03, rows=7, cols=28)
for d in fib(215):
    az, el = az_el(d)
    a = abs(az)
    if el < hairline(az, PERM) + 3.0:
        continue
    r = rnd.uniform(0.026, 0.046)
    side = math.exp(-((a - 100.0) / 45.0) ** 2) * ss(-30.0, 10.0, el)
    h = 0.024 + 0.034 * side + 0.012 * ss(40, 80, el) + rnd.uniform(-0.006, 0.008)
    if a < 50.0 and el < 62.0:
        h = 0.016
    hr.ball(on(d, h), r)
made.append(hr.done())

# --- moumoute: a toupee put on askew; his own hair, what is left, round the back --------------
rnd = random.Random(10)
hr = Hair("moumoute")
OWN = lambda az: lerp(-10.0, -24.0, ss(110, 180, abs(((az + 180.0) % 360.0) - 180.0)))
hr.cap(OWN, top=lambda az: 8.0, t=0.006, cols=30, rows=3, a0=72.0, a1=288.0)
ring(hr, 70.0, 12.0, OWN, 11, rnd)
P = dirv(22.0, 71.0)
hr.cap(lambda az: 90.0 - 30.0, t=0.016, cols=20, rows=3, P=P)
n = 13
for i in range(n):
    f0 = 360.0 * i / n
    hs = (0.012, 0.022, 0.03, 0.036, 0.022)
    pts = [on(polar(P, th, f0 + 46.0 * th / 40.0), h) for th, h in zip((3.0, 13.0, 25.0, 35.0, 41.0), hs)]
    w = 2.0 * math.pi * 0.19 * math.sin(math.radians(36.0)) / n * 1.4
    hr.lock(pts, w, 0.034, root=0.12, bulge=0.72, tip=0.7, n=9, segs=8)
made.append(hr.done(fill=False))                    # the gap under the toupee is the joke

# --- pics: big spikes all over, swept up and back ------------------------------------------
rnd = random.Random(11)
hr = Hair("pics")
PICS = [(0, 46), (40, 36), (70, 20), (95, 10), (130, -8), (180, -20)]
hr.cap(lambda az: hairline(az, PICS) - 1.0, t=0.009)
for d in fib(44):
    az, el = az_el(d)
    if el < hairline(az, PICS) + 9.0:
        continue
    sweep = (d * 0.35 + Vector((0.0, 0.35, 0.6))).normalized()
    L = rnd.uniform(0.085, 0.125) * (0.8 if abs(az) < 60.0 and el < 60.0 else 1.0)
    p = on(d, 0.004)
    hr.lock([p, p + d * (L * 0.4), p + d * (L * 0.62) + sweep * (L * 0.3), p + d * (L * 0.62) + sweep * (L * 0.75)], 0.1, 0.06,
            root=1.0, bulge=0.25, n=8, segs=8, clear=-1.0, power=1.6, tk=0.9,
            wide=d.cross(UP) if abs(d.z) < 0.95 else X)
made.append(hr.done())

# --- raie: curtains, a middle parting and two wings flicking out at the cheeks --------------
hr = Hair("raie")
RAIE = [(0, 52), (40, 38), (70, 16), (95, 2), (130, -14), (180, -26)]
hr.cap(lambda az: hairline(az, RAIE) - 1.0, t=0.008)
for sx in (1.0, -1.0):
    r0 = (mid(60.0) + X * (sx * 0.05)).normalized()
    pts = [on(r0, 0.01), sp(sx * 30, 43, 0.04), sp(sx * 54, 24, 0.04), sp(sx * 63, 4, 0.036), sp(sx * 66, -12, 0.056)]
    hr.lock(pts, 0.08, 0.032, root=0.45, bulge=0.45, n=11, segs=8)        # the wing
    for j in range(1, 6):
        s = j / 5.0
        r0 = (mid(lerp(60.0, 118.0, s)) + X * (sx * 0.05)).normalized()
        taz, tel = sx * lerp(62.0, 150.0, s), lerp(2.0, -18.0, s)
        pts = over(r0, (taz, tel), [0.01, 0.03, 0.032, 0.03], 3)
        pts.append(sp(taz * 1.03, tel - 12.0, 0.05))
        hr.lock(pts, 0.085, 0.03, root=0.4, bulge=0.5, n=10, segs=8)
for a in (-18.0, 0.0, 18.0):
    pts = over((180.0 + a * 0.5, 72), (180.0 + a, -22), [0.01, 0.02, 0.022, 0.022], 3)
    pts.append(sp(180.0 + a, -34, 0.04))
    hr.lock(pts, 0.085, 0.03, root=0.4, bulge=0.5, n=9, segs=8)
made.append(hr.done())

# --- rabat: the comb-over, three long locks from one ear across the bald top ------------------
rnd = random.Random(13)
hr = Hair("rabat")
hr.cap(OWN, top=lambda az: 14.0, t=0.006, cols=30, rows=3, a0=66.0, a1=294.0)
ring(hr, 64.0, 18.0, OWN, 12, rnd)
for k in (1, 2, 3, 0):
    if k == 0:
        hr.fill()                                   # not up to the loose one
    start = (84.0 + 10.0 * k, 17.0)
    m = mid(58.0 + 22.0 * k)
    pts = over(start, m, [0.003, 0.008, 0.009], 3)
    if k == 0:                                      # the front one has come loose
        pts += [sp(-22, 62, 0.03), sp(-40, 56, 0.07), sp(-50, 52, 0.095) + UP * 0.01]
    else:
        pts += over(m, (-(64.0 + 14.0 * k), 30.0), [0.009, 0.009, 0.007], 3)[1:]
    hr.lock(pts, 0.03, 0.014, root=0.9, tip=0.3, bulge=0.5, n=16, segs=6)
made.append(hr.done())

print("COUPES", len(made), [o.name for o in made])


# --- a look at them ----------------------------------------------------------------------
def render_all(folder):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_cavity = True
    sh.show_shadows = True
    sh.shadow_intensity = 0.3
    sc.render.resolution_x = 400
    sc.render.resolution_y = 400
    was = tuple(HAIR_MAT.diffuse_color)
    HAIR_MAT.diffuse_color = (0.5, 0.3, 0.12, 1.0)      # lighter, to read the shapes
    cam = bpy.data.objects.new("cam_cheveux", bpy.data.cameras.new("cam_cheveux"))
    sc.collection.objects.link(cam)
    cam.data.lens = 70
    sc.camera = cam
    for ob in made:
        if only and ob.name[len("cheveux_"):] not in only:
            continue
        for o in made:
            o.hide_render = o is not ob
        for tag, at in (("a", (0.55, -0.95, 0.85)), ("b", (-0.7, 0.85, 0.82)), ("c", (0.0, -1.1, 0.76)), ("d", (1.1, 0.0, 0.78))):
            cam.location = at
            dd = Vector((0.0, 0.02, 0.72)) - cam.location
            cam.rotation_euler = dd.to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(folder, "%s_%s.png" % (ob.name, tag))
            bpy.ops.render.render(write_still=True)
    for o in made:
        o.hide_render = False
    HAIR_MAT.diffuse_color = was
    bpy.data.objects.remove(cam, do_unlink=True)


if out_dir:
    render_all(out_dir)

bpy.ops.wm.save_mainfile()
