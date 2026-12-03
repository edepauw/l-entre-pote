# Blender 2.93+: gives the A-pose t-shirt the cut of loose cloth instead of a second skin.
#
# Run: blender -b tools/blender/base/personnage_habille.blend -P tools/blender/garment_reshape.py [-- <out.blend>]
#      (without <out.blend> the open file is saved in place)
#
# "top__tshirt" was built as the body's surface pushed out by a centimetre and cut flat
# under the belly: it reads as a barrel. Here, from the widest point of the belly down:
# - the cloth hangs: it drops straight from the belly instead of tucking back under it,
#   with some ease (FLARE);
# - it is longer (LONGER), enough to cover the trousers' waistband in every pose;
# - the hem is not a flat ring: soft vertical folds (FOLD), a hem that waves a little
#   (WAVE) and hangs lower at the front and the back than on the hips (DIP).
# Everything is a smooth function of the position, so the cloth, its inner side and the
# rolled hem move together. The untouched mesh is kept in the file ("top__tshirt_orig"),
# and the script always starts again from it: it can be run as often as needed.

import bpy, bmesh, sys
from math import atan2, sin, cos, sqrt

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = a[0] if a else bpy.data.filepath

Z_TOP = 0.335      # above this nothing moves (a bit above the widest point of the belly)
Z_FINE = 0.325     # below this the cloth gets a finer mesh
FINE = False       # only needed for the knee creases (off, see base_skin.SIT_KEYS)
Z_HEM = 0.2125     # the old hem (the rolled band is below this and moves in one piece)
LONGER = 0.026     # how much lower the hem goes
FLARE = 0.016      # how far the hem stands off its old place (it hangs from the belly)
FOLD = 0.009       # depth of the folds at the hem
WAVE = 0.0035      # the hem's ups and downs
DIP = 0.007        # the hem hangs lower at the front and the back than on the sides

shirt = bpy.data.objects["top__tshirt"]
orig = bpy.data.meshes.get("top__tshirt_orig")
if orig is None:
    orig = shirt.data.copy()
    orig.name = "top__tshirt_orig"
    orig.use_fake_user = True
mats = [m for m in shirt.data.materials]
me = orig.copy()
old = shirt.data
shirt.data = me
if old is not orig and old.users == 0:
    bpy.data.meshes.remove(old)
me.name = "top__tshirt"

bm = bmesh.new()
bm.from_mesh(me)
# The mesh comes in loose pieces (every sharp edge split) with frozen normals: weld it,
# the normals are worked out again from the new shape.
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)

# Finer cloth where it folds (the lower front and the hem: sitting, it creases on the
# knees, and the old 2 cm triangles cannot hold a crease).
fine = [e for e in bm.edges if max(e.verts[0].co.z, e.verts[1].co.z) < Z_FINE and e.calc_length() > 0.009] if FINE else []
if fine:
    bmesh.ops.subdivide_edges(bm, edges=fine, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
print("RESHAPE edges cut in two", len(fine))


def folds(th):
    """Uneven folds round the hem: -1..1."""
    return 0.55 * sin(7 * th + 0.6) + 0.3 * sin(11 * th + 2.1) + 0.15 * sin(4 * th - 1.0)


for v in bm.verts:
    p = v.co
    u = max(0.0, min(1.0, (Z_TOP - p.z) / (Z_TOP - Z_HEM)))
    if u <= 0.0:
        continue
    r = sqrt(p.x * p.x + p.y * p.y)
    if r < 1e-6:
        continue
    th = atan2(p.x, -p.y)                 # 0 at the front, +-pi/2 on the hips
    s = u * u * (3 - 2 * u)               # eases in under the belly
    grow = s * FLARE + u * u * u * FOLD * folds(th)
    p.x += p.x / r * grow
    p.y += p.y / r * grow
    p.z -= u * LONGER + s * (DIP * cos(th) ** 2 + WAVE * sin(5 * th + 0.9))

for f in bm.faces:
    f.smooth = True
bm.to_mesh(me)
bm.free()
if me.has_custom_normals:
    for o in bpy.context.view_layer.objects:
        o.select_set(o == shirt)
    bpy.context.view_layer.objects.active = shirt
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
me.use_auto_smooth = True
me.auto_smooth_angle = 1.05               # 60 deg: the folds stay soft, the hem's roll too
me.update()
zs = [v.co.z for v in me.vertices]
print("RESHAPE", len(me.vertices), "verts, hem now at z %.3f" % min(zs))
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("DONE")
