# The big fridge: the user's model (tools/blender/base/grand frigo.blend), a chest fridge with a
# glass lid and two chrome handles, exported for the game. The .blend itself is never saved.
#
# Run:
#   blender -b --factory-startup "tools/blender/base/grand frigo.blend" -P tools/blender/grand_frigo.py -- models/bar/grand_frigo.glb
#
# - Scaled to 1.80 m wide (0.81 x 0.81 m), origin on the floor under its middle, its front (the
#   handles) towards Blender +y (Godot -z: the boss's side), like models/bar/frigo.glb.
# - "Cube" is hollowed out (top face removed, walls given a thickness): the cans stand inside.
# - "couvercle": the glass lid ("vitre") with the handles on it, its origin on the hinge (back
#   top edge), shut flat; the game lifts it about x.

import bpy
import bmesh
import os
import sys
from mathutils import Vector, Matrix

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
WIDTH = 1.80

for o in list(bpy.data.objects):
    if o.type in ("CAMERA", "LIGHT"):
        bpy.data.objects.remove(o)

cube = bpy.data.objects["Cube"]
lid = bpy.data.objects["Plane"]
handles = [bpy.data.objects["Cylinder"], bpy.data.objects["Cylinder.001"]]
k = WIDTH / (cube.dimensions.x)


def mat(name, color, metal, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    return m


body_m = mat("carrosserie", (0.92, 0.93, 0.95), 0.0, 0.35)
inside_m = mat("interieur", (0.82, 0.88, 0.92), 0.0, 0.5)
chrome = mat("chrome", (0.85, 0.86, 0.88), 1.0, 0.18)
glass = mat("vitre", (0.85, 0.92, 1.0), 0.0, 0.02)

# Everything baked to its game size in world space, on the floor (no operators: headless).
for o in [cube, lid] + handles:
    o.data.transform(Matrix.Scale(k, 4) @ o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
lift = -min(v.co.z for v in cube.data.vertices)
for o in [cube, lid] + handles:
    o.data.transform(Matrix.Translation((0, 0, lift)))

# The bin: no top, walls 3 cm thick, white outside, pale blue liner.
bm = bmesh.new()
bm.from_mesh(cube.data)
top_z = max(v.co.z for v in bm.verts)
back_y = min(v.co.y for v in bm.verts)
top = [f for f in bm.faces if f.normal.z > 0.9]
bmesh.ops.delete(bm, geom=top, context="FACES")
bm.to_mesh(cube.data)
bm.free()
cube.data.materials.clear()
cube.data.materials.append(body_m)
cube.data.materials.append(inside_m)
sol = cube.modifiers.new("epaisseur", "SOLIDIFY")
sol.thickness = 0.03
sol.offset = -1.0
sol.material_offset = 1
sol.use_rim = True
dg = bpy.context.evaluated_depsgraph_get()
me = bpy.data.meshes.new_from_object(cube.evaluated_get(dg))
cube.modifiers.clear()
cube.data = me

# The lid: shut flat on the top, hinged on the back edge, the handles riding on it.
lz = sum(v.co.z for v in lid.data.vertices) / len(lid.data.vertices)
ly = sum(v.co.y for v in lid.data.vertices) / len(lid.data.vertices)
# Undo its tilt about its own middle, then lay it on the top.
lid.data.transform(Matrix.Translation((0, ly, lz)) @ Matrix.Rotation(-0.12, 4, "X") @ Matrix.Translation((0, -ly, -lz)))
lz2 = max(v.co.z for v in lid.data.vertices)
hinge = Vector((0.0, back_y, top_z + 0.004))
lid.data.transform(Matrix.Translation((0, 0, top_z + 0.004 - lz2)))
lid.data.transform(Matrix.Translation(-hinge))
lid.location = hinge
lid.data.materials.clear()
lid.data.materials.append(glass)
lid.name = "couvercle"
for h in handles:
    h.data.materials.clear()
    h.data.materials.append(chrome)
    hz = sum(v.co.z for v in h.data.vertices) / len(h.data.vertices)
    h.data.transform(Matrix.Translation((0, 0, top_z + 0.03 - hz)) )
    h.data.transform(Matrix.Translation(-hinge))
    h.parent = lid
    h.matrix_parent_inverse = Matrix.Identity(4)
    h.location = (0, 0, 0)

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_apply=True)
print("exported", OUT, "k", k, "size", tuple(cube.dimensions), "top", top_z, "back", back_y)
