# Blender 2.93 script: the character kit ("les potes").
# Run: blender -b -P tools/blender/characters.py -- <kenney_rig.glb> <out_dir> [<preview_dir>]
#
# Builds ONE file, pote-kit.glb: a 7-bone rig (root, leg-left, leg-right, torso, arm-left,
# arm-right, head, with its animations, taken from a Kenney Mini Character, CC0; none of its
# meshes are kept) and every body part as its own skinned mesh. The game shows one option
# per category and colours each material slot, so thousands of characters come out of it.
#
# Mesh names: "<category>__<option>__b<belly>h<head>" (b/h only where the shape depends on it).
# Material slots: skin, nose, shirt, pants, shoes, hair, hat, hat2, accent, dark, white.
# Blender axes: -Y is the front, +X is the character's left, Z up. Height ~0.55 units.
#
# REST POSE = T-POSE. The Kenney animations expect arms that point sideways at rest (idle
# turns the arm bones 45 degrees to bring them down). Arms modelled hanging down would end up
# inside the body in every animation.
#
# How shapes are made (no glued primitives):
#   tube()   sweeps a superellipse section along a spline (limbs, torso, shoes, noses, locks)
#   blob()   quad-sphere driven by a radius function (head, ears, eyes, buns, pompoms)
#   shell()  a fitted layer over the head surface, bounded by a hairline (hair, caps, beards)
#   Geo.wrap(HEAD) bends anything authored in flat "face space" (x, height, z) onto the head
# Head parts are authored once for head size 1 and scaled about the neck for size 2, torso
# parts read the Torso(b) profile, so everything fits every size by construction.

import bpy, bmesh, sys, os, math
from math import sin, cos, pi, radians, degrees
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
RIG, OUT = args[0], args[1]
SHOTS = args[2] if len(args) > 2 else None

BELLIES = {1: 0.9, 2: 1.1, 3: 1.35}
HEADS = {1: 1.0, 2: 1.15}

COLORS = {
    "skin": "F0BE96", "nose": "E79C7C", "shirt": "E2583A", "pants": "36476B", "shoes": "6B4630",
    "hair": "4B2E20", "hat": "C7352F", "hat2": "F3EEE2", "accent": "F2BE45", "dark": "241F26",
    "white": "FFFFFF",
}

_mats = {}
arm = None
TRIS = {}


def lin(hexcol):
    out = []
    for i in (0, 2, 4):
        c = int(hexcol[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], 1.0)


def make_mat(name, hexcol):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = lin(hexcol)
    p.inputs["Roughness"].default_value = 0.3 if name == "dark" else 0.6
    p.inputs["Specular"].default_value = 0.3
    return m


def slot(name):
    if name not in COLORS:
        raise ValueError("unknown material slot " + name)
    if name not in _mats:
        _mats[name] = make_mat(name, COLORS[name])
    return _mats[name]


# ------------------------------------------------------------------ maths

def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def sstep(a, b, x):
    t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)


def spow(v, p):
    # signed power: superellipse helper
    return math.copysign(abs(v) ** p, v)


def _cr(p0, p1, p2, p3, t):
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)


def spline(keys, steps, closed=False):
    """Catmull-Rom through tuples of floats; returns the sampled tuples."""
    n = len(keys)
    out = []
    spans = n if closed else n - 1
    for i in range(spans):
        if closed:
            k = [keys[(i + j - 1) % n] for j in range(4)]
        else:
            k = [keys[clamp(i + j - 1, 0, n - 1)] for j in range(4)]
        for s in range(steps):
            t = s / steps
            out.append(tuple(_cr(k[0][c], k[1][c], k[2][c], k[3][c], t) for c in range(len(keys[0]))))
    if not closed:
        out.append(tuple(keys[-1]))
    return out


# ------------------------------------------------------------------ geometry

class Geo:
    """Plain vertex/face lists with a few transforms. Generators return one."""

    def __init__(self, v=None, f=None):
        self.v = v or []
        self.f = f or []

    def map(self, fn):
        self.v = [Vector(fn(p)) for p in self.v]
        return self

    def move(self, d):
        d = Vector(d)
        return self.map(lambda p: p + d)

    def rot(self, axis, deg, about=(0, 0, 0)):
        m = Matrix.Rotation(radians(deg), 3, axis)
        c = Vector(about)
        return self.map(lambda p: c + m @ (p - c))

    def scale(self, s, about=(0, 0, 0)):
        c = Vector(about)
        s = Vector(s) if hasattr(s, "__len__") else Vector((s, s, s))
        return self.map(lambda p: Vector((c.x + (p.x - c.x) * s.x, c.y + (p.y - c.y) * s.y, c.z + (p.z - c.z) * s.z)))

    def mirror(self):
        return Geo([Vector((-p.x, p.y, p.z)) for p in self.v], [tuple(reversed(f)) for f in self.f])

    def wrap(self, surf):
        """Face space (x across, y height above the skin, z up) -> onto the surface."""
        return self.map(surf.wrap)

    def __add__(self, o):
        n = len(self.v)
        return Geo(self.v + o.v, self.f + [tuple(i + n for i in f) for f in o.f])


def loft(rings, p0=None, p1=None, closed=False):
    """Quads between consecutive rings (lists of points of equal length); p0/p1 close the
    ends with a fan; closed joins the last ring to the first."""
    n = len(rings[0])
    v, f = [], []
    for r in rings:
        v.extend(Vector(p) for p in r)
    m = len(rings)
    for i in range(m if closed else m - 1):
        a, b = i * n, ((i + 1) % m) * n
        for j in range(n):
            k = (j + 1) % n
            f.append((a + j, a + k, b + k, b + j))
    if p0 is not None:
        v.append(Vector(p0))
        c = len(v) - 1
        for j in range(n):
            f.append((c, (j + 1) % n, j))
    if p1 is not None:
        v.append(Vector(p1))
        c = len(v) - 1
        a = (m - 1) * n
        for j in range(n):
            f.append((c, a + j, a + (j + 1) % n))
    return Geo(v, f)


def tube(keys, n=12, steps=4, cap0="round", cap1="round", power=2.0, normal=None, closed=False, capl=None, capb=1.0, capm=3):
    """Sweeps a superellipse section along a spline.
    keys: (pos, r) or (pos, ra, rb). rb is measured along `normal` (one vector, or one per
    key), ra across it. caps: "round", "flat" or None (open). capl=(len0, len1) sets the cap
    lengths, capb<1 keeps rb thick in the caps (slabs: soles, visors)."""
    flat = []
    for i, k in enumerate(keys):
        p = Vector(k[0])
        ra = k[1]
        rb = k[2] if len(k) > 2 else ra
        nv = None
        if normal is not None:
            nv = Vector(normal[i]) if isinstance(normal, (list, tuple)) and hasattr(normal[0], "__len__") else Vector(normal)
        flat.append((p.x, p.y, p.z, ra, rb) + (tuple(nv) if nv is not None else (0.0, 0.0, 0.0)))
    S = spline(flat, steps, closed)
    m = len(S)
    C = [Vector(s[0:3]) for s in S]
    frames = []
    prev = None
    for i in range(m):
        if closed:
            T = C[(i + 1) % m] - C[(i - 1) % m]
        else:
            T = C[min(i + 1, m - 1)] - C[max(i - 1, 0)]
        T.normalize()
        if normal is not None:
            N = Vector(S[i][5:8])
        elif prev is not None:
            N = prev
        else:
            N = Vector((0, 0, 1)) if abs(T.z) < 0.9 else Vector((0, -1, 0))
        N = N - N.dot(T) * T
        N.normalize()
        prev = N
        frames.append((T, T.cross(N), N))

    def ring(c, B, N, ra, rb):
        out = []
        for j in range(n):
            a = 2 * pi * j / n
            out.append(c + B * (ra * spow(cos(a), 2.0 / power)) + N * (rb * spow(sin(a), 2.0 / power)))
        return out

    rings = []
    p0 = p1 = None
    if not closed and cap0:
        T, B, N = frames[0]
        ra, rb = S[0][3], S[0][4]
        if cap0 == "round":
            L = capl[0] if capl else min(ra, rb)
            for k in range(capm, 0, -1):
                a = (k / (capm + 1.0)) * pi / 2
                rings.append(ring(C[0] - T * L * sin(a), B, N, ra * cos(a), rb * cos(a) ** capb))
            p0 = C[0] - T * L
        else:
            p0 = C[0]
    for i in range(m):
        T, B, N = frames[i]
        rings.append(ring(C[i], B, N, max(S[i][3], 1e-5), max(S[i][4], 1e-5)))
    if not closed and cap1:
        T, B, N = frames[-1]
        ra, rb = S[-1][3], S[-1][4]
        if cap1 == "round":
            L = capl[1] if capl else min(ra, rb)
            for k in range(1, capm + 1):
                a = (k / (capm + 1.0)) * pi / 2
                rings.append(ring(C[-1] + T * L * sin(a), B, N, ra * cos(a), rb * cos(a) ** capb))
            p1 = C[-1] + T * L
        else:
            p1 = C[-1]
    return loft(rings, p0, p1, closed)


