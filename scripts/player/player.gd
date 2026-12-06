class_name Player
extends CharacterBody3D

## The boss, seen through his own eyes. Aim with the crosshair and hold [E] to collect,
## repair, clean, unpack, wake people up and kick troublemakers out.

const REACH := 2.8
const EYE := 1.68

var world: World
var avatar: Avatar
var head: Node3D
var camera: Camera3D
var role := "patron"
var input_enabled := true
var focus: Node3D
var focus_action := {}
var hold_t := 0.0
var holding := false
var hands: Hands
var yaw := 0.0
var pitch := 0.0
var _step_t := 0.0
var _bob := 0.0
var _coins: Array = []
## What the boss carries: {}, {"kind": "fut", "drink", "full"} or {"kind": "verres", "verres": n}.
var carry := {}
## Tap index whose lever the boss is pulling, -1 when none.
var _pour_tap := -1
var _carry_view: Node3D
var _carry_key := ""
const MAX_GLASSES := 8


func _ready() -> void:
	collision_layer = Npc.LAYER_CHARS
	collision_mask = Geo.LAYER_WORLD
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 0.32
	sh.height = 1.75
	cs.shape = sh
	cs.position.y = 0.875
	add_child(cs)
	avatar = Avatar.new()
	add_child(avatar)
	avatar.setup("pote-patron")
	avatar.rotation.y = PI
	for mi: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	head = Node3D.new()
	head.position.y = EYE
	add_child(head)
	camera = Camera3D.new()
	camera.fov = Settings.fov
	camera.near = 0.05
	camera.far = 250.0
	head.add_child(camera)
	camera.current = true
	_carry_view = Node3D.new()
	camera.add_child(_carry_view)
	hands = Hands.new()
	camera.add_child(hands)


func level() -> int:
	return clampi(int(floor((global_position.y + 0.8) / Structure.LEVEL_H)), 0, 2)


func look_at_point(p: Vector3) -> void:
	var d := p - (global_position + Vector3(0, EYE, 0))
	yaw = atan2(-d.x, -d.z)
	pitch = atan2(d.y, Vector2(d.x, d.z).length())
	_apply_look()


