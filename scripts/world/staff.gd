class_name Staff
extends Npc

## An employee: looks for jobs matching its role and does them with the same hold gesture.

const JOBS := {"caisse": ["serve", "cash"], "menage": ["clean", "glass", "repair"], "maintenance": ["repair"], "securite": ["trouble", "wake"]}

var job_target: Node3D
var job: Dictionary = {}
var hold_t := 0.0
var home := Vector3.ZERO
var _scan := 0.0
var _gauge: Label3D


func setup_staff(w: World, staff_id: String) -> void:
	var s: Dictionary = Catalog.STAFF[staff_id]
	setup(w, s.model, "%s · %s" % [s.name, s.job])
	role = staff_id
	mind = null
	speed = 3.0 if staff_id != "securite" else 3.6
	avatar.tag.modulate = Color(0.6, 0.85, 1.0)
	avatar.tag.visibility_range_end = 30.0
	remove_from_group("holdable")
	add_to_group("staff")
	state = "idle"
	_gauge = Label3D.new()
	_gauge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_gauge.no_depth_test = true
	_gauge.font_size = 40
	_gauge.outline_size = 10
	_gauge.pixel_size = 0.005
	_gauge.position.y = 2.35
	_gauge.visible = false
	add_child(_gauge)


func _think(delta: float) -> void:
	_scan -= delta
	match state:
		"idle":
			if _scan <= 0.0:
				_scan = 0.6
				_find_job()
			if state == "idle" and not _has_dest and global_position.distance_to(home) > 1.5:
				go_to(home)
		"go":
			if not _still_valid():
				_reset()
				return
			if job_target is Npc:
				go_to((job_target as Npc).hold_pos())
			if _near_target():
				_has_dest = false
				state = "work"
				hold_t = 0.0
				if job_target.has_method("hold_begin"):
					job_target.hold_begin(self)
			elif timer <= 0.0:
				_reset()
		"work":
			if not _still_valid():
				_reset()
				return
			_look = _target_pos()
			avatar.play("interact-right")
			hold_t += delta
			var t: float = float(job.time) * 1.35
			_gauge.visible = true
			_gauge.text = "%s %d%%" % [job.verb, int(hold_t / t * 100.0)]
			if hold_t >= t:
				job_target.hold_done(self, job)
				_reset()
	timer -= delta


func _target_pos() -> Vector3:
	if job_target is Npc:
		return (job_target as Npc).hold_pos()
	if job.has("pos"):
		return job.pos
	return job_target.global_position


func _near_target() -> bool:
	var p := _target_pos()
	var reach := 1.5
	if job_target is Placeable:
		var pl := job_target as Placeable
		reach = maxf(pl.size.x, pl.size.y) * 0.5 + 1.2
	return Vector2(global_position.x - p.x, global_position.z - p.z).length() < reach and absf(global_position.y - p.y) < 2.0


func _still_valid() -> bool:
	if job_target == null or not is_instance_valid(job_target) or not job_target.is_inside_tree():
		return false
	var a: Dictionary = job_target.hold_action(self)
	return not a.is_empty() and a.job == job.job


func _reset() -> void:
	if job_target and is_instance_valid(job_target) and job_target.has_method("hold_cancel"):
		job_target.hold_cancel(self)
	job_target = null
	job = {}
	state = "idle"
	_gauge.visible = false
	_has_dest = false
	_look = Vector3.ZERO


func _find_job() -> void:
	var best: Node3D = null
	var best_a := {}
	var best_d := INF
	var claimed := []
	for s in get_tree().get_nodes_in_group("staff"):
		if s != self and s.job_target:
			claimed.append(s.job_target)
	for n in get_tree().get_nodes_in_group("holdable"):
		if n in claimed or not n.is_inside_tree():
			continue
		var a: Dictionary = n.hold_action(self)
		if a.is_empty() or a.job not in JOBS[role]:
			continue
		if a.job == "cash" and n is Placeable and (n as Placeable).cash < int((n as Placeable).data.cap) * 0.25:
			continue
		var p: Vector3 = (n as Npc).hold_pos() if n is Npc else n.global_position
		var d := global_position.distance_to(p)
		if a.job == "repair" and n is Placeable and (n as Placeable).broken:
			d *= 0.3
		if d < best_d:
			best_d = d
			best = n
			best_a = a
	if best:
		job_target = best
		job = best_a
		state = "go"
		timer = 30.0
		var p := _target_pos()
		if best is Placeable:
			var pl := best as Placeable
			p = pl.global_position + (global_position - pl.global_position).normalized() * (maxf(pl.size.x, pl.size.y) * 0.5 + 0.7)
		go_to(p)


func collect_fx(_from: Vector3, _amount: int) -> void:
	pass
