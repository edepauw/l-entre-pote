class_name Parcel
extends Node3D

## A delivered cardboard box waiting at the door. Hold to unpack it.

signal unpacked(item_id: String, at: Vector3)

var item_id := ""


static func create(id: String) -> Parcel:
	var p := Parcel.new()
	p.item_id = id
	p._build()
	return p


func _build() -> void:
	var it: Dictionary = Catalog.item(item_id)
	if it.has("drink"):
		# A keg comes as it is, no box.
		var k := Props.blend("bar/fut")
		k.scale = Vector3.ONE * 1.3
		add_child(k)
		# Its band wears the beer's label: no floating name.
		Bar.label_keg(k, str(it.drink))
		add_to_group("holdable")
		add_to_group("parcel")
		return
	var big: bool = it.get("kind", "") == "attraction"
	var s := 1.15 if big else 0.75
	var tan := Geo.std(Color(0.72, 0.55, 0.36))
	Geo.box(self, Vector3(s, s * 0.8, s), Vector3(0, s * 0.4, 0), tan)
	Geo.box(self, Vector3(s * 0.2, s * 0.81, s * 1.01), Vector3(0, s * 0.4, 0), Geo.std(Color(0.85, 0.75, 0.5)))
	var l := Geo.label(self, it.get("name", "?"), Vector3(0, s * 0.55, s * 0.5 + 0.01), 34, Color(0.2, 0.12, 0.08), 0.0, 0)
	l.pixel_size = 0.0035
	l.width = 300
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var arrow := Geo.label(self, "↑ HAUT ↑", Vector3(0, s * 0.2, s * 0.5 + 0.01), 26, Color(0.6, 0.15, 0.1), 0.0, 0)
	arrow.pixel_size = 0.0035
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_to_group("holdable")
	add_to_group("parcel")


func hold_action(actor: Node) -> Dictionary:
	var role: String = actor.get("role") if actor.get("role") != null else "patron"
	if role != "patron":
		return {}
	var it := Catalog.item(item_id)
	if it.get("kind", "") == "chantier":
		var c: Dictionary = actor.get("carry") if actor.get("carry") != null else {}
		var kind := "carrelage" if it.floor else "papier"
		if not c.is_empty() and not (c.get("kind", "") == kind and c.get("fin", "") == it.fin):
			return {"text": "Tu as déjà les mains prises", "job": "hint", "time": 1.0}
		return {"text": "Prendre : %s" % it.name, "time": 0.6, "job": "parcel", "verb": "Portage"}
	if Catalog.item(item_id).has("drink"):
		if actor.get("carry") != null and not actor.carry.is_empty():
			return {"text": "Tu as déjà les mains prises", "job": "hint", "time": 1.0}
		return {"text": "Prendre le %s" % Catalog.item(item_id).name.to_lower(), "time": 0.8, "job": "parcel", "verb": "Portage"}
	var a := {"text": "Déballer : %s" % Catalog.item(item_id).get("name", "?"), "time": 1.3, "job": "parcel", "verb": "Déballage"}
	if actor.get("carry") != null and actor.carry.is_empty():
		a["alt"] = {"text": "Porter le colis", "job": "colis_porter"}
	return a


## A delivery box (not a keg, not tiles): what is inside comes out, the box stays there, open
## and empty, a Carton to take to the bin.
func _is_box() -> bool:
	var it := Catalog.item(item_id)
	return not it.has("drink") and it.get("kind", "") != "chantier"


func box_side() -> float:
	return 1.15 if Catalog.item(item_id).get("kind", "") == "attraction" else 0.75


func hold_done(actor: Node, action: Dictionary) -> void:
	remove_from_group("holdable")
	remove_from_group("parcel")
	if action.job == "colis_porter":
		# In his arms as it is, to put down somewhere else (Player.put_down).
		actor.carry = {"kind": "colis", "item": item_id}
		actor.take_from(global_position + Vector3(0, 0.4, 0))
		queue_free()
		return
	Sfx.play_at("paper", global_position)
	_burst()
	unpacked.emit(item_id, global_position)
	if _is_box():
		# The same box, opened: its flaps lift, nothing in it any more.
		var box := Carton.make("", 0, true, box_side())
		var w := get_parent()
		while w and not (w is World):
			w = w.get_parent()
		(w if w else get_parent()).add_child(box)
		box.global_transform = global_transform
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.3, 0.05, 1.3), 0.25).set_trans(Tween.TRANS_BACK)
	tw.tween_callback(queue_free)


func _burst() -> void:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 0.95
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0, -6, 0)
	pm.angular_velocity_min = -400
	pm.angular_velocity_max = 400
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.06, 0.03, 0.09)
	m.material = Geo.std(Color(0.97, 0.97, 0.94))
	p.draw_pass_1 = m
	p.position = global_position + Vector3(0, 0.6, 0)
	get_parent().add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)
