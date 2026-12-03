# Blender 2.93+: the metalhead's t-shirt, a black copy of the t-shirt with a band print
# on the chest.
#
# Run: blender -b <personnage_habille.blend> -P tools/blender/garment_metal.py -- <print.png> <out.blend>
#
# Same cut as "top__tshirt" (so it fits and rigs the same way), saved as "top__metal".
# Faces on the chest, facing forward, carry the print, projected straight from the front;
# all the rest is plain black cloth. The print's background is that same black, so where
# the printed part stops doesn't show.

import bpy, bmesh, sys, os

a = sys.argv[sys.argv.index("--") + 1:]
PRINT, OUT = a[0], a[1]

# Chest area the print covers (world units, front is -Y).
X0, X1 = -0.135, 0.135
Z0, Z1 = 0.285, 0.555
FACING = -0.35          # a face takes the print if its normal points at least this much forward

src = bpy.data.objects["top__tshirt"]
shirt = src.copy()
shirt.data = src.data.copy()
shirt.name = "top__metal"
shirt.data.name = "top__metal"
bpy.context.scene.collection.objects.link(shirt)
src.hide_set(True)
src.hide_render = True


def cloth(name, rgb, image=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Specular"].default_value = 0.2
    if image:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(image)
        tex.extension = "EXTEND"
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    return m


black = cloth("metal_black", (0.004, 0.004, 0.005))
printed = cloth("metal_print", None, os.path.abspath(PRINT))
me = shirt.data
me.materials.clear()
me.materials.append(black)
me.materials.append(printed)

bm = bmesh.new()
bm.from_mesh(me)
uv = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
mw = shirt.matrix_world
n_print = 0
for f in bm.faces:
    c = mw @ f.calc_center_median()
    n = (mw.to_3x3() @ f.normal).normalized()
    on_chest = X0 < c.x < X1 and Z0 < c.z < Z1 and n.y < FACING and c.y < 0.0   # not the inside of the back
    f.material_index = 1 if on_chest else 0
    if on_chest:
        n_print += 1
    for l in f.loops:
        p = mw @ l.vert.co
        if on_chest:
            # The print is seen from the front: left of the image on the wearer's right (+x
            # is his left, seen from the front it is on our right).
            l[uv].uv = ((p.x - X0) / (X1 - X0), (p.z - Z0) / (Z1 - Z0))
        else:
            l[uv].uv = (0.0, 0.0)
bm.to_mesh(me)
bm.free()
print("METAL faces with the print", n_print, "of", len(me.polygons))
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print("DONE")
