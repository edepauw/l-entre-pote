class_name ActFlaner
extends Activite

## Nothing in particular: somewhere in the room, and stand about there a while (sipping, if
## he has a glass). What he does when no envie is strong enough, and on his way from the bar.

const STAND := Vector2(5.0, 14.0)

var _spot := Vector3.ZERO
var _stand := 8.0


func _init() -> void:
	nom = "traîne"


func start(p: PoteBody) -> void:
	_spot = room.random_spot(p.position)
	_stand = randf_range(STAND.x, STAND.y)
	if p.glass != null:
		nom = "boit un coup"


func tick(p: PoteBody, dt: float) -> void:
	if p.busy():
		return
	p.walk_to(_spot, 0.3)
	p.settled = p.arrived
	if p.arrived:
		_stand -= dt
		if _stand <= 0.0:
			done = true
