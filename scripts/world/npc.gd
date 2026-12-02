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
var order := ""
## Challenge to the boss: machine, money at stake, the score he must beat.
var defi_machine: Placeable
var bet := 0
var defi_score := 0
var _challenged := false
const SERVE_PATIENCE := 40.0
var speed := 2.3
var ko := false
var thrown := false
var grabbed := false
var ragdoll: Ragdoll
var ko_timer := 0.0
var victim: Npc
var act := ""
var trouble_cd := 0.0
var _talk_t := 0.0
var _stuck := 0.0
var _last_pos := Vector3.ZERO
var _dest := Vector3.ZERO
var _has_dest := false
var _look := Vector3.ZERO
## Needs of a client (thirst, boredom, bladder, hunger); null for staff and troublemakers.
var mind: ClientMind
var _mind_t := 0.0
## Icon of the most pressing need over a gauge; full and he goes home.
var need_bubble: NeedBubble
var _order_time := 1.0
## Alcohol in him, in glasses (each sip of beer adds its share, it wears off slowly).
## Past TIPSY he sways, zigzags and lets his arms dangle; past FALL_AT he may fall flat.
var drunk := 0.0
const TIPSY := 0.8
const SMASHED := 3.0
const FALL_AT := 2.4
const SOBER_RATE := 0.008     # glasses per second
var _sway_t := 0.0
var _drunk_fall := false
var _state_before_fall := ""
## Bar-wide limit on thought bubbles, so the room doesn't turn into a comic strip.
static var _last_thought_ms := -100000
const THOUGHT_GAP_MS := 2500
## What a need that can't be answered is called in tonight's complaints.
const NEED_COMPLAINT := {"vessie": "toilettes", "faim": "faim", "soif": "soif", "ennui": "attente"}


func setup(w: World, model: String, nm: String, trouble := false) -> void:
	world = w
	display_name = nm
	is_trouble = trouble
	mind = null if trouble else ClientMind.create(Game.day)
	_mind_t = randf()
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
	avatar.setup(model)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.45
	agent.target_desired_distance = 0.35
	agent.radius = 0.35
	agent.height = 1.8
	agent.path_max_distance = 3.0
	add_child(agent)
	if mind:
		need_bubble = NeedBubble.new()
		need_bubble.position.y = 2.25
		add_child(need_bubble)
	max_visits = randi_range(2, 4)
	speed = randf_range(2.0, 2.6)
	trouble_cd = randf_range(10.0, 22.0)
	add_to_group("npc")
	add_to_group("holdable")


## Feeds PoteLife: walking speed, who to look at, mouth moving while a bubble is up.
func _update_life(spd: float) -> void:
	var life := avatar.life
	if life == null:
		return
	life.speed = spd
	life.drunk = tipsy()
	life.holding_glass = _glass != null and is_instance_valid(_glass)
	_talk_t -= get_physics_process_delta_time()
	life.talking = _talk_t > 0.0
	var p: Node3D = world.player if world else null
	life.look_at = Vector3.ZERO
	if p and spd < 0.3 and global_position.distance_to(p.global_position) < 5.0 and state in ["commande", "boire", "wander", "choose", "go"]:
		life.look_at = p.global_position + Vector3(0, 1.6, 0)
	elif _look != Vector3.ZERO and state == "use":
		life.look_at = _look


## How drunk he looks, 0 (sober) to 1 (smashed).
func tipsy() -> float:
	return clampf((drunk - TIPSY) / (SMASHED - TIPSY), 0.0, 1.0)


func level() -> int:
	return clampi(int(floor((global_position.y + 0.8) / Structure.LEVEL_H)), 0, 2)


