class_name Npc
extends CharacterBody3D

## A person in the hangar: client, troublemaker or staff (see Staff).
## Walks with the navmesh, uses attractions, gets knocked out like a sack of laundry.
## Its body is a PoteBody, driven: this node walks the navmesh and bumps into walls; the body
## shows it (soft by drink, balance, glass in hand, falls, rag doll).

const LAYER_CHARS := 4

var world: World
var avatar: PoteBody
var agent: NavigationAgent3D
var _safe_v := Vector3.ZERO     # his speed once the others are steered round (agent avoidance)
var _blocked_t := 0.0           # s held back, close to where he goes, by those already there
var _best := INF                # the nearest he has got to where he goes (m)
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
var ragdoll: LimpBody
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
## How drunk he is: his body's (0 sober .. 1 out cold). Every sip adds to it, it wears off
## slowly; the body sways, staggers and falls by itself as it rises.
var drunk: float:
	get:
		return avatar.drunk if avatar else 0.0
	set(v):
		if avatar:
			avatar.drunk = v
var _tick := 0
var _drunk_fall := false
## This drunk, the boss can refuse him a glass (hold [E] at the bar); serving him anyway is
## noted (Game.tonight.servi_ivre: the licence).
const REFUSE_FROM := 0.7
const SERVED_DRUNK := 0.85
var _state_before_fall := ""
## Bar-wide limit on thought bubbles, so the room doesn't turn into a comic strip.
static var _last_thought_ms := -100000
const THOUGHT_GAP_MS := 2500
## What a need that can't be answered is called in tonight's complaints.
const ROOM := 0.75               # m he keeps from whoever stands where he is going
const NEED_COMPLAINT := {"vessie": "toilettes", "faim": "faim", "soif": "soif", "ennui": "attente"}
## His trait of character (ClientTrait.ALL), "" for troublemakers and staff.
var caractere := ""
var calmed := false             # Le Râleur boxed into silence
var owes := 0                   # Le Fantôme's slate, € (hold_action "ardoise")
var _trait_t := 0.0
var _phase := 0                 # inside the trait states (drague, chante, pique…)
var _other: Npc                 # who the trait state is about
var _fetard_done := false


func setup(w: World, model: String, nm: String, trouble := false) -> void:
	world = w
	display_name = nm
	is_trouble = trouble
	mind = null if trouble else ClientMind.create(Game.day)
	caractere = "" if trouble else ClientTrait.pick()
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
	avatar = PoteBody.create(self, Vector3.ZERO, 0.0, randf_range(0.0, 0.08), get_instance_id() % 100000, true)
	avatar.room = w
	avatar.show_label = false
	avatar.drops = BeerDrops.of(w)
	avatar.placed = _placed
	avatar.dropped = _glass_dropped
	avatar.fell.connect(_body_fell)
	avatar.got_up.connect(_body_got_up)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.45
	agent.target_desired_distance = 0.35
	agent.radius = 0.35
	agent.height = 1.8
	agent.path_max_distance = 3.0
	# Walking, he steers round the others before he bumps into them (Godot's RVO avoidance,
	# the same idea as Recast's DetourCrowd): each tick he says where he wants to go
	# (agent.velocity) and gets back a speed that does not run into anyone (_safe_v). Those
	# standing still count too: they are what the others walk round.
	agent.avoidance_enabled = true
	agent.neighbor_distance = 3.0
	agent.max_neighbors = 8
	agent.time_horizon_agents = 1.2
	agent.max_speed = 2.4
	agent.velocity_computed.connect(func(sv: Vector3) -> void: _safe_v = sv)
	add_child(agent)
	if mind:
		need_bubble = NeedBubble.new()
		need_bubble.position.y = 2.25
		add_child(need_bubble)
	max_visits = randi_range(2, 4)
	speed = randf_range(1.4, 1.8)
	trouble_cd = randf_range(10.0, 22.0)
	add_to_group("npc")
	add_to_group("holdable")
	if caractere != "":
		ClientTrait.on_setup(self)
	_trait_t = randf_range(1.0, 3.0)


## Feeds the body: who he looks at, his mouth (hands) moving while he talks.
func _update_life(spd: float) -> void:
	_talk_t -= get_physics_process_delta_time()
	avatar.talk.talking = _talk_t > 0.0
	var p: Node3D = world.player if world else null
	var look := Vector3.ZERO
	if p and spd < 0.3 and global_position.distance_to(p.global_position) < 5.0 and state in ["commande", "boire", "wander", "choose", "go"]:
		look = p.global_position + Vector3(0, 1.6, 0)
	elif _look != Vector3.ZERO and state == "use":
		look = _look
	avatar.talk.look_at = look


## How drunk he looks, 0 (sober) to 1 (smashed).
func tipsy() -> float:
	return clampf(drunk, 0.0, 1.0)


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
	_blocked_t = 0.0
	_best = INF


const ARRIVE_CROWDED := 1.5     # m from his spot, held back by those on it: he is there


func arrived() -> bool:
	if not _has_dest:
		return true
	var flat := Vector2(global_position.x - _dest.x, global_position.z - _dest.z).length()
	if absf(global_position.y - _dest.y) >= 1.2:
		return false
	# Someone already stands on the spot and the others steer him round: close enough is there.
	return flat < 0.45 or (_blocked_t > 1.0 and (flat < ARRIVE_CROWDED or _queued()))


func _someone_near(r: float) -> bool:
	for o in world.npc_root.get_children():
		if o != self and o is Npc and not o.ko and o.global_position.distance_to(global_position) < r:
			return true
	return false


## Held back right behind someone waiting for the same spot, nearer to it: he is in the queue
## for it, as there as he can be.
func _queued() -> bool:
	var mine := Vector2(global_position.x - _dest.x, global_position.z - _dest.z).length()
	if mine > 4.0 or world == null:
		return false
	for o in world.npc_root.get_children():
		if o == self or not (o is Npc) or o.ko or o._dest.distance_to(_dest) > 2.2:
			continue
		if o.global_position.distance_to(global_position) > 1.3 or Vector2(o.velocity.x, o.velocity.z).length() > 0.3:
			continue
		if Vector2(o.global_position.x - _dest.x, o.global_position.z - _dest.z).length() < mine:
			return true
	return false


