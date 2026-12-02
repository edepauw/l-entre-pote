class_name Ragdoll
extends Node3D

## Rag-doll for a Kenney Mini Character: one rigid body per bone, loose joints,
## and the skeleton follows the bodies. Everything goes limp at once.

const LAYER_RAG := 8

var skel: Skeleton3D
var bodies := {}     # bone index -> RigidBody3D
var offsets := {}    # bone index -> Transform3D (body space -> bone world)
var driver := {}     # bone index -> body bone index
var _apples: Array[Node3D] = []
var _stars: Node3D
var _t := 0.0


static func create(parent: Node3D, skeleton: Skeleton3D, velocity: Vector3, apples := true) -> Ragdoll:
	var r := Ragdoll.new()
	parent.add_child(r)
	r._build(skeleton, velocity, apples)
	return r


## Muscles cut off mid-step: every part keeps the pose and the exact velocity it had
## (no kick, no spin), so the body just carries on and crumples under its own weight.
static func go_limp(parent: Node3D, skeleton: Skeleton3D, velocity: Vector3) -> Ragdoll:
	var r := Ragdoll.new()
	r._limp = true
	parent.add_child(r)
	r._build(skeleton, velocity, false)
	return r


var _limp := false


func _bone_world(i: int) -> Transform3D:
	return skel.global_transform * skel.get_bone_global_pose(i)


## Modifiers (PoteLife) we switched off: they would keep posing the arms and head on top
## of the bodies (arms stuck along the sides). Switched back on when the doll goes.
var _muted: Array[SkeletonModifier3D] = []


func _exit_tree() -> void:
	for m in _muted:
		if is_instance_valid(m):
			m.active = true
	_muted.clear()


func _build(skeleton: Skeleton3D, velocity: Vector3, apples: bool) -> void:
	skel = skeleton
	# Keep the pose as it was on screen (modifiers included): muting them would otherwise
	# snap the arms back to the clip's, stuck out at 45°.
	var seen := []
	for i in skel.get_bone_count():
		var g := skel.get_bone_global_pose(i)
		var p := skel.get_bone_parent(i)
		seen.append(skel.get_bone_global_pose(p).affine_inverse() * g if p >= 0 else g)
	for m in skel.get_children():
		if m is SkeletonModifier3D and m.active:
			m.active = false
			_muted.append(m)
	for i in skel.get_bone_count():
		var t: Transform3D = seen[i]
		skel.set_bone_pose_position(i, t.origin)
		skel.set_bone_pose_rotation(i, t.basis.get_rotation_quaternion())
		skel.set_bone_pose_scale(i, Vector3.ONE)
	skel.force_update_all_bone_transforms()
	var idx := {}
	for i in skel.get_bone_count():
		idx[skel.get_bone_name(i)] = i
	var up := skel.global_transform.basis.y.normalized()
	var s := skel.global_transform.basis.get_scale().x
	var hip: Vector3 = _bone_world(idx.get("root", 0)).origin
	var torso_i: int = idx.get("torso", 3)
	var head_i: int = idx.get("head", 6)
	var torso_o := _bone_world(torso_i).origin
	var head_o := _bone_world(head_i).origin
	var feet_y := skel.global_position.y
	var leg_len := maxf(0.25, (torso_o - Vector3(torso_o.x, feet_y, torso_o.z)).length() * 0.95)
	var torso_len := maxf(0.2, torso_o.distance_to(head_o))
	var head_size := maxf(0.3, torso_len * 1.4)
	var parts := {
		torso_i: {"shape": "box", "size": Vector3(torso_len * 1.1, torso_len, torso_len * 0.7), "center": (torso_o + head_o) * 0.5, "mass": 3.0},
		head_i: {"shape": "sphere", "size": Vector3.ONE * head_size * 0.5, "center": head_o + up * head_size * 0.45, "mass": 1.5},
	}
	for n in ["leg-left", "leg-right"]:
		if idx.has(n):
			var o := _bone_world(idx[n]).origin
			parts[idx[n]] = {"shape": "capsule", "size": Vector3(leg_len * 0.22, leg_len, 0), "center": o - up * leg_len * 0.5, "mass": 1.0}
	for n in ["arm-left", "arm-right"]:
		if idx.has(n):
			var o := _bone_world(idx[n]).origin
			var side := (o - torso_o)
			side.y = 0.0
			side = side.normalized() * torso_len * 0.15
			parts[idx[n]] = {"shape": "capsule", "size": Vector3(torso_len * 0.18, torso_len * 0.85, 0), "center": o - up * torso_len * 0.4 + side, "mass": 0.6}
	for b in parts:
		var info: Dictionary = parts[b]
		var bw := _bone_world(b)
		var rb := RigidBody3D.new()
		rb.collision_layer = LAYER_RAG
		rb.collision_mask = Geo.LAYER_WORLD
		rb.mass = info.mass
		rb.linear_damp = 0.4
		rb.angular_damp = 1.5
		var pm := PhysicsMaterial.new()
		pm.bounce = 0.15
		pm.friction = 0.9
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		match info.shape:
			"box":
				var sh := BoxShape3D.new()
				sh.size = info.size
				cs.shape = sh
			"sphere":
				var sh := SphereShape3D.new()
				sh.radius = info.size.x
				cs.shape = sh
			"capsule":
				var sh := CapsuleShape3D.new()
				sh.radius = info.size.x
				sh.height = maxf(info.size.y, info.size.x * 2.0 + 0.01)
				cs.shape = sh
		add_child(rb)
		var basis := bw.basis.orthonormalized()
		rb.global_transform = Transform3D(basis, info.center)
		rb.add_child(cs)
		if _limp:
			# The whole body keeps its momentum, the top a touch more than the feet (they
			# catch on the floor): he pitches forward and slides on, no sudden stop.
			var h := clampf((info.center.y - feet_y) / maxf(0.01, head_o.y - feet_y), 0.0, 1.0)
			rb.linear_velocity = velocity * lerpf(0.85, 1.15, h)
			pm.bounce = 0.02
			pm.friction = 0.25
			if b != torso_i and b != head_i:
				rb.angular_damp = 0.3   # limbs flop
		else:
			rb.linear_velocity = velocity + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)) * velocity.length() * 0.25
			rb.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
		bodies[b] = rb
		offsets[b] = rb.global_transform.affine_inverse() * bw
		driver[b] = b
	var root_i: int = idx.get("root", 0)
	driver[root_i] = torso_i
	offsets[root_i] = bodies[torso_i].global_transform.affine_inverse() * _bone_world(root_i)
	var links := {head_i: [torso_i, 50.0, 40.0], idx.get("arm-left", -1): [torso_i, 120.0, 80.0], idx.get("arm-right", -1): [torso_i, 120.0, 80.0], idx.get("leg-left", -1): [torso_i, 75.0, 30.0], idx.get("leg-right", -1): [torso_i, 75.0, 30.0]}
	for child in links:
		if child < 0 or not bodies.has(child):
			continue
		var j := ConeTwistJoint3D.new()
		add_child(j)
		j.global_position = _bone_world(child).origin
		j.node_a = bodies[links[child][0]].get_path()
		j.node_b = bodies[child].get_path()
		j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(links[child][1]))
		j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(links[child][2]))
		j.set_param(ConeTwistJoint3D.PARAM_SOFTNESS, 0.9)
		j.set_param(ConeTwistJoint3D.PARAM_RELAXATION, 0.6)
	if apples:
		_spawn_apples()
		_stars = Node3D.new()
		add_child(_stars)
		for i in 3:
			var st := Geo.sphere(_stars, 0.07, Vector3.ZERO, Geo.std(Color(1, 0.9, 0.2), 0.3, 0.0, Color(1, 0.85, 0.2), 2.0))
			st.name = "S%d" % i