func say(text: String, _col := Color(1, 1, 1), dur := 2.8) -> void:
	# Nothing is written over heads: you just see his mouth move.
	_talk_t = minf(dur, 0.5 + text.length() * 0.05)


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
			v = _stagger(v, delta)
	else:
		_has_dest = false
	drunk = maxf(0.0, drunk - SOBER_RATE * delta)
	velocity.x = v.x
	velocity.z = v.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 18.0 * delta
	move_and_slide()
	var flat_v := Vector2(velocity.x, velocity.z)
	# Real ground speed: pushing against the counter is not walking.
	var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length() / maxf(delta, 0.001)
	flat_v = flat_v.limit_length(moved)
	_update_life(flat_v.length())
	if flat_v.length() > 0.2:
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(velocity.x, velocity.z), minf(1.0, delta * 10.0))
		avatar.locomote(flat_v.length())
		_stuck = maxf(0.0, _stuck - delta)
	else:
		if v.length() > 0.1:
			_stuck += delta
			if _stuck > 3.0:
				_stuck = 0.0
				global_position += Vector3(randf_range(-0.4, 0.4), 0.1, randf_range(-0.4, 0.4))
				agent.target_position = _dest
		# Stopped: never leave the walk cycle running (legs pedalling while he waits).
		if avatar._current in ["walk", "sprint"]:
			avatar.locomote(0.0)
		if _look != Vector3.ZERO:
			_face(delta)
	_last_pos = global_position


## Drunk walk: slower, weaving left and right of his path, now and then a lurch; past
## FALL_AT he can trip and go down.
func _stagger(v: Vector3, delta: float) -> Vector3:
	var w := tipsy()
	if w <= 0.0:
		return v
	_sway_t += delta
	var dir := v.normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var weave := sin(_sway_t * 2.1) * 0.9 + sin(_sway_t * 5.3) * 0.25
	v = v * (1.0 - 0.4 * w) + side * weave * speed * 0.55 * w
	if drunk > FALL_AT and randf() < delta * 0.07 * (1.0 + drunk - FALL_AT):
		call_deferred("fall_drunk", v)
	return v


## Trips over his own feet: down like a sack, up again a few seconds later, a bit soberer.
func fall_drunk(v := Vector3.ZERO) -> void:
	if ko or thrown or grabbed:
		return
	ko = true
	_drunk_fall = true
	_state_before_fall = state
	ko_timer = randf_range(4.0, 7.0)
	_leave_slot()
	var skel := avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	if avatar.anim:
		avatar.anim.stop()
		avatar.anim.active = false
	avatar.set_process(false)
	collision_layer = 0
	# He goes on with the speed he had (the weave included) and just stops holding himself up.
	var carry := Vector3(velocity.x, 0, velocity.z)
	if carry.length() < 0.3:
		carry = v
	ragdoll = Ragdoll.go_limp(world, skel, carry)
	Sfx.play_at("thud", global_position, 0.8, 1.4)
	say("Wooouh…", Color(1, 1, 1), 1.5)


func _face(delta: float) -> void:
	if true:
		var to := _look - global_position
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 8.0))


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
				var sw := target.slot_world(slot)
				_look = sw[1]
				if target.id == "comptoir":
					# At the bar you wait for the boss (or Sophie) to serve you.
					state = "commande"
					_order_drink()
				else:
					_start_use()
			elif timer < 0.0:
				_drop_target("")
		"commande":
			if target == null or not is_instance_valid(target) or target.broken:
				_drop_target("cassé")
				return
			if timer <= 0.0:
				_drop_target("service")
				sat -= 6.0
				Game.add_reputation(-0.5)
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
		"boire":
			_drink_tick(delta)
		"defi":
			if defi_machine == null or not is_instance_valid(defi_machine) or defi_machine.broken:
				_end_defi()
				return
			_look = world.player.global_position + Vector3(0, 1.6, 0)
			# He waves at the boss and points at the machine every few seconds.
			if fmod(timer, 3.0) < 0.05:
				avatar.gesture("interact-right" if randf() < 0.5 else "emote-yes", 0.9)
			if timer <= 0.0:
				say(["Dégonflé !", "Bon, t'as peur de perdre, c'est ça ?", "Pfff. Même pas cap'."][randi() % 3], Color(1, 0.75, 0.55), 2.5)
				Game.add_reputation(-0.3)
				_end_defi()
		"duel":
			_look = defi_machine.global_position if defi_machine and is_instance_valid(defi_machine) else Vector3.ZERO
		"servi":
			if timer < -8.0:
				_drop_target("")
		"leave":
			if not _has_dest:
				go_to(world.exit_point())
			elif arrived():
				_depart()
		"trouble":
			_trouble_tick(delta)
	if mind:
		_mind_tick(delta)
	if is_trouble and state in ["choose", "wander", "use", "go"] and Game.is_open:
		trouble_cd -= delta
		if trouble_cd <= 0.0:
			_start_trouble()
	if not Game.is_open and state == "defi":
		_end_defi()
	if not Game.is_open and state in ["choose", "wander"]:
		_leave()


