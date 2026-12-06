class_name PoteBody
extends Node3D

## One pote's body: everything each sandbox (boire, piste, discussion...) built by hand,
## in one place.
## - The model, and its modifiers in their order: GrooveWalk, DanceMoves, TalkMoves,
##   RecoverySteps, FightMoves (his hands: the glass), FloppyBody, PoteEyes (eyes, lids
##   and brows, modelled on the base), HandGrip (his fingers and thumb round what he holds).
## - Walking to a point, round the others in his way, wandering off his line as drunk as he
##   is; turning to face something; walk / idle clips.
## - His balance (Balance + RecoverySteps), falling (LimpBody) and getting up; out cold past
##   100 %, and up again a little soberer.
## - A glass in his hand he sips from whenever he stands about, beer down his chin, and the
##   empty put down at his feet (or over his shoulder).
##
## Driven (`driven`, the real game's Npc): his owner (a CharacterBody3D on the navmesh) moves
## him and turns him (`rotation.y`), and tells him how fast he goes (`drive_vel`); the body only
## shows it (walk / idle, softness, balance, glass, falls) and hands back the shove its feet
## are catching (`balance.u`). It also answers what the old Avatar was asked (play, gesture,
## locomote), so the rest of the game talks to it the same way.
##
## What he does with all that is up to his owner (an activity): it says where to go
## (`goal`, `going`), which way to face (`face`), whether he dances (`dancing`) and reads
## `arrived`. One body costs little when nothing happens: he thinks a few times a second.

signal fell
signal got_up
## Beer down his throat (share of a glass).
signal gulped(amount: float)

const MODEL := "res://models/potes/perso_metal.glb"
## Collision layers: the body standing (as the old Npc and the player: Npc.LAYER_CHARS), not
## the world's (1), so it is never baked into the navmesh nor taken for a wall.
const LAYER_CHARS := 4
## The t-shirts there are (pictures for the shirt's pattern, see tools/blender/tshirt_appliquer.py):
## each pote puts one on at random.
const TSHIRTS := "res://models/potes/tshirts"
## The haircuts on the model ("cheveux_<name>", see tools/blender/base_cheveux.py): each pote
## gets one at random, or none (bald, BALD of them), in a colour of HAIR_COLORS; his brows
## take the same colour.
const HAIRCUTS := ["mulet", "crete", "couronne", "banane", "bol", "dreads", "catogan", "emo",
		"annees80", "moumoute", "pics", "raie", "rabat"]
const BALD := 0.15
## Colour, how often (the bright ones are rarer, more so on a sensible cut).
const HAIR_COLORS := [
	[Color("1c1714"), 4.0], [Color("3b2416"), 4.0], [Color("6b4426"), 3.0], [Color("c9a15e"), 3.0],
	[Color("a8481c"), 2.0], [Color("8e8a86"), 1.2], [Color("e4e0d8"), 0.5],
	[Color("ff4fa3"), 0.5], [Color("2f63e8"), 0.4], [Color("39c94f"), 0.35], [Color("8a3fd1"), 0.35],
]
const HAIR_LOUD := ["crete", "pics", "emo", "annees80"]   # bright colours twice as likely
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 4.0
const BRAKE := 8.0
const TURN_RATE := 6.0
const WALK := 1.0               # m/s, sober (slower drunk)
const DRIFT := 0.45             # m/s his line wanders sideways, smashed
const THINK := Vector2(0.25, 0.4)
const ELBOW_ROOM := 0.75
const LOOK_AHEAD := 1.7
const PASS_WIDE := 0.75
const RISE_FROM := 1.4
const DOWN_TIME := Vector2(3.0, 5.0)
const OUT_AT := 1.0             # this drunk, he keels over
const OUT_TIME := Vector2(8.0, 12.0)
const SLEPT_OFF := 0.3
const SOBER := 0.0002           # a second, the drink wearing off
const SWAY_CHANCE := 0.03       # per decision, smashed (by drunk⁴)
const SWAY := Vector2(0.2, 0.8)
## Sips, s.
const LIFT := 0.5
const SWALLOW := Vector2(0.8, 1.6)
const LOWER := 0.45
const BETWEEN := Vector2(3.0, 25.0)     # between two sips: thirsty .. not (shorter drunk)
const GULP := 0.26              # of the glass a second at his lips
const GLASS_DRUNK := 0.12       # one glass, all of it
const TOSS_FROM := 0.55
const DRIBBLE := Vector2(6.0, 30.0)     # drops a second off his chin, sober .. smashed
## He walks like a self-balancing pendulum: he leans first where he wants to go (or back to
## stop), and his feet catch up with the lean, late. The rounder he is, the further he leans,
## the later he catches it and the more he sways (thin .. round, see roundness()).
const LEAN := Vector2(0.07, 0.3)        # rad, the most he leans
const LEAN_STIFF := Vector2(70.0, 16.0) # how fast the lean goes where he puts it
const LEAN_DAMP := Vector2(12.0, 4.2)   # (must stay above LEAN_CATCH: or he never settles)
const LEAN_CATCH := Vector2(5.0, 2.6)   # m/s² his feet speed up, leaning all the way
## His belly holds what he drank: it swells glass after glass, goes down slowly, and all at
## once at the toilets (Npc). How round he is: born so (plump) plus his belly.
const BELLY_GLASS := 0.3        # one glass, all of it
const BELLY_DOWN := 0.0015      # a second
const BELLY_MAX := 1.0
const BELLY_AT := 0.43          # height of the belly, share of the body
const BELLY_SIZE := 0.1         # how far it sticks out at most, share of the body's height