func _physics_process(delta: float) -> void:
	if world == null:
		return
	_tick += 1
	if ko or thrown:
		_ko_tick(delta)
		avatar.tick(delta, [], _tick)
		return
	if avatar.down:
		# Fallen over drunk: the body lies there and gets up by itself.
		velocity = Vector3.ZERO
		avatar.tick(delta, [], _tick)
		return
	if grabbed:
		velocity = Vector3.ZERO
		avatar.drive_vel = Vector3.ZERO
		avatar.tick(delta, [], _tick)
		return
	_think(delta)
	var v := Vector3.ZERO
	var bal := avatar.balance
	if _has_dest and not arrived():
		var next := agent.get_next_path_position()
		var d := next - global_position
		d.y = 0.0
		if d.length() < 0.05:
			d = _dest - global_position
			d.y = 0.0
		if d.length() > 0.01:
			v = d.normalized() * speed * (1.0 - 0.3 * tipsy())
	else:
		_has_dest = false
	if bal.active or avatar.busy() or Paiement.holds(self):
		v = Vector3.ZERO            # his feet are busy catching him (or he is getting up)
	# Standing, the others go round him; walking, he goes round them.
	agent.avoidance_priority = 0.5 if v != Vector3.ZERO else 1.0
	agent.velocity = v
	if v != Vector3.ZERO:
		var sv := Vector3(_safe_v.x, 0.0, _safe_v.z)
		# Held back: close to his spot, someone in the way, and no nearer to it for a while.
		var flat := Vector2(global_position.x - _dest.x, global_position.z - _dest.z).length()
		if flat < _best - 0.1 or flat > 4.0 or not _someone_near(1.3):
			_best = minf(_best, flat)
			_blocked_t = 0.0
		else:
			_blocked_t += delta
		v = sv if sv.length() > 0.05 else v * 0.3     # just set off, or hemmed in: a shuffle
	velocity.x = v.x + bal.u.x
	velocity.z = v.z + bal.u.z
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
	if Vector2(v.x, v.z).length() > 0.2 and flat_v.length() > 0.2:
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(v.x, v.z), minf(1.0, delta * 8.0))
		_stuck = maxf(0.0, _stuck - delta)
	else:
		if v.length() > 0.1:
			_stuck += delta
			if _stuck > 3.0:
				_stuck = 0.0
				global_position += Vector3(randf_range(-0.4, 0.4), 0.1, randf_range(-0.4, 0.4))
				agent.target_position = _dest
		if _look != Vector3.ZERO:
			_face(delta)
	avatar.drive_vel = Vector3(flat_v.x, 0.0, flat_v.y) if not bal.active else Vector3.ZERO
	avatar.thirst = clampf(0.55 + (mind.value("soif") / 100.0 if mind else 0.3) * 0.4, 0.0, 1.0) if state == "boire" else 0.3
	avatar.tick(delta, [], _tick)
	_last_pos = global_position


## He fell over by himself (drunk, or a shove he could not catch): down a few seconds, then
## his body gets him up again; he carries on a bit soberer.
func _body_fell() -> void:
	if ko or thrown:
		return
	Game.incident("ivre mort" if avatar.out_cold else "chute", display_name)
	_drunk_fall = true
	_state_before_fall = state
	_leave_slot()
	velocity = Vector3.ZERO
	Sfx.play_at("thud", global_position, 0.8, 1.4)
	say("Wooouh…", Color(1, 1, 1), 1.5)


func _body_got_up() -> void:
	if not _drunk_fall:
		return
	_drunk_fall = false
	drunk = maxf(0.0, drunk - 0.15)
	say("Ça va, ça va… hips !", Color(1, 1, 1))
	if _state_before_fall in ["leave", "depart"]:
		_leave()
	else:
		state = "choose"


## Where the body gets up: this node goes there (the body stays at its feet).
func _placed(at: Vector3, _yaw: float) -> void:
	global_position = Vector3(at.x, maxf(global_position.y, at.y - 0.6), at.z)
	_last_pos = global_position
	velocity = Vector3.ZERO


func _face(delta: float) -> void:
	var to := _look - global_position
	avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 8.0))


# ---------------------------------------------------------------- client brain