func _apply_look() -> void:
	pitch = clampf(pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
	rotation.y = yaw
	head.rotation.x = pitch


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and input_enabled:
		var m := event as InputEventMouseMotion
		var s := Settings.sensitivity * 0.01
		yaw -= m.relative.x * s
		pitch -= m.relative.y * s
		_apply_look()


func aim_origin() -> Vector3:
	return camera.global_position


func aim_dir() -> Vector3:
	return -camera.global_transform.basis.z


func _physics_process(delta: float) -> void:
	var dir := Vector3.ZERO
	var can_move := input_enabled and not (world.hud and world.hud.blocks_movement())
	if can_move:
		var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		dir = (transform.basis * Vector3(iv.x, 0, iv.y))
		dir.y = 0.0
		dir = dir.normalized() * minf(iv.length(), 1.0)
	var spd := 6.0 if Input.is_action_pressed("sprint") else 3.9
	if holding:
		spd *= 0.35
	if carry.get("kind", "") == "fut":
		spd *= 0.6
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if is_on_floor():
		velocity.y = -1.0
		if can_move and Input.is_action_just_pressed("jump"):
			velocity.y = 5.2
	else:
		velocity.y -= 16.0 * delta
	move_and_slide()
	if global_position.y < -5.0:
		global_position = Vector3(World.DOOR_X, 0.5, 9.0)
	var flat := Vector2(velocity.x, velocity.z).length()
	if flat > 0.3 and is_on_floor():
		_bob += delta * flat * 2.2
		_step_t -= delta * flat
		if _step_t <= 0.0:
			_step_t = 1.7
			Sfx.step("concrete", flat > 5.0)
	else:
		_bob = lerpf(_bob, roundf(_bob / PI) * PI, minf(1.0, delta * 6.0))
	head.position.y = EYE + sin(_bob * 2.0) * 0.035
	head.position.x = cos(_bob) * 0.02
	avatar.locomote(flat)
	_update_focus()
	_update_hold(delta, can_move)
	_update_coins(delta)
	_update_carry_view(delta)
	_update_hands(delta, can_move, flat)


# ---------------------------------------------------------------- aiming

func _target_pos(n: Node3D, a: Dictionary) -> Vector3:
	if a.has("pos"):
		return a.pos + Vector3(0, 1.3, 0)
	if n is DirtyGlass or n is BarPoint:
		return n.hold_pos()
	if n is Npc:
		return (n as Npc).hold_pos() + Vector3(0, 0.2 if (n as Npc).ko else 1.2, 0)
	if n is Placeable:
		return n.global_position + Vector3(0, minf((n as Placeable).height, 1.6) * 0.6, 0)
	if n is Parcel:
		return n.global_position + Vector3(0, 0.5, 0)
	if n is Mess:
		return n.global_position + Vector3(0, 0.05, 0)
	return n.global_position + Vector3(0, 1.3, 0)


func _ray_hit(mask := Geo.LAYER_WORLD | Npc.LAYER_CHARS | Ragdoll.LAYER_RAG) -> Dictionary:
	var o := aim_origin()
	var q := PhysicsRayQueryParameters3D.create(o, o + aim_dir() * REACH * 1.4, mask)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _update_focus() -> void:
	if holding and focus and is_instance_valid(focus):
		return
	var o := aim_origin()
	var fwd := aim_dir()
	# Levers, kegs and sink sit on/in the counter: aiming close to one wins over the till.
	var best_tap: Node3D = null
	var best_ang := INF
	for t in get_tree().get_nodes_in_group("bar_point") + get_tree().get_nodes_in_group("dirty_glass"):
		var to: Vector3 = t.hold_pos() - o
		var d := to.length()
		if d > REACH:
			continue
		var ang := fwd.angle_to(to)
		var tol := 0.07 + 0.03 / maxf(d, 0.4) if t is DirtyGlass else 0.12 + 0.05 / maxf(d, 0.4)
		if ang < tol and ang < best_ang and not t.hold_action(self).is_empty():
			best_ang = ang
			best_tap = t
	if best_tap:
		focus = best_tap
		focus_action = best_tap.hold_action(self)
		return
	var hit := _ray_hit()
	var wall := _ray_hit(Geo.LAYER_WORLD)
	var hit_dist: float = o.distance_to(wall.position) if wall else INF
	# Direct hit on a machine body or a person wins.
	if hit and hit.collider:
		var c: Object = hit.collider
		var cand: Node = null
		if c.has_meta("placeable"):
			cand = c.get_meta("placeable")
		elif c is Npc:
			cand = c
		elif c is RigidBody3D and (c as Node).get_parent() is Ragdoll:
			for n in get_tree().get_nodes_in_group("npc"):
				if n is Npc and n.ragdoll == (c as Node).get_parent():
					cand = n
		if cand and hit_dist < REACH + 0.3:
			var a: Dictionary = cand.hold_action(self)
			if not a.is_empty():
				focus = cand
				focus_action = a
				return
	var best: Node3D = null
	var best_a := {}
	var best_s := INF
	for n in get_tree().get_nodes_in_group("holdable"):
		if not n.is_inside_tree() or not n.is_visible_in_tree():
			continue
		var a: Dictionary = n.hold_action(self)
		# A client's card only shows when you look right at him, never over a machine.
		if a.is_empty() or a.job == "info":
			continue
		var p := _target_pos(n, a)
		var to := p - o
		var d := to.length()
		var reach := REACH
		if n is Placeable:
			reach += maxf((n as Placeable).size.x, (n as Placeable).size.y) * 0.5
		if d > reach or d > hit_dist + 0.8:
			continue
		var ang := fwd.angle_to(to)
		var tol := 0.3 if n is Mess else 0.22
		if n is Placeable:
			tol = 0.4
		if ang > tol + 0.25 / maxf(d, 0.5):
			continue
		var score := ang + d * 0.05
		if score < best_s:
			best_s = score
			best = n
			best_a = a
	# A box of tiles or wallpaper in his arms: the floor or the wall he aims at (Chantier).
	if best == null and carry_kind() in ["carrelage", "papier"] and world.chantier.aim(self):
		var ca: Dictionary = world.chantier.hold_action(self)
		if not ca.is_empty():
			focus = world.chantier
			focus_action = ca
			return
	elif world.chantier:
		world.chantier.hide_aim()
	focus = best
	focus_action = best_a


## One press of [E] does the thing. Quick actions happen at once; longer chores (cleaning,
## repairing, washing up) then carry on by themselves while you stay close, and a second
## press stops them. Only a tap lever is held, like the real one: let go and it springs back.
func _update_hold(delta: float, can_move: bool) -> void:
	var down := can_move and Input.is_action_pressed("interact")
	var press := can_move and Input.is_action_just_pressed("interact")
	if _pour_tap >= 0:
		var bp := focus as BarPoint
		if not down or bp == null or not is_instance_valid(bp) or bp.index != _pour_tap or bp.kind != "tap":
			_end_pour()
			return
		holding = true
		bp.bar.pour(bp.index, delta, self)
		return
	if holding:
		if focus == null or not is_instance_valid(focus) or not focus.is_inside_tree() or press:
			_cancel_hold()
			return
		if global_position.distance_to(_target_pos(focus, focus_action)) > REACH + 2.5:
			_cancel_hold()
			return
		var a: Dictionary = focus.hold_action(self)
		if a.is_empty() or a.job != focus_action.get("job", ""):
			_cancel_hold()
			return
		hold_t += delta
		_work_sound(a.job, delta)
		if hold_t >= float(a.time):
			_complete(a)
		return
	# Laying a floor: keep [E] down and sweep the floor, a square metre after the other.
	if down and not press and focus != null and focus == world.chantier and carry_kind() == "carrelage":
		press = true
	if not press or focus == null or not is_instance_valid(focus) or not focus.is_inside_tree():
		return
	var act: Dictionary = focus.hold_action(self)
	if act.is_empty() or act.job in ["hint", "info"]:
		return
	if act.job == "pour":
		_pour_tap = (focus as BarPoint).index
		holding = true
		(focus as BarPoint).bar.pour(_pour_tap, delta, self)
		return
	focus_action = act
	holding = true
	hold_t = 0.0
	if focus.has_method("hold_begin"):
		focus.hold_begin(self)
	if float(act.time) <= 0.5 or act.job in INSTANT:
		_complete(act)


## Jobs done in one go (picking up, handing over, flipping the sign...).
const INSTANT := ["glass", "give", "sign", "play", "duel", "parcel", "keg_in", "keg_out", "jeter", "cash", "take_glass", "trouble", "wake", "serve"]


func _complete(a: Dictionary) -> void:
	var f := focus
	holding = false
	hold_t = 0.0
	f.hold_done(self, a)
	_after_done(a)
	focus = null


func _end_pour() -> void:
	var bp := focus as BarPoint
	if bp and is_instance_valid(bp):
		bp.bar.release(_pour_tap, self)
	else:
		var bar := Bar.of(world)
		if bar:
			bar.release(_pour_tap, self)
	_pour_tap = -1
	holding = false


func _work_sound(job: String, delta: float) -> void:
	match job:
		"clean":
			if randf() < delta * 6.0:
				Sfx.play("slide", randf_range(1.4, 1.9), -12.0)
		"repair":
			if randf() < delta * 7.0:
				Sfx.play("click", randf_range(0.6, 1.3), -6.0)


func _after_done(a: Dictionary) -> void:
	if a.job == "give" and Game.tutorial_step == 3:
		Game.tutorial_step = 4
	elif a.job in ["wash", "clean"] and Game.tutorial_step == 4:
		Game.tutorial_step = 5


func _cancel_hold() -> void:
	if _pour_tap >= 0:
		_end_pour()
		return
	if holding and focus and is_instance_valid(focus) and focus.has_method("hold_cancel"):
		focus.hold_cancel(self)
	holding = false
	hold_t = 0.0


func hold_ratio() -> float:
	if not holding or focus_action.is_empty():
		return 0.0
	if _pour_tap >= 0 or focus_action.get("job", "") == "pour":
		return 0.0
	return clampf(hold_t / float(focus_action.time), 0.0, 1.0)


# ---------------------------------------------------------------- carrying

func carry_kind() -> String:
	return carry.get("kind", "")


## Picks up a dirty glass. Returns false when the hands are full.
func take_dirty_glass() -> bool:
	if carry_kind() == "fut":
		return false
	var n := int(carry.get("verres", 0))
	if n >= MAX_GLASSES:
		return false
	carry = {"kind": "verres", "verres": n + 1}
	return true


## Keg on the shoulder or a stack of dirty glasses, bottom of the view, like any held item.
func _update_carry_view(delta: float) -> void:
	var key := "%s:%s:%s:%s:%s:%s:%s:%s" % [carry_kind(), carry.get("drink", ""), carry.get("verres", carry.get("full", "")), carry.get("fill", ""), carry.get("items", ""), carry.get("entame", ""), carry.get("fin", ""), carry.get("left", "")]
	if key != _carry_key:
		_carry_key = key
		var kind := carry_kind()
		var was := _carry_was
		_carry_was = kind
		for c in _carry_view.get_children():
			if kind == "" and was != "":
				_throw_off(c, was)
			else:
				c.queue_free()
		match kind:
			"fut":
				var k := Props.blend("bar/fut")
				k.position = Vector3(0.0, -0.62, -0.62)
				k.rotation = Vector3(0.35, 0.4, 0.0)
				_carry_view.add_child(k)
				if not carry.get("full", true):
					# An empty keg is light: carried higher, on one hand.
					k.position = Vector3(0.12, -0.5, -0.6)
			"verre":
				var g := Glass.make(true)
				g.position = Vector3(0.19, -0.27, -0.6)
				g.rotation.y = 0.4
				if str(carry.get("drink", "")) != "":
					g.set_drink(carry.drink)
					g.set_fill(float(carry.get("fill", 0.9)))
				_carry_view.add_child(g)
			"canette":
				var cn := Chope.make_can(_carry_view)
				cn.rb.freeze = true
				cn.rb.collision_layer = 0
				cn.rb.collision_mask = 0
				cn.set_drink(str(carry.drink))
				cn.rb.position = Vector3(0.24, -0.36, -0.7)
				cn.rb.rotation.y = 0.4
			"packs":
				var all: Array = []
				for d: String in carry.get("items", {}):
					for i in int(carry.items[d]):
						all.append(d)
				# The opened pack on top (Bar._unpack_tick: the last beer's when none is).
				var ent: Dictionary = carry.get("entame", {})
				if not ent.is_empty() and all.has(ent.drink):
					all.erase(ent.drink)
					all.append(ent.drink)
				_top_pack = null
				for k in all.size():
					# Stacked low on the right: the boss still sees where he goes. The top
					# one has its cans in it: it opens at the fridge (_open_top_pack).
					var top: bool = k == all.size() - 1
					var m := Supermarche.pack_model(all[k], top)
					m.position = Vector3(0.42, -1.05 + k * 0.35, -1.0)
					m.rotation.y = -0.3 + 0.06 * (k % 2)
					_carry_view.add_child(m)
					if top:
						_top_pack = m
						if not ent.is_empty():
							var inside := m.get_node("Canettes")
							for ci in Catalog.PACK - int(ent.left):
								inside.get_child(ci).visible = false
			"carrelage":
				# A box of tiles, a sample tile on top.
				var it := Catalog.item("carton:" + str(carry.fin))
				var bx := Node3D.new()
				bx.position = Vector3(0.36, -0.62, -0.85)
				bx.rotation.y = -0.25
				Geo.box(bx, Vector3(0.5, 0.26, 0.4), Vector3(0, 0.13, 0), Geo.std(Color(0.72, 0.55, 0.36)))
				Geo.box(bx, Vector3(0.34, 0.03, 0.26), Vector3(0, 0.275, 0), Geo.std(it.color, 0.5))
				Geo.box(bx, Vector3(0.1, 0.262, 0.402), Vector3(0, 0.13, 0), Geo.std(Color(0.85, 0.75, 0.5)))
				_carry_view.add_child(bx)
			"papier":
				# Rolls of wallpaper under his arm.
				var it := Catalog.item("rouleau:" + str(carry.fin))
				var rl := Node3D.new()
				rl.position = Vector3(0.34, -0.5, -0.75)
				rl.rotation = Vector3(0.0, -0.35, 0.0)
				var rolls := clampi(int(ceil(float(carry.get("left", 1)) * World.CELL / Catalog.ROLL_M)), 1, 4)
				for i in rolls:
					var cy := Geo.cyl(rl, 0.07, 0.55, Vector3((i % 2) * 0.15 - 0.07, (i / 2) * 0.14, 0), Geo.std(it.color, 0.7), Vector3(0, 0, PI / 2))
					cy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_carry_view.add_child(rl)
			"verres":
				for i in int(carry.verres):
					var g := Glass.make(false)
					g.set_dirty()
					g.position = Vector3(0.22 + (i % 2) * 0.09, -0.34 + (i / 2) * 0.03, -0.5 - (i / 2) * 0.05)
					_carry_view.add_child(g)
		for mi: MeshInstance3D in _carry_view.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind != "" and was == "":
			_fly_in_from(_take_from if _take_from is Vector3 else _handoff_pos())
		_take_from = null
		_land_to = null
	_open_top_pack(delta)
	var sway := Vector3(sin(_bob) * 0.012, absf(cos(_bob)) * -0.015, 0.0)
	_carry_base = _carry_base.lerp(sway, minf(1.0, delta * 8.0))
	_carry_view.position = _carry_base
	_fly_carry(delta)


# ---------------------------------------------------------------- take / put down

## Whatever he takes flies from where it was into his hands, and whatever he puts down flies
## from his hands to where it goes (the thing he aims at), for every carry kind.
const FLY_TIME := 0.28
var _carry_was := ""
var _carry_base := Vector3.ZERO
var _fly_in := 0.0
var _fly_off := Vector3.ZERO
var _fly_rot := 0.0
var _fly_anchor := Vector3.ZERO
var _fly_src := Vector3.ZERO      # where it comes from, in the world (he may turn meanwhile)
var _flying_off: Array = []     # [node, from Transform3D, to Vector3, t, spin]
var _last_focus_pos := Vector3.ZERO
var _last_focus_t := -10.0
var _land_to: Node3D = null       # where what he puts down really goes (land_on)
var _land_reveal := Callable()
var _take_from = null             # where what he takes really comes from (take_from)


## What he just put down is `n` (a can on the fridge shelf, the glass in a client's hand…):
## the very thing in his hands flies there and becomes it. `n` stays hidden until it lands,
## then `reveal` shows it (default: n.visible = true). Call it right after emptying carry.
func land_on(n: Node3D, reveal := Callable()) -> void:
	if n == null or not is_instance_valid(n):
		return
	_land_to = n
	_land_reveal = reveal
	n.visible = false


## What he just took was at `p` (the can's place on the shelf…): it flies from there.
func take_from(p: Vector3) -> void:
	_take_from = p


## Where the thing he takes comes from, or goes to: what he aims at (or aimed at a moment
## ago), else just in front of him.
func _handoff_pos() -> Vector3:
	var f: Node = focus
	if f and is_instance_valid(f) and f is Node3D:
		return _anchor_of(f as Node3D)
	if Time.get_ticks_msec() / 1000.0 - _last_focus_t < 0.6:
		return _last_focus_pos
	return camera.global_position + aim_dir() * 1.1 - camera.global_basis.y * 0.25


static func _anchor_of(n: Node3D) -> Vector3:
	if n.has_method("hold_pos"):
		return n.hold_pos()
	return n.global_position + Vector3(0, 1.0, 0)


func _fly_in_from(from: Vector3) -> void:
	var anchor := Vector3(0.25, -0.4, -0.7)
	if _carry_view.get_child_count() > 0:
		var c := _carry_view.get_child(0)
		if c is Node3D:
			anchor = (c as Node3D).position
		elif c.get_child_count() > 0 and c.get_child(0) is Node3D:
			anchor = (c.get_child(0) as Node3D).position
	_fly_anchor = anchor
	_fly_src = from
	_fly_in = 1.0
	_fly_rot = randf_range(-0.6, 0.6)


## The things he just put down leave his view for the world, then fly where they go.
func _throw_off(c: Node, kind: String) -> void:
	if not (c is Node3D):
		c.queue_free()
		return
	var n := c as Node3D
	var tr := n.global_transform
	_carry_view.remove_child(n)
	world.add_child(n)
	n.global_transform = tr
	if _land_to and is_instance_valid(_land_to):
		# The real destination: it lands exactly on the thing it becomes.
		var off := Transform3D.IDENTITY
		var vis := n.get_node_or_null("Canette") as Node3D
		if vis and _land_to.get_node_or_null("Canette") == null:
			off = vis.transform.affine_inverse()
		_flying_off.append([n, tr, Vector3.ZERO, 0.0, 0.0, false, _land_to, off, _land_reveal])
		_land_to = null
		_land_reveal = Callable()
		return
	var to := _handoff_pos()
	if kind == "packs":
		# The empty cartons go on the floor at his feet, folded away.
		to = global_position + aim_dir() * Vector3(1, 0, 1) * 0.6 + Vector3(0, 0.1, 0)
	_flying_off.append([n, tr, to, 0.0, randf_range(-1.0, 1.0), kind == "packs", null, Transform3D.IDENTITY, Callable()])


func _fly_carry(delta: float) -> void:
	if focus and is_instance_valid(focus) and focus is Node3D:
		_last_focus_pos = _anchor_of(focus as Node3D)
		_last_focus_t = Time.get_ticks_msec() / 1000.0
	if _fly_in > 0.0:
		_fly_in = maxf(0.0, _fly_in - delta / FLY_TIME)
		var e := _fly_in * _fly_in * (3.0 - 2.0 * _fly_in)
		var arc := Vector3(0, sin(e * PI) * 0.12, 0)
		_fly_off = camera.to_local(_fly_src) - _fly_anchor
		# Not from behind his head: it comes from in front at worst.
		_fly_off.z = minf(_fly_off.z, 0.0)
		# Turning about the thing itself, not about the camera (it starts right where it was).
		var rot := Basis(Vector3.BACK, _fly_rot * e)
		_carry_view.position += _fly_off * e + arc + _fly_anchor - rot * _fly_anchor
		_carry_view.rotation = Vector3(0, 0, _fly_rot * e)
	elif _carry_view.rotation != Vector3.ZERO:
		_carry_view.rotation = Vector3.ZERO
	for k in range(_flying_off.size() - 1, -1, -1):
		var f: Array = _flying_off[k]
		var n: Node3D = f[0]
		if not is_instance_valid(n):
			_flying_off.remove_at(k)
			continue
		f[3] = float(f[3]) + delta / (FLY_TIME * (1.6 if f[5] else 1.0))
		var t: float = minf(1.0, f[3])
		var e := t * t * (3.0 - 2.0 * t)
		var from: Transform3D = f[1]
		var dest = f[6]
		if dest != null:
			if not is_instance_valid(dest):
				n.queue_free()
				_flying_off.remove_at(k)
				continue
			# Onto the real thing, its place and its turn: then it is that thing.
			var goal: Transform3D = (dest as Node3D).global_transform * (f[7] as Transform3D)
			var q := from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), e)
			var sc := from.basis.get_scale().lerp(goal.basis.get_scale(), e)
			var pos := from.origin.lerp(goal.origin, e) + Vector3(0, sin(e * PI) * 0.15, 0)
			n.global_transform = Transform3D(Basis(q).scaled(sc), pos)
			if t >= 1.0:
				n.queue_free()
				_flying_off.remove_at(k)
				var rv: Callable = f[8]
				if rv.is_valid():
					rv.call()
				else:
					(dest as Node3D).visible = true
			continue
		var to: Vector3 = f[2]
		var at := from.origin.lerp(to, e) + Vector3(0, sin(e * PI) * (0.35 if f[5] else 0.18), 0)
		n.global_transform = Transform3D(from.basis.rotated(Vector3.UP, float(f[4]) * e), at)
		if t > 0.6:
			n.scale = Vector3.ONE * clampf(1.0 - (t - 0.6) / 0.4, 0.05, 1.0)
		if t >= 1.0:
			n.queue_free()
			_flying_off.remove_at(k)