static var _scene: PackedScene
static var _stream_mesh: CylinderMesh
static var _shirts: Array[Texture2D] = []
## Only these t-shirts (names without .png), empty: all of them (set before the first pote).
static var shirt_filter: PackedStringArray = []
static var _shirt_mats := {}            # Texture2D -> the shirt's material with it
## Only these haircuts ("chauve": none), empty: all of them (set before the first pote).
static var hair_filter: PackedStringArray = []
static var _hair_mats := {}             # "<material name> <colour>" -> the material in it

var id := 0                     # also his place in the list the owner passes to tick()
var drunk := 0.0
## How much harder drink hits him (a client's trait: Le Petit Joueur 2.6, L'Éponge 0.45).
var drink_mult := 1.0
var plump := 0.0                # how round he was born (0 .. 0.5)
var belly := 0.0                # what he has drunk, still in him (0 .. BELLY_MAX)
var lean := Vector3.ZERO        # rad, world: towards where his body leans
var _lean_v := Vector3.ZERO
var _belly_mi: Array[MeshInstance3D] = []
var _belly_shown := -1.0
static var _bellied := {}       # skinned mesh -> its copy with a "ventre" blend shape
var room: Node3D                # where his rag doll goes
var drops: BeerDrops
var bounds := Rect2(-9, -9, 18, 18)
## func(pos: Vector3) -> Vector3: keeps him out of the furniture (optional).
var keep_out: Callable
## func(g: Chope): a glass he let go of (optional).
var dropped: Callable
## What he is up to, for his label.
var doing := ""

# What his owner wants this tick.
var goal := Vector3.ZERO
var going := false
var arrive := 0.15
var pace := 1.0
var face := Vector3.ZERO        # turn this way when not walking; ZERO: leave it
var dancing := false
var settled := false            # where he means to be: no elbowing the others
var may_sip := true
## How thirsty he is (0..1, his owner keeps it): how soon the next sip comes.
var thirst := 0.5

# Driven by an owner that moves itself (see above).
var driven := false
var drive_vel := Vector3.ZERO
## func(at: Vector3, yaw: float): the owner goes to where he gets up (driven only).
var placed: Callable
## On the floor until someone gets him up (get_up()): knocked out, not just fallen.
var stay_down := false
## Labels over his head (drunk %, what he does): the sandboxes show them, the game does not.
var show_label := true

# What he is.
var arrived := false
var vel := Vector3.ZERO
var down := false
var out_cold := false
var glass: Chope
var falls := 0

var anim: AnimationPlayer
var skel: Skeleton3D
var groove: GrooveWalk
var dance: DanceMoves
var talk: TalkMoves
var balance: Balance
var moves: FightMoves
var flop: FloppyBody
var eyes: PoteEyes
var grip: HandGrip
var solid: AnimatableBody3D

var _inst: Node3D
var _label: Label3D
var _bubble: Label3D
var _bubble_t := 0.0
var _stream: MeshInstance3D
var _shown := ""
var _there := false
var _avoid := Vector3.ZERO
var _dodge := 0.0
var _think := 0.0
var _stun := 0.0
var _down_t := 0.0
var _doll: LimpBody
var _rise := 1.0
var _rise_way := -1.0
var _sip_phase := 3
var _sip_t := 0.0
var _sip_dur := 1.0
var _sip_from := 0.0
var _drip := 0.0
var _dance_style := Vector4.ONE
var _dance_steps := 0.0
var _talk_size := 1.0
var _shirt: Texture2D
var _hair := ""                 # one of HAIRCUTS, "" bald
var _hair_color := Color.BLACK
var _kick := Vector3.ZERO
var _gesture := ""
var _gesture_t := 0.0


## A new pote standing at `at`, in `parent`.
static func create(parent: Node3D, at: Vector3, yaw: float, drunk_: float, id_: int, driven_ := false) -> PoteBody:
	if _scene == null:
		_scene = load(MODEL)
		_stream_mesh = CylinderMesh.new()
		_stream_mesh.top_radius = 0.017
		_stream_mesh.bottom_radius = 0.012
		_stream_mesh.height = 1.0
		_stream_mesh.radial_segments = 6
		_stream_mesh.rings = 1
	var p := PoteBody.new()
	p.driven = driven_
	p.id = id_
	p.drunk = drunk_
	p.room = parent
	parent.add_child(p)
	p.position = Vector3(at.x, 0.0, at.z)
	p.rotation.y = yaw
	# His own ways, kept through his falls.
	p._dance_style = Vector4(randf_range(0.5, 1.2), randf_range(0.3, 1.2), randf_range(0.0, 1.0), randf_range(0.3, 1.2))
	p._dance_steps = randf_range(0.0, 1.0) if randf() < 0.6 else 0.0
	p._talk_size = randf_range(0.6, 1.4)
	p.plump = pow(randf(), 1.6) * 0.5
	if _shirts.is_empty():
		for f in DirAccess.get_files_at(TSHIRTS):
			f = f.trim_suffix(".import")
			if not shirt_filter.is_empty() and not shirt_filter.has(f.get_basename()):
				continue
			if f.ends_with(".png") and not _shirts.any(func(t: Texture2D) -> bool: return t.resource_path.ends_with("/" + f)):
				var t := load(TSHIRTS + "/" + f) as Texture2D
				if t:
					_shirts.append(t)
	if not _shirts.is_empty():
		p._shirt = _shirts[randi() % _shirts.size()]
	p._pick_hair()
	p._think = randf_range(0.0, THINK.y)
	p._build_fixed()
	p._build_model()
	return p


