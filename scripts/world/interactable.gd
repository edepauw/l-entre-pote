class_name Interactable
extends Area3D

var prompt_fn: Callable
var use_fn: Callable


func _init() -> void:
	collision_layer = Geo.LAYER_INTERACT
	collision_mask = 0
	monitoring = false
	monitorable = true


func prompt() -> String:
	if prompt_fn.is_valid():
		return prompt_fn.call()
	return ""


func use() -> void:
	if use_fn.is_valid():
		use_fn.call()


static func make(parent: Node3D, size: Vector3, pos: Vector3, p_fn: Callable, u_fn: Callable, rot := Vector3.ZERO) -> Interactable:
	var it := Interactable.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	it.add_child(cs)
	it.position = pos
	it.rotation = rot
	it.prompt_fn = p_fn
	it.use_fn = u_fn
	parent.add_child(it)
	return it
