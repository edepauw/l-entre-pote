class_name Npc
extends CharacterBody3D

## A person in the hangar: client, troublemaker or staff (see Staff).
## Walks with the navmesh, uses attractions, gets knocked out like a sack of laundry.

const LAYER_CHARS := 4

var world: World
var avatar: Avatar
var agent: NavigationAgent3D
var role := "client"
var display_name := ""
var is_trouble := false
var revealed := false
var state := "arrive"
var target: Placeable
var slot := -1
var timer := 0.0
var sat := 50.0
var visits := 0
var max_visits := 3
var waits := 0
var speed := 2.3
var ko := false
var thrown := false
var grabbed := false
var ragdoll: Ragdoll
var ko_timer := 0.0
var victim: Npc
var act := ""
var trouble_cd := 0.0
var _bubble: Label3D
var _bubble_t := 0.0
var _stuck := 0.0
var _last_pos := Vector3.ZERO
var _dest := Vector3.ZERO
var _has_dest := false
var _look := Vector3.ZERO


func setup(w: World, model: String, nm: String, trouble := false) -> void:
	world = w
	display_name = nm
	is_trouble = trouble
	collision_layer = LAYER_CHARS
	collision_mask = Geo.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 0.3
	sh.height = 1.7
	cs.shape = sh
	cs.position.y = 0.85
	add_child(cs)
	avatar = Avatar.new()
	add_child(avatar)
	avatar.setup(model, nm, Color(1, 1, 1))
	avatar.tag.font_size = 30
	avatar.tag.visibility_range_end = 11.0
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.45
	agent.target_desired_distance = 0.35
	agent.radius = 0.35
	agent.height = 1.8
	agent.path_max_distance = 3.0
	add_child(agent)
	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.no_depth_test = true
	_bubble.font_size = 34
	_bubble.outline_size = 10
	_bubble.pixel_size = 0.005
	_bubble.position.y = 2.6
	_bubble.modulate = Color(1, 1, 1)
	_bubble.visible = false
	_bubble.width = 420
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_bubble)
	max_visits = randi_range(2, 4)
	speed = randf_range(2.0, 2.6)
	trouble_cd = randf_range(10.0, 22.0)
	add_to_group("npc")
	add_to_group("holdable")


func level() -> int:
	return clampi(int(floor((global_position.y + 0.8) / Structure.LEVEL_H)), 0, 2)


func say(text: String, col := Color(1, 1, 1), dur := 2.8) -> void:
	_bubble.text = text
	_bubble.modulate = col
	_bubble.visible = true
	_bubble_t = dur


func go_to(p: Vector3) -> void:
	_dest = p
	_has_dest = true
	agent.target_position = p
	_stuck = 0.0


func arrived() -> bool:
	if not _has_dest:
		return true
	var flat := Vector2(global_position.x - _dest.x, global_position.z - _dest.z).length()
	return flat < 0.45 and absf(global_position.y - _dest.y) < 1.2


func _physics_process(delta: float) -> void:
	if world == null:
		return
	if _bubble_t > 0.0:
		_bubble_t -= delta
		if _bubble_t <= 0.0:
			_bubble.visible = false
	if ko or thrown:
		_ko_tick(delta)
		return
	if grabbed:
		velocity = Vector3.ZERO
		avatar.locomote(0.0)
		return
	_think(delta)
	var v := Vector3.ZERO
	if _has_dest and not arrived():
		var next := agent.get_next_path_position()
		var d := next - global_position
		d.y = 0.0
		if d.length() < 0.05:
			d = _dest - global_position
			d.y = 0.0
		if d.length() > 0.01:
			v = d.normalized() * speed
	else:
		_has_dest = false
	velocity.x = v.x
	velocity.z = v.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 18.0 * delta
	move_and_slide()
	var flat_v := Vector2(velocity.x, velocity.z)
	if flat_v.length() > 0.2:
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(velocity.x, velocity.z), minf(1.0, delta * 10.0))
		avatar.locomote(flat_v.length())
		if global_position.distance_to(_last_pos) < delta * 0.4:
			_stuck += delta
		else:
			_stuck = maxf(0.0, _stuck - delta)
		if _stuck > 3.0:
			_stuck = 0.0
			global_position += Vector3(randf_range(-0.4, 0.4), 0.1, randf_range(-0.4, 0.4))
			agent.target_position = _dest
	elif _look != Vector3.ZERO:
		var to := _look - global_position
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 8.0))
	_last_pos = global_position