## What stays through a fall: his solid shape, labels, the beer stream.
func _build_fixed() -> void:
	if driven:
		_build_labels()
		return
	solid = AnimatableBody3D.new()
	solid.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	solid.add_child(cs)
	solid.set_meta("pote", id)
	solid.collision_layer = LAYER_CHARS
	solid.collision_mask = 0
	add_child(solid)
	_build_labels()


func _build_labels() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 28
	_label.outline_size = 8
	_label.position = Vector3(0, 2.1, 0)
	add_child(_label)
	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.font_size = 44
	_bubble.outline_size = 12
	_bubble.position = Vector3(0, 2.45, 0)
	_bubble.visible = false
	add_child(_bubble)
	Chope._init_shared()
	_stream = MeshInstance3D.new()
	_stream.mesh = _stream_mesh
	_stream.material_override = Chope.beer_mat
	_stream.top_level = true
	_stream.visible = false
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)


## The model and its modifiers (new, or again after a fall).
func _build_model() -> void:
	var inst := _scene.instantiate() as Node3D
	inst.scale = Vector3.ONE * SCALE
	add_child(inst)
	_inst = inst
	var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for n in ["idle", "walk"]:
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.play("idle")
	ap.seek(randf() * 2.0)
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	groove = GrooveWalk.new()
	groove.player = ap
	groove.drunk = drunk
	sk.add_child(groove)
	dance = DanceMoves.new()
	dance.body = self
	dance.drunk = drunk
	dance.style = _dance_style
	dance.steps = _dance_steps
	dance.arms = randi() % 4
	sk.add_child(dance)
	talk = TalkMoves.new()
	talk.body = self
	talk.drunk = drunk
	talk.size = _talk_size
	sk.add_child(talk)
	balance = Balance.new()
	balance.drunk = drunk
	var steps := RecoverySteps.new()
	steps.balance = balance
	steps.body = self
	sk.add_child(steps)
	moves = FightMoves.new()
	moves.body = self
	moves.drunk = drunk
	moves.held_side = 1
	moves.upright = true
	moves.held_off = Vector3(Chope.R + 0.035, 0.02, 0.0)
	sk.add_child(moves)
	flop = FloppyBody.new()
	flop.drunk = drunk
	flop.catches = true
	sk.add_child(flop)
	eyes = PoteEyes.new()
	sk.add_child(eyes)
	grip = HandGrip.new()
	grip.moves = moves
	sk.add_child(grip)
	if _shirt:
		var top := inst.find_child("top__metal", true, false) as MeshInstance3D
		if top:
			if not _shirt_mats.has(_shirt):
				var m := top.get_active_material(0).duplicate() as BaseMaterial3D
				if m:
					m.albedo_texture = _shirt
				_shirt_mats[_shirt] = m
			if _shirt_mats[_shirt]:
				top.material_override = _shirt_mats[_shirt]
	_wear_hair(inst)
	_belly_mi.clear()
	_belly_shown = -1.0
	var ref := inst.find_child("base", true, false) as MeshInstance3D
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if ref and ref.mesh and mi.name in ["base", "top__metal", "bottom__pants"] and mi.mesh is ArrayMesh:
			mi.mesh = _with_belly(mi.mesh as ArrayMesh, ref.mesh.get_aabb(), _torso_binds(mi, sk))
			_belly_mi.append(mi)
	_show_belly()
	anim = ap
	skel = sk
	vel = Vector3.ZERO
	var bal := balance
	flop.knocked.connect(func(dv: Vector3) -> void: bal.push(dv))
	flop.reeling.connect(func(dir: Vector3) -> void: bal.doom(dir))
	flop.fell.connect(_fall)
	_show()


## His haircut and its colour, for good (kept through his falls).
func _pick_hair() -> void:
	var cuts: Array = HAIRCUTS.duplicate()
	var bald := BALD
	if not hair_filter.is_empty():
		cuts = cuts.filter(func(c: String) -> bool: return hair_filter.has(c))
		bald = 1.0 if cuts.is_empty() else (BALD if hair_filter.has("chauve") else 0.0)
	_hair = "" if randf() < bald or cuts.is_empty() else cuts[randi() % cuts.size()]
	var loud := HAIR_LOUD.has(_hair)
	var total := 0.0
	for i in HAIR_COLORS.size():
		total += _hair_weight(i, loud)
	var r := randf() * total
	for i in HAIR_COLORS.size():
		r -= _hair_weight(i, loud)
		if r <= 0.0:
			_hair_color = HAIR_COLORS[i][0]
			break
	# A little of his own in it: no two browns quite the same.
	_hair_color = _hair_color.lightened(randf_range(-0.08, 0.08)) if randf() < 0.5 else _hair_color.darkened(randf_range(0.0, 0.1))