func _spawn_apples() -> void:
	var head := head_body()
	for i in randi_range(2, 4):
		var rb := RigidBody3D.new()
		rb.collision_layer = LAYER_RAG
		rb.collision_mask = Geo.LAYER_WORLD
		rb.mass = 0.2
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 0.15
		cs.shape = sh
		rb.add_child(cs)
		var m := Props.kenney("food/apple", 1.6)
		m.position.y = -0.15
		rb.add_child(m)
		add_child(rb)
		rb.global_position = head.global_position + Vector3(randf_range(-0.3, 0.3), 0.6 + i * 0.15, randf_range(-0.3, 0.3))
		rb.linear_velocity = Vector3(randf_range(-2, 2), randf_range(1, 3), randf_range(-2, 2))
		_apples.append(rb)


func head_body() -> RigidBody3D:
	var best: RigidBody3D = null
	for b in bodies:
		if best == null or bodies[b].global_position.y > best.global_position.y:
			best = bodies[b]
	return best


func center() -> Vector3:
	var c := Vector3.ZERO
	for b in bodies:
		c += bodies[b].global_position
	return c / maxf(1.0, bodies.size())


func push(v: Vector3) -> void:
	for b in bodies:
		bodies[b].linear_velocity += v


func _physics_process(delta: float) -> void:
	if skel == null or not is_instance_valid(skel):
		return
	_t += delta
	if _limp and _t > 0.9 and _t - delta <= 0.9:
		# Slid far enough: the body grips the floor again.
		for b in bodies:
			bodies[b].physics_material_override.friction = 0.9
	if _t > 2.0 and _t - delta <= 2.0:
		# Settle down once the fall is over, so bodies stop twitching on the floor.
		for b in bodies:
			bodies[b].linear_damp = 3.0
			bodies[b].angular_damp = 6.0
	var inv := skel.global_transform.affine_inverse()
	for i in skel.get_bone_count():
		if not driver.has(i):
			continue
		var bw: Transform3D = bodies[driver[i]].global_transform * offsets[i]
		skel.set_bone_global_pose(i, inv * bw)
	if _stars:
		var h := head_body()
		_stars.global_position = h.global_position + Vector3(0, 0.45, 0)
		for k in _stars.get_child_count():
			var a := _t * 4.0 + k * TAU / 3.0
			(_stars.get_child(k) as Node3D).position = Vector3(cos(a) * 0.35, sin(_t * 3.0 + k) * 0.05, sin(a) * 0.35)


func is_resting() -> bool:
	for b in bodies:
		if bodies[b].linear_velocity.length() > 0.5:
			return false
	return true