var _top_pack: Node3D
var _pack_open := 0.0


## Aiming at the fridge with packs: the top one opens, its cans ready to go in.
func _open_top_pack(delta: float) -> void:
	if not is_instance_valid(_top_pack):
		_pack_open = 0.0
		return
	var want := 1.0 if (focus is BarPoint and (focus as BarPoint).kind == "glaciere") or carry.has("entame") else 0.0
	_pack_open = move_toward(_pack_open, want, delta * 3.0)
	Supermarche.open_pack(_top_pack, _pack_open)


## Can k of the opened pack in his arms, where it stands (the cans leave it in order).
func pack_can_pos(k: int) -> Vector3:
	if is_instance_valid(_top_pack):
		var inside := _top_pack.get_node_or_null("Canettes")
		if inside and k < inside.get_child_count():
			return (inside.get_child(k) as Node3D).global_position
	return pack_mouth()


## Where the cans leave from when he puts packs in the fridge: the top pack in his arms.
func pack_mouth() -> Vector3:
	if is_instance_valid(_top_pack):
		return _top_pack.global_position + Vector3(0, Supermarche.PACK_SIZE.y, 0)
	return camera.global_position + aim_dir() * 0.6 - camera.global_basis.y * 0.3


## His fists: [clic gauche] punches when his hands are free (Npc.punched for whoever the
## fist meets).
func _update_hands(delta: float, can_move: bool, speed: float) -> void:
	if can_move and not holding and carry_kind() == "" and Input.is_action_just_pressed("click"):
		if hands.punch():
			Sfx.play("flutter", randf_range(1.4, 1.7), -14.0)
	if hands.update(delta, carry_kind(), clampf(speed / 6.0, 0.0, 1.0)):
		_punch_lands()


