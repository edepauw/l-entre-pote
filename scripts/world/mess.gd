class_name Mess
extends Node3D

## Something dirty on the floor. Lowers the mood around it until someone cleans it.

var kind := "flaque"
var level := 0
var _parts: Array[Node3D] = []


static func create(k: String) -> Mess:
	var m := Mess.new()
	m.kind = k
	m._build()
	return m


func _build() -> void:
	rotation.y = randf() * TAU
	match kind:
		"flaque":
			_puddle(Color(0.85, 0.6, 0.15, 0.75), 0.45)
		"verre":
			_puddle(Color(0.85, 0.6, 0.15, 0.6), 0.3)
			var g := Props.kenney("food/glass", 0.55)
			g.rotation.z = PI / 2
			g.position = Vector3(0.1, 0.08, 0)
			_add(g)
		"tickets":
			for i in 5:
				var t := Geo.box(self, Vector3(0.16, 0.005, 0.22), Vector3(randf_range(-0.35, 0.35), 0.005 + i * 0.002, randf_range(-0.35, 0.35)), Geo.std([Color(1, 0.85, 0.3), Color(0.5, 0.9, 0.5), Color(1, 0.5, 0.6)][i % 3]))
				t.rotation.y = randf() * TAU
		"chips":
			for i in 14:
				Geo.box(self, Vector3(0.06, 0.012, 0.05), Vector3(randf_range(-0.4, 0.4), 0.006, randf_range(-0.4, 0.4)), Geo.std(Color(0.95, 0.75, 0.3)))
			var bag := Geo.box(self, Vector3(0.22, 0.04, 0.3), Vector3(0.15, 0.02, 0.1), Geo.std(Color(0.9, 0.2, 0.2)))
			bag.rotation.y = 0.6
		"gum":
			for i in 3:
				Geo.cyl(self, 0.06, 0.012, Vector3(randf_range(-0.25, 0.25), 0.006, randf_range(-0.25, 0.25)), Geo.std(Color(1, 0.45, 0.7)))
		"canette":
			_add(Props.kenney("food/soda-can-crushed", 0.8))
		"bris":
			_puddle(Color(0.5, 0.1, 0.15, 0.6), 0.35)
			for i in 7:
				var s := Geo.box(self, Vector3(0.08, 0.01, 0.05), Vector3(randf_range(-0.35, 0.35), 0.01, randf_range(-0.35, 0.35)), Geo.std(Color(0.3, 0.55, 0.3, 1), 0.1, 0.2))
				s.rotation.y = randf() * TAU
	add_to_group("mess")
	add_to_group("holdable")
	scale = Vector3.ONE * 0.2
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _puddle(c: Color, r: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.metallic_specular = 1.0
	var mi := Geo.cyl(self, r, 0.01, Vector3(0, 0.006, 0), mat)
	mi.scale = Vector3(1.0, 1.0, randf_range(0.6, 1.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add(n: Node3D) -> void:
	add_child(n)
	_parts.append(n)


func hold_action(actor: Node) -> Dictionary:
	var role: String = actor.get("role") if actor.get("role") != null else "patron"
	if role not in ["patron", "menage"]:
		return {}
	return {"text": "Nettoyer : %s" % Catalog.MESS[kind].name, "time": float(Catalog.MESS[kind].time), "job": "clean", "verb": "Nettoyage"}


func hold_done(_actor: Node, _action: Dictionary) -> void:
	Game.tonight.cleaned += 1
	Sfx.play_at("sparkle", global_position)
	remove_from_group("mess")
	remove_from_group("holdable")
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.3, 0.01, 1.3), 0.2)
	tw.tween_callback(queue_free)
