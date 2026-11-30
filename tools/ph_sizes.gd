extends SceneTree
## Prints the size of each Poly Haven model (godot -s tools/ph_sizes.gd).
func _init() -> void:
	var d := DirAccess.open("res://models/ph")
	for id in d.get_directories():
		var ps := load("res://models/ph/%s/%s.gltf" % [id, id]) as PackedScene
		if ps == null:
			print("??? ", id)
			continue
		var n: Node3D = ps.instantiate()
		root.add_child(n)
		var bb := Props.bounds(n)
		var tris := 0
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				tris += mi.mesh.surface_get_array_index_len(s) / 3
		print("%-32s size=%s tris=%d" % [id, bb.size.snapped(Vector3.ONE * 0.01), tris])
		n.free()
	quit()