def ring(center, r, thick, n=24, m=8, normal=(0, 1, 0), rz=None):
    """A torus (or oval hoop if rz is given) lying in the plane across `normal`."""
    c = Vector(center)
    N = Vector(normal).normalized()
    U = Vector((1, 0, 0)) if abs(N.x) < 0.9 else Vector((0, 0, 1))
    U = (U - U.dot(N) * N).normalized()
    W = N.cross(U)
    rz = r if rz is None else rz
    keys = []
    for i in range(n):
        a = 2 * pi * i / n
        keys.append((c + U * (r * cos(a)) + W * (rz * sin(a)), thick))
    return tube(keys, n=m, steps=1, closed=True, normal=tuple(N))


def blob(c, radii, n=6, power=2.0, fn=None):
    """Quad-sphere (no poles). radii = (rx, ry, rz) of a superellipsoid; fn(d) -> extra radius
    factor per unit direction, which is where the sculpting happens."""
    c = Vector(c)
    if not hasattr(radii, "__len__"):
        radii = (radii, radii, radii)
    idx = {}
    v, f = [], []

    def vert(p):
        key = (round(p[0], 5), round(p[1], 5), round(p[2], 5))
        if key not in idx:
            d = Vector(p).normalized()
            r = (abs(d.x / radii[0]) ** power + abs(d.y / radii[1]) ** power + abs(d.z / radii[2]) ** power) ** (-1.0 / power)
            if fn:
                r *= fn(d)
            idx[key] = len(v)
            v.append(c + d * r)
        return idx[key]

    ts = [math.tan((i / n * 2 - 1) * pi / 4) for i in range(n + 1)]
    for axis in range(3):
        for sign in (1, -1):
            for i in range(n):
                for j in range(n):
                    quad = []
                    for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                        p = [0, 0, 0]
                        p[axis] = sign
                        p[(axis + 1) % 3] = ts[a]
                        p[(axis + 2) % 3] = ts[b]
                        quad.append(vert(p))
                    f.append(tuple(quad) if sign > 0 else tuple(reversed(quad)))
    return Geo(v, f)


def edge(keys):
    """Hairline: {azimuth_deg: angle_from_pole_deg}. Azimuth 0 = front, 90 = the character's
    left, 180 = back. Keys given only for 0..180 are mirrored. Smooth and periodic."""
    pts = dict(keys)
    if min(pts) >= 0:
        for a, v in list(pts.items()):
            pts[-a] = v
    if 180 in pts:
        pts[-180] = pts[180]
    ks = sorted(pts.items())
    ks = [(ks[-1][0] - 360, ks[-1][1])] + ks + [(ks[0][0] + 360, ks[0][1])]

    def fn(phi):
        for i in range(len(ks) - 1):
            a0, v0 = ks[i]
            a1, v1 = ks[i + 1]
            if a0 <= phi <= a1:
                if a1 == a0:
                    return v0
                t = (phi - a0) / (a1 - a0)
                t = t * t * (3 - 2 * t)
                return v0 + (v1 - v0) * t
        return ks[0][1]
    return fn


def shell(surf, pole, hairline, thick, nphi=40, nth=10, t0=0.0, sink=0.004, front=(0, -1, 0)):
    """A fitted layer over a surface. Grows from `pole` (a direction) down to `hairline`
    (edge() function), `thick`(azimuth_deg, t) metres above the skin (t = 0 at the pole, 1 at
    the hairline). The border turns in under the skin, so the layer has a real, chunky edge.
    t0 > 0 leaves a hole around the pole: that makes bands and cuffs."""
    pole = Vector(pole).normalized()
    e1 = Vector(front)
    e1 = (e1 - e1.dot(pole) * pole).normalized()
    e2 = pole.cross(e1)
    if not callable(thick):
        const = thick
        thick = lambda phi, t: const

    def P(phi, th, off):
        a = radians(phi)
        d = pole * cos(th) + (e1 * cos(a) + e2 * sin(a)) * sin(th)
        return surf.point(d, off)

    phis = [((j * 360.0 / nphi + 180) % 360) - 180 for j in range(nphi)]
    rings = []
    if t0 > 0:
        rings.append([P(p, radians(hairline(p)) * t0, -sink) for p in phis])
    for k in range(0 if t0 > 0 else 1, nth + 1):
        t = t0 + (1 - t0) * k / nth
        rings.append([P(p, radians(hairline(p)) * t, thick(p, t)) for p in phis])
    rings.append([P(p, radians(hairline(p)), -sink) for p in phis])
    return loft(rings, p0=None if t0 > 0 else P(0, 0, thick(0, 0)))


