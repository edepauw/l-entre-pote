class_name ActPoser
extends Activite

## Worn out (the dancing, the walking, the drink): off to a table to lean on it a while.
## Shares the table with whoever is there, so it often ends in a chat (SoireeCausette does
## the talking). Done when no table has room.

var _g: SoireeCausette.Group


func _init() -> void:
	nom = "se pose"
	envie = "repos"


func start(p: PoteBody) -> void:
	_g = room.causette.join(p, true)
	if _g == null:
		done = true


func tick(p: PoteBody, _dt: float) -> void:
	if _g == null or not _g.members.has(p):
		done = true
		return
	if p.busy():
		return
	p.walk_to(room.causette.place(p, _g), 0.12)
	p.settled = p.arrived
	p.face = _g.center - p.position if p.arrived else Vector3.ZERO


func answering(p: PoteBody) -> bool:
	return _g != null and p.arrived


## Talking, too, when someone else is at the table.
func also(p: PoteBody) -> String:
	return "causer" if _g != null and p.arrived and room.causette.here(_g) >= 2 else ""


func stop(p: PoteBody) -> void:
	room.causette.leave(p, _g)
	_g = null
	super.stop(p)
