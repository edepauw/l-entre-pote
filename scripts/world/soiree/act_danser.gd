class_name ActDanser
extends Activite

## Onto the floor: a free place on it, facing the juke-box (more or less), and dance to the
## floor's beat (DanceMoves), glass in hand or not. Drunk, now and then a move too far: he
## has to catch himself, or goes down. Done when the floor is full.

const TOO_FAR := 0.035          # chance per beat, smashed (by drunk³)
const TOO_FAR_PUSH := Vector2(0.45, 1.0)

var _spot := -1
var _facing := 0.0
var _beat := 0


func _init() -> void:
	nom = "danse"
	envie = "bouger"


func start(p: PoteBody) -> void:
	var pi := room.piste
	_spot = pi.take_spot(p.id, p.position)
	if _spot < 0:
		done = true
		return
	var to := pi.juke_at - pi.spots[_spot]
	_facing = atan2(to.x, to.z) + randf_range(-0.5, 0.5)


func tick(p: PoteBody, _dt: float) -> void:
	if _spot < 0 or p.busy():
		return
	var pi := room.piste
	p.walk_to(pi.spots[_spot], 0.15)
	p.settled = p.arrived
	p.dancing = p.arrived
	if not p.arrived:
		p.face = Vector3.ZERO
		return
	p.face = Vector3(sin(_facing), 0.0, cos(_facing))
	p.dance.clock = pi.clock
	p.dance.bpm = pi.bpm
	var b := int(floorf(p.dance.beat))
	if b != _beat:
		_beat = b
		var d3 := p.drunk * p.drunk * p.drunk
		if p.dance.level > 0.9 and randf() < TOO_FAR * d3:
			var a := randf() * TAU
			p.balance.push(Vector3(sin(a), 0.0, cos(a)) * lerpf(TOO_FAR_PUSH.x, TOO_FAR_PUSH.y, minf(p.drunk, 1.0)))


func answering(p: PoteBody) -> bool:
	return p.dancing and p.dance.level > 0.5


func stop(p: PoteBody) -> void:
	room.piste.free_spot(_spot, p.id)
	_spot = -1
	super.stop(p)