static func _hair_weight(i: int, loud: bool) -> float:
	var w: float = HAIR_COLORS[i][1]
	return w * 2.0 if loud and i >= 7 else w


## Shows his haircut (the others go) in his colour, and his brows in it too.
func _wear_hair(inst: Node3D) -> void:
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("cheveux_"):
			if mi.name != "cheveux_" + _hair:
				mi.get_parent().remove_child(mi)
				mi.free()
				continue
			_tint(mi, "cheveux")
		elif mi.name == "yeux":
			_tint(mi, "brow")


## The surfaces of `mi` in the material called `mat_name`, in his hair's colour.
func _tint(mi: MeshInstance3D, mat_name: String) -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
		if m == null or m.resource_name != mat_name:
			continue
		var key := "%s %s" % [mat_name, _hair_color.to_html(false)]
		if not _hair_mats.has(key):
			var c := m.duplicate() as BaseMaterial3D
			c.albedo_color = _hair_color
			_hair_mats[key] = c
		mi.set_surface_override_material(s, _hair_mats[key])


# --- for the owner ----------------------------------------------------------------------

## Walk to `to` (on the floor), and stop within `within` of it.
func walk_to(to: Vector3, within := 0.15) -> void:
	if not going or goal.distance_squared_to(to) > 0.0004:
		_there = false
	goal = Vector3(to.x, 0.0, to.z)
	going = true
	arrive = within


## Stand where he is.
func stop() -> void:
	going = false
	_there = false
	arrived = false


## Busy with himself: on the floor, getting up, or catching his balance.
func busy() -> bool:
	return down or _stun > 0.0 or _rise < 1.0 or balance.active


func say(text: String, color := Color(1, 1, 1), time := 0.0) -> void:
	_bubble_t = time
	if _bubble.text == text and _bubble.modulate == color and _bubble.visible == (text != ""):
		return
	_bubble.text = text
	_bubble.modulate = color
	_bubble.visible = text != ""


## How much beer is left in his hand (0 with none).
func beer() -> float:
	return glass.fill if glass != null else 0.0


## A shove (m/s), at his chest.
func shove(push: Vector3) -> void:
	if not down:
		flop.hit(position + Vector3(0, 1.2, 0), push * 70.0)


## Takes the glass in his hand. The first sip comes soon.
func take(g: Chope) -> void:
	if glass != null:
		let_go()
	g.grab()
	glass = g
	moves.held = g.rb
	# What his hand closes on: the can is fatter than the glass, and sits off its middle.
	grip.shape = Vector3(Chope.CAN_R, Chope.CAN_R, Chope.CAN_H) if g.is_can else Vector3(Chope.R * 0.85, Chope.R, Chope.H)
	grip.centre = Vector3(Chope.R - Chope.CAN_R, 0.0, 0.0) if g.is_can else Vector3.ZERO
	# It sits against his palm, not in it (FightMoves has the thing on his middle's side).
	moves.held_off.x = grip.reach(SCALE) - grip.centre.x
	moves.sip = 0.0
	_sip_phase = 3
	_sip_t = 0.0
	_sip_dur = randf_range(0.6, 1.6)


## Lets go of the glass as it is.
func let_go() -> void:
	var g := glass
	_stream.visible = false
	glass = null
	moves.held = null
	moves.sip = 0.0
	if g == null:
		return
	g.release(vel + balance.u)
	if dropped.is_valid():
		dropped.call(g)


## Gets rid of what is left of him (the scene starts again).
func remove() -> void:
	if _doll and is_instance_valid(_doll):
		_doll.queue_free()
	if glass != null and is_instance_valid(glass.rb):
		glass.rb.queue_free()
	queue_free()


# --- each tick --------------------------------------------------------------------------