## Needs rise once a second. A pressing need costs satisfaction and shows as a thought;
## one that can't wait sends the client to what answers it, or home with a complaint.
func _mind_tick(delta: float) -> void:
	if state in ["leave", "test", "trouble"] or role != "client":
		return
	_mind_t -= delta
	if _mind_t > 0.0:
		return
	_mind_t += 1.0
	var activity := ""
	if state == "wander":
		activity = "idle"
	elif state == "use" and target and is_instance_valid(target) and not target.data.get("need_only", false):
		activity = "play"
	sat -= mind.tick(1.0, activity)
	var shown := mind.shown()
	if state == "commande" and order != "":
		_show_order()
	else:
		need_bubble.show_need(shown, mind.urgency(shown))
	if shown != "" and mind.full(shown) and not (state == "use" and _on_the_way_to(shown)):
		# The gauge is full: he has had enough and goes home.
		_think_aloud(shown, "none", true)
		Game.complain(NEED_COMPLAINT[shown])
		sat -= 8.0
		_leave()
		return
	var n := mind.new_warning()
	if n != "":
		_think_aloud(n, "warn")
	for need in ["vessie", "faim"]:
		if not mind.critical(need) or _on_the_way_to(need) or not world.answers(need):
			continue
		# It can't wait: put the glass down, stop strolling and go.
		if state == "boire":
			_finish_drinking()
		elif state == "wander":
			state = "choose"


func _on_the_way_to(need: String) -> bool:
	return state in ["go", "use"] and target and is_instance_valid(target) and target.data.get("serves", {}).has(need)


func _think_aloud(need: String, kind: String, force := false) -> void:
	var now := Time.get_ticks_msec()
	if not force and now - _last_thought_ms < THOUGHT_GAP_MS:
		return
	if state in ["commande", "defi"]:
		return
	_last_thought_ms = now
	var lines: Array = Catalog.THOUGHTS[need][kind]
	say(lines[randi() % lines.size()], Color(0.75, 0.88, 1.0) if kind == "warn" else Color(1, 0.75, 0.55))


## A nice room makes people stay for more rounds; a grim one sends them home early.
var _looked_around := false


func _look_around() -> void:
	_looked_around = true
	var b := world.beauty()
	max_visits = clampi(max_visits + int(round(b * 0.7)), 1, 8)
	if randf() < 0.45:
		var good := ["Oh, c'est mignon ici !", "Belle déco, dis donc.", "J'adore le papier peint !", "Ça, c'est un bar chaleureux."]
		var meh := ["Hmm… ça fait un peu hangar.", "C'est un peu glauque, non ?", "Faudrait un coup de peinture ici.", "Brr, on se croirait dans un garage."]
		if b >= 2.0:
			say(good[randi() % good.size()], UiTheme.GOOD, 2.5)
		elif b < 0.3:
			say(meh[randi() % meh.size()], Color(1, 0.8, 0.6), 2.5)


## Now and then a client dares the boss to a game, with money on it.
func _maybe_challenge() -> bool:
	if _challenged or is_trouble or role != "client" or visits < 1 or not Game.is_open or randf() > 0.12:
		return false
	_challenged = true
	for o in get_tree().get_nodes_in_group("npc"):
		if o is Npc and o.state == "defi":
			return false
	var machines := world.attractions().filter(func(p: Placeable) -> bool: return Catalog.GAMES.has(p.id) and not p.broken)
	if machines.is_empty():
		return false
	defi_machine = machines[randi() % machines.size()]
	bet = [10, 20, 20, 30, 50][randi() % 5] + Game.level * 10
	defi_score = int(280 + 640 * pow(randf(), 0.85))
	state = "defi"
	timer = 75.0
	var sw := defi_machine.global_position + (global_position - defi_machine.global_position).normalized() * (maxf(defi_machine.size.x, defi_machine.size.y) * 0.5 + 0.7)
	go_to(world.client_point(sw))
	say("Hé patron ! Un défi au %s ? %s que je te bats !" % [defi_machine.data.name, Game.fmt(bet)], Color(1, 0.9, 0.5), 8.0)
	Game.toast.emit("Un client te défie : %s, mise %s" % [defi_machine.data.name, Game.fmt(bet)], Color(1, 0.85, 0.4))
	return true


