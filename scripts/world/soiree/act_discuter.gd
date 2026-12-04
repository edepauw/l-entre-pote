class_name ActDiscuter
extends Activite

## Feels like talking: joins a group with room near him, or starts one (a table, or a spot
## to stand) and waits there for company (SoireeCausette does the talking). Done when he has
## waited alone too long.

const ALONE_MAX := Vector2(15.0, 30.0)

var _g: SoireeCausette.Group
var _alone := 0.0
var _patience := 20.0


func _init() -> void:
	nom = "discute"
	envie = "causer"


func start(p: PoteBody) -> void:
	_g = room.causette.join(p)
	_patience = randf_range(ALONE_MAX.x, ALONE_MAX.y)


func tick(p: PoteBody, dt: float) -> void:
	var c := room.causette
	if _g == null or not _g.members.has(p):
		done = true
		return
	if p.busy():
		return
	p.walk_to(c.place(p, _g), 0.12)
	p.settled = p.arrived
	p.face = _g.center - p.position if p.arrived else Vector3.ZERO
	if _g.members.size() < 2:
		_alone += dt
		if _alone > _patience:
			done = true
	else:
		_alone = 0.0


func answering(p: PoteBody) -> bool:
	return _g != null and p.arrived and room.causette.here(_g) >= 2


func stop(p: PoteBody) -> void:
	room.causette.leave(p, _g)
	_g = null
	super.stop(p)