## The whole body for one tick. `others`: every pote in the room (PoteBody, `id` their
## place in it); one of them is looked at each tick for elbow room.
func tick(dt: float, others: Array, n_tick: int) -> void:
	if _bubble_t > 0.0:
		_bubble_t -= dt
		if _bubble_t <= 0.0:
			_bubble.visible = false
	eyes.look = talk.look_at
	eyes.drunk = minf(drunk, 1.0)
	eyes.talking = talk.talking
	if down:
		if not stay_down:
			_down_t -= dt
			if _down_t <= 0.0:
				_get_up()
		return
	drunk = maxf(0.0, drunk - SOBER * dt)
	belly = maxf(0.0, belly - BELLY_DOWN * dt)
	_show_belly()
	if _rise < 1.0:
		# Getting up: from flat on the floor, about his feet.
		_rise = minf(1.0, _rise + dt * 1.5)
		var e := _rise * _rise * (3.0 - 2.0 * _rise)
		rotation.x = _rise_way * RISE_FROM * (1.0 - e)
	_think -= dt
	if _think <= 0.0:
		_think = randf_range(THINK.x, THINK.y)
		_decide(others)
		if down:
			return
	var want := Vector3.ZERO
	var turn := Vector3.ZERO
	var bal := balance
	arrived = false
	if bal.active:
		# His feet are busy catching him: everything else waits.
		moves.reach = 0.0
		bal.step(global_position, global_basis, dt)
		if bal.failed:
			flop.fall()
			return
	elif _stun > 0.0:
		_stun -= dt
	elif not driven:
		if going:
			var to := goal - position
			to.y = 0.0
			var d := to.length()
			if d > (arrive * 2.0 if _there else arrive):
				_there = false
				want = _walk(to)
			else:
				_there = true
				arrived = true
		if want == Vector3.ZERO:
			turn = face
	# The dance eases in, and out (at once while his feet catch him).
	if dancing and not bal.active and _stun <= 0.0 and want == Vector3.ZERO:
		dance.level = minf(1.0, dance.level + dt / 0.8)
	else:
		dance.level = maxf(0.0, dance.level - dt / (0.16 if bal.active else 0.4))
	if driven or bal.active:
		# Moved by his owner, or his feet busy catching him: no leaning on top of it.
		_lean_v = Vector3.ZERO
		lean = lean.lerp(Vector3.ZERO, minf(1.0, dt * 8.0))
		_show_lean()
	if driven:
		# His owner moved him: show it.
		vel = drive_vel
		_gesture_tick(dt)
		_animate(vel)
		_sips(dt)
		return
	var v := _lean_walk(want, dt)
	if bal.active:
		v = vel.move_toward(want, (ACCEL if want.length() >= vel.length() else BRAKE) * dt)
	vel = v
	var n := others.size()
	if n > 1 and not bal.active and not settled:
		var o: PoteBody = others[(id + 1 + n_tick % (n - 1)) % n]
		if o != self and not o.down:
			var away := position - o.position
			away.y = 0.0
			var gap := away.length()
			if gap < ELBOW_ROOM and gap > 0.01:
				_avoid = away / gap * ((ELBOW_ROOM - gap) * 3.0)
	_avoid *= 0.9
	if bal.active or settled:
		_avoid = Vector3.ZERO
	var pos := position + (v + bal.u + _avoid) * dt
	pos.x = clampf(pos.x, bounds.position.x, bounds.end.x)
	pos.z = clampf(pos.z, bounds.position.y, bounds.end.y)
	if keep_out.is_valid():
		pos = keep_out.call(pos)
	position = pos
	if turn.length_squared() > 0.01:
		rotation.y = rotate_toward(rotation.y, atan2(turn.x, turn.z), TURN_RATE * 0.6 * dt)
	elif v.length() > 0.1 and want.length() > 0.1:
		rotation.y = rotate_toward(rotation.y, atan2(v.x, v.z), TURN_RATE * dt)
	_animate(v)
	_sips(dt)
	if not bal.active:
		_show_lean()


## How round he is: born so, and what he drank (0 thin .. 1 a barrel).
func roundness() -> float:
	return clampf(plump + belly * 0.7, 0.0, 1.0)


## His speed, one tick: he leans where he wants his speed to go, and his feet catch up with
## the lean (a self-balancing pendulum). Stopping, his feet plant (no backing up) but his
## body still sways over them.
func _lean_walk(want: Vector3, dt: float) -> Vector3:
	var r := roundness()
	var most := lerpf(LEAN.x, LEAN.y, r)
	var err := want - vel
	err.y = 0.0
	var damp := lerpf(LEAN_DAMP.x, LEAN_DAMP.y, r) * (1.0 - 0.15 * minf(drunk, 1.0))
	_lean_v += ((err.limit_length(1.0) * most - lean) * lerpf(LEAN_STIFF.x, LEAN_STIFF.y, r) - _lean_v * damp) * dt
	lean += _lean_v * dt
	if want == Vector3.ZERO:
		return vel.move_toward(Vector3.ZERO, BRAKE * dt)
	var v := vel + lean / most * lerpf(LEAN_CATCH.x, LEAN_CATCH.y, r) * dt
	v.y = 0.0
	return v


## Tilts the body over his feet, as far as he leans.
func _show_lean() -> void:
	if _inst == null:
		return
	var l := global_basis.inverse() * lean
	l.y = 0.0
	var a := l.length()
	var b := Basis.from_scale(Vector3.ONE * SCALE)
	if a > 0.0005:
		b = Basis(Vector3.UP.cross(l / a), a) * b
	_inst.basis = b


## The belly as big as he is round.
func _show_belly() -> void:
	var w := clampf(plump * 0.8 + belly, 0.0, 1.0)
	if absf(w - _belly_shown) < 0.004:
		return
	_belly_shown = w
	for mi in _belly_mi:
		if is_instance_valid(mi):
			var i := mi.find_blend_shape_by_name("ventre")
			if i >= 0:
				mi.set_blend_shape_value(i, w)


