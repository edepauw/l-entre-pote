# The t-shirt's pattern: the whole t-shirt unfolded in two pieces, the front and the back,
# each as you see it (from in front, from behind), side by side in one picture. Its colour
# all comes from that picture: black cloth, and whatever is drawn on it.
#
# Run (it saves the .blend; Blender keeps the previous one as .blend1):
#   blender -b tools/blender/base/mixamo/personnage_metal.blend -P tools/blender/base_tshirt.py
# Then: python tools/blender/tshirt_patron.py   (draws the pattern to draw on)
# and export again with base_anims.py.
#
# What it does:
# - a UV map "patron" on top__metal: every face facing forwards goes in the left half of the
#   picture (seen from in front: his left on the right), every face facing backwards in the
#   right half (seen from behind). Same scale for both, straight projections, so a motif
#   drawn on the picture lands on the shirt the size and way up it is drawn (the sides,
#   seen edge-on, are stretched: the pattern shows where);
# - the print the shirt had ("print_metal.png" on the chest) is copied into the new picture
#   where the chest now is, on the cloth's black: textures/tshirt_motifs.png (2048 x 1024);
# - one material "tshirt" with that picture, for the whole shirt;
# - textures/tshirt_faces.json: each face's place in the picture (for the pattern).
# Run it again and it starts over from the shirt as it was ("top_origine", kept in the file).

import bpy
import bmesh
import json
import os
import numpy as np

W, H = 2048, 1024
MARGIN = 0.03           # of each half, round the piece

top = bpy.data.objects["top__metal"]
here = os.path.dirname(bpy.data.filepath)
tex_dir = os.path.normpath(os.path.join(here, "..", "textures"))
out_png = os.path.join(tex_dir, "tshirt_motifs.png")
out_json = os.path.join(tex_dir, "tshirt_faces.json")

# --- start from the shirt as it was ------------------------------------------------------
orig = bpy.data.meshes.get("top_origine")
if orig is None:
    orig = top.data.copy()
    orig.name = "top_origine"
    orig.use_fake_user = True
else:
    was = top.data
    top.data = orig.copy()
    if was.users == 0:
        bpy.data.meshes.remove(was)
me = top.data
me.name = "top_patron"
black = me.materials[0]
cloth = tuple(black.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value)
rough = black.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value
print_mat = me.materials[1] if len(me.materials) > 1 else None
print_img = None
if print_mat:
    for n in print_mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image:
            print_img = n.image

# --- the unfolding -----------------------------------------------------------------------
bm = bmesh.new()
bm.from_mesh(me)
old_uv = bm.loops.layers.uv.get("UVMap")
new_uv = bm.loops.layers.uv.get("patron") or bm.loops.layers.uv.new("patron")
xs = [v.co.x for v in bm.verts]
zs = [v.co.z for v in bm.verts]
x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
size = max(x1 - x0, z1 - z0)
k = (1.0 - 2.0 * MARGIN) / size
cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5


def place(co, front):
    """Where a point goes in the picture (u, v: 0..1, v up)."""
    x = (co.x - cx) * k
    z = (co.z - cz) * k
    if front:
        # From in front: his left (+x) on the viewer's right.
        return (0.25 + x * 0.5, 0.5 + z)
    return (0.75 - x * 0.5, 0.5 + z)


faces = []
prints = []
for f in bm.faces:
    front = f.normal.y < 0.0
    uvs = []
    for l in f.loops:
        u, v = place(l.vert.co, front)
        l[new_uv].uv = (u, v)
        uvs.append((u, v))
    # How stretched the picture is here: the face's real size over its size in the picture.
    a3 = f.calc_area()
    a2 = 0.0
    for i in range(len(uvs)):
        a2 += uvs[i][0] * uvs[(i + 1) % len(uvs)][1] - uvs[(i + 1) % len(uvs)][0] * uvs[i][1]
    a2 = abs(a2) * 0.5 / (0.5 * 1.0) / (k * k) if a2 else 0.0        # back to m²
    faces.append({"devant": front, "uv": uvs, "etire": (a3 / a2) if a2 > 1e-12 else 99.0})
    if print_img is not None and f.material_index == 1 and old_uv is not None:
        prints.append(([tuple(l[old_uv].uv) for l in f.loops], uvs))