# ---------------------------------------------------------------- client brain

func _think(delta: float) -> void:
	timer -= delta
	match state:
		"arrive":
			if not _has_dest:
				go_to(world.entry_point())
			elif arrived():
				state = "choose"
		"choose":
			_choose()
		"go":
			if target == null or not is_instance_valid(target) or target.broken:
				_drop_target("cassé" if target and is_instance_valid(target) else "")
				return
			if arrived():
				state = "use"
				var sw := target.slot_world(slot)
				_look = sw[1]
				timer = float(target.data.use_time) * randf_range(0.8, 1.2)
				var anim: String = target.data.get("anim", "idle")
				avatar.play(anim)
				avatar.set_process(false)
			elif timer < 0.0:
				_drop_target("")
		"use":
			if target == null or not is_instance_valid(target) or target.broken:
				_drop_target("cassé")
				return
			avatar.play(target.data.get("anim", "idle"))
			if timer <= 0.0:
				_finish_use()
		"wander":
			if arrived() and timer <= 0.0:
				state = "choose"
		"leave":
			if not _has_dest:
				go_to(world.exit_point())
			elif arrived():
				_depart()
		"trouble":
			_trouble_tick(delta)
	if is_trouble and state in ["choose", "wander", "use", "go"] and Game.is_open:
		trouble_cd -= delta
		if trouble_cd <= 0.0:
			_start_trouble()
	if not Game.is_open and state in ["choose", "wander"]:
		_leave()


func _choose() -> void:
	if visits >= max_visits:
		_leave()
		return
	var best: Placeable = null
	var best_w := 0.0
	for p: Placeable in world.attractions():
		var i := p.free_slot()
		if i < 0:
			continue
		var d := global_position.distance_to(p.global_position)
		var w := float(p.data.get("fun", 1.0)) * randf_range(0.6, 1.4) / (1.0 + d / 12.0)
		if visits == 0 and p.id == "comptoir":
			w *= 3.0
		if p.is_full():
			w *= 0.5
		if w > best_w:
			best_w = w
			best = p
	if best == null:
		waits += 1
		if waits > 3:
			_grumble("attente")
			sat -= 8.0
			_leave()
			return
		if randf() < 0.4:
			_grumble("attente")
		state = "wander"
		timer = randf_range(3.0, 6.0)
		go_to(world.wander_point(global_position))
		return
	target = best
	slot = best.free_slot()
	best.reserve(slot, self)
	var sw := best.slot_world(slot)
	go_to(sw[0])
	state = "go"
	timer = 40.0


func _drop_target(reason: String) -> void:
	if target and is_instance_valid(target):
		target.release(self)
	target = null
	slot = -1
	avatar.set_process(true)
	_look = Vector3.ZERO
	if reason != "":
		_grumble(reason)
		sat -= 10.0
	state = "choose"


func _finish_use() -> void:
	var p := target
	var res := p.use_done(2.5 if is_trouble else 1.0)
	visits += 1
	var mood := clampf(1.0 + world.mood_at(global_position) * 0.12, 0.4, 1.8)
	if res == "ok":
		sat += float(p.data.get("fun", 1.0)) * 9.0 * mood
		Game.add_reputation(0.25 * mood)
		if randf() < 0.18:
			say(Catalog.HAPPY_LINES[randi() % Catalog.HAPPY_LINES.size()], UiTheme.GOOD)
	else:
		_grumble(res)
		sat -= 8.0
	if randf() < float(p.data.get("mess", 0.2)) * world.trash_factor(global_position):
		var kinds: Array = p.data.get("messes", ["flaque"])
		world.spawn_mess(kinds[randi() % kinds.size()], global_position + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)))
	if mood < 0.8 and randf() < 0.3:
		_grumble("sale")
	_drop_target("")


