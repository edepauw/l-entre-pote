import bpy, bmesh, sys
from mathutils import Vector
a = sys.argv[sys.argv.index("--")+1:]
src, out = a[0], a[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = [x for x in bpy.context.scene.objects if x.type == "MESH"][0]
bpy.context.view_layer.objects.active = o
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bm = bmesh.new(); bm.from_mesh(o.data)
bm.faces.ensure_lookup_table()
kill = []
for f in bm.faces:
    c = f.calc_center_median()
    # the background cylinder, and the flat plane TRELLIS puts through the middle
    if Vector((c.x, c.y)).length > 0.44 or (abs(c.x) < 0.012 and abs(f.normal.x) > 0.6):
        kill.append(f)
bmesh.ops.delete(bm, geom=kill, context="FACES")
bm.to_mesh(o.data); bm.free()
o.data.materials.clear()
r = o.modifiers.new("r", "REMESH"); r.mode = "VOXEL"; r.voxel_size = 0.006
bpy.ops.object.modifier_apply(modifier="r")
# keep only the biggest piece
bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table()
seen = set(); comps = []
for v in bm.verts:
    if v.index in seen: continue
    comp = []; stack = [v]; seen.add(v.index)
    while stack:
        x = stack.pop(); comp.append(x)
        for e in x.link_edges:
            y = e.other_vert(x)
            if y.index not in seen: seen.add(y.index); stack.append(y)
    comps.append(comp)
comps.sort(key=len, reverse=True)
print("PIECES", [len(c) for c in comps[:5]])
bmesh.ops.delete(bm, geom=[v for c in comps[1:] for v in c], context="VERTS")
bm.to_mesh(o.data); bm.free()
m = o.modifiers.new("m", "MIRROR"); m.use_bisect_axis[0] = True; m.use_axis[0] = True; m.use_clip = True
bpy.ops.object.modifier_apply(modifier="m")
r = o.modifiers.new("r2", "REMESH"); r.mode = "VOXEL"; r.voxel_size = 0.006
bpy.ops.object.modifier_apply(modifier="r2")
s = o.modifiers.new("s", "SMOOTH"); s.iterations = 4; s.factor = 0.5
bpy.ops.object.modifier_apply(modifier="s")
d = o.modifiers.new("d", "DECIMATE"); d.ratio = 0.2
bpy.ops.object.modifier_apply(modifier="d")
bpy.ops.object.shade_smooth()
# TRELLIS comes out squeezed sideways: measured against the photo's outline (belly, head,
# legs, arm span all about 1.5 times wider there). Depth follows, so the body stays round.
WIDEN = 1.5
for v in o.data.vertices:
    v.co.x *= WIDEN
    v.co.y *= WIDEN
zs = [v.co.z for v in o.data.vertices]
z0, z1 = min(zs), max(zs); H = z1 - z0
def ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)
# Arms a little thicker, as on the photo: grow them around their own axis, fading out
# where they join the shoulder.
xm = max(abs(v.co.x) for v in o.data.vertices)
av = [v.co for v in o.data.vertices if abs(v.co.x) > xm * 0.6]
az = sum(c.z for c in av) / len(av); ay = sum(c.y for c in av) / len(av)
ARMS = 1.15
ARMPIT = 0.18      # extra near the shoulder, where the photo's arm is fullest
for v in o.data.vertices:
    x, dz = abs(v.co.x), abs(v.co.z - az)
    near = ss(0.11, 0.17, x) * (1 - ss(0.2, 0.3, x)) * (1 - ss(0.07, 0.12, dz))
    k = 1 + (ARMS - 1) * ss(0.16, 0.26, x) + ARMPIT * near
    v.co.y = ay + (v.co.y - ay) * k
    v.co.z = az + (v.co.z - az) * k
# The beak TRELLIS put under the face: smooth that patch hard so it melts back into the head.
bm = bmesh.new(); bm.from_mesh(o.data)
patch = [v for v in bm.verts if 0.64 < (v.co.z - z0) / H < 0.8 and v.co.y < -0.05 and abs(v.co.x) < 0.11]
for i in range(40):
    bmesh.ops.smooth_vert(bm, verts=patch, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
bm.to_mesh(o.data); bm.free()
mn = Vector((1e9,)*3); mx = -mn
for v in o.data.vertices: mn = Vector(map(min, mn, v.co)); mx = Vector(map(max, mx, v.co))
print("CLEAN", len(o.data.vertices), "bounds", tuple(round(x,3) for x in mn), tuple(round(x,3) for x in mx))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