class Part:
    """Collects geometry, then becomes one skinned mesh object. xf (optional) is applied to
    every vertex: head parts use it to fit the head size."""

    def __init__(self, name, xf=None):
        self.name = name
        self.xf = xf
        self.v, self.f, self.fm, self.vb = [], [], [], []
        self.slots = []

    def add(self, geo, mslot, bone):
        n = len(self.v)
        for p in geo.v:
            self.v.append(self.xf(Vector(p)) if self.xf else Vector(p))
            self.vb.append(bone)
        if mslot not in self.slots:
            self.slots.append(mslot)
        mi = self.slots.index(mslot)
        for f in geo.f:
            self.f.append(tuple(i + n for i in f))
            self.fm.append(mi)
        return self

    def both(self, geo, mslot, bone):
        """Left-side geometry + its mirror, on "<bone>-left" / "<bone>-right"."""
        self.add(geo, mslot, bone + "-left")
        self.add(geo.mirror(), mslot, bone + "-right")
        return self

    def done(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        for s in self.slots:
            me.materials.append(slot(s))
        for poly, mi in zip(me.polygons, self.fm):
            poly.material_index = mi
            poly.use_smooth = True
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.use_auto_smooth = True
        me.auto_smooth_angle = radians(68)
        me.update()
        o = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(o)
        groups = {}
        for i, b in enumerate(self.vb):
            groups.setdefault(b, []).append(i)
        for b, ids in groups.items():
            o.vertex_groups.new(name=b).add(ids, 1.0, "REPLACE")
        o.parent = arm
        m = o.modifiers.new("rig", "ARMATURE")
        m.object = arm
        TRIS[self.name] = sum(len(p.vertices) - 2 for p in me.polygons)
        return o


# ------------------------------------------------------------------ the head surface

class Head:
    """The skull as a radius function around its centre (head size 1). Everything that sits
    on the head asks this surface where the skin is."""
    C = Vector((0, 0.004, 0.438))
    R = 0.108                       # reference radius of face space
    PIVOT = Vector((0, 0.008, 0.336))  # head sizes scale about the neck

    def radius(self, d):
        a = 0.119 * (1 + 0.09 * sstep(0.3, -0.5, d.z))   # fuller cheeks, narrower crown
        b = 0.106 if d.y < 0 else 0.111
        c = 0.113 if d.z > 0 else 0.102
        p = 2.45
        return (abs(d.x / a) ** p + abs(d.y / b) ** p + abs(d.z / c) ** p) ** (-1.0 / p)

    def point(self, d, off=0.0):
        d = Vector(d).normalized()
        return self.C + d * (self.radius(d) + off)

    def wrap(self, v):
        az, el = v[0] / self.R, v[2] / self.R
        return self.point((sin(az) * cos(el), -cos(az) * cos(el), sin(el)), v[1])

    def at(self, az, el, off=0.0):
        """Point from angles in degrees: az 0 = front, 90 = left, 180 = back; el up."""
        a, e = radians(az), radians(el)
        return self.point((sin(a) * cos(e), -cos(a) * cos(e), sin(e)), off)

    def dir(self, az, el):
        a, e = radians(az), radians(el)
        return Vector((sin(a) * cos(e), -cos(a) * cos(e), sin(e)))


HEAD = Head()


def head_part(cat, opt, h):
    s = HEADS[h]
    return Part("%s__%s__h%d" % (cat, opt, h), xf=lambda p: HEAD.PIVOT + (p - HEAD.PIVOT) * s)


# ------------------------------------------------------------------ the torso surface

class Torso:
    """Torso profile for belly b: ring(z) -> (centre y, half width, half depth). Tops and
    accessories should use point()/band()/patch() so they follow every belly."""
    POWER = 2.35
    BELT = 0.200
    Z0, Z1 = 0.162, 0.312

    def __init__(self, b):
        e = (BELLIES[b] - 0.9) / 0.45
        self.e = e
        self.keys = [
            (0.162, 0.022, 0.076 + 0.030 * e, 0.060 + 0.026 * e),
            (0.215, 0.020 - 0.014 * e, 0.083 + 0.046 * e, 0.067 + 0.050 * e),
            (0.268, 0.020 - 0.004 * e, 0.081 + 0.026 * e, 0.061 + 0.028 * e),
            (0.312, 0.018, 0.066 + 0.016 * e, 0.047 + 0.014 * e),
        ]
        self.samples = spline(self.keys, 8)

    def ring(self, z):
        s = self.samples
        if z <= s[0][0]:
            return s[0][1:]
        for i in range(len(s) - 1):
            if s[i][0] <= z <= s[i + 1][0]:
                t = (z - s[i][0]) / (s[i + 1][0] - s[i][0])
                return tuple(s[i][c] + (s[i + 1][c] - s[i][c]) * t for c in (1, 2, 3))
        return s[-1][1:]

    def point(self, ang, z, off=0.0):
        """ang in degrees around the body: 0 = front, 90 = left, 180 = back."""
        cy, rx, ry = self.ring(z)
        a = radians(ang)
        x = (rx + off) * spow(sin(a), 2.0 / self.POWER)
        y = cy - (ry + off) * spow(cos(a), 2.0 / self.POWER)
        return Vector((x, y, z))

    def body(self, z0, z1, off=0.0, n=20, rows=8, cap0="round", cap1="round", capl=None):
        keys = []
        for i in range(rows + 1):
            z = z0 + (z1 - z0) * i / rows
            cy, rx, ry = self.ring(z)
            keys.append(((0, cy, z), rx + off, ry + off))
        return tube(keys, n=n, steps=1, power=self.POWER, normal=(0, -1, 0), cap0=cap0, cap1=cap1, capl=capl)

    def band(self, z0, z1, off=0.004, n=20, rows=2):
        """A closed loop of cloth around the body (stripes, belts, scarves)."""
        return self.body(z0, z1, off, n, rows, cap0="flat", cap1="flat")

    def patch(self, a0, a1, z0, z1, off=0.005, na=10, nz=6, sink=0.004):
        """A piece of cloth on the body between two angles and two heights (aprons, vests,
        badges, ties). It has thickness: the border turns in under the shirt."""
        rows = []
        zs = [z0] + [z0 + (z1 - z0) * i / nz for i in range(nz + 1)] + [z1]
        for r, z in enumerate(zs):
            row = []
            inner = r == 0 or r == len(zs) - 1
            angs = [a0] + [a0 + (a1 - a0) * i / na for i in range(na + 1)] + [a1]
            for c, a in enumerate(angs):
                o = -sink if (inner or c == 0 or c == len(angs) - 1) else off
                row.append(self.point(a, z, o))
            rows.append(row)
        v, f = [], []
        w = len(rows[0])
        for row in rows:
            v.extend(row)
        for r in range(len(rows) - 1):
            for c in range(w - 1):
                f.append((r * w + c, r * w + c + 1, (r + 1) * w + c + 1, (r + 1) * w + c))
        return Geo(v, f)


# ------------------------------------------------------------------ legs, body, arms

LEG_X, LEG_Y, HIP_Z = 0.045, 0.027, 0.176


def shoe_upper(keys, floor, power=2.4, capl=(0.022, 0.024), n=10):
    g = tube(keys, n=n, steps=2, power=power, normal=(0, 0, 1), capl=capl)
    return g.map(lambda p: Vector((p.x, p.y, max(p.z, floor))))


def shoe_sole(keys, thick, grow=0.003, capl=(0.024, 0.026), n=10):
    ks = [((k[0][0], k[0][1], thick / 2), k[1] + grow, thick / 2) for k in keys]
    return tube(ks, n=n, steps=2, power=4.0, normal=(0, 0, 1), capl=capl, capb=0.15, capm=2)


def legs(shoe):
    p = Part("legs__%s" % shoe)
    x, y = LEG_X, LEG_Y
    leg = tube([((x, y, HIP_Z), 0.032), ((x, y, 0.115), 0.0295), ((x, y, 0.065), 0.0295), ((x, y, 0.04), 0.0325)],
               n=10, steps=2, normal=(0, -1, 0), cap0="round", cap1="flat")
    p.both(leg, "pants", "leg")
    if shoe == "chaussure":
        ks = [((x, y + 0.016, 0.021), 0.031, 0.025), ((x, y - 0.012, 0.020), 0.0345, 0.023),
              ((x, y - 0.040, 0.016), 0.0335, 0.016), ((x, y - 0.060, 0.014), 0.028, 0.012)]
        p.both(shoe_upper(ks, 0.009), "shoes", "leg")
        p.both(shoe_sole(ks, 0.011), "dark", "leg")
        heel = tube([((x, y + 0.03, 0.004), 0.027, 0.0045), ((x, y + 0.006, 0.004), 0.03, 0.0045)], n=8, steps=1, power=4.0,
                    normal=(0, 0, 1), capl=(0.012, 0.004), capb=0.15)
        p.both(heel.move((0, 0, -0.0005)), "dark", "leg")
    elif shoe == "basket":
        ks = [((x, y + 0.016, 0.026), 0.033, 0.030), ((x, y - 0.012, 0.025), 0.037, 0.028),
              ((x, y - 0.040, 0.022), 0.038, 0.022), ((x, y - 0.058, 0.021), 0.036, 0.019)]
        p.both(shoe_upper(ks, 0.013), "shoes", "leg")
        p.both(shoe_sole(ks, 0.017, grow=0.0035), "white", "leg")
        toe = [((x, y - 0.050, 0.0215), 0.0385, 0.021), ((x, y - 0.058, 0.021), 0.0375, 0.0205)]
        p.both(shoe_upper(toe, 0.013, capl=(0.001, 0.0255)), "white", "leg")
        tongue = tube([((x, y - 0.012, 0.044), 0.014, 0.008), ((x, y - 0.034, 0.036), 0.015, 0.008)], n=8, steps=1,
                      normal=(0, -0.4, 1), capl=(0.008, 0.008))
        p.both(tongue, "white", "leg")
    else:  # botte
        ks = [((x, y + 0.016, 0.026), 0.034, 0.030), ((x, y - 0.012, 0.026), 0.038, 0.030),
              ((x, y - 0.040, 0.024), 0.039, 0.025), ((x, y - 0.056, 0.023), 0.037, 0.022)]
        p.both(shoe_upper(ks, 0.012), "shoes", "leg")
        p.both(shoe_sole(ks, 0.015, grow=0.003), "dark", "leg")
        shaft = tube([((x, y + 0.002, 0.03), 0.036), ((x, y + 0.002, 0.07), 0.0365), ((x, y + 0.002, 0.098), 0.038), ((x, y + 0.002, 0.106), 0.0395)],
                     n=10, steps=2, normal=(0, -1, 0), cap0=None, cap1="flat")
        p.both(shaft, "shoes", "leg")
        cuff = tube([((x, y + 0.002, 0.096), 0.0405), ((x, y + 0.002, 0.109), 0.0412)], n=10, steps=1, normal=(0, -1, 0), cap0="flat", cap1="flat")
        p.both(cuff, "accent", "leg")
    p.done()


def body(b):
    T = Torso(b)
    p = Part("body__base__b%d" % b)
    # pants: the hips, closed underneath, going up under the shirt
    p.add(T.body(T.Z0, T.BELT + 0.012, off=0.0, rows=4, cap0="round", cap1=None, capl=(0.03, 0)), "pants", "torso")
    # shirt: one skin from the hem (a small lip over the pants) to the rounded shoulders
    hem = [(T.BELT - 0.004, 0.0025), (T.BELT + 0.004, 0.0045)]
    keys = []
    for z, off in hem + [(T.BELT + (T.Z1 - T.BELT) * i / 9.0, 0.004) for i in range(1, 10)]:
        cy, rx, ry = T.ring(z)
        keys.append(((0, cy, z), rx + off, ry + off))
    p.add(tube(keys, n=20, steps=1, power=T.POWER, normal=(0, -1, 0), cap0="flat", cap1="round", capl=(0, 0.026)), "shirt", "torso")
    # belt line: a thin dark lip that reads as the waistband
    p.add(T.band(T.BELT - 0.012, T.BELT - 0.003, off=0.0018), "dark", "torso")
    p.done()
    for sleeves in ("court", "long"):
        arms(b, T, sleeves)


ARM_Y, ARM_Z = 0.017, 0.288


def arms(b, T, sleeves):
    """T-pose, along +X for the left arm. The shoulder starts inside the torso so the arm
    reads as part of the body (not a capsule stuck on its side) once it hangs down; the arm
    tapers from a round shoulder to the wrist and ends in a proper mitten hand."""
    p = Part("arms__%s__b%d" % (sleeves, b))
    k = (0.95, 1.0, 1.1)[b - 1]
    sx = T.ring(ARM_Z)[1] + 0.010
    y, z = ARM_Y, ARM_Z
    sh = sx - 0.024                                    # buried shoulder
    xw = sx + 0.104                                    # wrist
    up = (0, 0, 1)
    start = sx + (0.042 if sleeves == "court" else 0.09)
    skin = tube([((sh if sleeves == "none" else start - 0.01, y, z), 0.0245 * k), ((sx + 0.06, y, z - 0.001), 0.0215 * k),
                 ((xw, y, z - 0.002), 0.0185 * k), ((xw + 0.012, y - 0.001, z - 0.002), 0.024 * k, 0.017 * k),
                 ((xw + 0.034, y - 0.003, z - 0.003), 0.0315 * k, 0.0205 * k), ((xw + 0.058, y - 0.003, z - 0.004), 0.028 * k, 0.018 * k)],
                n=12, steps=3, power=2.3, normal=up, cap0=None, capl=(0, 0.024))
    p.both(skin, "skin", "arm")
    thumb = tube([((xw + 0.02, y - 0.02, z - 0.002), 0.0125 * k), ((xw + 0.032, y - 0.038, z - 0.003), 0.0115 * k),
                  ((xw + 0.041, y - 0.049, z - 0.004), 0.01 * k)], n=8, steps=2, normal=up)
    p.both(thumb, "skin", "arm")
    if sleeves == "court":
        sl = tube([((sh, y, z), 0.036 * k), ((sx, y, z), 0.035 * k), ((sx + 0.03, y, z), 0.031 * k), ((start, y, z), 0.0295 * k), ((start + 0.004, y, z), 0.03 * k)],
                  n=12, steps=3, normal=up, cap0="round", cap1="flat")
    else:
        sl = tube([((sh, y, z), 0.036 * k), ((sx, y, z), 0.035 * k), ((sx + 0.05, y, z), 0.029 * k), ((xw - 0.012, y, z), 0.0255 * k), ((xw - 0.004, y, z), 0.0265 * k)],
                  n=12, steps=3, normal=up, cap0="round", cap1="flat")
    p.both(sl, "shirt", "arm")
    p.done()


# ------------------------------------------------------------------ head and face

EYE_X, EYE_Z = 0.040, 0.004
BROW_Z, NOSE_Z, MOUTH_Z = 0.037, -0.018, -0.054
SKIN_UP = (0, 1, 0)   # "away from the skin" in face space


def head(h):
    p = head_part("head", "base", h)
    p.add(blob(HEAD.C, 1.0, n=10, fn=lambda d: HEAD.radius(d)), "skin", "head")
    for side in (1, -1):
        c = HEAD.at(side * 90, -4, -0.004) + Vector((0, 0.006, 0))
        ear = blob((0, 0, 0), (0.014, 0.021, 0.027), n=3, power=2.2, fn=lambda d: 1 - 0.28 * sstep(0.2, 0.9, -d.y) * sstep(0.75, 0.1, abs(d.z)))
        ear.rot("Z", side * -24).move(c)
        p.add(ear, "skin", "head")
    p.add(tube([((0, 0.014, 0.300), 0.036, 0.032), ((0, 0.010, 0.350), 0.034, 0.030)], n=14, steps=1, normal=(0, -1, 0), cap0="flat", cap1="flat"), "skin", "head")
    p.done()

    # eyes: glossy ovals with a catch light, bent onto the face
    p = head_part("eyes", "rond", h)
    for side in (1, -1):
        ex = side * EYE_X
        p.add(blob((ex, 0, EYE_Z), (0.0135, 0.006, 0.0195), n=4).wrap(HEAD), "dark", "head")
        p.add(blob((ex + 0.0045, 0.0052, EYE_Z + 0.008), (0.0042, 0.0016, 0.0052), n=2).wrap(HEAD), "white", "head")
    p.done()
    p = head_part("eyes", "mi_clos", h)
    for side in (1, -1):
        ex = side * EYE_X
        low = blob((ex, 0, EYE_Z), (0.0135, 0.006, 0.0195), n=4).map(lambda q: (q.x, q.y, min(q.z, EYE_Z + 0.003)))
        p.add(low.wrap(HEAD), "dark", "head")
        lid = blob((ex, 0, EYE_Z), (0.0158, 0.0085, 0.0218), n=4).map(lambda q: (q.x, q.y, max(q.z, EYE_Z + 0.0015)))
        p.add(lid.wrap(HEAD), "skin", "head")
        lash = tube([((ex - 0.0155, 0.0015, EYE_Z + 0.0015), 0.0018, 0.006), ((ex, 0.004, EYE_Z + 0.0012), 0.002, 0.0065), ((ex + 0.0155, 0.0015, EYE_Z + 0.0015), 0.0018, 0.006)],
                    n=6, steps=2, normal=SKIN_UP, capl=(0.002, 0.002))
        p.add(lash.wrap(HEAD), "dark", "head")
    p.done()

    for kind, zi, zm, zo in (("neutre", 0.035, 0.040, 0.036), ("colere", 0.027, 0.036, 0.043), ("triste", 0.047, 0.042, 0.031)):
        p = head_part("brows", kind, h)
        for side in (1, -1):
            g = tube([((side * 0.022, 0.0012, zi), 0.0058, 0.0042), ((side * 0.040, 0.0012, zm), 0.0062, 0.0045), ((side * 0.059, 0.0012, zo), 0.0048, 0.004)],
                     n=6, steps=3, normal=SKIN_UP, capl=(0.005, 0.005))
            p.add(g.wrap(HEAD), "hair", "head")
        p.done()

    p = head_part("mouth", "sourire", h)
    ks = []
    for i in range(7):
        u = i / 3.0 - 1
        w = 0.0042 - 0.0012 * abs(u)
        ks.append(((u * 0.031, 0.001, MOUTH_Z - 0.004 + 0.015 * u * u), w, 0.0032))
    p.add(tube(ks, n=8, steps=2, normal=SKIN_UP, capl=(0.003, 0.003)).wrap(HEAD), "dark", "head")
    p.done()
    p = head_part("mouth", "plat", h)
    p.add(tube([((-0.019, 0.001, MOUTH_Z), 0.0036, 0.003), ((0, 0.001, MOUTH_Z + 0.001), 0.0038, 0.003), ((0.019, 0.001, MOUTH_Z), 0.0036, 0.003)],
               n=8, steps=3, normal=SKIN_UP, capl=(0.0035, 0.0035)).wrap(HEAD), "dark", "head")
    p.done()
    p = head_part("mouth", "oh", h)
    p.add(blob((0, 0, MOUTH_Z - 0.001), (0.0105, 0.0045, 0.0135), n=4).wrap(HEAD), "dark", "head")
    p.done()

    p = head_part("nose", "petit", h)
    p.add(blob((0, 0.004, NOSE_Z), (0.0155, 0.015, 0.0135), n=5, fn=lambda d: 1 + 0.12 * sstep(0.0, 1.0, d.z) * sstep(0.2, 1.0, d.y)).wrap(HEAD), "nose", "head")
    p.done()
    p = head_part("nose", "gros", h)
    p.add(blob((0, 0.008, NOSE_Z - 0.004), (0.027, 0.026, 0.023), n=6, fn=lambda d: 1 + 0.16 * sstep(0.3, -0.7, d.z) - 0.1 * sstep(0.2, 1.0, d.z)).wrap(HEAD), "nose", "head")
    p.done()
    p = head_part("nose", "long", h)
    nb = HEAD.wrap((0, 0, NOSE_Z + 0.003))   # sticks straight out, so it is not bent onto the face
    p.add(tube([(nb + Vector((0, 0.012, 0)), 0.017, 0.016), (nb + Vector((0, -0.022, -0.001)), 0.0145, 0.0135), (nb + Vector((0, -0.05, -0.006)), 0.0175, 0.016)],
               n=12, steps=4, normal=(0, 0, 1), capl=(0.005, 0.017)), "nose", "head")
    p.done()

    p = head_part("facehair", "moustache", h)
    for side in (1, -1):
        g = tube([((side * -0.002, 0.006, -0.035), 0.0085, 0.0075), ((side * 0.02, 0.0075, -0.038), 0.0115, 0.0085),
                  ((side * 0.041, 0.005, -0.038), 0.0085, 0.0065), ((side * 0.056, 0.003, -0.028), 0.0038, 0.0035)],
                 n=8, steps=3, normal=SKIN_UP, capl=(0.006, 0.004))
        p.add(g.wrap(HEAD), "hair", "head")
    p.done()
    p = head_part("facehair", "barbe", h)
    line = edge({0: 19, 30: 23, 60: 52, 90: 84, 115: 60, 145: 40, 180: 32})
    p.add(shell(HEAD, (0, -0.55, -0.84), line, lambda a, t: 0.011 + 0.014 * (1 - t) ** 1.5, nphi=32, nth=8, front=(0, 0, 1)), "hair", "head")
    p.done()

    p = head_part("glasses", "rondes", h)
    gz = EYE_Z + 0.002
    for side in (1, -1):
        p.add(ring((side * EYE_X, 0.011, gz), 0.0235, 0.003, n=24, m=5).wrap(HEAD), "hat2", "head")
        p.add(tube([((side * 0.0635, 0.011, gz + 0.004), 0.0026), ((side * 0.11, 0.006, gz + 0.008), 0.0026), ((side * 0.168, 0.004, gz + 0.006), 0.0026)],
                   n=5, steps=4, normal=SKIN_UP).wrap(HEAD), "hat2", "head")
    p.add(tube([((-0.0168, 0.011, gz + 0.006), 0.0026), ((0, 0.0135, gz + 0.011), 0.0026), ((0.0168, 0.011, gz + 0.006), 0.0026)], n=6, steps=3, normal=SKIN_UP).wrap(HEAD),
          "hat2", "head")
    p.done()
    hair_styles(h)


# ------------------------------------------------------------------ hair and hats

HAIR_POLE = (0, 0.25, 1)   # crown, a little to the back
# hairlines: angle from the crown, by azimuth (0 front, 90 side, 180 back)
LINE_SHORT = {0: 57, 40: 62, 68: 80, 90: 79, 112: 93, 150: 104, 180: 107}
LINE_TIGHT = {0: 52, 40: 58, 68: 74, 90: 77, 112: 90, 150: 100, 180: 103}
LINE_UNDER = {0: 50, 40: 56, 68: 79, 90: 78, 112: 92, 150: 103, 180: 106}   # what shows under a hat


def hair_shell(line, thick, **kw):
    return shell(HEAD, HAIR_POLE, line if callable(line) else edge(line), thick, **kw)


def hair_styles(h):
    def part(name):
        return head_part("hair", name, h)

    # --- raie: side parting, the long side sweeps over the forehead
    p = part("raie")
    line = edge({-180: 107, -150: 104, -112: 93, -90: 79, -68: 80, -40: 60, -18: 50, 10: 58, 40: 68, 68: 82, 90: 79, 112: 93, 150: 104})

    def th(a, t):
        groove = math.exp(-((a + 28) / 9.0) ** 2) * sstep(0.05, 0.3, t) * (1 if abs(a) < 120 else 0)
        sweep = sstep(-28, 30, a) * sstep(150, 60, a) * sstep(0.25, 0.85, t)
        return 0.011 + 0.009 * sweep - 0.007 * groove
    p.add(hair_shell(line, th, nphi=40, nth=9), "hair", "head")
    p.done()

    # --- meche: short hair and a big quiff
    p = part("meche")
    p.add(hair_shell(LINE_SHORT, lambda a, t: 0.009 + 0.004 * sstep(70, 0, abs(a)) * sstep(0.3, 0.9, t)), "hair", "head")
    ks, ns = [], []
    for az, el, off, ra, rb in ((4, 46, -0.004, 0.036, 0.016), (6, 54, 0.022, 0.036, 0.02), (9, 66, 0.045, 0.03, 0.019), (13, 80, 0.058, 0.02, 0.014), (16, 96, 0.056, 0.008, 0.006)):
        ks.append((HEAD.at(az, el, off), ra, rb))
        ns.append(tuple(HEAD.dir(az, el - 25)))
    p.add(tube(ks, n=12, steps=4, normal=ns, power=2.3, capl=(0.01, 0.008)), "hair", "head")
    p.done()

    # --- chignon: hair pulled back, a bun with a twist
    p = part("chignon")
    p.add(hair_shell(LINE_TIGHT, 0.009), "hair", "head")
    c = HEAD.point((0, 0.42, 1), 0.026)
    bun = blob((0, 0, 0), (0.044, 0.044, 0.037), n=6, fn=lambda d: 1 + 0.05 * sin(3 * math.atan2(d.y, d.x) + 7 * d.z))
    p.add(bun.rot("X", -22).move(c), "hair", "head")
    p.add(ring(HEAD.point((0, 0.42, 1), 0.006), 0.03, 0.006, n=16, m=6, normal=(0, 0.42, 1)), "accent", "head")
    p.done()

    # --- queue: ponytail
    p = part("queue")
    p.add(hair_shell(LINE_TIGHT, lambda a, t: 0.009 + 0.004 * sstep(60, 0, abs(a)) * sstep(0.4, 0.9, t)), "hair", "head")
    b0 = HEAD.at(180, 28, -0.004)
    ks = [(b0, 0.018), (b0 + Vector((0, 0.028, 0.004)), 0.02), (b0 + Vector((0, 0.05, -0.024)), 0.029, 0.026),
          (b0 + Vector((0, 0.054, -0.07)), 0.024, 0.02), (b0 + Vector((0, 0.04, -0.112)), 0.008, 0.007)]
    p.add(tube(ks, n=12, steps=4, normal=(1, 0, 0), capl=(0.005, 0.008)), "hair", "head")
    p.add(ring(b0 + Vector((0, 0.024, 0.004)), 0.019, 0.0055, n=14, m=6, normal=(0, 1, 0.1)), "accent", "head")
    p.done()

    # --- afro: one big lumpy cloud
    p = part("afro")
    line = edge({0: 60, 40: 66, 68: 88, 90: 96, 112: 104, 150: 112, 180: 114})

    def th(a, t):
        lump = 1 + 0.11 * sin(radians(a) * 7 + 1.0) * sin(t * 8.0 + 0.5) + 0.06 * sin(radians(a) * 4 - t * 11)
        return (0.016 + 0.044 * (1 - t ** 4) ** 0.5) * lump
    p.add(hair_shell(line, th, nphi=44, nth=12, sink=0.006), "hair", "head")
    p.done()

    # --- crete: mohawk
    p = part("crete")
    ks, ns = [], []
    steps = 15
    for i in range(steps):
        u = i / (steps - 1.0)
        ang = 38 + u * 172          # 38 deg above the forehead ... over the top ... nape
        d = Vector((0, -cos(radians(ang)), sin(radians(ang))))
        spike = 0.036 if i % 2 == 1 else 0.02
        fade = sstep(0, 0.12, u) * sstep(1, 0.85, u)
        hgt = 0.004 + spike * (0.35 + 0.65 * fade) * (1 - 0.25 * u)
        ks.append((HEAD.point(d, hgt * 0.45), 0.013, hgt))
        ns.append(tuple(d))
    p.add(tube(ks, n=10, steps=3, normal=ns, power=1.7, capl=(0.012, 0.012)), "hair", "head")
    p.add(hair_shell(LINE_SHORT, 0.0035, nphi=32, nth=6), "hair", "head")
    p.done()

    # --- beret: big floppy disc worn to one side, over short hair
    p = part("beret")
    p.add(hair_shell(LINE_UNDER, 0.007, nphi=32, nth=5), "hair", "head")
    bpole = Vector((0.05, 0.16, 1)).normalized()
    band = edge({0: 47, 60: 60, 90: 67, 130: 79, 180: 85})

    def th(a, t):
        flop = 0.5 + 0.5 * cos(radians(a + 70))          # the cloth falls to the right-front
        bell = math.exp(-((t - 0.8) / 0.17) ** 2)        # a roll of cloth above the band
        return 0.008 + 0.005 * t + (0.016 + 0.034 * flop) * bell
    p.add(shell(HEAD, bpole, band, th, nphi=40, nth=14), "hat", "head")
    top = HEAD.point(bpole, 0.006)
    p.add(tube([(top, 0.0055), (top + bpole * 0.02, 0.0045)], n=8, steps=2), "hat", "head")
    p.done()

    # --- casquette: cap with a visor
    p = part("casquette")
    p.add(hair_shell(LINE_UNDER, 0.007, nphi=32, nth=5), "hair", "head")
    cap_pole = Vector((0, 0.1, 1)).normalized()
    cap_line = edge({0: 62, 50: 68, 90: 72, 130: 80, 180: 84})
    p.add(shell(HEAD, cap_pole, cap_line, lambda a, t: 0.013 + 0.008 * sstep(75, 10, abs(a)) * sstep(0.15, 0.7, t)), "hat", "head")
    p.add(blob(HEAD.point(cap_pole, 0.013), (0.011, 0.011, 0.006), n=3), "hat2", "head")
    e1 = (Vector((0, -1, 0)) - Vector((0, -1, 0)).dot(cap_pole) * cap_pole).normalized()
    e2 = cap_pole.cross(e1)
    rings, ends = [], []
    span, nv = 62.0, 14
    for i in range(nv + 1):
        a = -span + 2 * span * i / nv
        th = radians(cap_line(a))
        d = cap_pole * cos(th) + (e1 * cos(radians(a)) + e2 * sin(radians(a))) * sin(th)
        base = HEAD.point(d, 0.006)
        fwd = Vector((sin(radians(a)) * 0.55, -1, -0.16)).normalized()
        up = Vector((0, -0.16, 1)).normalized()
        L = 0.012 + 0.078 * max(0.0, cos(radians(a) * 90 / span)) ** 0.55
        if i in (0, nv):
            ends.append(base)
            continue
        row = []
        for j in range(10):
            b = 2 * pi * j / 10
            row.append(base + fwd * (-0.01 + (L + 0.01) * 0.5 * (1 + spow(cos(b), 2 / 3.0))) + up * (0.0042 * spow(sin(b), 2 / 3.0)))
        rings.append(row)
    p.add(loft(rings, ends[0], ends[1]), "hat2", "head")
    p.done()

    # --- bonnet: beanie with a ribbed cuff and a pompom
    p = part("bonnet")
    bpole = Vector((0, 0.16, 1)).normalized()
    bline = edge({0: 60, 50: 68, 90: 80, 130: 88, 180: 91})
    p.add(shell(HEAD, bpole, lambda a: bline(a) * 0.95, lambda a, t: 0.012 + 0.02 * (1 - t) ** 2), "hat", "head")
    p.add(shell(HEAD, bpole, bline, lambda a, t: 0.0205 + 0.0016 * cos(radians(a) * 15), nphi=60, nth=3, t0=0.72), "hat2", "head")
    pom = blob(HEAD.point(bpole, 0.05), 0.03, n=5, fn=lambda d: 1 + 0.07 * sin(9 * d.x + 1) * sin(8 * d.y + 2) * sin(9 * d.z))
    p.add(pom, "hat2", "head")
    p.done()


def add_rest_keys():
    # Bones an action leaves untouched get explicit rest keys, otherwise the exporter bakes
    # them in a wrong pose. Animation names lose the Kenney model suffix.
    for a in bpy.data.actions:
        a.name = a.name.split("_character")[0]
        start, end = a.frame_range
        for bone in arm.pose.bones:
            base = 'pose.bones["%s"].' % bone.name
            for prop, n, rest in (("location", 3, 0.0), ("rotation_quaternion", 4, None), ("scale", 3, 1.0)):
                for i in range(n):
                    if a.fcurves.find(base + prop, index=i) is None:
                        fc = a.fcurves.new(base + prop, index=i, action_group=bone.name)
                        v = rest if rest is not None else (1.0 if i == 0 else 0.0)
                        fc.keyframe_points.insert(start, v)
                        fc.keyframe_points.insert(end, v)
    if arm.animation_data:
        for t in arm.animation_data.nla_tracks:
            t.name = t.name.split("_character")[0]
            for s in t.strips:
                s.name = s.name.split("_character")[0]


# ------------------------------------------------------------------ previews (optional)

def pote(b=2, h=1, legs="basket", arms="court", eyes="rond", brows="neutre", mouth="sourire", nose="petit",
         facehair=None, glasses=None, hair=None, action="idle", colors=None):
    names = ["legs__%s" % legs, "body__base__b%d" % b, "arms__%s__b%d" % (arms, b), "head__base__h%d" % h]
    for cat, opt in (("eyes", eyes), ("brows", brows), ("mouth", mouth), ("nose", nose), ("facehair", facehair), ("glasses", glasses), ("hair", hair)):
        if opt:
            names.append("%s__%s__h%d" % (cat, opt, h))
    return {"parts": names, "action": action, "colors": colors or {}}


def render_lineup(path, specs, frame=3, spacing=0.42, target=(0, 0, 0.27), dist=5.6, res=(1800, 760), az=24, el=10, lens=85, turn=0):
    sc = bpy.context.scene
    made = []
    n = len(specs)
    for i, spec in enumerate(specs):
        a2 = arm.copy()
        sc.collection.objects.link(a2)
        made.append(a2)
        a2.animation_data_clear()
        a2.location.x = (i - (n - 1) / 2.0) * spacing
        a2.rotation_mode = "XYZ"
        a2.rotation_euler = (0, 0, radians(turn))
        if spec["action"]:
            a2.animation_data_create()
            a2.animation_data.action = bpy.data.actions[spec["action"]]
            if spec["action"] == "sit":
                a2.location.z = 0.15
        mats = {}
        for name in spec["parts"]:
            src = bpy.data.objects[name]
            o = src.copy()
            o.data = src.data.copy()
            sc.collection.objects.link(o)
            made.append(o)
            o.parent = a2
            o.modifiers["rig"].object = a2
            o.hide_render = False
            for mi, m in enumerate(o.data.materials):
                if m.name not in mats:
                    mats[m.name] = make_mat("pv_" + m.name, spec["colors"].get(m.name, COLORS[m.name]))
                    mats[m.name].use_backface_culling = True
                o.data.materials[mi] = mats[m.name]
    sc.frame_set(frame)
    cam = bpy.data.objects["pv_cam"]
    cam.data.lens = lens
    t = Vector(target)
    d = Vector((sin(radians(az)) * cos(radians(el)), -cos(radians(az)) * cos(radians(el)), sin(radians(el))))
    cam.location = t + d * dist
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    for o in made:
        bpy.data.objects.remove(o, do_unlink=True)


def previews(shots):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.use_gtao = True
    sc.eevee.gtao_distance = 0.08
    sc.eevee.use_soft_shadows = True
    sc.eevee.taa_render_samples = 32
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    w = bpy.data.worlds.new("pv")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = lin("DCE6EE")
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    sc.world = w
    cam = bpy.data.objects.new("pv_cam", bpy.data.cameras.new("pv_cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for nm, rot, energy in (("pv_key", (radians(52), 0, radians(32)), 3.0), ("pv_fill", (radians(65), 0, radians(-60)), 0.9)):
        l = bpy.data.lights.new(nm, "SUN")
        l.energy = energy
        l.angle = radians(12)
        lo = bpy.data.objects.new(nm, l)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, 0))
    g = bpy.context.active_object
    g.data.materials.append(make_mat("pv_ground", "DCE6EE"))
    for o in sc.objects:
        if o.type == "MESH" and o is not g:
            o.hide_render = True

    blond = {"hair": "E0B050", "shirt": "3F8FBF", "pants": "5B4636", "skin": "F6CFAE", "nose": "EFA98E"}
    dark = {"skin": "9A6240", "nose": "8A5236", "hair": "1E1716", "shirt": "F2BE45", "pants": "2F3B45", "shoes": "D9D2C5"}
    green = {"shirt": "4F9D69", "pants": "3A3A44", "hair": "7A3B1E", "hat": "2F4F8F", "hat2": "F3EEE2"}
    grey = {"hair": "B9B4AE", "shirt": "F1ECE4", "pants": "55606E", "skin": "EBC0A0", "hat": "30343C", "hat2": "30343C", "shoes": "2B2B30"}
    pink = {"shirt": "D86A9C", "pants": "4A4E7A", "hair": "C24B2A", "skin": "F4C8A8", "accent": "F2BE45", "hat": "E8A33D"}
    A = [
        pote(1, 1, "chaussure", "long", "rond", "neutre", "sourire", "long", None, "rondes", "raie", colors=grey),
        pote(2, 1, "basket", "court", "rond", "neutre", "sourire", "petit", None, None, "meche", colors=blond),
        pote(3, 2, "botte", "court", "mi_clos", "colere", "plat", "gros", "moustache", None, "beret"),
        pote(2, 2, "basket", "long", "rond", "triste", "oh", "petit", None, None, "afro", colors=dark),
        pote(3, 1, "chaussure", "court", "rond", "neutre", "sourire", "gros", "barbe", None, "bonnet", colors=green),
    ]
    render_lineup(os.path.join(shots, "kit_idle.png"), A)
    for s in A:
        s["action"] = None
    render_lineup(os.path.join(shots, "kit_rest.png"), A, frame=0, spacing=0.56, dist=7.2, res=(1800, 560))
    B = [
        pote(1, 2, "basket", "court", "rond", "neutre", "sourire", "petit", None, None, "chignon", colors=pink, action="walk"),
        pote(2, 1, "botte", "long", "mi_clos", "neutre", "plat", "long", "moustache", None, "casquette", colors=green, action="walk"),
        pote(3, 1, "basket", "court", "rond", "colere", "oh", "gros", None, None, "crete", colors=dark, action="walk"),
        pote(1, 1, "chaussure", "long", "rond", "triste", "plat", "petit", "barbe", "rondes", "queue", colors=blond, action="sit"),
        pote(3, 2, "basket", "long", "rond", "neutre", "sourire", "gros", None, None, None, colors=grey, action="sit"),
    ]
    render_lineup(os.path.join(shots, "kit_walk_sit.png"), B, frame=2)
    render_lineup(os.path.join(shots, "kit_walk_sit_side.png"), B, frame=3, turn=-50)
    # faces, close
    hairs = ["raie", "meche", "chignon", "queue", "afro", "crete", "beret", "casquette", "bonnet"]
    faces = []
    opts = [("rond", "neutre", "sourire", "petit", None, None), ("mi_clos", "colere", "plat", "gros", "moustache", None),
            ("rond", "triste", "oh", "long", None, "rondes"), ("rond", "neutre", "sourire", "gros", "barbe", None),
            ("mi_clos", "neutre", "sourire", "long", "moustache", "rondes")]
    pal = [blond, {}, dark, green, pink, grey]
    for i, hs in enumerate(hairs + [None]):
        o = opts[i % len(opts)]
        faces.append(pote(2, 1 + (i % 2), "basket", "court", o[0], o[1], o[2], o[3], o[4], o[5], hs, colors=pal[i % len(pal)], action="idle"))
    kw = dict(frame=0, spacing=0.36, target=(0, 0, 0.44), dist=4.4, res=(1800, 520))
    feet = [pote(1, 1, "chaussure", "long", colors=grey), pote(2, 1, "basket", "court", colors=blond), pote(3, 1, "botte", "long")]
    render_lineup(os.path.join(shots, "kit_feet.png"), feet, frame=0, spacing=0.34, target=(0, 0, 0.12), dist=2.6, res=(1800, 620), el=14)
    render_lineup(os.path.join(shots, "kit_feet_side.png"), feet, frame=0, spacing=0.34, target=(0, 0, 0.12), dist=2.6, res=(1800, 620), el=14, turn=-60)
    render_lineup(os.path.join(shots, "kit_faces_a.png"), faces[:5], **kw)
    render_lineup(os.path.join(shots, "kit_faces_b.png"), faces[5:], **kw)
    render_lineup(os.path.join(shots, "kit_faces_a_side.png"), faces[:5], turn=-55, **kw)
    render_lineup(os.path.join(shots, "kit_faces_b_side.png"), faces[5:], turn=-55, **kw)
    render_lineup(os.path.join(shots, "kit_faces_a_back.png"), faces[:5], turn=-140, el=18, **kw)
    render_lineup(os.path.join(shots, "kit_faces_b_back.png"), faces[5:], turn=-140, el=18, **kw)


# ------------------------------------------------------------------ tops, extras, more hair

class MeshTorso(Torso):
    """Torso profile measured on the built body mesh (ray casts), so clothing sits exactly on
    the shirt whatever the spline does. Same API as Torso; offsets stay relative to the
    profile (the shirt is the profile + 0.004)."""

    def __init__(self, b):
        Torso.__init__(self, b)
        from mathutils.bvhtree import BVHTree
        me = bpy.data.objects["body__base__b%d" % b].data
        self.bvh = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
        self._cache = {}

    def _hit(self, o, d):
        loc, _n, _i, _dist = self.bvh.ray_cast(Vector(o), Vector(d))
        return loc

    def ring(self, z):
        key = round(z, 4)
        if key not in self._cache:
            cy0 = Torso.ring(self, z)[0]
            o = (0, cy0, z)
            f = self._hit(o, (0, -1, 0))
            bk = self._hit(o, (0, 1, 0))
            sd = self._hit(o, (1, 0, 0))
            if f is None or bk is None or sd is None:
                self._cache[key] = Torso.ring(self, z)
            else:
                cy = (f.y + bk.y) / 2
                self._cache[key] = (cy, sd.x - 0.004, (bk.y - f.y) / 2 - 0.004)
        return self._cache[key]


def tops(b):
    """Clothing details over the shirt, one set per belly (they follow the Torso profile)."""
    T = MeshTorso(b)
    p = Part("top__mariniere__b%d" % b)
    for z in (0.214, 0.238, 0.262, 0.286):
        p.add(T.band(z, z + 0.009, off=0.0072, n=32), "accent", "torso")
    p.done()
    p = Part("top__bande__b%d" % b)
    p.add(T.band(0.244, 0.264, off=0.0072, n=32), "accent", "torso")
    p.done()
    p = Part("top__tablier__b%d" % b)
    p.add(T.patch(-40, 40, 0.168, 0.29, off=0.011, na=16, nz=12), "accent", "torso")
    p.add(T.band(0.236, 0.246, off=0.0085, n=32), "accent", "torso")
    p.done()
    p = Part("top__gilet__b%d" % b)
    p.add(T.patch(-95, -14, 0.205, 0.308, off=0.0085), "accent", "torso")
    p.add(T.patch(14, 95, 0.205, 0.308, off=0.0085), "accent", "torso")
    p.done()
    p = Part("top__badge__b%d" % b)
    p.add(T.patch(22, 46, 0.262, 0.284, off=0.0065), "accent", "torso")
    p.done()
    p = Part("top__cravate__b%d" % b)
    ks = []
    for i in range(9):
        z = 0.302 - i * 0.01
        ks.append((T.point(0, z, 0.009), 0.008 + 0.0065 * i / 8.0, 0.0038))
    p.add(tube(ks, n=8, steps=2, power=3.0, normal=(0, -1, 0), cap0="round", cap1="round", capl=(0.004, 0.012)), "accent", "torso")
    p.add(blob(T.point(0, 0.304, 0.01), (0.011, 0.007, 0.008), n=3), "accent", "torso")
    p.done()
    p = Part("top__noeud__b%d" % b)
    c = T.point(0, 0.302, 0.01)
    for side in (1, -1):
        p.add(blob(c + Vector((side * 0.014, 0, 0)), (0.013, 0.006, 0.01), n=3, fn=lambda d: 1 + 0.25 * abs(d.x)), "accent", "torso")
    p.add(blob(c, (0.006, 0.007, 0.007), n=2), "accent", "torso")
    p.done()
    p = Part("top__echarpe__b%d" % b)
    p.add(T.band(0.294, 0.318, off=0.011, rows=3), "accent", "torso")
    a, z = 28, 0.296
    p.add(tube([(T.point(a, z, 0.016), 0.014, 0.005), (T.point(a + 4, 0.262, 0.016), 0.013, 0.005), (T.point(a + 6, 0.232, 0.015), 0.013, 0.005)],
               n=8, steps=3, power=3.0, normal=(0, -1, 0), cap0="flat", cap1="flat"), "accent", "torso")
    p.done()


def extras(h):
    """Small face and head extras."""
    p = head_part("facehair", "guidon", h)
    for side in (1, -1):
        g = tube([((side * -0.002, 0.006, -0.035), 0.008, 0.007), ((side * 0.022, 0.0075, -0.038), 0.0105, 0.008),
                  ((side * 0.045, 0.006, -0.034), 0.007, 0.006), ((side * 0.06, 0.006, -0.018), 0.0045, 0.004), ((side * 0.054, 0.006, -0.008), 0.003, 0.003)],
                 n=8, steps=3, normal=SKIN_UP, capl=(0.006, 0.003))
        p.add(g.wrap(HEAD), "hair", "head")
    p.done()
    p = head_part("glasses", "noires", h)
    gz = EYE_Z + 0.002
    for side in (1, -1):
        p.add(blob((side * EYE_X, 0.008, gz), (0.022, 0.004, 0.016), n=4, power=3.0).wrap(HEAD), "dark", "head")
        p.add(tube([((side * 0.0635, 0.009, gz + 0.004), 0.0026), ((side * 0.11, 0.006, gz + 0.008), 0.0026), ((side * 0.168, 0.004, gz + 0.006), 0.0026)],
                   n=5, steps=4, normal=SKIN_UP).wrap(HEAD), "dark", "head")
    p.add(tube([((-0.017, 0.009, gz + 0.006), 0.0028), ((0, 0.011, gz + 0.009), 0.0028), ((0.017, 0.009, gz + 0.006), 0.0028)], n=6, steps=3, normal=SKIN_UP).wrap(HEAD), "dark", "head")
    p.done()
    p = head_part("extra", "joues", h)
    for side in (1, -1):
        p.add(blob((side * 0.058, 0.0015, -0.03), (0.013, 0.003, 0.009), n=3).wrap(HEAD), "nose", "head")
    p.done()
    p = head_part("extra", "clope", h)
    base = HEAD.wrap((0.02, 0.0, MOUTH_Z - 0.002))
    tip = base + Vector((0.012, -0.034, -0.006))
    p.add(tube([(base + Vector((0, 0.004, 0)), 0.0032), (tip, 0.0032)], n=8, steps=1, cap0="flat", cap1="flat"), "white", "head")
    p.add(tube([(tip, 0.0033), (tip + Vector((0.0015, -0.005, -0.001)), 0.0033)], n=8, steps=1, cap0="flat", cap1="round"), "accent", "head")
    p.done()
    p = head_part("extra", "oreillette", h)
    e = HEAD.at(-92, -6, 0.004)
    p.add(blob(e, 0.007, n=3), "dark", "head")
    p.add(tube([(e, 0.0016), (e + Vector((-0.004, 0.006, -0.04)), 0.0016), (e + Vector((-0.002, 0.012, -0.09)), 0.0016)], n=5, steps=3), "dark", "head")
    p.done()


def more_hair(h):
    def part(name):
        return head_part("hair", name, h)

    # --- casquette_envers: the cap, worn backwards
    p = part("casquette_envers")
    p.add(hair_shell(LINE_UNDER, 0.007, nphi=32, nth=5), "hair", "head")
    cap_pole = Vector((0, -0.1, 1)).normalized()
    cap_line = edge({0: 84, 50: 80, 90: 72, 130: 68, 180: 62})
    p.add(shell(HEAD, cap_pole, cap_line, lambda a, t: 0.013 + 0.008 * sstep(105, 170, abs(a)) * sstep(0.15, 0.7, t)), "hat", "head")
    p.add(blob(HEAD.point(cap_pole, 0.013), (0.011, 0.011, 0.006), n=3), "hat2", "head")
    rings, ends = [], []
    span, nv = 62.0, 14
    back = Vector((0, 1, 0))
    e1 = (back - back.dot(cap_pole) * cap_pole).normalized()
    e2 = cap_pole.cross(e1)
    for i in range(nv + 1):
        a = -span + 2 * span * i / nv
        th = radians(cap_line(((a + 360) % 360) - 180))
        d = cap_pole * cos(th) + (e1 * cos(radians(a)) + e2 * sin(radians(a))) * sin(th)
        base = HEAD.point(d, 0.006)
        fwd = Vector((-sin(radians(a)) * 0.55, 1, -0.05)).normalized()
        up = Vector((0, 0.1, 1)).normalized()
        L = 0.010 + 0.06 * max(0.0, cos(radians(a) * 90 / span)) ** 0.55
        if i in (0, nv):
            ends.append(base)
            continue
        row = []
        for j in range(10):
            bb = 2 * pi * j / 10
            row.append(base + fwd * (-0.01 + (L + 0.01) * 0.5 * (1 + spow(cos(bb), 2 / 3.0))) + up * (0.0042 * spow(sin(bb), 2 / 3.0)))
        rings.append(row)
    p.add(loft(rings, ends[1], ends[0]), "hat2", "head")
    p.done()

    # --- bol: bowl cut, a heavy fringe down to the brows
    p = part("bol")
    line = edge({0: 66, 40: 70, 68: 86, 90: 92, 112: 98, 150: 104, 180: 106})
    p.add(hair_shell(line, lambda a, t: 0.012 + 0.006 * sstep(0.5, 1.0, t), nphi=44, nth=10), "hair", "head")
    p.done()

    # --- couettes: two bunches on the sides
    p = part("couettes")
    p.add(hair_shell(LINE_TIGHT, 0.009), "hair", "head")
    for side in (1, -1):
        b0 = HEAD.at(side * 98, 8, -0.004)
        out = Vector((side, 0.15, 0)).normalized()
        ks = [(b0, 0.016), (b0 + out * 0.022 + Vector((0, 0, 0.004)), 0.019), (b0 + out * 0.045 + Vector((0, 0, -0.02)), 0.024, 0.021),
              (b0 + out * 0.055 + Vector((0, 0, -0.06)), 0.018, 0.016), (b0 + out * 0.05 + Vector((0, 0, -0.09)), 0.007, 0.006)]
        p.add(tube(ks, n=12, steps=4, normal=(0, 1, 0), capl=(0.005, 0.008)), "hair", "head")
        p.add(ring(b0 + out * 0.016, 0.016, 0.005, n=14, m=6, normal=tuple(out)), "accent", "head")
    p.done()

    # --- herisse: short hair with spikes all over
    p = part("herisse")
    p.add(hair_shell(LINE_SHORT, 0.006, nphi=32, nth=6), "hair", "head")
    for el, n_, off in ((88, 1, 0), (68, 5, 0), (48, 8, 20), (30, 9, 0)):
        for i in range(n_):
            az = off + i * 360.0 / n_
            if el < 50 and abs(((az + 180) % 360) - 180) < 30:
                continue  # keep the forehead clear
            d = HEAD.dir(az, el)
            c = HEAD.point(d, 0.002)
            p.add(tube([(c, 0.013), (c + d * 0.028, 0.006), (c + d * 0.042, 0.0015)], n=8, steps=2, cap0=None, cap1="round", capl=(0, 0.002)), "hair", "head")
    p.done()

    # --- chapeau: a little trilby with a hat band
    p = part("chapeau")
    p.add(hair_shell(LINE_UNDER, 0.007, nphi=32, nth=5), "hair", "head")
    hpole = Vector((0, 0.05, 1)).normalized()
    hline = edge({0: 62, 60: 66, 90: 70, 130: 74, 180: 76})
    p.add(shell(HEAD, hpole, hline, lambda a, t: 0.026 + 0.012 * (1 - t) - 0.012 * sstep(0.0, 0.25, t) * sstep(0.45, 0.25, t) * sstep(60, 0, abs(a)), nphi=44, nth=12), "hat", "head")
    p.add(shell(HEAD, hpole, hline, lambda a, t: 0.0275, nphi=44, nth=2, t0=0.82), "hat2", "head")
    e1 = Vector((0, -1, 0))
    e1 = (e1 - e1.dot(hpole) * hpole).normalized()
    e2 = hpole.cross(e1)
    inner, outer, lip = [], [], []
    for j in range(44):
        a = -180 + j * 360.0 / 44
        th = radians(hline(a))
        d = hpole * cos(th) + (e1 * cos(radians(a)) + e2 * sin(radians(a))) * sin(th)
        bp = HEAD.point(d, 0.02)
        rad = (bp - (HEAD.C + hpole * (bp - HEAD.C).dot(hpole)))
        rad = (rad - rad.dot(hpole) * hpole).normalized()
        w = 0.03 + 0.008 * cos(radians(a))
        inner.append(bp)
        outer.append(bp + rad * w + hpole * (0.006 * cos(radians(a))))
        lip.append(bp + rad * w + hpole * (0.006 * cos(radians(a)) - 0.006))
    p.add(loft([inner, outer, lip, [q - hpole * 0.004 for q in inner]], closed=True), "hat", "head")
    p.done()


# ------------------------------------------------------------------ build

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=RIG)
for o in list(bpy.context.scene.objects):
    if o.type == "ARMATURE":
        arm = o
    elif o.type == "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