func _think(delta: float) -> void:
	timer -= delta
	match state:
		"arrive":
			if not _has_dest:
				go_to(world.entry_point())
				if caractere == "fetard" and not _fetard_done:
					_fetard_done = true
					world.bring_friends(self, randi_range(1, 2))
			elif arrived():
				_claim_seat()
				# No place left at a table: he takes a can at the bar and goes.
				takeaway = role == "client" and not is_trouble and not _seat_ok()
				state = "choose"
		"choose":
			_choose()
		"go_cmd":
			# On his way back to his place at the table, to order from there.
			if not _seat_ok():
				state = "choose"
			elif arrived():
				_look = seat.global_position + Vector3(0, 0.75, 0)
				state = "commande"
				_order_drink()
			elif timer < 0.0:
				state = "choose"
		"go":
			if target == null or not is_instance_valid(target) or target.broken:
				_drop_target("cassé" if target and is_instance_valid(target) else "")
				return
			if arrived():
				var sw := target.slot_world(slot)
				_look = sw[1]
				if target.data.get("bar", false):
					# At the bar you wait for the boss (or Sophie) to serve you.
					state = "commande"
					_order_drink()
				else:
					_start_use()
			elif timer < 0.0:
				_drop_target("")
		"commande":
			var at_table := target == null and _seat_ok()
			if not at_table and (target == null or not is_instance_valid(target) or target.broken):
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
				_parked_away = false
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
		"pique", "pique_reste", "reprend", "drague", "chante", "baston":
			_trait_state_tick(delta)
	if mind:
		_mind_tick(delta)
	if caractere != "":
		_trait_t -= delta
		if _trait_t <= 0.0:
			_trait_t = 2.0
			ClientTrait.tick(self)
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
		# It can't wait: put the glass down (on his table if he has one: he'll be back for
		# it), stop strolling and go.
		if state == "boire":
			if _park_glass():
				state = "choose"
			else:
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
	if caractere == "nostalgique":
		# The old dump suits him better than the new paint.
		b = 2.2 - b
		if randf() < 0.5:
			ClientTrait.say(self, "Ah, ça me rappelle le troquet de mon père…" if world.beauty() < 1.0 else "C'était mieux avant, quand c'était miteux.", Color(0.85, 0.85, 1.0))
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
	if parked != null and not _parked_away:
		_go_back_to_glass()
		return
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
		if parked != null and p.data.get("bar", false):
			continue
		var d := global_position.distance_to(p.global_position)
		var base := mind.score(p.data) if mind else float(p.data.get("fun", 1.0))
		if base <= 0.01:
			continue
		var w := base * randf_range(0.6, 1.4) / (1.0 + d / 12.0)
		if mind == null and visits == 0 and p.data.get("bar", false):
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
	if best.data.get("bar", false) and _seat_ok():
		# A drink: he orders from his place at the table, the boss brings it.
		go_to(seat_spot())
		_look = seat.global_position + Vector3(0, 0.75, 0)
		state = "go_cmd"
		timer = 40.0
		return
	target = best
	slot = _roomy_slot(best)
	best.reserve(slot, self)
	var sw := best.slot_world(slot)
	go_to(_room_at(sw[0], best.global_position))
	state = "go"
	timer = 40.0


## The free place of `p` with the most room round it: at a table that is also the bar, the
## places at the bar are the seats of those sitting at it (he would walk into them).
func _roomy_slot(p: Placeable) -> int:
	var best := p.free_slot()
	var best_room := -1.0
	for i in p.slot_users.size():
		if p.slot_users[i] != null and is_instance_valid(p.slot_users[i]):
			continue
		var room := _room((p.slot_world(i)[0] as Vector3))
		if room > best_room:
			best_room = room
			best = i
	return best


## How far the nearest other person is from `at` (flat), up to 9 m.
func _room(at: Vector3) -> float:
	var near := 9.0
	for o in world.npc_root.get_children():
		if o is Npc and o != self and not o.ko and not o.thrown:
			near = minf(near, Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length())
	return near


## `at`, or a step back from the thing (away from `center`) while someone stands there.
func _room_at(at: Vector3, center: Vector3) -> Vector3:
	if _room(at) >= ROOM:
		return at
	var out := Vector3(at.x - center.x, 0.0, at.z - center.z).normalized()
	for k in [1, 2]:
		var p := world.client_point(at + out * ROOM * k)
		if _room(p) >= ROOM:
			return p
	return world.client_point(at + out * ROOM * 2.0)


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
	# What he feels like: mostly something he sees on tap, now and then a beer the bar could
	# have (its level allows it) but has not plugged in: he makes do, and it is counted.
	var known := Catalog.DRINKS.keys().filter(func(k: String) -> bool: return int(Catalog.DRINKS[k].level) <= Game.level)
	var wish: String = on_tap[randi() % on_tap.size()] if randf() < 0.6 or known.is_empty() else known[randi() % known.size()]
	order = wish if wish in on_tap else on_tap[randi() % on_tap.size()]
	if caractere == "radin":
		# The cheapest there is, whatever he fancied.
		on_tap.sort_custom(func(a: String, b: String) -> bool: return int(Catalog.DRINKS[a].get("prix", 3)) < int(Catalog.DRINKS[b].get("prix", 3)))
		order = on_tap[0]
		wish = order
	var d: Dictionary = Catalog.DRINKS[order]
	var text: String = d.asks[randi() % d.asks.size()]
	if wish != order:
		text = "Pas de %s ? Bon… %s alors." % [Catalog.DRINKS[wish].marque, d.name]
		sat -= 2.0
		Game.tonight.demande[wish] = int(Game.tonight.demande.get(wish, 0)) + 1
	timer = SERVE_PATIENCE * randf_range(0.85, 1.15) * (2.0 if caractere == "pilier" else 1.0)
	_order_time = timer
	say(text, (d.color as Color).lerp(Color.WHITE, 0.45), 2.0)
	_show_order()
	if caractere == "genereux" and randf() < 0.7:
		round_for_table()


## The bubble shows a little glass of what he wants, over his patience running out.
func _show_order() -> void:
	if need_bubble == null or not Catalog.DRINKS.has(order):
		return
	var d: Dictionary = Catalog.DRINKS[order]
	need_bubble.show_order(d.color, bool(d.get("foam", false)), 1.0 - clampf(timer / maxf(_order_time, 0.1), 0.0, 1.0), order)


