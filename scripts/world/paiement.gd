class_name Paiement
extends SkeletonModifier3D

## Served, the client pays by hand: the beer stays in the hand that took it, the other arm
## comes up and holds the money out to the boss (a note and two coins in his fingers). The
## boss takes it: the very note and coins leave the hand and fly to him (nothing appears or
## is copied), then the arm comes down and he goes off to drink. The till's side is not
## here: Npc.receive has already counted the sale.
##
## A modifier on his skeleton, added last, so it has the final word on that one arm (the
## glass arm is FightMoves', untouched). While it lasts he stands still facing the boss
## (Npc._physics_process asks `holds`).

const UP := 0.45                # s for the arm to come up
const HOLD := 0.9               # s held out before the boss takes it
const FLY := 0.35               # s for the money to reach the boss
const DOWN := 0.5               # s for the arm to come down
const TWIST := 0.45             # rad: the paying shoulder forward
const LEAN := 0.12              # rad: leaning in towards the boss
const SIZE := 1.6               # the money, bigger than life (seen from behind the zinc)
const REACH := 3.5              # m: further than this the boss can't take it; it goes to the till

var npc: Npc
var moves: FightMoves
var side := 0                   # the arm that pays (the one without the glass)
var money: Node3D
var _t := 0.0
var _w := 0.0
var _taken := -1.0              # time the money left his hand (-1: still in it)
var _from := Vector3.ZERO
var _sip := true
var _look := Vector3.ZERO


## Starts it on a client just served (Npc.receive). Does nothing on a body without arms.
static func tend(n: Npc) -> Paiement:
	if n == null or n.avatar == null or n.avatar.skel == null or n.avatar.moves == null:
		return null
	var old := n.avatar.skel.get_node_or_null("Paiement") as Paiement
	if old:
		old._finish()
	var p := Paiement.new()
	p.name = "Paiement"
	p.npc = n
	p.moves = n.avatar.moves
	p.side = 1 - p.moves.held_side
	p._sip = n.avatar.may_sip
	p._look = n._look
	n.avatar.may_sip = false
	n.set_meta("paiement", p)
	p.money = _make_money()
	n.world.add_child(p.money)
	p.money.global_position = n.global_position + Vector3(0, 0.9, 0)
	n.avatar.skel.add_child(p)
	return p


## True while he is paying: he stands where he is.
static func holds(n: Npc) -> bool:
	return n.has_meta("paiement")


## A note held up by its edge (facing -z, the way he holds it out) and two coins on it.
static func _make_money() -> Node3D:
	var m := Node3D.new()
	m.name = "Argent"
	m.scale = Vector3.ONE * SIZE
	var note := Geo.std(Color(0.55, 0.72, 0.62), 0.8)
	var ink := Geo.std(Color(0.3, 0.47, 0.4), 0.8)
	var coin := Geo.std(Color(0.93, 0.76, 0.35), 0.3, 0.8)
	Geo.box(m, Vector3(0.13, 0.065, 0.004), Vector3(0.0, 0.035, 0.0), note)
	Geo.box(m, Vector3(0.045, 0.035, 0.002), Vector3(0.03, 0.035, -0.003), ink)
	Geo.box(m, Vector3(0.045, 0.035, 0.002), Vector3(0.03, 0.035, 0.003), ink)
	for i in 2:
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.013
		cm.bottom_radius = 0.013
		cm.height = 0.004
		cm.radial_segments = 12
		c.mesh = cm
		c.material_override = coin
		c.rotation.x = PI / 2
		c.position = Vector3(-0.035 + i * 0.022, 0.018 + i * 0.006, -0.005)
		m.add_child(c)
	return m


func _boss() -> Node3D:
	var pl: Node3D = npc.world.player if npc.world else null
	if pl and pl.global_position.distance_to(npc.global_position) < REACH:
		return pl
	return null


## Where the boss takes it: in front of his eyes, low, as his hand would.
func _boss_hand(pl: Node3D) -> Vector3:
	var cam: Camera3D = pl.get("camera")
	if cam:
		return cam.global_transform * Vector3(0.12, -0.32, -0.42)
	return pl.global_position + Vector3(0, 1.1, 0)