func _grumble(reason: String) -> void:
	var lines: Array = Catalog.GRUMBLE_LINES.get(reason, [])
	if lines.size() > 0:
		say(lines[randi() % lines.size()], Color(1, 0.75, 0.55))


func _leave() -> void:
	if target and is_instance_valid(target):
		target.release(self)
	target = null
	avatar.set_process(true)
	_look = Vector3.ZERO
	state = "leave"
	_has_dest = false


func _depart() -> void:
	if not is_trouble:
		Game.add_reputation(clampf((sat - 45.0) / 12.0, -3.0, 4.0))
		if sat >= 60.0:
			Game.tonight.happy += 1
		elif sat < 40.0:
			Game.tonight.angry += 1
	queue_free()


func flee() -> void:
	if ko or thrown or is_trouble or role != "client":
		return
	sat -= 15.0
	_grumble("bagarre")
	speed = 4.2
	_leave()


# ---------------------------------------------------------------- troublemakers

func _start_trouble() -> void:
	trouble_cd = randf_range(12.0, 20.0)
	var acts := ["secoue", "bouteille", "coup"]
	if world.has_item("billard"):
		acts.append("coup")
	act = acts[randi() % acts.size()]
	victim = null
	target_release()
	if act == "secoue":
		var machines := world.attractions().filter(func(p: Placeable) -> bool: return not p.broken and p.id != "comptoir")
		if machines.is_empty():
			act = "bouteille"
		else:
			target = machines[randi() % machines.size()]
			go_to(target.global_position + (global_position - target.global_position).normalized() * (maxf(target.size.x, target.size.y) * 0.5 + 0.6))
	if act in ["bouteille", "coup"]:
		victim = world.random_client(global_position, self)
		if victim == null:
			trouble_cd = 5.0
			return
	state = "trouble"
	timer = 20.0
	_reveal()


func target_release() -> void:
	if target and is_instance_valid(target):
		target.release(self)
	target = null
	avatar.set_process(true)
	_look = Vector3.ZERO


func _reveal() -> void:
	if revealed:
		return
	revealed = true
	avatar.tag.modulate = UiTheme.BAD
	avatar.tag.text = "⚠ " + display_name
	avatar.tag.visibility_range_end = 40.0
	say(Catalog.TROUBLE_LINES[randi() % Catalog.TROUBLE_LINES.size()], UiTheme.BAD)
	world.trouble_started(self)


func _trouble_tick(_delta: float) -> void:
	if timer <= 0.0:
		state = "choose"
		return
	match act:
		"secoue":
			if target == null or not is_instance_valid(target):
				state = "choose"
				return
			if arrived():
				_look = target.global_position
				avatar.play("interact-right")
				if randf() < 0.05:
					target.add_wear(randf_range(4.0, 9.0))
					Sfx.play_at("thud", target.global_position, randf_range(0.7, 1.2), -4.0)
					if randf() < 0.3:
						say(["Marche, saleté !", "Donne-moi mes sous !", "Tilt !"][randi() % 3], UiTheme.BAD, 1.5)
				if target.broken:
					say("Oups.", UiTheme.BAD)
					target = null
					state = "choose"
		"bouteille":
			if victim == null or not is_instance_valid(victim) or victim.ko:
				state = "choose"
				return
			var d := global_position.distance_to(victim.global_position)
			if d > 7.0:
				go_to(victim.global_position)
			else:
				_has_dest = false
				_look = victim.global_position
				avatar.gesture("holding-right-shoot", 0.6)
				world.throw_bottle(self, victim)
				say("Tiens, attrape !", UiTheme.BAD, 1.5)
				state = "choose"
		"coup":
			if victim == null or not is_instance_valid(victim) or victim.ko:
				state = "choose"
				return
			if global_position.distance_to(victim.global_position) > 1.2:
				go_to(victim.global_position)
			else:
				_has_dest = false
				_look = victim.global_position
				avatar.gesture("attack-melee-right", 0.6)
				var cue := world.has_item("billard") and randf() < 0.6
				say("Coup de queue !" if cue else "Pif paf !", UiTheme.BAD, 1.5)
				Sfx.play_at("thud", global_position, 0.8)
				var push := (victim.global_position - global_position).normalized() * 5.0 + Vector3(0, 3, 0)
				victim.knock_out(push, self)
				state = "choose"