func duel_started() -> void:
	state = "duel"
	say("Allez, montre-moi ce que tu vaux !", Color(1, 0.9, 0.5), 2.0)


func duel_over(boss_won: bool) -> void:
	if boss_won:
		Game.add_money(bet, "Pari gagné · %s" % display_name)
		Game.add_reputation(1.2)
		say(["Bien joué patron… Je reviendrai !", "Pfff, t'as eu de la chance.", "Respect. T'es le boss."][randi() % 3], UiTheme.GOOD, 3.0)
		sat += 4.0
	else:
		Game.add_money(-bet, "Pari perdu · %s" % display_name)
		Game.add_reputation(0.3)
		say("Haha ! Tu me dois %s… et la tournée !" % Game.fmt(bet), Color(1, 0.9, 0.5), 3.0)
		sat += 12.0
	_end_defi()


func _end_defi() -> void:
	defi_machine = null
	_look = Vector3.ZERO
	state = "choose"


func _choose() -> void:
	if not _looked_around and role == "client":
		_look_around()
	if _maybe_challenge():
		return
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
		var base := mind.score(p.data) if mind else float(p.data.get("fun", 1.0))
		if base <= 0.01:
			continue
		var w := base * randf_range(0.6, 1.4) / (1.0 + d / 12.0)
		if mind == null and visits == 0 and p.id == "comptoir":
			w *= 3.0
		if p.is_full():
			w *= 0.5
		if p.id == Game.trend_item():
			w *= 1.8
		w *= p.record_pull()
		# Clients like variety: the third baby-foot doesn't excite anyone.
		var same := 0
		for q: Placeable in world.attractions():
			if q.id == p.id:
				same += 1
		w /= 1.0 + 0.5 * (same - 1)
		if w > best_w:
			best_w = w
			best = p
	if best == null:
		waits += 1
		if mind:
			mind.change("ennui", 12.0)
		if (mind and mind.critical("ennui")) or (mind == null and waits > 3) or waits > 8:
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


func _start_use() -> void:
	state = "use"
	timer = float(target.data.use_time) * randf_range(0.8, 1.2)
	avatar.play(target.data.get("anim", "idle"))
	avatar.set_process(false)


## Picks something on tap. Asking for a drink that is not plugged in tells the boss
## what he should stock; with nothing on tap at all, the client walks away.
func _order_drink() -> void:
	var bar := Bar.of(world)
	var on_tap := []
	for d in Catalog.DRINKS:
		if bar and bar.available(d):
			on_tap.append(d)
	if on_tap.is_empty():
		say(["Y'a plus rien à boire ?!", "Même pas une bière ? Je m'en vais.", "Le bar est à sec !"][randi() % 3], Color(1, 0.75, 0.55), 3.0)
		Game.complain("sec")
		sat -= 12.0
		Game.add_reputation(-0.8)
		_drop_target("")
		visits += 1
		return
	var ids := Catalog.DRINKS.keys()
	var wish: String = ids[randi() % ids.size()]
	order = wish if wish in on_tap else on_tap[randi() % on_tap.size()]
	var d: Dictionary = Catalog.DRINKS[order]
	var text: String = d.asks[randi() % d.asks.size()]
	if wish != order:
		text = "Pas de %s ? Bon… %s alors." % [Catalog.DRINKS[wish].name.trim_prefix("une "), d.name]
		sat -= 3.0
	timer = SERVE_PATIENCE * randf_range(0.85, 1.15)
	_order_time = timer
	say(text, (d.color as Color).lerp(Color.WHITE, 0.45), 2.0)
	_show_order()


