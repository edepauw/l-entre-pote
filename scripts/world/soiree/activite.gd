class_name Activite
extends RefCounted

## One thing a pote does in the evening (go for a glass, dance, talk, hang about). His mind
## (PoteMind) starts it, ticks it before his body, and stops it when something else wins, or
## when it says it is `done`. An activity only says what the body should do (PoteBody's
## goal, face, dancing, settled...) and takes and gives back its place in the room; stop()
## must leave the body as it found it.

var nom := ""           # for his label
var envie := ""         # the envie it answers (PoteMind)
var done := false
var time := 0.0
var room: Soiree


func start(_p: PoteBody) -> void:
	pass


func tick(_p: PoteBody, _dt: float) -> void:
	pass


func stop(p: PoteBody) -> void:
	p.settled = false
	p.dancing = false
	p.face = Vector3.ZERO
	p.stop()


## Is it answering its envie right now (dancing on the floor, talking with someone...)?
func answering(_p: PoteBody) -> bool:
	return false


## Another envie it answers on the side right now ("" none).
func also(_p: PoteBody) -> String:
	return ""
