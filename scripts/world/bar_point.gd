class_name BarPoint
extends Node3D

## Something to aim at behind the zinc: a tap lever, a keg slot or the sink. The Bar
## decides what [E] does there.

var bar: Bar
var kind := "tap"
var index := 0


func _ready() -> void:
	add_to_group("bar_point")


func hold_action(actor: Node) -> Dictionary:
	return bar.point_action(self, actor) if bar else {}


func hold_done(actor: Node, a: Dictionary) -> void:
	bar.point_done(self, actor, a)


func hold_pos() -> Vector3:
	return global_position