func _process_modification_with_delta(dt: float) -> void:
	if npc == null or not is_instance_valid(npc) or npc.avatar.down or npc.ko or npc.thrown:
		_finish()
		return
	var sk := get_skeleton()
	if sk == null or moves._spine < 0 or not moves._set:
		return
	_t += dt
	var pl := _boss()
	# He faces whoever he pays.
	if pl:
		npc._look = pl.global_position + Vector3(0, 1.5, 0)
	if _taken < 0.0:
		_w = move_toward(_w, 1.0, dt / UP)
		if _t >= UP + HOLD:
			_take(pl)
	else:
		_w = move_toward(_w, 0.0, dt / DOWN)
	_fly(pl)
	if _w > 0.0:
		var xf := sk.global_transform
		var to_sk := sk.global_basis.inverse()
		var bx := npc.avatar.global_basis.x
		var bz := npc.avatar.global_basis.z
		var k := 1.0 if side == 0 else -1.0
		var w := smoothstep(0.0, 1.0, _w)
		# The paying shoulder comes forward and he leans in a little: the arm clears his belly.
		moves._turn(sk, moves._spine, Quaternion((to_sk * Vector3.UP).normalized(), -k * TWIST * w))
		moves._turn(sk, moves._spine, Quaternion((to_sk * bx).normalized(), LEAN * w))
		var sh := xf * sk.get_bone_global_pose(moves._arm[side]).origin
		# Out towards the boss's hand, never behind him: the arm nearly straight, palm up.
		var to := (_boss_hand(pl) if pl else sh + bz) - sh
		var dir := to.normalized()
		if dir.dot(bz) < 0.35:
			dir = (dir - bz * (dir.dot(bz) - 0.35)).normalized()
		dir.y = clampf(dir.y - 0.15, -0.5, 0.15)
		var span := (moves._l1 + moves._l2) * moves._scale * 0.99
		var want := sh + dir.normalized() * span + bx * (k * 0.05)
		var now := xf * sk.get_bone_global_pose(moves._hand[side]).origin
		moves._reach(sk, side, xf.affine_inverse() * now.lerp(want, w), to_sk * (Vector3.DOWN * 0.9 + bx * (k * 0.5) - bz * 0.2))
	# The money sits in his fingers until it is taken.
	if _taken < 0.0 and money:
		var wr := _hand_xf(sk)
		money.global_transform = Transform3D((wr[1] as Basis).scaled(Vector3.ONE * SIZE), wr[0])
	if _taken >= 0.0 and _w <= 0.0 and money == null:
		_finish()


## His paying hand, world: where the fingers pinch the money, and its turn (upright,
## facing the one he pays).
func _hand_xf(sk: Skeleton3D) -> Array:
	var xf := sk.global_transform
	var wr := xf * sk.get_bone_global_pose(moves._hand[side]).origin
	var el := xf * sk.get_bone_global_pose(moves._fore[side]).origin
	var along := (wr - el).normalized()
	var at := wr + along * 0.1 + Vector3(0, 0.06, 0)
	var fwd := Vector3(along.x, 0, along.z)
	if fwd.length_squared() < 0.0001:
		fwd = npc.avatar.global_basis.z
	return [at, Basis.looking_at(fwd.normalized(), Vector3.UP)]


func _take(pl: Node3D) -> void:
	_taken = _t
	if money:
		_from = money.global_position
	if pl == null:
		# Nobody to take it: he leaves it on the counter, in the till.
		var bar := Bar.of(npc.world)
		_from = money.global_position if money else npc.global_position
		if bar and bar.counter:
			set_meta("till", bar.counter.global_position + Vector3(0, 1.05, 0))


func _fly(pl: Node3D) -> void:
	if _taken < 0.0 or money == null:
		return
	var f := clampf((_t - _taken) / FLY, 0.0, 1.0)
	var to: Vector3 = _boss_hand(pl) if pl else get_meta("till", npc.global_position + Vector3(0, 1.0, 0))
	var e := f * f * (3.0 - 2.0 * f)
	money.global_position = _from.lerp(to, e) + Vector3(0, sin(f * PI) * 0.15, 0)
	money.scale = Vector3.ONE * lerpf(SIZE, SIZE * 0.5, e)
	if f >= 1.0:
		Sfx.play_at("cash", to, 1.1)
		money.queue_free()
		money = null


## Done (or cut short): money gone, arm his own again, back to what he was doing.
func _finish() -> void:
	if money and is_instance_valid(money):
		money.queue_free()
	money = null
	if npc and is_instance_valid(npc):
		if npc.get_meta("paiement", null) == self:
			npc.remove_meta("paiement")
			npc._look = _look
			if npc.avatar:
				npc.avatar.may_sip = _sip
	if not is_queued_for_deletion():
		queue_free()