# ---------------------------------------------------------------- knock-outs

func knock_out(push: Vector3, by: Npc = null) -> void:
	if ko or thrown:
		return
	ko = true
	ko_timer = 25.0 if is_trouble else 30.0
	_leave_slot()
	var skel := avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	if avatar.anim:
		avatar.anim.stop()
		avatar.anim.active = false
	avatar.set_process(false)
	collision_layer = 0
	ragdoll = Ragdoll.create(world, skel, push, true)
	Sfx.play_at("thud", global_position, 0.6, 2.0)
	say("Dans les pommes !", Color(1, 0.6, 0.6), 2.0)
	Game.tonight.fights += 1
	Game.add_reputation(-1.5)
	world.knocked_out(self, by)


func _leave_slot() -> void:
	if target and is_instance_valid(target):
		target.release(self)
	target = null
	_has_dest = false
	velocity = Vector3.ZERO


func _ko_tick(delta: float) -> void:
	if ragdoll == null:
		return
	if thrown:
		ko_timer -= delta
		if ko_timer <= 0.0:
			ragdoll.queue_free()
			queue_free()
		return
	ko_timer -= delta
	if ko_timer <= 0.0 and ragdoll.is_resting():
		wake_up()


func wake_up() -> void:
	if not ko or thrown:
		return
	ko = false
	var c := ragdoll.center()
	ragdoll.queue_free()
	ragdoll = null
	global_position = Vector3(c.x, maxf(global_position.y, c.y - 0.6), c.z)
	collision_layer = LAYER_CHARS
	if avatar.anim:
		avatar.anim.active = true
	avatar.set_process(true)
	avatar._current = ""
	avatar.play("idle")
	say("Où suis-je ?", Color(0.8, 0.9, 1.0))
	if not is_trouble and role == "client":
		sat -= 20.0
		_leave()
	else:
		state = "choose"


func throw_out() -> void:
	var dir := (world.door_point() - global_position)
	dir.y = 0.0
	dir = dir.normalized()
	if not ko:
		var skel := avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		if avatar.anim:
			avatar.anim.stop()
			avatar.anim.active = false
		avatar.set_process(false)
		collision_layer = 0
		_leave_slot()
		ragdoll = Ragdoll.create(world, skel, dir * 11.0 + Vector3(0, 5.5, 0), false)
	else:
		ragdoll.push(dir * 11.0 + Vector3(0, 5.5, 0))
	ko = true
	thrown = true
	ko_timer = 3.5
	say("Je reviendrai !", UiTheme.BAD, 2.0)
	Sfx.play_at("thud", global_position, 1.3, 2.0)
	Game.tonight.kicked += 1
	Game.add_reputation(2.0)
	world.thrown_out(self)


# ---------------------------------------------------------------- hold actions

func hold_action(actor: Node) -> Dictionary:
	if thrown or actor == self:
		return {}
	var r: String = actor.get("role") if actor.get("role") != null else "patron"
	if r not in ["patron", "securite"] or role != "client":
		return {}
	if is_trouble and (revealed or ko):
		return {"text": "Sortir %s" % display_name, "time": 0.9, "job": "trouble", "verb": "Expulsion"}
	if ko:
		return {"text": "Réveiller %s (verre d'eau)" % display_name, "time": 1.0, "job": "wake", "verb": "Réveil"}
	return {}


func hold_begin(_actor: Node) -> void:
	if is_trouble and not ko:
		grabbed = true
		say("Lâche-moi !", UiTheme.BAD, 1.0)


func hold_cancel(_actor: Node) -> void:
	grabbed = false


func hold_done(_actor: Node, action: Dictionary) -> void:
	grabbed = false
	match action.job:
		"trouble":
			throw_out()
		"wake":
			Sfx.play_at("splat", global_position, 1.2)
			ko_timer = 0.0
			wake_up()


func hold_pos() -> Vector3:
	if ragdoll:
		return ragdoll.center()
	return global_position