## The bubble shows a little glass of what he wants, over his patience running out.
func _show_order() -> void:
	if need_bubble == null or not Catalog.DRINKS.has(order):
		return
	var d: Dictionary = Catalog.DRINKS[order]
	need_bubble.show_order(d.color, bool(d.get("foam", false)), 1.0 - clampf(timer / maxf(_order_time, 0.1), 0.0, 1.0))


## Served by Sophie: a decent glass, poured off-screen (still costs a glass and a demi).
func serve() -> void:
	if state != "commande":
		return
	var bar := Bar.of(world)
	if bar == null or not bar.staff_pour(order):
		return
	Sfx.play_at("pour", global_position, 1.0)
	receive({"drink": order, "fill": 0.88, "quality": "bien"})


## Takes the glass handed over the zinc. Returns false (and keeps the boss's glass in his
## hand) when it is not what was ordered.
func receive(g: Dictionary) -> bool:
	if state != "commande" and state != "servi":
		return false
	var lines: Dictionary = Catalog.SERVED_LINES
	if g.drink != order:
		say(lines.faux[randi() % lines.faux.size()] + " (" + Catalog.DRINKS[order].name + ")", Color(1, 0.75, 0.55), 2.5)
		sat -= 3.0
		return false
	var q: String = g.get("quality", "bien")
	if mind:
		mind.drank(order)
	Game.tonight.served = int(Game.tonight.get("served", 0)) + 1
	if q == "parfait":
		Game.tonight.perfect = int(Game.tonight.get("perfect", 0)) + 1
	var col := UiTheme.GOOD if q in ["parfait", "bien"] else Color(1, 0.75, 0.55)
	say(lines[q][randi() % lines[q].size()], col, 2.2)
	var mood := clampf(1.0 + world.mood_at(global_position) * 0.12, 0.4, 1.8)
	var bonus: float = {"parfait": 1.6, "bien": 1.0, "leger": 0.4, "deborde": 0.5}[q]
	# Pays into the till of the counter; a perfect pint earns a tip.
	var p := target
	var res := p.use_done(1.0)
	if res == "ok" and q == "parfait":
		p.cash = mini(p.cash + 2, int(p.data.get("cap", 60)))
	sat += 9.0 * mood * bonus
	Game.add_reputation(0.25 * mood * bonus)
	if q == "leger":
		sat -= 4.0
	visits += 1
	_drop_target("")
	_start_drinking(g)
	return true


# ---------------------------------------------------------------- drinking around

var _glass: Glass
## Shoulder to middle of the mitten, along the arm bone; how high the mitten grips the glass.
const HAND_REACH := 0.15
## The glass stands on the inner side of the mitten (the hand wraps it from outside).
const GLASS_IN := 0.075
const GRIP := 0.45
## A sip: the glass goes up to the mouth and tilts, then comes back down.
const SIP_TIME := 1.8
## Rim just in front of the lips; the bottom raised this many degrees above level.
const RIM_OUT := 0.03
const SIP_RAISE := 35.0
var _sips := 0.0
var _sip_t := 0.0
var _sip_anim := -1.0
var _move_t := 0.0
## He can't drink: while the glass is at his lips, drops run off his chin to the floor.
var _spill: Spill
var _drip_t := 0.0
const DRIP_EVERY := 0.08
## Which side of the body the mitten holds the glass (+/- the avatar's X axis).
var _grip_side := -1.0


func _start_drinking(g: Dictionary) -> void:
	state = "boire"
	timer = randf_range(24.0, 40.0) * (1.0 + clampf(world.beauty(), -1.0, 4.0) * 0.12)
	_sip_t = randf_range(2.0, 4.0)
	avatar.gesture("interact-right", 0.5)
	_glass = Glass.make(false)
	_glass.scale = Vector3.ONE * 1.4
	_glass.set_drink(g.drink)
	_glass.set_fill(float(g.fill))
	_sips = float(g.fill)
	var skel := avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var att := BoneAttachment3D.new()
	att.bone_name = "arm-right"
	skel.add_child(att)
	var hand := Node3D.new()
	# Middle of the mitten, at the end of the (long) arm.
	hand.position = Vector3(-HAND_REACH, 0, 0.0)
	att.add_child(hand)
	hand.add_child(_glass)
	_glass.set_meta("hand", hand)
	if avatar.life:
		avatar.life.arm_reach = HAND_REACH
	_drink_spot()