## Served by Sophie: a decent glass, poured off-screen (still costs a glass and a demi).
func serve() -> void:
	if state != "commande":
		return
	var bar := Bar.of(world)
	if bar == null:
		return
	var can := Bar.tap_of(order) < 0
	if not bar.staff_pour(order):
		return
	Sfx.play_at("click" if can else "pour", global_position, 1.0)
	receive({"drink": order, "fill": 1.0 if can else 0.88, "quality": "bien", "can": can})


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
	# Pays the beer's price into the till of the counter; a perfect pint earns a tip (double
	# for a slow one, like the Guignasse).
	var p := target
	if p == null or not is_instance_valid(p):
		# Ordered at his table: he pays into the counter's till all the same.
		var bar := Bar.of(world)
		p = bar.counter if bar else null
	var price := int(Catalog.DRINKS[order].get("prix", 3))
	if caractere == "radin" and price > 1:
		price -= 1
		ClientTrait.say(self, "Je te dois un euro de moins, hein, elle était pas pleine.", Color(1, 0.85, 0.6))
	var res := "ok"
	if caractere == "fantome" and randf() < 0.6:
		# "I'll pay you later": on his slate, until the boss asks for it.
		owes += price
		res = "ardoise"
		ClientTrait.say(self, ["Je te paie après, promis !", "Mets-le sur mon ardoise.", "Je repasse te payer, t'inquiète."][randi() % 3], Color(0.85, 0.85, 1.0))
	elif p:
		res = p.use_done(1.0, price)
	else:
		Game.add_money(price, "Vente · %s" % Catalog.DRINKS[order].marque)
	if res == "ok":
		Game.sale(order, price)
		_trait_paid(p)
	if drunk >= SERVED_DRUNK:
		# Serving a man who can hardly stand: the licence will hear of it.
		Game.tonight.servi_ivre = int(Game.tonight.get("servi_ivre", 0)) + 1
		Game.incident("servi ivre", display_name)
	if res == "ok" and q == "parfait" and p and caractere != "radin":
		var tip := 2 if float(Catalog.DRINKS[order].get("tirage", 1.0)) >= 1.0 else 4
		p.cash = mini(p.cash + tip, int(p.data.get("cap", 60)))
	sat += 9.0 * mood * bonus
	Game.add_reputation(0.25 * mood * bonus)
	if q == "leger":
		sat -= 4.0
	visits += 1
	_drop_target("")
	_start_drinking(g)
	Paiement.tend(self)          # the beer in one hand, the money held out with the other
	return true


# ---------------------------------------------------------------- drinking around

## The glass in his hand is a Chope his body holds and sips from (as fast as he is thirsty),
## beer down his chin; empty, he puts it down where he stands: a dirty glass to pick up.
var _glass: Chope
var _move_t := 0.0


func _start_drinking(g: Dictionary) -> void:
	state = "boire"
	timer = ClientTrait.drink_time(caractere, randf_range(24.0, 40.0) * (1.0 + clampf(world.beauty(), -1.0, 4.0) * 0.12))
	avatar.gesture("interact-right", 0.5)
	_glass = Chope.make_can(world) if g.get("can", false) else Chope.make(world)
	_glass.set_drink(g.drink)
	_glass.set_fill(float(g.fill))
	_glass.rb.global_position = avatar.global_position + avatar.global_basis.z * 0.4 + Vector3(0, 1.1, 0)
	avatar.take(_glass)
	if takeaway:
		say(["À emporter, merci !", "J'la bois en route !", "Pas de place, tant pis, salut !"][randi() % 3], Color(1, 1, 1), 1.8)
		_leave(true)
		return
	_drink_spot()


var _stand_at: Placeable


## His place at a table (his seat, standing or not), for the whole visit: tables bring people (World.table_places), he
## orders from his place and drinks at it. Places are kept on the table (meta "places").
var seat: Placeable
var seat_i := -1


static func places_of(t: Placeable) -> Array:
	var n := int(t.data.get("standing", 0))
	var pl: Array = t.get_meta("places", [])
	pl.resize(n)
	for i in n:
		if pl[i] != null and not is_instance_valid(pl[i]):
			pl[i] = null
	t.set_meta("places", pl)
	return pl


func _seat_ok() -> bool:
	return seat != null and is_instance_valid(seat) and not seat.is_queued_for_deletion()


## A free place at a table, the nearest one (none: he does as before, the counter).
func _claim_seat() -> void:
	if _seat_ok() or role != "client":
		return
	var best: Placeable = null
	var best_i := -1
	var best_d := INF
	for t in world.placed_root.get_children():
		if not (t is Placeable) or int(t.data.get("standing", 0)) <= 0 or t.is_queued_for_deletion():
			continue
		var pl := places_of(t)
		for i in pl.size():
			if pl[i] == null:
				var d := global_position.distance_to(t.global_position) + randf() * 2.0
				if d < best_d:
					best_d = d
					best = t
					best_i = i
	if best:
		var pl := places_of(best)
		pl[best_i] = self
		best.set_meta("places", pl)
		seat = best
		seat_i = best_i


func _release_seat() -> void:
	if _seat_ok():
		var pl := places_of(seat)
		if seat_i < pl.size() and pl[seat_i] == self:
			pl[seat_i] = null
			seat.set_meta("places", pl)
	seat = null
	seat_i = -1


## Where he stands at his table: the places spread round it (an ellipse a little bigger
## than the top).
func seat_spot() -> Vector3:
	# At a bar (the boss's table), the places are its clients' side, where they order.
	if seat.data.get("bar", false) and seat_i < seat.slot_defs.size():
		return world.client_point(seat.slot_world(seat_i)[0])
	var n := maxi(1, int(seat.data.get("standing", 1)))
	var a := TAU * (float(seat_i) + 0.5) / n
	var half := Vector2(seat.size.x, seat.size.y) * 0.5 + Vector2(0.4, 0.4)
	var local := Vector3(cos(a) * half.x, 0, sin(a) * half.y)
	return world.client_point(seat.global_position + local.rotated(Vector3.UP, seat.rotation.y))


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
	if _seat_ok():
		go_to(seat_spot())
		_look = seat.global_position + Vector3(0, 0.75, 0)
		_move_t = 999.0
		return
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
		# Somewhere a few steps away (not right where he got his glass).
		to = world.wander_point(global_position)
		for _k in 6:
			if to.distance_to(global_position) > 1.5:
				break
			to = world.wander_point(global_position)
		_look = Vector3.ZERO
	go_to(to)
	_move_t = randf_range(9.0, 16.0)


func _drink_tick(delta: float) -> void:
	if _glass == null:
		_finish_drinking()
		return
	if not arrived():
		return
	if randf() < delta * 0.02:
		say(Catalog.HAPPY_LINES[randi() % Catalog.HAPPY_LINES.size()], UiTheme.GOOD)
	# Now and then he leaves his glass on his table to go and play a round.
	if timer > 10.0 and randf() < delta * 0.012 and world.attractions().size() > 1 and _park_glass():
		state = "choose"
		return
	_move_t -= delta
	if _move_t <= 0.0 and timer > 8.0:
		_drink_spot()
	if timer <= 0.0:
		_finish_drinking()