## The bones of his trunk, in the mesh's skin (the belly moves only what they carry).
static func _torso_binds(mi: MeshInstance3D, sk: Skeleton3D) -> PackedInt32Array:
	var out := PackedInt32Array()
	if mi.skin == null:
		return out
	for i in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(i))
		if nm == "":
			nm = sk.get_bone_name(mi.skin.get_bind_bone(i))
		if nm.ends_with("Hips") or nm.ends_with("Spine") or nm.ends_with("Spine1"):
			out.append(i)
	return out


## A copy of the mesh with one more blend shape, "ventre": the trunk swollen round the belly,
## more in front than at the sides, nothing that the arms and legs carry. Made once a mesh.
static func _with_belly(src: ArrayMesh, ref: AABB, torso: PackedInt32Array) -> ArrayMesh:
	if _bellied.has(src):
		return _bellied[src]
	var out := ArrayMesh.new()
	out.blend_shape_mode = src.blend_shape_mode
	for i in src.get_blend_shape_count():
		out.add_blend_shape(src.get_blend_shape_name(i))
	out.add_blend_shape("ventre")
	var c := ref.get_center()
	var h := ref.size.y
	var by := ref.position.y + h * BELLY_AT
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var shapes := src.surface_get_blend_shape_arrays(s)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		if arrays[Mesh.ARRAY_BONES] != null:
			bones = arrays[Mesh.ARRAY_BONES]
			weights = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / vs.size() if vs.size() > 0 else 0
		var nv := vs.duplicate()
		for k in vs.size():
			var v := vs[k]
			var t := 1.0
			if per > 0:
				t = 0.0
				for j in per:
					if torso.has(bones[k * per + j]):
						t += weights[k * per + j]
			if t <= 0.01:
				continue
			var e := (v.y - by) / (h * 0.14)
			var r := Vector2(v.x - c.x, v.z - c.z)
			if r.length() < 0.0001:
				continue
			var d := r.normalized()
			var bulge := exp(-e * e) * t * (0.25 + 0.75 * maxf(d.y, 0.0)) * BELLY_SIZE * h
			nv[k] = v + Vector3(d.x * 0.7, 0.0, d.y) * bulge
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = nv
		shape[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
		shape[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		shapes.append(shape)
		var flags := src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, shapes, {}, flags)
		out.surface_set_material(s, src.surface_get_material(s))
		out.surface_set_name(s, src.surface_get_name(s))
	out.custom_aabb = src.get_aabb().grow(h * BELLY_SIZE * 1.5)
	_bellied[src] = out
	return out


## Walk or stand, the walk clip as fast as he goes.
func _animate(v: Vector3) -> void:
	var sp := Vector2(v.x, v.z).length()
	if sp > 0.15:
		anim.speed_scale = maxf(0.4, sp / ANIM_STRIDE)
		if anim.current_animation != "walk":
			anim.play("walk", 0.2)
	else:
		anim.speed_scale = 1.0
		if anim.current_animation != "idle":
			anim.play("idle", 0.3)


## The speed he wants towards `to`: slowing as he gets there, round whoever is in his way,
## and off his line as drunk as he is.
func _walk(to: Vector3) -> Vector3:
	var d := to.length()
	var dir := to / d
	var speed := minf(WALK * pace * (1.0 - 0.35 * drunk), d * 2.0 + 0.2)
	var side := Vector3(dir.z, 0.0, -dir.x)
	if _dodge != 0.0:
		speed *= 1.0 - 0.35 * absf(_dodge)
		dir = (dir + side * (_dodge * 1.3)).normalized()
		side = Vector3(dir.z, 0.0, -dir.x)
	var wander := sin(Time.get_ticks_msec() * 0.0017 + id * 2.3) * DRIFT * drunk * drunk * minf(1.0, d)
	return dir * speed + side * wander


## A few times a second: how drunk he is now, out cold?, who is in his way, a sway.
func _decide(others: Array) -> void:
	flop.drunk = minf(drunk, 1.0)
	var eff := flop.unsteady()
	balance.drunk = eff
	groove.drunk = eff
	dance.drunk = eff
	talk.drunk = eff
	moves.drunk = eff
	_show()
	if drunk >= OUT_AT:
		out_cold = true
		flop.fall()
		return
	if not driven:
		_look_ahead(others)
	var d4 := drunk * drunk * drunk * drunk
	if not balance.active and not dancing and _stun <= 0.0 and moves.reach <= 0.0 and randf() < SWAY_CHANCE * d4:
		var a := randf() * TAU
		balance.push(Vector3(sin(a), 0.0, cos(a)) * lerpf(SWAY.x, SWAY.y, drunk) * randf_range(0.6, 1.0))


func _show() -> void:
	_label.visible = show_label
	if not show_label:
		return
	var t := "%d %%" % roundi(drunk * 100.0)
	if doing != "":
		t += " · " + doing
	if t != _shown:
		_shown = t
		_label.text = t
		_label.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.45, 0.3), clampf(drunk, 0.0, 1.0))