var _stand_at: Placeable


func _release_stand() -> void:
	if _stand_at and is_instance_valid(_stand_at):
		var users: Array = _stand_at.get_meta("standers", [])
		users.erase(self)
		_stand_at.set_meta("standers", users)
	_stand_at = null


## Goes to stand at a free standing table, else by a table, a stool or the sofa, or just
## strolls around.
func _drink_spot() -> void:
	_release_stand()
	var tables := []
	for p in world.placed_root.get_children():
		if p is Placeable and int(p.data.get("standing", 0)) > 0 and not p.is_queued_for_deletion():
			var users: Array = p.get_meta("standers", []).filter(func(u: Node) -> bool: return is_instance_valid(u))
			if users.size() < int(p.data.standing):
				tables.append(p)
	if tables.size() > 0 and randf() < 0.85:
		var t: Placeable = tables[randi() % tables.size()]
		var users: Array = t.get_meta("standers", []).filter(func(u: Node) -> bool: return is_instance_valid(u))
		var side := 0 if users.is_empty() else 1
		users.append(self)
		t.set_meta("standers", users)
		_stand_at = t
		var a := t.rotation.y + side * PI + randf_range(-0.3, 0.3)
		go_to(world.client_point(t.global_position + Vector3(cos(a), 0, sin(a)) * 0.62))
		_look = t.global_position + Vector3(0, 1.1, 0)
		_move_t = 999.0
		return
	var spots := []
	for p in world.placed_root.get_children():
		if p is Placeable and p.id in ["table", "tabouret", "canape", "plante", "lampe", "palmier"] and p.global_position.distance_to(global_position) < 18.0:
			spots.append(p)
	var to: Vector3
	if spots.size() > 0 and randf() < 0.75:
		var s: Placeable = spots[randi() % spots.size()]
		var a := randf() * TAU
		to = s.global_position + Vector3(cos(a), 0, sin(a)) * (maxf(s.size.x, s.size.y) * 0.5 + 0.45)
		_look = s.global_position + Vector3(0, 1, 0)
		to = world.client_point(to)
	else:
		to = world.wander_point(global_position)
		_look = Vector3.ZERO
	go_to(to)
	_move_t = randf_range(9.0, 16.0)


## Advances the sip under way and returns how far the glass is raised (0..1): up in a
## quarter of the time, held at the lips, then down.
func _sip_amount(delta: float) -> float:
	if _sip_anim < 0.0:
		return 0.0
	_sip_anim += delta
	var t := _sip_anim / SIP_TIME
	if t >= 1.0:
		_sip_anim = -1.0
		return 0.0
	var s := clampf(minf(t / 0.25, (1.0 - t) / 0.25), 0.0, 1.0)
	return s * s * (3.0 - 2.0 * s)


## The glass lives in the hand socket (a node at the middle of the mitten, on the arm
## bone) and is always placed from where the mitten is: the mitten wraps its outer side
## at GRIP height. Held, it stands upright; sipping, it tilts towards the mouth while the
## arm (stretched a little) carries the mitten to where the rim meets the lips.
func _place_glass(s: float) -> void:
	var hand: Node3D = _glass.get_meta("hand")
	var b := avatar.global_transform.basis
	var fwd := b.z.normalized()
	var flat_out := Vector3(hand.global_position.x - global_position.x, 0, hand.global_position.z - global_position.z)
	if s <= 0.0 and flat_out.length() > 0.01:
		_grip_side = signf(flat_out.dot(b.x))
	var out := b.x.normalized() * _grip_side
	var h := Glass.H * 1.4
	var to_bottom := (fwd * cos(deg_to_rad(SIP_RAISE)) + Vector3.UP * sin(deg_to_rad(SIP_RAISE))).normalized()
	var up := Vector3.UP.slerp(-to_bottom, s).normalized()
	var o := (out - up * out.dot(up)).normalized()
	_glass.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * 1.4), hand.global_position - o * GLASS_IN - up * h * GRIP)
	var life := avatar.life
	if life == null:
		return
	var lips := _lips()
	if s > 0.0 and lips != Vector3.ZERO:
		# Where the mitten must be for the rim to sit on the lips, bottom raised.
		var up_full := -to_bottom
		var o_full := (out - up_full * out.dot(up_full)).normalized()
		var origin := lips + fwd * RIM_OUT + to_bottom * h
		life.sip_aim = origin + up_full * h * GRIP + o_full * GLASS_IN
	else:
		life.sip_aim = Vector3.ZERO


