# The boss's little fridge: a glass-door bar fridge, black, under-counter size, for the cans.
#
# Run (from an empty scene):
#   blender -b --factory-startup -P tools/blender/frigo.py -- models/bar/frigo.glb
#
# - 52 x 90 x 50 cm, origin on the floor under its middle, its door towards Blender +y
#   (Godot -z: the boss's side).
# - "porte": the door alone (black frame, "vitre" glass, chrome handle), its origin on the
#   hinge (left edge, seen from the front), so the game swings it about y.
# - Inside: white liner, a light panel at the top ("lumiere"), four levels of 4 x 3 cans
#   (three wire shelves, "grille", over the bottom), 48 cans: the game puts them there.

import bpy
import bmesh
import os
import sys
from mathutils import Vector, Matrix

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
W, H, D = 0.52, 0.90, 0.50
WALL = 0.035
FEET = 0.03
VENT = 0.06
Z0 = FEET + VENT                 # bottom of the box above the vent
DOOR_T = 0.035

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)


def mat(name, color, metal, rough, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission"].default_value = (*emit, 1.0)
    return m


BLACK = mat("carrosserie", (0.025, 0.025, 0.028), 0.2, 0.3)
LINER = mat("interieur", (0.88, 0.9, 0.92), 0.0, 0.45)
LIGHT = mat("lumiere", (1.0, 1.0, 1.0), 0.0, 0.3, (0.85, 0.93, 1.0))
GLASS = mat("vitre", (0.85, 0.92, 1.0), 0.0, 0.02)
CHROME = mat("chrome", (0.9, 0.9, 0.92), 1.0, 0.15)
WIRE = mat("grille", (0.8, 0.8, 0.82), 1.0, 0.3)
RUBBER = mat("caoutchouc", (0.04, 0.04, 0.04), 0.0, 0.8)


def box(name, size, at, m, bevel=0.0, parts=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(at)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=3, affect="EDGES")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.use_auto_smooth = True
    me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    if parts is not None:
        parts.append(o)
    return o


def cyl(name, r, h, at, m, axis="Z", parts=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, diameter1=r, diameter2=r, depth=h)
    rot = {"Z": Matrix.Identity(3), "X": Matrix.Rotation(1.5708, 3, "Y"), "Y": Matrix.Rotation(1.5708, 3, "X")}[axis]
    for v in bm.verts:
        v.co = rot @ v.co + Vector(at)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.use_auto_smooth = True
    me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    if parts is not None:
        parts.append(o)
    return o


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


# The box: open at the front (+y), its walls black outside, white inside.
body = []
fy = D * 0.5 - DOOR_T            # front of the box, the door against it
by = -D * 0.5
cy = (fy + by) * 0.5
dy = fy - by
box("dessus", (W, dy, WALL), (0, cy, H - WALL * 0.5), BLACK, 0.008, body)
box("fond", (W, dy, WALL), (0, cy, Z0 + WALL * 0.5), BLACK, 0.006, body)
box("cote_g", (WALL, dy, H - Z0), (-W * 0.5 + WALL * 0.5, cy, (H + Z0) * 0.5), BLACK, 0.008, body)
box("cote_d", (WALL, dy, H - Z0), (W * 0.5 - WALL * 0.5, cy, (H + Z0) * 0.5), BLACK, 0.008, body)
box("dos", (W, WALL, H - Z0), (0, by + WALL * 0.5, (H + Z0) * 0.5), BLACK, 0.006, body)
# The plinth under the box: the vent grille at the front.
box("socle", (W - 0.01, dy - 0.01, VENT), (0, cy, FEET + VENT * 0.5), BLACK, 0.004, body)
for k in range(6):
    box("fente%d" % k, (W - 0.12, 0.004, 0.006), (0, fy - 0.002, FEET + 0.012 + k * 0.008), RUBBER, 0.0, body)
for sx in (-1, 1):
    for sy in (-1, 1):
        cyl("pied", 0.022, FEET, (sx * (W * 0.5 - 0.05), cy + sy * (dy * 0.5 - 0.05), FEET * 0.5), RUBBER, parts=body)
# The liner, a hair inside the walls.
iw = W - 2 * WALL
iz0 = Z0 + WALL
iz1 = H - WALL
box("liner_fond", (iw, 0.004, iz1 - iz0), (0, by + WALL + 0.002, (iz0 + iz1) * 0.5), LINER, 0.0, body)
box("liner_g", (0.004, dy - WALL, iz1 - iz0), (-iw * 0.5 + 0.002, cy + WALL * 0.5, (iz0 + iz1) * 0.5), LINER, 0.0, body)
box("liner_d", (0.004, dy - WALL, iz1 - iz0), (iw * 0.5 - 0.002, cy + WALL * 0.5, (iz0 + iz1) * 0.5), LINER, 0.0, body)
box("liner_bas", (iw, dy - WALL, 0.004), (0, cy + WALL * 0.5, iz0 + 0.002), LINER, 0.0, body)
box("liner_haut", (iw, dy - WALL, 0.004), (0, cy + WALL * 0.5, iz1 - 0.002), LINER, 0.0, body)
# The light panel under the top, at the front.
box("lumiere", (iw * 0.7, 0.05, 0.01), (0, fy - 0.06, iz1 - 0.008), LIGHT, 0.002, body)
# Three wire shelves (four levels): rails front and back, wires across.
LEVEL = (iz1 - iz0 - 0.03) / 4.0
for k in range(1, 4):
    z = iz0 + k * LEVEL
    for y in (by + WALL + 0.02, fy - 0.02):
        cyl("rail", 0.004, iw, (0, y, z), WIRE, "X", body)
    for j in range(9):
        x = -iw * 0.5 + 0.02 + j * (iw - 0.04) / 8
        cyl("fil", 0.0025, dy - WALL - 0.03, (x, cy + WALL * 0.5, z), WIRE, "Y", body)
join(body, "caisse")

# The door, about its hinge at the front left (seen from the front, +y: x < 0 is... the
# viewer faces -y, so their left is +x).
door = []
hx = W * 0.5
y_door = fy + DOOR_T * 0.5
F = 0.045
box("cadre_h", (W, DOOR_T, F), (0, y_door, H - F * 0.5), BLACK, 0.008, door)
box("cadre_b", (W, DOOR_T, F), (0, y_door, Z0 + F * 0.5), BLACK, 0.008, door)
box("cadre_g", (F, DOOR_T, H - Z0), (-W * 0.5 + F * 0.5, y_door, (H + Z0) * 0.5), BLACK, 0.008, door)
box("cadre_d", (F, DOOR_T, H - Z0), (W * 0.5 - F * 0.5, y_door, (H + Z0) * 0.5), BLACK, 0.008, door)
box("joint", (W - 2 * F + 0.01, DOOR_T * 0.4, H - Z0 - 2 * F + 0.01), (0, y_door - DOOR_T * 0.2, (H + Z0) * 0.5), RUBBER, 0.0, door)
glass = box("verre", (W - 2 * F + 0.004, 0.008, H - Z0 - 2 * F + 0.004), (0, y_door, (H + Z0) * 0.5), GLASS, 0.0)
# The handle on the free side (the hinge on +x, the viewer's left; the handle on -x).
hxp = -W * 0.5 + F * 0.5
cyl("poignee", 0.008, 0.32, (hxp, y_door + DOOR_T * 0.5 + 0.03, (H + Z0) * 0.5), CHROME, parts=door)
for dz in (-0.15, 0.15):
    cyl("patte", 0.006, 0.03, (hxp, y_door + DOOR_T * 0.5 + 0.015, (H + Z0) * 0.5 + dz), CHROME, "Y", door)
porte = join(door, "porte")
# The glass apart (its own material, no shadow): a child of the door.
pivot = Vector((hx, fy, 0))
for o in (porte, glass):
    o.data.transform(Matrix.Translation(-pivot))
porte.location = pivot
glass.parent = porte
glass.name = "vitre"

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True)
print("frigo ->", OUT, "level", LEVEL, "inner", iw, dy - WALL, iz0)
