class_name LimpBody
extends Node3D

## Rag doll for the Mixamo-rigged characters: the muscles have given up. One rigid body
## per part (pelvis, chest, head, upper arms, forearms, thighs, shins), loose joints, and
## the skeleton follows the bodies. Every part starts with the velocity the body had, and
## the hit that floored him lands on the part it struck.

const LAYER_RAG := 8
const FLOOR_MASK := 1

## [bone, bone where the part ends, radius as a share of its length, mass kg]
const PARTS := [
	["Hips", "Spine1", 0.75, 14.0],
	["Spine1", "Neck", 0.6, 18.0],
	["Head", "HeadTop_End", 0.5, 5.0],
	["LeftArm", "LeftForeArm", 0.25, 2.5], ["RightArm", "RightForeArm", 0.25, 2.5],
	["LeftForeArm", "LeftHandIndex4", 0.25, 2.0], ["RightForeArm", "RightHandIndex4", 0.25, 2.0],
	["LeftUpLeg", "LeftLeg", 0.4, 8.0], ["RightUpLeg", "RightLeg", 0.4, 8.0],
	["LeftLeg", "LeftToeBase", 0.35, 4.5], ["RightLeg", "RightToeBase", 0.35, 4.5],
]
## [child part, parent part, swing limit, twist limit] in degrees
const JOINTS := [
	["Spine1", "Hips", 40.0, 25.0], ["Head", "Spine1", 50.0, 45.0],
	["LeftArm", "Spine1", 100.0, 60.0], ["RightArm", "Spine1", 100.0, 60.0],
	["LeftForeArm", "LeftArm", 75.0, 15.0], ["RightForeArm", "RightArm", 75.0, 15.0],
	["LeftUpLeg", "Hips", 75.0, 20.0], ["RightUpLeg", "Hips", 75.0, 20.0],
	["LeftLeg", "LeftUpLeg", 70.0, 10.0], ["RightLeg", "RightUpLeg", 70.0, 10.0],
]

var skel: Skeleton3D
var bodies := {}     # part name -> RigidBody3D
var _driver := {}    # bone index -> RigidBody3D that carries it
var _offset := {}    # bone index -> Transform3D (body space -> bone world)
var _t := 0.0


static func create(parent: Node, skeleton: Skeleton3D, velocity: Vector3, point := Vector3.ZERO, impulse := Vector3.ZERO) -> LimpBody:
	var r := LimpBody.new()
	parent.add_child(r)
	r._build(skeleton, velocity, point, impulse)
	return r


func _bone(n: String) -> int:
	for i in skel.get_bone_count():
		var b := skel.get_bone_name(i)
		if b == n or b.ends_with(":" + n) or b.ends_with("_" + n):
			return i
	return -1


func _world(i: int) -> Transform3D:
	return skel.global_transform * skel.get_bone_global_pose(i)


func _build(skeleton: Skeleton3D, velocity: Vector3, point: Vector3, impulse: Vector3) -> void:
	skel = skeleton
	# Freeze the pose as it is on screen, then switch off what moves the bones.
	var seen := []
	for i in skel.get_bone_count():
		seen.append(skel.get_bone_pose(i))
	for m in skel.get_children():
		if m is SkeletonModifier3D:
			m.active = false
	var top: Node = skel.owner if skel.owner else skel.get_parent()
	for ap in top.find_children("*", "AnimationMixer", true, false):
		(ap as AnimationMixer).active = false
	for i in skel.get_bone_count():
		var t: Transform3D = seen[i]
		skel.set_bone_pose_position(i, t.origin)
		skel.set_bone_pose_rotation(i, t.basis.get_rotation_quaternion())
	skel.force_update_all_bone_transforms()

	for p in PARTS:
		var a := _bone(p[0])
		var e := _bone(p[1])
		if a < 0 or e < 0:
			continue
		var from := _world(a).origin
		var to := _world(e).origin
		var len := from.distance_to(to)
		var rb := RigidBody3D.new()
		rb.collision_layer = LAYER_RAG
		rb.collision_mask = FLOOR_MASK
		rb.mass = p[3]
		rb.linear_damp = 0.2
		rb.angular_damp = 2.0
		var pm := PhysicsMaterial.new()
		pm.friction = 0.8
		pm.bounce = 0.05
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		if p[0] == "Head":
			var sh := SphereShape3D.new()
			sh.radius = len * p[2]
			cs.shape = sh
		else:
			var sh := CapsuleShape3D.new()
			sh.radius = maxf(0.03, len * p[2])
			sh.height = maxf(len + sh.radius * 0.5, sh.radius * 2.0 + 0.01)
			cs.shape = sh
		rb.add_child(cs)
		add_child(rb)
		# The part's Y axis along it, from its bone to where it ends.
		var y := (to - from).normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		rb.global_transform = Transform3D(Basis(x, y, x.cross(y)), (from + to) * 0.5)
		rb.linear_velocity = velocity
		bodies[p[0]] = rb

	# Every bone rides on the part of its nearest ancestor (or its own).
	for i in skel.get_bone_count():
		var b := i
		var body: RigidBody3D = null
		while b >= 0 and body == null:
			var n := skel.get_bone_name(b)
			for key in bodies:
				if n == key or n.ends_with(":" + key) or n.ends_with("_" + key):
					body = bodies[key]
			b = skel.get_bone_parent(b)
		if body == null:
			body = bodies.get("Hips")
		_driver[i] = body
		_offset[i] = body.global_transform.affine_inverse() * _world(i)

	for jn in JOINTS:
		if not bodies.has(jn[0]) or not bodies.has(jn[1]):
			continue
		var j := ConeTwistJoint3D.new()
		add_child(j)
		var child: RigidBody3D = bodies[jn[0]]
		j.global_transform = Transform3D(child.global_basis, _world(_bone(jn[0])).origin)
		j.node_a = bodies[jn[1]].get_path()
		j.node_b = child.get_path()
		j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(jn[2]))
		j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(jn[3]))
		j.set_param(ConeTwistJoint3D.PARAM_SOFTNESS, 0.8)
		j.set_param(ConeTwistJoint3D.PARAM_RELAXATION, 0.7)

	# The blow lands on the part it struck.
	if impulse != Vector3.ZERO:
		var best: RigidBody3D = null
		for k in bodies:
			if best == null or bodies[k].global_position.distance_to(point) < best.global_position.distance_to(point):
				best = bodies[k]
		best.apply_impulse(impulse, point - best.global_position)


func _physics_process(delta: float) -> void:
	if skel == null or not is_instance_valid(skel):
		return
	_t += delta
	if _t > 2.5 and _t - delta <= 2.5:
		for k in bodies:            # once down, stop twitching
			bodies[k].linear_damp = 3.0
			bodies[k].angular_damp = 6.0
	var inv := skel.global_transform.affine_inverse()
	for i in skel.get_bone_count():
		var rb: RigidBody3D = _driver[i]
		skel.set_bone_global_pose(i, inv * (rb.global_transform * _offset[i]))