## Glass at the lips: he misses half of it. It splashes around the mouth, drops stick to
## his face and trickle down the chin before falling to the floor.
func _dribble(s: float, delta: float) -> void:
	if s < 0.8 or _glass.fill <= 0.01:
		return
	var lips := _lips()
	if lips == Vector3.ZERO:
		return
	if _spill == null:
		_spill = Spill.new()
		world.add_child(_spill)
		if _glass.drink != "":
			_spill.set_color(Catalog.DRINKS[_glass.drink].color)
	_spill.floor_y = global_position.y
	_drip_t -= delta
	if _drip_t > 0.0:
		return
	_drip_t = DRIP_EVERY * randf_range(0.6, 1.6)
	var b := avatar.global_transform.basis
	var fwd := b.z.normalized()
	var side := b.x.normalized()
	var at := lips + side * randf_range(-0.035, 0.035) + fwd * 0.012 + Vector3.UP * randf_range(-0.015, 0.01)
	_spill.splash_face(_mouth(), at, fwd, side)


func _exit_tree() -> void:
	if _spill and is_instance_valid(_spill):
		_spill.orphan = true


var _mouth_socket: Node3D


## Middle of the mouth in the world, or ZERO when the avatar has none.
func _lips() -> Vector3:
	var s := _mouth()
	return s.global_position if s else Vector3.ZERO


## A socket on the head bone at the middle of the mouth: it follows the head as it turns
## and tips back (the mouth mesh is skinned, its own transform stays in the rest pose).
func _mouth() -> Node3D:
	if _mouth_socket and is_instance_valid(_mouth_socket):
		return _mouth_socket
	var life := avatar.life
	if life == null or life.mouth == null:
		return null
	var sk := life.get_skeleton()
	var hb := sk.find_bone("head")
	if hb < 0:
		return null
	var m: MeshInstance3D = life.mouth
	var rest_pt := sk.global_transform.affine_inverse() * (m.global_transform * m.get_aabb().get_center())
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	sk.add_child(att)
	_mouth_socket = Node3D.new()
	_mouth_socket.position = sk.get_bone_global_rest(hb).affine_inverse() * rest_pt
	att.add_child(_mouth_socket)
	return _mouth_socket


func _drink_tick(delta: float) -> void:
	var s := _sip_amount(delta)
	if avatar.life:
		avatar.life.sip = s
	if _glass and is_instance_valid(_glass):
		_place_glass(s)
		_dribble(s, delta)
	if not arrived():
		return
	avatar.play("holding-right")
	_sip_t -= delta
	if _sip_t <= 0.0 and _sip_anim < 0.0:
		_sip_t = randf_range(3.5, 6.0)
		_sip_anim = 0.0
	if _sip_anim >= SIP_TIME * 0.5 and _sip_anim - delta < SIP_TIME * 0.5:
		# Mouth on the rim: the level drops.
		var gulp := minf(_sips, randf_range(0.12, 0.22))
		_sips -= gulp
		if _glass and Catalog.DRINKS.get(_glass.drink, {}).get("alcool", false):
			drunk += gulp
		if _glass:
			_glass.set_fill(_sips)
		if randf() < 0.12:
			say(Catalog.HAPPY_LINES[randi() % Catalog.HAPPY_LINES.size()], UiTheme.GOOD)
	_move_t -= delta
	if _move_t <= 0.0 and timer > 8.0:
		_drink_spot()
	if timer <= 0.0 or _sips <= 0.0:
		_finish_drinking()