const PUNCH_REACH := 1.25


func _punch_lands() -> void:
	var fist := camera.global_position + aim_dir() * PUNCH_REACH
	var best: Npc = null
	var best_d := 0.75
	for n in get_tree().get_nodes_in_group("npc"):
		if not (n is Npc) or n.ko or n.thrown:
			continue
		var p: Vector3 = n.global_position
		var d := Geometry3D.get_closest_point_to_segment(fist, p + Vector3(0, 0.4, 0), p + Vector3(0, 2.1, 0)).distance_to(fist)
		if d < best_d and camera.global_position.distance_to(p + Vector3(0, 1.3, 0)) < 2.6:
			best_d = d
			best = n
	if best == null:
		return
	var dir := aim_dir()
	dir.y = 0.0
	best.punched(fist, dir.normalized())


## Coins fly from a cash box into the boss's pocket with rising marimba notes.
func collect_fx(from: Vector3, amount: int) -> void:
	var n := clampi(3 + amount / 4, 3, 18)
	for i in n:
		var c := Geo.cyl(world, 0.05, 0.015, from + Vector3(randf_range(-0.2, 0.2), randf_range(0, 0.3), randf_range(-0.2, 0.2)), Geo.std(Color(1.0, 0.8, 0.25), 0.25, 0.9, Color(1, 0.7, 0.2), 0.4))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_coins.append({"node": c, "t": -i * 0.035, "from": c.global_position, "note": mini(i, 9), "mid": from + Vector3(randf_range(-0.6, 0.6), 0.8 + randf() * 0.6, randf_range(-0.6, 0.6))})


func _update_coins(delta: float) -> void:
	var keep := []
	var to := camera.global_position + aim_dir() * 0.35 - camera.global_transform.basis.y * 0.25
	for c in _coins:
		var prev: float = c.t
		c.t += delta * 2.4
		var node: Node3D = c.node
		if c.t >= 0.0 and prev < 0.0:
			Sfx.note(c.note, -8.0)
		var t := clampf(c.t, 0.0, 1.0)
		var a: Vector3 = (c.from as Vector3).lerp(c.mid, t)
		var b: Vector3 = (c.mid as Vector3).lerp(to, t)
		node.global_position = a.lerp(b, t)
		node.rotation.x += delta * 12.0
		if c.t >= 1.0:
			node.queue_free()
		else:
			keep.append(c)
	_coins = keep