## Is anyone in his way? The nearest one on his line ahead, and which side to pass him.
func _look_ahead(others: Array) -> void:
	_dodge = 0.0
	if not going or _there:
		return
	var to := goal - position
	to.y = 0.0
	var left := to.length()
	if left < 0.4:
		return
	var dir := to / left
	var side := Vector3(dir.z, 0.0, -dir.x)
	var best := LOOK_AHEAD
	for o: PoteBody in others:
		if o == self or o.down:
			continue
		var rel := o.position - position
		rel.y = 0.0
		var ahead := rel.dot(dir)
		if ahead <= 0.0 or ahead > minf(best, left - 0.2):
			continue
		var off := rel.dot(side)
		if absf(off) > PASS_WIDE:
			continue
		best = ahead
		var way := -signf(off) if absf(off) > 0.05 else (1.0 if id % 2 == 0 else -1.0)
		_dodge = clampf(way * (1.0 - ahead / LOOK_AHEAD) * (1.0 - absf(off) / PASS_WIDE * 0.5) * 1.6, -1.0, 1.0)


# --- what the game asks of a body (it asked the old Avatar the same) ----------------------

## Knocked down by a blow (`push`, m/s): down at once, and down he stays until get_up().
func knock_down(push: Vector3) -> void:
	if down:
		return
	stay_down = true
	_kick = push
	flop.fall()


## Gets him back up (from a knock-out).
func get_up() -> void:
	if down:
		_get_up()


## His rag doll while he is down (else null).
func doll() -> LimpBody:
	return _doll if _doll and is_instance_valid(_doll) else null


## An old clip name: what it was for, done with this body's own moves (or nothing).
func play(_clip: String) -> void:
	pass


## A short gesture by an old clip name: a punch, a hand out, a cheer.
func gesture(clip: String, time := 1.0) -> void:
	if down:
		return
	if clip.begins_with("attack-melee"):
		if not moves.busy():
			var side := 0 if clip.ends_with("left") else 1
			moves.punch(side, global_position + global_basis.z * 0.9 + Vector3(0, 1.4, 0))
	elif clip.begins_with("interact") or clip.begins_with("holding"):
		_gesture = "reach"
		_gesture_t = minf(time, 0.8)
	elif clip == "emote-yes":
		_gesture = "cheer"
		_gesture_t = time


## Walking speed for the old Avatar: the owner sets drive_vel instead.
func locomote(_speed: float) -> void:
	pass


func _gesture_tick(dt: float) -> void:
	if _gesture_t <= 0.0:
		return
	_gesture_t -= dt
	match _gesture:
		"reach":
			if glass == null:
				moves.reach_at = global_position + global_basis.z * 0.55 + global_basis.x * -0.15 + Vector3(0, 1.0, 0)
				moves.reach = clampf(minf(_gesture_t, 0.8 - _gesture_t) * 6.0, 0.0, 1.0)
		"cheer":
			dance.arms = DanceMoves.RAISE
			dance.level = maxf(dance.level, minf(1.0, _gesture_t * 2.0))
	if _gesture_t <= 0.0:
		if _gesture == "reach":
			moves.reach = 0.0
		_gesture = ""


# --- the glass --------------------------------------------------------------------------

## The sips: up to his lips, a swallow, down again, a while standing about. Only standing
## (or dancing), not while talking or busy with his hands; walking off mid-sip lowers it.
func _sips(dt: float) -> void:
	_stream.visible = false
	var g := glass
	if g == null:
		return
	var can := may_sip and not balance.active and _stun <= 0.0 and vel.length() < 0.3 \
		and not talk.talking and moves.reach <= 0.0
	if not can and _sip_phase <= 1:
		_sip_phase = 2
		_sip_t = 0.0
		_sip_dur = LOWER
		_sip_from = moves.sip
	if _sip_phase == 3 and not can:
		moves.sip = 0.0
		return
	_sip_t += dt
	var k := clampf(_sip_t / _sip_dur, 0.0, 1.0)
	match _sip_phase:
		0:
			moves.sip = k
		1:
			moves.sip = 1.0
			var gulp := minf(g.fill, GULP * dt * (1.0 + 0.6 * drunk))
			g.set_fill(g.fill - gulp)
			drunk += gulp * g.force * drink_mult
			belly = minf(BELLY_MAX, belly + gulp * BELLY_GLASS)
			gulped.emit(gulp)
			_pouring(g, dt)
			if g.fill <= 0.0:
				k = 1.0
		2:
			moves.sip = _sip_from * (1.0 - k)
		3:
			moves.sip = 0.0
	if k < 1.0:
		return
	_sip_t = 0.0
	match _sip_phase:
		0:
			_sip_phase = 1
			_sip_dur = randf_range(SWALLOW.x, SWALLOW.y)
		1:
			_sip_phase = 2
			_sip_dur = LOWER * (1.0 + 0.5 * drunk)
			_sip_from = 1.0
		2:
			if g.fill <= 0.0:
				_done_with_glass()
			else:
				_sip_phase = 3
				_sip_dur = lerpf(BETWEEN.y, BETWEEN.x, thirst) * randf_range(0.7, 1.3) * (1.0 - 0.4 * minf(drunk, 1.0))
		3:
			_sip_phase = 0
			_sip_dur = LIFT * (1.0 + 0.5 * drunk)