func _finish_drinking() -> void:
	_release_stand()
	var at := _glass.global_position if _glass and is_instance_valid(_glass) else global_position
	_drop_glass()
	avatar.gesture("interact-right", 0.6)
	DirtyGlass.put_down(world, at, global_position)
	_look = Vector3.ZERO
	state = "choose"


func _drop_glass() -> void:
	if _glass and is_instance_valid(_glass):
		var att: Node = (_glass.get_meta("hand") as Node).get_parent()
		att.queue_free()
	_glass = null
	_sip_anim = -1.0
	if avatar.life:
		avatar.life.sip = 0.0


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
	var dirty := p.wear > 70.0
	var res := p.use_done(2.5 if is_trouble else 1.0)
	if mind and res != "cassé":
		mind.used(p.data)
	# Toilets and the like: a relief, not a round of fun.
	if p.data.get("need_only", false):
		if res == "cassé":
			_grumble(res)
			sat -= 8.0
		elif dirty:
			_grumble("wc_sale")
			sat -= 5.0
		else:
			sat += 3.0
		_drop_target("")
		return
	if res == "ok" and Catalog.GAMES.has(p.id):
		p.client_try_record(self)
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
	if role == "client":
		Game.complain(reason)
	var lines: Array = Catalog.GRUMBLE_LINES.get(reason, [])
	if lines.size() > 0:
		say(lines[randi() % lines.size()], Color(1, 0.75, 0.55))


func _leave() -> void:
	_drop_glass()
	_release_stand()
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
	avatar.gesture("attack-melee-right", 0.8)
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
	_drop_glass()
	_release_stand()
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
	if _drunk_fall:
		_drunk_fall = false
		drunk = maxf(0.0, drunk - 0.6)
		say("Ça va, ça va… hips !", Color(1, 1, 1))
		if _state_before_fall in ["leave", "depart"]:
			_leave()
		else:
			state = "choose"
		return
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
	if r not in ["patron", "securite", "caisse"] or role != "client":
		return {}
	if is_trouble and (revealed or ko):
		return {"text": "Sortir %s" % display_name, "time": 0.9, "job": "trouble", "verb": "Expulsion"}
	if state == "commande" and not ko and actor.has_method("carry_kind"):
		var want: String = Catalog.DRINKS[order].name
		var c: Dictionary = actor.carry
		if c.get("kind", "") == "verre" and c.get("drink", "") != "":
			return {"text": "Servir %s" % Catalog.DRINKS[c.drink].name, "time": 0.0, "job": "give", "verb": "Service"}
		return {"text": "Il veut %s" % want, "time": 1.0, "job": "hint"}
	if state == "commande" and not ko and r == "caisse":
		return {"text": "Servir %s" % display_name, "time": 1.1, "job": "serve", "verb": "Service"}
	if ko:
		return {"text": "Réveiller %s (verre d'eau)" % display_name, "time": 1.0, "job": "wake", "verb": "Réveil"}
	# The boss looking right at a client reads how he feels (see Player._update_focus).
	if r == "patron" and mind and not is_trouble and state != "leave":
		return {"text": "%s · %s" % [display_name, mind.summary(sat)], "time": 1.0, "job": "info"}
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
		"serve":
			serve()
		"give":
			var c: Dictionary = _actor.carry
			if c.get("kind", "") == "verre" and c.get("drink", "") != "":
				var info := {"drink": c.drink, "fill": float(c.get("fill", 0.9)), "quality": str(c.get("quality", "bien"))}
				if c.drink != order:
					avatar.gesture("emote-no", 1.0)
				if receive(info):
					_actor.carry = {}
					Sfx.play_at("click", global_position + Vector3(0, 1.1, 0), 1.5, -10.0)
		"wake":
			Sfx.play_at("splat", global_position, 1.2)
			ko_timer = 0.0
			wake_up()


func hold_pos() -> Vector3:
	if ragdoll:
		return ragdoll.center()
	return global_position
