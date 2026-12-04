class_name ActBoire
extends Activite

## Off to the bar for a glass: a free place at the counter (or wait near it for one), up to
## it, face it, reach for the glass and take it. Done with the glass in his hand: he drinks
## it wherever he goes next (PoteBody sips whenever he stands about).

const REACH_TIME := 0.55
const GIVE_UP := 25.0

var _slot := -1
var _wait := 0.0
var _reach := -1.0


func _init() -> void:
	nom = "au bar"
	envie = "soif"


func start(p: PoteBody) -> void:
	_ask(p)


func _ask(p: PoteBody) -> void:
	_slot = room.comptoir.take_slot(p.id, p.position)
	if _slot < 0:
		# Full: wait a step back from the counter, and ask again.
		_wait = randf_range(1.0, 2.0)
		var near := room.comptoir.to_global(Vector3(room.comptoir.to_local(p.position).x, 0.0, 1.6))
		p.walk_to(near, 0.5)


func tick(p: PoteBody, dt: float) -> void:
	if time > GIVE_UP:
		done = true
		return
	if p.busy():
		_reach = -1.0
		return
	var c := room.comptoir
	if _slot < 0:
		_wait -= dt
		if _wait <= 0.0:
			_ask(p)
		return
	if _reach < 0.0:
		p.walk_to(c.stand_point(_slot), 0.12)
		if p.arrived:
			var f := c.facing()
			p.face = f
			if absf(angle_difference(p.rotation.y, atan2(f.x, f.z))) < 0.25:
				_reach = 0.0
		return
	var g := c.glass_at(_slot)
	if g == null:
		p.moves.reach = 0.0         # the barman has not put one down yet
		return
	_reach += dt
	p.moves.reach_at = g.rb.global_position - p.basis.x * (Chope.R + 0.035) - Vector3(0, 0.02, 0)
	p.moves.reach = minf(1.0, _reach / REACH_TIME)
	if _reach >= REACH_TIME + 0.1:
		p.take(c.take_glass(_slot))
		c.free_slot(_slot, p.id)
		_slot = -1
		p.moves.reach = 0.0
		done = true


func stop(p: PoteBody) -> void:
	room.comptoir.free_slot(_slot, p.id)
	_slot = -1
	p.moves.reach = 0.0
	super.stop(p)
