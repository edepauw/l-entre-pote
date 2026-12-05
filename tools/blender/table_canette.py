# The camping table and the can (tools/blender/base/camping_table.blend, can.blend), dressed
# and exported for the game.
#
# Run (it does not touch the .blend files):
#   blender -b tools/blender/base/camping_table.blend -P tools/blender/table_canette.py -- table models/bar/table_camping.glb
#   blender -b tools/blender/base/can.blend -P tools/blender/table_canette.py -- canette models/bar/canette.glb
#
# - The table: 90 cm high (the potes are big), its top a light wood laminate
#   (models/bar/table_camping_bois.png, laid flat from above), its folding legs (curves,
#   turned into meshes) brushed aluminium, rubber feet. Origin on the floor under its middle.
# - The can: 32 cm (big hands), aluminium body, lid and tab; "MARQUE" gets the material "bande", which
#   the game swaps for the beer's label band (Bar.label_keg, as on the kegs). Origin at its
#   middle (the hand holds it there).

import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
KIND, OUT = args[0], os.path.abspath(args[1])
TABLE_H = 0.9         # the boss's table, at the potes' scale (they are big)
CAN_H = 0.32          # a can in a pote's big hand (they are big)
ROOT = os.path.abspath(os.path.join(os.path.dirname(bpy.data.filepath), "..", "..", ".."))


def mat(name, color, metal, rough, image=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if image:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(image)
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    return m


def meshes():
    return [o for o in bpy.data.objects if o.type == "MESH"]


def world_bounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)])


def bake_transforms(objs, m):
    """Applies each object's transform, then m, into its mesh; objects at the origin."""
    for o in objs:
        o.data = o.data.copy()
        o.data.transform(m @ o.matrix_world)
        o.matrix_world = Matrix.Identity(4)


def set_mat(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)


if KIND == "table":
    # The legs are curves with a bevel: meshes for the export.
    for o in [o for o in bpy.data.objects if o.type == "CURVE"]:
        bpy.context.view_layer.objects.active = o
        for s in bpy.context.selected_objects:
            s.select_set(False)
        o.select_set(True)
        bpy.ops.object.convert(target="MESH")
    bpy.context.view_layer.update()
    parts = meshes()
    lo, hi = world_bounds(parts)
    s = TABLE_H / (hi.z - lo.z)
    bake_transforms(parts, Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, lo.z))))
    wood = mat("bois", (0.8, 0.66, 0.47), 0.0, 0.55, os.path.join(ROOT, "models", "bar", "table_camping_bois.png"))
    alu = mat("alu", (0.82, 0.83, 0.85), 1.0, 0.35)
    for o in parts:
        if o.name.startswith("Cube"):
            o.name = "plateau"
            set_mat(o, wood)
            # The wood laid flat from above, the grain along the length.
            me = o.data
            uv = me.uv_layers.active or me.uv_layers.new()
            vs = [v.co for v in me.vertices]
            x0, x1 = min(v.x for v in vs), max(v.x for v in vs)
            y0, y1 = min(v.y for v in vs), max(v.y for v in vs)
            for poly in me.polygons:
                for li in poly.loop_indices:
                    p = me.vertices[me.loops[li].vertex_index].co
                    uv.data[li].uv = ((p.x - x0) / (x1 - x0), (p.y - y0) / (y1 - y0) * 0.5)
        else:
            o.name = "pieds_" + o.name.replace(".", "_")
            set_mat(o, alu)
        for p in o.data.polygons:
            p.use_smooth = True
        o.data.use_auto_smooth = True
        o.data.auto_smooth_angle = math.radians(40.0)
elif KIND == "canette":
    parts = meshes()
    lo, hi = world_bounds(parts)
    s = CAN_H / (hi.z - lo.z)
    bake_transforms(parts, Matrix.Scale(s, 4) @ Matrix.Translation(-(lo + hi) * 0.5))
    alu = mat("alu_canette", (0.85, 0.86, 0.88), 1.0, 0.28)
    band = mat("bande", (0.8, 0.2, 0.15), 0.4, 0.35)
    for o in parts:
        o.name = o.name.lower()
        set_mat(o, band if o.name == "marque" else alu)
        if o.name == "marque":
            # The label band all round, bottom to top (its own UVs took half the height).
            me = o.data
            uv = me.uv_layers.active
            z0 = min(v.co.z for v in me.vertices)
            z1 = max(v.co.z for v in me.vertices)
            for poly in me.polygons:
                for li in poly.loop_indices:
                    z = me.vertices[me.loops[li].vertex_index].co.z
                    uv.data[li].uv = (uv.data[li].uv[0], (z - z0) / (z1 - z0))
        for p in o.data.polygons:
            p.use_smooth = True
        o.data.use_auto_smooth = True
        o.data.auto_smooth_angle = math.radians(40.0)

for o in [o for o in bpy.data.objects if o.type != "MESH"]:
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True)
lo, hi = world_bounds(meshes())
print("EXPORT", OUT, [round(x, 3) for x in lo], [round(x, 3) for x in hi], [o.name for o in meshes()])
