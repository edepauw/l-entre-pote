extends SceneTree
func _init() -> void:
	var s: PackedScene = load("res://models/chars/character-male-a.glb")
	var n := s.instantiate()
	root.add_child(n)
	for sk: Skeleton3D in n.find_children("*", "Skeleton3D", true, false):
		var names := []
		for i in sk.get_bone_count():
			names.append("%s<-%d" % [sk.get_bone_name(i), sk.get_bone_parent(i)])
		print("BONES ", names)
	for ap: AnimationPlayer in n.find_children("*", "AnimationPlayer", true, false):
		print("ANIMS ", ap.get_animation_list())
	_print_tree(n, 0)
	for d in ["furniture", "arcade", "food"]:
		for f in DirAccess.get_files_at("res://models/%s" % d):
			if not f.ends_with(".glb"): continue
			var inst: Node3D = load("res://models/%s/%s" % [d, f]).instantiate()
			var bb := AABB()
			var first := true
			for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				var a: AABB = mi.get_aabb()
				var t := Transform3D()
				var p: Node = mi
				while p != inst and p != null:
					t = (p as Node3D).transform * t
					p = p.get_parent()
				a = t * a
				bb = a if first else bb.merge(a)
				first = false
			print("SIZE %s/%s %s %s" % [d, f, bb.size.snapped(Vector3.ONE*0.01), bb.position.snapped(Vector3.ONE*0.01)])
			inst.free()
	quit()
func _print_tree(n: Node, d: int) -> void:
	if d > 4: return
	print("  ".repeat(d), n.name, " ", n.get_class())
	for c in n.get_children(): _print_tree(c, d+1)