## Empty: put down at his feet, or over his shoulder if he is far gone.
func _done_with_glass() -> void:
	var g := glass
	var toss := drunk > TOSS_FROM and randf() < 0.6
	let_go()
	if toss:
		g.rb.linear_velocity = -basis.z * randf_range(1.0, 2.5) + basis.x * randf_range(-1.0, 1.0) + Vector3(0, randf_range(2.5, 3.5), 0)
		g.rb.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	else:
		g.rb.linear_velocity = basis.z * 0.3 + Vector3(0, -0.2, 0)


## He pours it in from above: a stream from the glass's lip to his mouth, and what does not
## go in splashes off his face (more of it the drunker he is).
func _pouring(g: Chope, dt: float) -> void:
	_stream.visible = true
	var lip := g.lip()
	var m := moves.mouth
	var d := m - lip
	var span := d.length()
	if span > 0.02:
		var y := d / span
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		_stream.global_transform = Transform3D(Basis(x, y * span, x.cross(y)), lip + d * 0.5)
	if drops == null:
		return
	_drip += lerpf(DRIBBLE.x, DRIBBLE.y, minf(drunk * drunk, 1.0)) * dt
	var fwd := basis.z
	var side := basis.x
	while _drip >= 1.0:
		_drip -= 1.0
		drops.drop(m + fwd * 0.03, fwd * randf_range(0.2, 0.9) + side * randf_range(-0.7, 0.7) + Vector3(0, randf_range(0.0, 1.0), 0), randf_range(0.5, 1.0))


# --- down and up again ------------------------------------------------------------------

func _fall(point: Vector3, impulse: Vector3) -> void:
	if down:
		return
	down = true
	falls += 1
	out_cold = out_cold or drunk >= OUT_AT
	_down_t = randf_range(OUT_TIME.x, OUT_TIME.y) if out_cold else randf_range(DOWN_TIME.x, DOWN_TIME.y)
	moves.cancel()
	moves.reach = 0.0
	dance.level = 0.0
	talk.talking = false
	talk.look_at = Vector3.ZERO
	if glass != null:
		# A gush out of it as it goes; it pours out the rest wherever it lands.
		var g := glass
		if drops != null:
			var lip := g.lip()
			for k in mini(roundi(g.fill * 40.0), 40):
				drops.drop(lip, vel + basis.z * randf_range(0.3, 1.6) + Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 1.6), randf_range(-0.6, 0.6)))
		g.set_fill(g.fill * 0.5)
		let_go()
	going = false
	dancing = false
	settled = false
	if solid:
		solid.collision_layer = 0
	var bal := balance
	if out_cold or stay_down:
		eyes.shut_now()             # the rag doll keeps the pose as it is: eyes shut
	if impulse == Vector3.ZERO and _kick != Vector3.ZERO:
		# Knocked down: the blow lands on his chest.
		point = skel.global_transform * skel.get_bone_global_pose(maxi(0, skel.find_bone("mixamorig_Spine1"))).origin
		impulse = _kick * 18.0
	_doll = LimpBody.create(room, skel, vel + bal.u * 0.3 + _kick * 0.5, point, impulse, bal.u)
	_kick = Vector3.ZERO
	bal.reset()
	say("zzz" if out_cold else "", Color(0.7, 0.8, 1.0))
	fell.emit()


func _get_up() -> void:
	var at := position
	var yaw := randf() * TAU
	var way := -1.0
	if _doll and is_instance_valid(_doll):
		var hips: RigidBody3D = _doll.bodies.get("Hips")
		var chest: RigidBody3D = _doll.bodies.get("Spine1")
		if hips and chest:
			var along := chest.global_position - hips.global_position
			along.y = 0.0
			if along.length() > 0.05:
				along = along.normalized()
				var front := skel.global_basis * skel.get_bone_global_pose(_hips_bone()).basis.z
				way = -1.0 if front.y > 0.0 else 1.0
				yaw = atan2(along.x * way, along.z * way)
				at = hips.global_position - along * 0.5
			else:
				at = hips.global_position
		_doll.queue_free()
	_doll = null
	_inst.queue_free()
	if drunk >= OUT_AT:
		drunk = OUT_AT - SLEPT_OFF
	out_cold = false
	stay_down = false
	if driven:
		# His owner goes there; he stays at its feet.
		if placed.is_valid():
			placed.call(at, yaw)
		rotation = Vector3(way * RISE_FROM, yaw, 0.0)
	else:
		at.y = 0.0
		at.x = clampf(at.x, bounds.position.x, bounds.end.x)
		at.z = clampf(at.z, bounds.position.y, bounds.end.y)
		if keep_out.is_valid():
			at = keep_out.call(at)
		position = at
		rotation = Vector3(way * RISE_FROM, yaw, 0.0)
	down = false
	_build_model()
	if solid:
		solid.collision_layer = LAYER_CHARS
	_rise = 0.0
	_rise_way = way
	_stun = randf_range(1.0, 2.0)
	_think = 0.1
	say("")
	got_up.emit()


func _hips_bone() -> int:
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n == "Hips" or n.ends_with(":Hips") or n.ends_with("_Hips"):
			return i
	return 0
