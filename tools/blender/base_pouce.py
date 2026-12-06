# Blender 2.93+: a thumb bone in each hand of the base character, so the thumb can close on
# what he holds (the game turns it: scripts/world/hand_grip.gd).
#
# Run (it saves the .blend; Blender keeps the previous one as .blend1):
#   blender -b tools/blender/base/mixamo/personnage_metal.blend -P tools/blender/base_pouce.py
# Then export again with base_anims.py.
#
# The hands are mittens: a flat slab (the Mixamo rig has one chain of bones for all the
# fingers, mixamorig:*HandIndex1..4) and a stub of a thumb on its front edge, by the wrist.
# This adds mixamorig:LeftHandThumb1 / RightHandThumb1 under mixamorig:*Hand, from the root
# of the stub to its tip, and gives it the stub's skin: all of it at the tip, less and less
# down to the ball of the thumb, taken evenly from the bones that had it (so the rest pose
# does not move at all). The mesh itself is not touched: shape keys stay as they are.
# Run it again and it starts over: the old thumb bones go, their skin goes back to the hand.
# Run it again too after base_yeux.py, which goes back to the skin as it was before this.

import bpy
from mathutils import Vector

LENGTH = 0.040          # the bone, from the tip back into the hand
FROM = -0.022           # skin starts to follow the thumb here, along the bone from its head
FULL = 0.020            # and follows it alone from here on
REACH = 0.048           # how far round the bone the skin is the thumb's (and the ball's)
M = "mixamorig:"

arm = bpy.data.objects["pote"]
base = bpy.data.objects["base"]


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def group(name):
    return base.vertex_groups.get(name) or base.vertex_groups.new(name=name)


bpy.context.view_layer.objects.active = arm

# Start over: the thumb's skin goes back to the hand. (The groups themselves are kept: taking
# one out would renumber the others under "base_origine", the mesh base_yeux.py keeps.)
for side in ("Left", "Right"):
    old = base.vertex_groups.get(M + side + "HandThumb1")
    if old is None:
        continue
    hand = group(M + side + "Hand")
    for v in base.data.vertices:
        w = sum(g.weight for g in v.groups if g.group == old.index)
        if w > 0.0:
            had = sum(g.weight for g in v.groups if g.group == hand.index)
            hand.add([v.index], had + w, "REPLACE")
    old.remove([v.index for v in base.data.vertices])
bpy.ops.object.mode_set(mode="EDIT")
for side in ("Left", "Right"):
    b = arm.data.edit_bones.get(M + side + "HandThumb1")
    if b:
        arm.data.edit_bones.remove(b)
bpy.ops.object.mode_set(mode="OBJECT")

for side, k in (("Left", 1.0), ("Right", -1.0)):
    hand = arm.data.bones[M + side + "Hand"]
    index = arm.data.bones[M + side + "HandIndex1"]
    along = (index.tail_local - hand.head_local).normalized()     # the way the fingers point
    # The hand's skin, and the tip of the thumb: the point of it furthest to the front (-Y).
    ids = {base.vertex_groups[M + side + n].index for n in ("Hand", "HandIndex1", "HandIndex2")}
    skin = [v for v in base.data.vertices if any(g.group in ids and g.weight > 0.05 for g in v.groups)]
    tip = min(skin, key=lambda v: v.co.y).co.copy()
    out = Vector((0.0, -1.0, 0.0))
    out = (out - along * out.dot(along)).normalized()             # square to the fingers
    head = tip - out * LENGTH

    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones.new(M + side + "HandThumb1")
    eb.head = head
    eb.tail = tip
    eb.parent = arm.data.edit_bones[M + side + "Hand"]
    eb.use_connect = False
    eb.use_deform = True
    eb.align_roll(along * k)                                      # its Z along the fingers
    bpy.ops.object.mode_set(mode="OBJECT")

    g = group(M + side + "HandThumb1")
    n = 0
    for v in base.data.vertices:
        if v.co.x * k < 0.2:
            continue
        d = v.co - head
        a = d.dot(out)
        w = smooth(FROM, FULL, a) * (1.0 - smooth(REACH * 0.25, REACH, (d - out * a).length))
        if w <= 0.001 or not v.groups:
            continue
        for e in v.groups:
            e.weight *= 1.0 - w
        g.add([v.index], w, "REPLACE")
        n += 1
    print("THUMB", side, "head", tuple(round(c, 4) for c in head), "tip", tuple(round(c, 4) for c in tip), n, "vertices")

bpy.ops.wm.save_mainfile()
print("DONE")