func _finish_drinking() -> void:
	_release_stand()
	_drop_glass()
	_look = Vector3.ZERO
	state = "choose"


## Puts down (or lets go of) the glass in his hand.
func _drop_glass() -> void:
	if _glass and avatar.glass == _glass:
		avatar.let_go()
	_glass = null


## The body let go of a glass (empty, or as he fell): it becomes a dirty glass on the nearest
## surface, for the boss or the staff to pick up.
func _glass_dropped(g: Chope) -> void:
	if g == _glass:
		_glass = null
	if not is_instance_valid(g.rb):
		return
	var at := g.rb.global_position
	if caractere == "con" and g.is_can and g.fill < 0.1 and world and randf() < 0.75:
		var v := world.random_client(at, self)
		if v and v.global_position.distance_to(at) < 9.0:
			g.rb.queue_free()
			ClientTrait.throw_can(self, v)
			return
	if g.fill > 0.05:
		# Spilt on the way down: beer paid for, but on the floor.
		Game.lost(g.drink, g.fill)
	if world and g.is_can:
		# A can: it falls from his hand and lies where it ends up, for someone to pick up.
		EmptyCan.adopt(world, g)
		return
	g.rb.queue_free()
	if world:
		DirtyGlass.put_down(world, at, global_position)


func _exit_tree() -> void:
	_release_seat()
	if parked and is_instance_valid(parked.rb):
		parked.rb.queue_free()
	if ragdoll and is_instance_valid(ragdoll) and not ragdoll.is_queued_for_deletion():
		ragdoll.queue_free()
	if _glass and is_instance_valid(_glass.rb):
		_glass.rb.queue_free()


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
	if res != "cassé" and p.data.get("serves", {}).has("vessie"):
		avatar.belly *= 0.3     # what he drank, gone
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
	_parked_away = false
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
	if caractere == "pilier":
		return      # never a word against the house
	if role == "client":
		Game.complain(reason)
	var lines: Array = Catalog.GRUMBLE_LINES.get(reason, [])
	if lines.size() > 0:
		say(lines[randi() % lines.size()], Color(1, 0.75, 0.55))


## A client with no place at a table (see "arrive"): served at the bar, he leaves with his can.
var takeaway := false


func _leave(keep_glass := false) -> void:
	if not keep_glass:
		_drop_glass()
	_abandon_parked()
	_release_stand()
	_release_seat()
	if target and is_instance_valid(target):
		target.release(self)
	target = null
	avatar.set_process(true)
	_look = Vector3.ZERO
	state = "leave"
	_has_dest = false


func _depart() -> void:
	# A can taken away goes with him.
	if _glass and avatar.glass == _glass:
		avatar.dropped = func(_g: Chope) -> void: pass
		avatar.let_go()
		if is_instance_valid(_glass.rb):
			_glass.rb.queue_free()
		_glass = null
	if owes > 0:
		Game.toast.emit("%s est parti sans payer son ardoise (%s)" % [display_name, Game.fmt(owes)], UiTheme.BAD)
		Game.incident("ardoise", display_name)
	if caractere == "critique":
		ClientTrait.review(self)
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
		var machines := world.attractions().filter(func(p: Placeable) -> bool: return not p.broken and not p.data.get("bar", false))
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
	collision_layer = 0
	avatar.knock_down(push)
	ragdoll = avatar.doll()
	Sfx.play_at("thud", global_position, 0.6, 2.0)
	say("Dans les pommes !", Color(1, 0.6, 0.6), 2.0)
	Game.tonight.fights += 1
	Game.incident("KO", display_name)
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
	if ragdoll == null or not is_instance_valid(ragdoll):
		ragdoll = avatar.doll()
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
	ragdoll = null
	avatar.get_up()
	collision_layer = LAYER_CHARS
	if _drunk_fall:
		_drunk_fall = false
		drunk = maxf(0.0, drunk - 0.15)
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
	var fling := dir * 11.0 + Vector3(0, 5.5, 0)
	var was_ko := ko
	ko = true
	thrown = true
	if not was_ko:
		collision_layer = 0
		_leave_slot()
		avatar.knock_down(fling)
		ragdoll = avatar.doll()
	elif ragdoll and is_instance_valid(ragdoll):
		ragdoll.push(fling)
	ko_timer = 3.5
	say("Je reviendrai !", UiTheme.BAD, 2.0)
	Sfx.play_at("thud", global_position, 1.3, 2.0)
	Game.tonight.kicked += 1
	Game.incident("expulsé", display_name)
	Game.add_reputation(2.0)
	world.thrown_out(self)


var _punches := 0


