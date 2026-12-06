class_name Phone
extends Node3D

## The boss's smartphone, a real object in his right hand (first-person, child of the
## camera). Its screen is a SubViewport running PhoneUI; the mouse clicks on the 3D screen.
## [Tab] takes it out or puts it away, [Échap]/right click goes back.

const REST := Vector3(0.055, -0.36, -0.2)
const UP := Vector3(0.0, -0.004, -0.118)

var hud: Hud
var ui: PhoneUI
var opened := false
var _vp: SubViewport
var _model: Node3D
var _screen: MeshInstance3D
var _t := 0.0


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(PhoneUI.W, PhoneUI.H)
	_vp.transparent_bg = false
	_vp.gui_disable_input = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	ui = PhoneUI.new()
	ui.phone = self
	_vp.add_child(ui)
	_model = Props.blend("ui/phone")
	add_child(_model)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if String(mi.name) == "ecran":
			_screen = mi
	# The scene's AgX tone mapping greys whites and washes colours out: the screen is
	# pushed back up (brighter, more saturated) so the apps read like a real phone.
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform sampler2D screen_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float gain = 1.35;
uniform float gamma = 1.45;
uniform float sat = 1.3;
void fragment() {
	vec3 c = texture(screen_tex, UV).rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = max(mix(vec3(l), c, sat), vec3(0.0));
	ALBEDO = pow(c, vec3(gamma)) * gain;
}
"""
	m.shader = sh
	m.set_shader_parameter("screen_tex", _vp.get_texture())
	_screen.material_override = m
	# The boss's own skin tone on the hand.
	var skin: Color = PoteGen.PRESETS["pote-patron"].colors.skin
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src and src.resource_name == "skin":
				var sm := StandardMaterial3D.new()
				sm.albedo_color = skin
				sm.roughness = 0.6
				sm.emission_enabled = true
				sm.emission = skin * 0.35
				mi.set_surface_override_material(s, sm)
	position = REST
	visible = false


# ---------------------------------------------------------------- open / close

func toggle() -> void:
	if opened:
		close()
	else:
		open()


func open() -> void:
	if not Game.phone_unlocked:
		# No phone yet: one is for sale at the Carrefourre, by the door.
		Game.toast.emit("Pas encore de téléphone : il y en a un reconditionné au Carrefourre (%s)." % Game.fmt(Game.PHONE_PRICE), UiTheme.BAD)
		return
	opened = true
	visible = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	Sfx.play("blip", 1.3)
	ui.open_app("home")
	pass


func close() -> void:
	if not opened:
		return
	opened = false
	Sfx.play("blip", 0.9)


func open_app(app: String) -> void:
	ui.open_app(app)


func _process(delta: float) -> void:
	_t = move_toward(_t, 1.0 if opened else 0.0, delta * 4.5)
	var e := 1.0 - pow(1.0 - _t, 3.0)
	position = REST.lerp(UP, e)
	rotation = Vector3(lerpf(-0.5, 0.04, e), lerpf(-0.35, 0.0, e), lerpf(-0.25, 0.0, e))
	if not opened and _t <= 0.0 and visible:
		visible = false
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


# ---------------------------------------------------------------- actions (shared with tests)

func _order(id: String) -> void:
	var it := Catalog.item(id)
	if not Game.spend(it.price, "Achat · %s" % it.name):
		return
	var now := Game.place_order(id)
	Sfx.play("buy")
	if now:
		Game.notify("Le livreur", "%s : déposé devant ta porte à l'instant." % it.name)
	elif it.get("kind", "") == "boisson":
		Game.notify("Boissons", "Bien reçu chef ! %s, livré %s devant le hangar. Merci pour ta confiance." % [it.name, _when(id)])
	else:
		Game.notify("Matériel", "Paiement accepté : « %s » (%s). Livraison %s devant ta porte." % [it.name, Game.fmt(it.price), _when(id)])
	ui.open_app(ui.app)


## When an order just placed reaches the door: by courier (Coursier Express) or tomorrow.
func _when(id: String) -> String:
	if not Game.express.is_empty() and Game.express[-1].id == id:
		return "dans %d min par coursier" % int(ceil(Game.express_eta(id)))
	return "demain à 16 h"


## Buys a second-hand listing of the day: delivered tomorrow, in its condition.
func _buy(lid: String) -> void:
	var l := Game.listing(lid)
	if l.is_empty() or l.sold:
		return
	var it := Catalog.item(l.item)
	if it.level > Game.level:
		return
	if not Game.spend(int(l.price), "Matériel · %s" % it.name):
		return
	l.sold = true
	var now := Game.place_order("%s#%s" % [l.item, l.cond])
	Sfx.play("buy")
	if not now:
		Game.notify(l.seller, "Vendu ! « %s » (%s), livré devant ton hangar %s." % [it.name, Catalog.CONDITIONS[l.cond].name.to_lower(), _when("%s#%s" % [l.item, l.cond])])
	ui.open_app(ui.app)


## Brand new, from the pro catalogue: always available, dearer, wears slowly.
func _buy_new(id: String) -> void:
	var it := Catalog.item(id)
	var price := int(round(float(it.price) * Catalog.NEW_MARKUP / 5.0)) * 5
	if it.level > Game.level or not Game.spend(price, "Matériel neuf · %s" % it.name):
		return
	var now := Game.place_order(id + "#neuf")
	Sfx.play("buy")
	if now:
		Game.notify("Le livreur", "%s : déposé devant ta porte à l'instant." % it.name)
	else:
		Game.notify("Matériel neuf", "Commande confirmée : « %s » neuf. Livraison %s." % [it.name, _when(id + "#neuf")])
	ui.open_app(ui.app)


## Haggle: ask a discount once. The seller accepts, or gets upset and keeps the price.
func _offer(lid: String, pct: float) -> void:
	var l := Game.listing(lid)
	if l.is_empty() or l.sold or l.haggled:
		return
	l.haggled = true
	var chance := clampf(0.95 - pct * 2.2 - float(l.temper) * 0.35 + (0.15 if l.cond in ["use", "hs"] else 0.0), 0.05, 0.9)
	var it := Catalog.item(l.item)
	var asked := int(round(float(l.price) * (1.0 - pct) / 5.0)) * 5
	if randf() < chance:
		l.price = asked
		Game.notify(l.seller, ["Bon allez, %s et on n'en parle plus.", "Ok pour %s, mais tu viens pas te plaindre après !", "Marché conclu à %s. Tu sais négocier toi."][randi() % 3] % Game.fmt(asked))
		Sfx.play("coin", 1.4)
	else:
		var refus := ["Tu te moques de moi ? C'est %s, pas un centime de moins.", "Mdr. Non. %s, à prendre ou à laisser.", "Pour ce prix-là, va voir à la déchetterie. C'est %s."]
		Game.notify(l.seller, refus[randi() % refus.size()] % Game.fmt(int(l.price)))
		Sfx.play("deny")
	ui.open_app(ui.app)


func _sell(p: Placeable) -> void:
	if hud == null or hud.world == null or not is_instance_valid(p):
		return
	var name: String = p.data.name
	var v := hud.world.sell_item(p)
	if v > 0:
		Sfx.play("cash")
		Game.notify("Matériel", "Ton annonce « %s » est partie en 4 minutes pour %s. Le livreur est passé la chercher." % [name, Game.fmt(v)])
	await get_tree().process_frame
	ui.open_app(ui.app)


## Raises the false ceiling one step tonight.
func _raise_ceiling() -> void:
	var nxt := Game.ceiling + 1
	if nxt >= Catalog.CEILINGS.size() or Game.ceiling_work >= nxt:
		return
	var c: Dictionary = Catalog.CEILINGS[nxt]
	if not Game.spend(int(c.cost), "Travaux · plafond à %s m" % str(c.h).replace(".", ",")):
		return
	Game.ceiling_work = nxt
	Sfx.play("buy")
	Game.notify("Travaux", "Devis signé ! On remonte ton faux plafond à %s m cette nuit. Prévois des bouchons d'oreilles." % str(c.h).replace(".", ","))
	ui.open_app(ui.app)


## Signs the Travaux' quote: they clear the zone and knock the wall down tonight.
func _works(zid: String) -> void:
	for z in Catalog.ZONES:
		if z.id != zid or Game.works.has(zid) or Game.zones_cleared.has(zid):
			continue
		if not Game.spend(int(z.cost), "Travaux · %s" % z.name):
			return
		Game.works.append(zid)
		Sfx.play("buy")
		Game.notify("Travaux", "Devis signé ! On attaque « %s » cette nuit après la fermeture. Demain 16 h, la cloison aura sauté." % z.name)
		if hud and hud.world:
			hud.world.rebuild_zone_walls()
	ui.open_app(ui.app)


func _hire(sid: String) -> void:
	var s: Dictionary = Catalog.STAFF[sid]
	Game.staff_pending.append(sid)
	Sfx.play("buy")
	Game.notify(s.name, "Merci pour le job patron ! Je suis là demain à 16 h pétantes.")
	ui.open_app("jobs")


func _fire(sid: String) -> void:
	var s: Dictionary = Catalog.STAFF[sid]
	Game.staff.erase(sid)
	for st in get_tree().get_nodes_in_group("staff"):
		if st.role == sid:
			st.queue_free()
	Game.notify(s.name, "Bon. Je range mon badge. Sans rancune… enfin, un peu quand même.")
	ui.open_app("jobs")


# ---------------------------------------------------------------- mouse on the 3D screen

func _input(event: InputEvent) -> void:
	if not opened or _t < 0.9:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_BACKSPACE:
		ui.back()
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouse):
		return
	var me := event as InputEventMouse
	if me is InputEventMouseButton and (me as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		if (me as InputEventMouseButton).pressed:
			ui.back()
		get_viewport().set_input_as_handled()
		return
	var uv := screen_uv(me.position)
	if uv.x < 0.0:
		return
	var ev := me.duplicate() as InputEventMouse
	ev.position = Vector2(uv.x * PhoneUI.W, uv.y * PhoneUI.H)
	ev.global_position = ev.position
	_vp.push_input(ev)
	get_viewport().set_input_as_handled()


## Where a screen pixel lands on the phone's display, as UV (0..1), or (-1, -1).
func screen_uv(mouse: Vector2) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _screen == null:
		return Vector2(-1, -1)
	var o := cam.project_ray_origin(mouse)
	var d := cam.project_ray_normal(mouse)
	var aabb := _screen.get_aabb()
	var t := _screen.global_transform
	var p0 := t * Vector3(aabb.position.x, aabb.end.y, aabb.get_center().z)
	var px := t * Vector3(aabb.end.x, aabb.end.y, aabb.get_center().z)
	var py := t * Vector3(aabb.position.x, aabb.position.y, aabb.get_center().z)
	var plane := Plane(p0, px, py)
	var hit = plane.intersects_ray(o, d)
	if hit == null:
		return Vector2(-1, -1)
	var ax := px - p0
	var ay := py - p0
	var rel: Vector3 = hit - p0
	var u := rel.dot(ax) / ax.length_squared()
	var v := rel.dot(ay) / ay.length_squared()
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return Vector2(-1, -1)
	return Vector2(u, v)


## Where a point of the phone's screen (in UI pixels) appears on the game screen.
func screen_point(ui_pos: Vector2) -> Vector2:
	var aabb := _screen.get_aabb()
	var t := _screen.global_transform
	var u := ui_pos.x / PhoneUI.W
	var v := ui_pos.y / PhoneUI.H
	var p := t * Vector3(lerpf(aabb.position.x, aabb.end.x, u), lerpf(aabb.end.y, aabb.position.y, v), aabb.get_center().z)
	return get_viewport().get_camera_3d().unproject_position(p)