bm.to_mesh(me)
bm.free()

# --- the picture: black cloth, and the old print where the chest is ----------------------
out = np.empty((H, W, 4), dtype=np.float32)
out[:, :] = (cloth[0], cloth[1], cloth[2], 1.0)
if print_img is not None:
    pw, ph = print_img.size
    src = np.array(print_img.pixels[:], dtype=np.float32).reshape(ph, pw, 4)
    for old, new in prints:
        for t in range(1, len(old) - 1):
            tri_o = np.array([old[0], old[t], old[t + 1]])
            tri_n = np.array([new[0], new[t], new[t + 1]]) * (W, H)
            lo = np.floor(tri_n.min(axis=0)).astype(int)
            hi = np.ceil(tri_n.max(axis=0)).astype(int)
            lo = np.clip(lo, 0, (W - 1, H - 1))
            hi = np.clip(hi, 0, (W - 1, H - 1))
            if (hi - lo).min() < 0:
                continue
            px, py = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
            a, b, c = tri_n
            m = np.array([[b[0] - a[0], c[0] - a[0]], [b[1] - a[1], c[1] - a[1]]])
            if abs(np.linalg.det(m)) < 1e-9:
                continue
            inv = np.linalg.inv(m)
            dx = px - a[0]
            dy = py - a[1]
            l1 = inv[0, 0] * dx + inv[0, 1] * dy
            l2 = inv[1, 0] * dx + inv[1, 1] * dy
            inside = (l1 >= -0.01) & (l2 >= -0.01) & (l1 + l2 <= 1.01)
            if not inside.any():
                continue
            uo = tri_o[0, 0] + l1 * (tri_o[1, 0] - tri_o[0, 0]) + l2 * (tri_o[2, 0] - tri_o[0, 0])
            vo = tri_o[0, 1] + l1 * (tri_o[1, 1] - tri_o[0, 1]) + l2 * (tri_o[2, 1] - tri_o[0, 1])
            sx = np.clip((uo * pw).astype(int), 0, pw - 1)
            sy = np.clip((vo * ph).astype(int), 0, ph - 1)
            ys = (py - 0.5).astype(int)
            xs_ = (px - 0.5).astype(int)
            col = src[sy[inside], sx[inside]]
            # The print over the cloth, as its alpha says.
            al = col[:, 3:4]
            dst = out[ys[inside], xs_[inside]]
            out[ys[inside], xs_[inside]] = dst * (1.0 - al) + np.concatenate([col[:, :3], np.ones_like(al)], axis=1) * al
img = bpy.data.images.get("tshirt_motifs") or bpy.data.images.new("tshirt_motifs", W, H, alpha=True)
if tuple(img.size) != (W, H):
    img.scale(W, H)
img.pixels[:] = out.ravel()
img.filepath_raw = out_png
img.file_format = "PNG"
img.save()
img.filepath = bpy.path.relpath(out_png)
img.source = "FILE"
img.reload()

with open(out_json, "w", encoding="utf-8") as fh:
    json.dump({"largeur": W, "hauteur": H, "echelle_px_par_m": k * H, "faces": faces}, fh)

# --- one material for the whole shirt ----------------------------------------------------
mat = bpy.data.materials.get("tshirt") or bpy.data.materials.new("tshirt")
mat.use_nodes = True
nt = mat.node_tree
for n in list(nt.nodes):
    if n.type not in ("BSDF_PRINCIPLED", "OUTPUT_MATERIAL"):
        nt.nodes.remove(n)
bsdf = nt.nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value = rough
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = img
uvn = nt.nodes.new("ShaderNodeUVMap")
uvn.uv_map = "patron"
nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
me.materials.clear()
me.materials.append(mat)
for p in me.polygons:
    p.material_index = 0
me.uv_layers["patron"].active = True
me.uv_layers["patron"].active_render = True
if "UVMap" in me.uv_layers:
    me.uv_layers.remove(me.uv_layers["UVMap"])

print("TSHIRT", len(faces), "faces,", len(prints), "imprimées; échelle %.0f px/m" % (k * H), out_png)
bpy.ops.wm.save_mainfile()