## The boss's fist landed on him at `at`, pushing along `dir`. A troublemaker shows himself
## and goes down on the third; a client takes it badly, and so does the bar's name.
func punched(at: Vector3, dir: Vector3) -> void:
	if ko or thrown:
		return
	_punches += 1
	avatar.flop.hit(at, (dir + Vector3(0, 0.15, 0)) * randf_range(55.0, 80.0))
	Sfx.play_at("thud", at, randf_range(1.3, 1.6), -2.0)
	if is_trouble:
		_reveal()
		if _punches >= 3:
			knock_out(dir * 4.0 + Vector3(0, 2.5, 0))
			say("Pitié !", UiTheme.BAD, 1.5)
		else:
			say(["Aïe !", "Hé, doucement !", "Tu vas voir !"][randi() % 3], UiTheme.BAD, 1.2)
		return
	if role != "client":
		say("Hé patron, c'est moi !", Color(1, 0.8, 0.6), 1.5)
		return
	if caractere == "raleur" and not calmed:
		# The one everyone was waiting for: he shuts up, the room is grateful.
		calmed = true
		_punches = 0
		ClientTrait.say(self, "Bon… ok, ok. Je me tais.", Color(0.85, 0.85, 1.0))
		for o: Npc in ClientTrait.near_clients(self, 7.0):
			o.sat += 6.0
			if randf() < 0.4:
				ClientTrait.say(o, ["Bien fait !", "Enfin le silence.", "Merci patron !"][randi() % 3], UiTheme.GOOD, 1.8)
		Game.add_reputation(0.4)
		Game.toast.emit("Le râleur s'est calmé : la salle applaudit", UiTheme.GOOD)
		return
	sat -= 35.0
	Game.add_reputation(-1.0)
	Game.incident("coup de poing", display_name)
	if _punches >= 3:
		knock_out(dir * 4.0 + Vector3(0, 2.5, 0))
		return
	say(["Mais t'es malade ?!", "Aïe ! Pourquoi ?!", "Je me casse !"][randi() % 3], UiTheme.BAD, 1.5)
	if _punches >= 2 and state not in ["leave", "depart"]:
		_leave()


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
		if c.get("kind", "") in ["verre", "canette"] and c.get("drink", "") != "":
			return {"text": "Servir %s" % Catalog.DRINKS[c.drink].name, "time": 0.0, "job": "give", "verb": "Service"}
		if drunk >= REFUSE_FROM:
			# He wants another one, and he can hardly stand: the boss may say no.
			return {"text": "Refuser de servir %s (ivre à %d %%)" % [display_name, roundi(drunk * 100.0)], "time": 0.9, "job": "refuse", "verb": "Refus"}
		return {"text": "Il veut %s" % want, "time": 1.0, "job": "hint"}
	if state == "commande" and not ko and r == "caisse":
		return {"text": "Servir %s" % display_name, "time": 1.1, "job": "serve", "verb": "Service"}
	if ko:
		return {"text": "Réveiller %s (verre d'eau)" % display_name, "time": 1.0, "job": "wake", "verb": "Réveil"}
	if owes > 0 and r == "patron":
		return {"text": "Réclamer l'ardoise de %s (%s)" % [display_name, Game.fmt(owes)], "time": 0.8, "job": "ardoise", "verb": "Ardoise"}
	# The boss looking right at a client reads how he feels (see Player._update_focus).
	if r == "patron" and mind and not is_trouble and state != "leave":
		var who := display_name if caractere == "" else "%s (%s)" % [display_name, ClientTrait.name_of(caractere)]
		return {"text": "%s · %s" % [who, mind.summary(sat)], "time": 1.0, "job": "info"}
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
			if c.get("kind", "") in ["verre", "canette"] and c.get("drink", "") != "":
				var can: bool = c.kind == "canette"
				var info := {"drink": c.drink, "fill": 1.0 if can else float(c.get("fill", 0.9)), "quality": "bien" if can else str(c.get("quality", "bien")), "can": can}
				if c.drink != order:
					avatar.gesture("emote-no", 1.0)
				if receive(info):
					_actor.carry = {}
					if _glass and is_instance_valid(_glass.rb) and _actor.has_method("land_on"):
						_actor.land_on(_glass.rb)
					Sfx.play_at("click", global_position + Vector3(0, 1.1, 0), 1.5, -10.0)
		"refuse":
			refuse()
		"ardoise":
			if owes > 0:
				Game.add_money(owes, "Ardoise · %s" % display_name)
				if _actor.has_method("collect_fx"):
					_actor.collect_fx(global_position + Vector3(0, 1.3, 0), owes)
				Sfx.play_at("cash", global_position)
				ClientTrait.say(self, ["Ah oui… j'avais complètement oublié.", "Bon, bon, tiens.", "T'as une sacrée mémoire, toi."][randi() % 3], Color(0.85, 0.85, 1.0))
				owes = 0
		"wake":
			Sfx.play_at("splat", global_position, 1.2)
			ko_timer = 0.0
			wake_up()


## The boss will not serve him another: he grumbles and goes home (most of the time), or
## takes it badly. No sale, but no man out cold on the floor either.
func refuse() -> void:
	if state != "commande":
		return
	Game.tonight.refus = int(Game.tonight.get("refus", 0)) + 1
	Game.incident("refusé", display_name)
	say(["Quoi ?! Juste une petite dernière…", "T'es pas drôle, patron.", "Bon, bon… j'rentre.", "C'est un scandale !"][randi() % 4], Color(1, 0.75, 0.55), 2.5)
	sat -= 6.0
	_drop_target("")
	_leave()


func hold_pos() -> Vector3:
	if ragdoll and is_instance_valid(ragdoll):
		return ragdoll.center()
	return global_position


# ---------------------------------------------------------------- traits of character

## Paid for his glass: what his trait adds (a round paid by a generous mate, a scratch card).
func _trait_paid(p: Placeable) -> void:
	if has_meta("tournee"):
		# A round the generous one paid for: a euro more in the till and a happy face.
		var by: String = get_meta("tournee")
		remove_meta("tournee")
		sat += 5.0
		if p:
			p.cash = mini(p.cash + 1, int(p.data.get("cap", 60)))
		ClientTrait.say(self, "Merci %s !" % by, UiTheme.GOOD, 1.8)
	match caractere:
		"grincheux":
			if visits == 0:
				sat += 15.0
				ClientTrait.say(self, "Ahhh… ça va mieux. Salut tout le monde !", UiTheme.GOOD)
		"gratteur":
			Game.add_money(2, "Ticket à gratter · %s" % display_name)
			if randf() < 0.12:
				ClientTrait.say(self, "J'AI GAGNÉ ! Tournée générale !", Color(1, 0.9, 0.4), 3.0)
				Game.toast.emit("%s a gagné au grattage et paie sa tournée" % display_name, Color(1, 0.85, 0.4))
				round_for_table()
			else:
				ClientTrait.say(self, ["Perdu… comme d'hab.", "Rien. La prochaine, c'est la bonne.", "Grrr, à un numéro près !"][randi() % 3], Color(0.85, 0.85, 1.0), 1.8)


