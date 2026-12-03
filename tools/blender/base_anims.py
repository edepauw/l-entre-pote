# Blender 2.93+: simple looping "idle" and "walk" for the rigged base character, then a
# .glb for Godot.
#
# Run: blender -b tools/blender/base/mixamo/personnage_metal.blend -P tools/blender/base_anims.py -- <out.glb>
#
# Stand-ins until real Mixamo clips are downloaded: the legs swing and the knees bend in
# the swing, the hips bob and turn, the arms (lowered from the A-pose) swing against the
# legs. The spine is left nearly still on purpose: the game's SoftSpine makes the upper
# body lag behind the hips, and that is where the floppiness comes from.
# Poses are built in world space (front is -Y, up is +Z), turning each bone about its head.

import bpy, sys
from math import radians, sin, cos, pi
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
OUT = a[0]

FPS = 24
WALK_FRAMES = 20          # one full stride (left and right step)
IDLE_FRAMES = 72
ARM_DOWN = 28.0           # degrees, from the A-pose towards the body

arm = bpy.data.objects["pote"]
pb = arm.pose.bones
sc = bpy.context.scene
sc.render.fps = FPS
M = "mixamorig:"


def upd():
    bpy.context.view_layer.update()


def turn(name, axis, deg):
    if abs(deg) < 1e-4:
        return
    b = pb[M + name]
    upd()
    h = b.head.copy()
    b.matrix = Matrix.Translation(h) @ Matrix.Rotation(radians(deg), 4, axis) @ Matrix.Translation(-h) @ b.matrix
    upd()


def move(name, v):
    b = pb[M + name]
    upd()
    b.matrix = Matrix.Translation(v) @ b.matrix
    upd()


def reset():
    for b in pb:
        b.matrix_basis = Matrix()
    upd()


def arms_down(swing_l=0.0, swing_r=0.0, elbow=12.0):
    # lower the arms towards the body, then swing them (positive = backwards)
    turn("LeftArm", "Y", ARM_DOWN)
    turn("RightArm", "Y", -ARM_DOWN)
    turn("LeftArm", "X", swing_l)
    turn("RightArm", "X", swing_r)
    turn("LeftForeArm", "X", -elbow)
    turn("RightForeArm", "X", -elbow)


def walk(p):
    s, c = sin(p), cos(p)
    move("Hips", Vector((0, 0, 0.007 * (1 - abs(s)) - 0.004)))
    turn("Hips", "Z", 5 * s)
    turn("Spine2", "Z", -4 * s)
    for side, k in (("Left", 1), ("Right", -1)):
        ss, cc = k * s, k * c          # this leg's own phase
        turn(side + "UpLeg", "X", -24 * ss)                  # forward when ss > 0
        knee = 8 + 38 * max(0.0, cc) ** 1.5                 # bends while the leg swings forward
        turn(side + "Leg", "X", knee)
        turn(side + "Foot", "X", -0.5 * knee + 10 * ss)     # toes up as the foot lands
    arms_down(18 * s, -18 * s, 14 + 6 * abs(s))


def idle(p):
    turn("Spine1", "X", 1.2 * sin(p))           # breathing
    turn("Hips", "Y", 1.0 * sin(p * 0.5))        # weight shifting from foot to foot
    arms_down(1.5 * sin(p), 1.5 * sin(p + 0.7), 10)


def bake(name, frames, fn):
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    for f in range(frames + 1):              # last frame = first: clean loop
        reset()
        fn(2 * pi * f / frames)
        for b in pb:
            b.keyframe_insert("rotation_quaternion", frame=f + 1)
            b.keyframe_insert("location", frame=f + 1)
    tr = arm.animation_data.nla_tracks.new()
    tr.name = name
    st = tr.strips.new(name, 1, act)
    st.name = name
    arm.animation_data.action = None
    act.use_fake_user = True
    print("ANIM", name, frames, "frames")


bake("idle", IDLE_FRAMES, idle)
bake("walk", WALK_FRAMES, walk)
reset()

for o in bpy.data.objects:
    o.select_set(o.type in ("MESH", "ARMATURE") and not o.hide_render)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True,
                          export_animations=True, export_nla_strips=True, export_skins=True,
                          export_morph=False, export_force_sampling=True, export_yup=True)
print("DONE", OUT)