arm.name = "pote"
for shoe in ("chaussure", "basket", "botte"):
    legs(shoe)
for b in BELLIES:
    body(b)
    tops(b)
for h in HEADS:
    head(h)
    extras(h)
    more_hair(h)
add_rest_keys()
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "pote-kit.glb"), export_format="GLB", export_animations=True, export_apply=False)
for name in sorted(TRIS):
    print("PART %-28s %5d tris" % (name, TRIS[name]))
print("PARTS", len(TRIS), "TRIS", sum(TRIS.values()))
print("CHARACTERS DONE")
if SHOTS:
    previews(SHOTS)

    def with_parts(spec, *names):
        spec["parts"] += list(names)
        return spec
    pal = {"accent": "2B4C8C", "shirt": "F1ECE4", "hat": "C0392B", "hat2": "F2BE45"}
    C = [
        with_parts(pote(2, 1, "chaussure", "court", hair="casquette_envers", colors={"accent": "E74C3C"}), "top__mariniere__b2", "extra__clope__h1"),
        with_parts(pote(3, 1, "botte", "long", hair="bol", mouth="plat", colors={"accent": "F2BE45"}), "top__tablier__b3", "facehair__guidon__h1"),
        with_parts(pote(1, 2, "basket", "court", hair="couettes", colors={"accent": "D86A9C"}), "top__noeud__b1", "extra__joues__h2"),
        with_parts(pote(2, 1, "chaussure", "long", hair="herisse", brows="colere", colors={"accent": "30343C", "shirt": "4F9D69"}), "top__gilet__b2", "glasses__noires__h1"),
        with_parts(pote(3, 2, "basket", "long", hair="chapeau", colors=pal), "top__cravate__b3", "extra__oreillette__h2"),
        with_parts(pote(1, 1, "botte", "court", hair=None, colors={"accent": "E8A33D"}), "top__echarpe__b1", "top__badge__b1"),
    ]
    render_lineup(os.path.join(SHOTS, "kit_extras.png"), C, spacing=0.42)
    render_lineup(os.path.join(SHOTS, "kit_extras_side.png"), C, spacing=0.42, turn=-55)
    render_lineup(os.path.join(SHOTS, "kit_extras_back.png"), C, spacing=0.42, turn=-150, el=16)
    print("PREVIEWS DONE")