## Le Généreux (or a lucky scratcher) buys a round for his table: those at it with nothing in
## hand order too. No table, no round.
func round_for_table() -> int:
	if not _seat_ok():
		return 0
	var n := 0
	for o in world.npc_root.get_children():
		if o is Npc and o != self and o.seat == seat and o._glass == null and not o.ko \
				and o.state in ["choose", "wander", "go", "use", "pique_reste"]:
			o.join_round(display_name)
			n += 1
	if n > 0:
		ClientTrait.say(self, "C'est ma tournée !", Color(1, 0.9, 0.5), 2.0)
		Game.toast.emit("%s paie sa tournée : %d de plus à sa table" % [display_name, n], Color(1, 0.85, 0.4))
	return n


func join_round(by: String) -> void:
	if not _seat_ok():
		return
	set_meta("tournee", by)
	if target and is_instance_valid(target):
		target.release(self)
	target = null
	avatar.set_process(true)
	go_to(seat_spot())
	_look = seat.global_position + Vector3(0, 0.75, 0)
	state = "go_cmd"
	timer = 40.0


## His glass, put down on his table while he is off somewhere: he remembers it and comes
## back for it (a pique-assiette may get there first).
var parked: Chope
var _parked_timer := 0.0
var _parked_away := false


func _table_top() -> Vector3:
	var spot := seat_spot()
	var c := seat.global_position
	var p := spot.lerp(Vector3(c.x, spot.y, c.z), 0.55)
	return Vector3(p.x, seat.global_position.y + seat.height + 0.005, p.z)


## Leaves the glass in his hand on his table. False when he can't (no table, nearly empty).
func _park_glass() -> bool:
	if _glass == null or avatar.glass != _glass or not _seat_ok() or _glass.fill < 0.2 or not is_instance_valid(_glass.rb):
		return false
	var g := _glass
	avatar.dropped = func(_g: Chope) -> void: pass
	avatar.let_go()
	avatar.dropped = _glass_dropped
	g.grab()
	var half := (Chope.CAN_H if g.is_can else Chope.H) * 0.5
	g.rb.global_transform = Transform3D(Basis(), _table_top() + Vector3(0, half, 0))
	parked = g
	_glass = null
	_parked_timer = maxf(timer, 8.0)
	_parked_away = true
	_release_stand()
	_look = Vector3.ZERO
	return true


func _go_back_to_glass() -> void:
	if parked == null or not is_instance_valid(parked.rb):
		parked = null
		state = "choose"
		return
	go_to(world.client_point(parked.rb.global_position))
	state = "reprend"
	timer = 30.0


## Gone home without it: it stays there, a dirty glass for the boss.
func _abandon_parked() -> void:
	if parked == null:
		return
	if is_instance_valid(parked.rb):
		var at := parked.rb.global_position
		if parked.fill > 0.05:
			Game.lost(parked.drink, parked.fill)
		if world and parked.is_can:
			EmptyCan.adopt(world, parked)
		else:
			parked.rb.queue_free()
			if world:
				DirtyGlass.put_down(world, at, at)
	parked = null


## Le Pique-assiette goes for someone's glass left on a table.
func start_pique(owner_: Npc) -> void:
	_drop_glass()
	_other = owner_
	_phase = 0
	go_to(world.client_point(owner_.parked.rb.global_position))
	state = "pique"
	timer = 25.0


## Le Dragueur goes and chats someone up.
func start_drague(o: Npc) -> void:
	_other = o
	_phase = 0
	go_to(world.client_point(o.global_position + (global_position - o.global_position).normalized() * 0.9))
	state = "drague"
	timer = 25.0


## Le Chanteur off to his corner, glass in hand.
func start_chant(at: Vector3) -> void:
	_release_stand()
	_phase = 0
	go_to(at)
	state = "chante"
	timer = 30.0


## Goes for someone who wronged him (his glass drunk, a can in the face…).
func fight(o: Npc, line: String) -> void:
	if ko or thrown or o == null or not is_instance_valid(o) or o.ko:
		return
	# His glass waits on his table (he'll come back for it), or it goes flying.
	if _park_glass():
		_parked_away = false
	else:
		_drop_glass()
	if target and is_instance_valid(target):
		target.release(self)
	target = null
	avatar.set_process(true)
	_other = o
	state = "baston"
	timer = 10.0
	ClientTrait.say(self, line, UiTheme.BAD, 2.0)


## Le Maladroit: the glass slips, beer on the floor, he orders another.
func spill() -> void:
	if _glass == null or not is_instance_valid(_glass.rb):
		return
	var g := _glass
	var at := g.rb.global_position
	Game.lost(g.drink, g.fill)
	avatar.dropped = func(_g: Chope) -> void: pass
	avatar.let_go()
	avatar.dropped = _glass_dropped
	g.rb.queue_free()
	_glass = null
	world.spawn_mess("flaque", Vector3(at.x, 0.0, at.z))
	if not g.is_can:
		world.spawn_mess("bris", Vector3(at.x + 0.3, 0.0, at.z))
	Sfx.play_at("splat", at, 1.3)
	ClientTrait.say(self, ["Oups !", "Oh non, ma bière…", "C'est pas moi, c'est la table !"][randi() % 3], Color(1, 0.85, 0.6))
	visits = maxi(0, visits - 1)
	_release_stand()
	_look = Vector3.ZERO
	state = "choose"


func _back_to_drink() -> void:
	_other = null
	_phase = 0
	if _glass:
		state = "boire"
		_drink_spot()
	else:
		state = "choose"


func _trait_state_tick(delta: float) -> void:
	match state:
		"reprend":
			if parked == null or not is_instance_valid(parked.rb):
				parked = null
				state = "choose"
				return
			if arrived() or global_position.distance_to(parked.rb.global_position) < 1.0:
				var g := parked
				parked = null
				var thief = g.rb.get_meta("pique") if g.rb.has_meta("pique") else null
				if g.rb.has_meta("pique"):
					g.rb.remove_meta("pique")
				avatar.take(g)
				_glass = g
				state = "boire"
				timer = _parked_timer
				if _seat_ok():
					_look = seat.global_position + Vector3(0, 0.75, 0)
				_move_t = 999.0
				if thief != null and is_instance_valid(thief) and not thief.ko and thief.global_position.distance_to(global_position) < 12.0:
					Game.toast.emit("%s a bu dans le verre de %s : ça va mal finir" % [thief.display_name, display_name], UiTheme.BAD)
					fight(thief, ["Tu bois dans mon verre, toi ?!", "Hé ! C'était MA bière !", "Elle était pleine y'a deux minutes !"][randi() % 3])
			elif timer <= 0.0:
				_abandon_parked()
				state = "choose"
		"pique":
			if _other == null or not is_instance_valid(_other) or _other.parked == null or not is_instance_valid(_other.parked.rb):
				_back_to_drink()
				return
			var g: Chope = _other.parked
			if global_position.distance_to(g.rb.global_position) < 1.1 or arrived():
				g.set_fill(maxf(0.0, g.fill - 0.35))
				drunk += 0.08
				g.rb.set_meta("pique", self)
				_look = g.rb.global_position
				avatar.gesture("interact-right", 0.8)
				ClientTrait.say(self, ["Mmh, gratuit !", "Il en voudra pas, il est parti.", "Juste une gorgée…"][randi() % 3], Color(0.85, 0.85, 1.0))
				state = "pique_reste"
				timer = randf_range(4.0, 8.0)
			elif timer <= 0.0:
				_back_to_drink()
		"pique_reste":
			if timer <= 0.0:
				_look = Vector3.ZERO
				_back_to_drink()
		"drague":
			if _other == null or not is_instance_valid(_other) or _other.ko or _other.state == "leave":
				_back_to_drink()
				return
			if _phase == 0:
				if global_position.distance_to(_other.global_position) < 1.4 or arrived():
					_phase = 1
					timer = 6.0
				elif timer <= 0.0:
					_back_to_drink()
				return
			_has_dest = false
			_look = _other.global_position + Vector3(0, 1.6, 0)
			_other._look = global_position + Vector3(0, 1.6, 0)
			if fmod(timer, 2.0) < delta:
				ClientTrait.say(self, ClientTrait.DRAGUE[randi() % ClientTrait.DRAGUE.size()], Color(1, 0.8, 0.9), 1.8)
			if timer <= 0.0:
				var o := _other
				var r := randf()
				if r < 0.45:
					o.sat -= 8.0
					ClientTrait.say(o, ["Lâche-moi, tu veux ?", "Non merci.", "Va voir ailleurs."][randi() % 3], Color(1, 0.75, 0.55), 2.0)
					if randf() < 0.15:
						o.fight(self, "Bon, t'as pas compris ?!")
				elif r < 0.7:
					o.sat += 8.0
					o.max_visits += 1
					o.timer += 10.0
					ClientTrait.say(o, ["Hihi, t'es bête.", "Bon… un dernier verre alors.", "Tu me fais rire, toi."][randi() % 3], UiTheme.GOOD, 2.0)
				else:
					ClientTrait.say(o, "Mouais.", Color(0.85, 0.85, 1.0), 1.5)
				o._look = Vector3.ZERO
				_back_to_drink()
		"chante":
			if _phase == 0:
				if arrived():
					_phase = 1
					timer = randf_range(16.0, 24.0)
					Game.toast.emit("%s (chanteur) pousse la chansonnette dans un coin" % display_name, Color(1, 0.85, 0.4))
				elif timer <= 0.0:
					_back_to_drink()
				return
			_look = Vector3.ZERO
			if fmod(timer, 0.8) < delta:
				_note()
				avatar.gesture("emote-yes", 0.6)
			if fmod(timer, 3.0) < delta:
				for o: Npc in ClientTrait.near_clients(self, 7.0):
					if o.has_meta("chant"):
						continue
					o.set_meta("chant", true)
					if randf() < 0.6:
						o.sat += 6.0
						if o.state == "boire":
							o.timer += 6.0
						if randf() < 0.4:
							ClientTrait.say(o, ["Une autre !", "Ouaiiis !", "Il chante bien, le bougre."][randi() % 3], UiTheme.GOOD, 1.6)
					else:
						o.sat -= 5.0
						if randf() < 0.4:
							ClientTrait.say(o, ["Par pitié, qu'il se taise.", "Mes oreilles…", "Faux, c'est faux !"][randi() % 3], Color(1, 0.75, 0.55), 1.6)
			if timer <= 0.0:
				_back_to_drink()
		"baston":
			if _other == null or not is_instance_valid(_other) or _other.ko or _other.thrown:
				_back_to_drink()
				return
			var d := global_position.distance_to(_other.global_position)
			if d > 1.2:
				if not _has_dest or _dest.distance_to(_other.global_position) > 0.8:
					go_to(_other.global_position)
				if timer <= 0.0:
					_back_to_drink()
				return
			_has_dest = false
			_look = _other.global_position
			avatar.gesture("attack-melee-right", 0.6)
			Sfx.play_at("thud", global_position, 0.8)
			var push := (_other.global_position - global_position).normalized() * 5.0 + Vector3(0, 3, 0)
			_other.knock_out(push, self)
			_back_to_drink()


## A note rising from Le Chanteur's head.
func _note() -> void:
	var l := Label3D.new()
	l.text = ["♪", "♫", "♬"][randi() % 3]
	l.font_size = 72
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color.from_hsv(randf(), 0.5, 1.0)
	world.add_child(l)
	var a := global_position + Vector3(randf_range(-0.2, 0.2), 1.95, randf_range(-0.2, 0.2))
	l.global_position = a
	var tw := l.create_tween()
	tw.tween_property(l, "global_position", a + Vector3(randf_range(-0.4, 0.4), 0.9, randf_range(-0.4, 0.4)), 1.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.6)
	tw.tween_callback(l.queue_free)
	Sfx.play_at("click", global_position, randf_range(1.8, 2.6), -16.0)
