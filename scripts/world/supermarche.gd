class_name Supermarche
extends Node3D

## The Carrefourre Market next door, west of the hangar, its door on the pavement: where the
## boss buys his beer before he has kegs and taps (and his phone, sold here too).
## - each beer has its shelf of packs (6 cans) along the back wall; [E] puts a pack in his
##   arms (4 at most); the beers the bar is not known enough for are "en rupture";
## - [E] at the till pays for them (Game.groceries: the Compta counts it as the drinks' cost);
## - out of the door with packs not paid for: the gates beep, the packs stay in the shop;
## - a reconditioned smartphone by the door unlocks the phone (Game.phone_unlocked).
## The packs go into the cooler behind the counter (Bar, point "glaciere").

const X0 := -31.0
const X1 := -20.0
const Z0 := -2.0
const Z1 := 11.7
const DOOR_X := -25.5
const DOOR_W := 2.6
const H := 4.0
const MAX_PACKS := 4
const SHELF_W := 0.82

var world: World
var cashier: PoteBody
var _was_in := false
var _tick := 0
static var _pack_mats := {}


static func build(w: World) -> Supermarche:
	var s := Supermarche.new()
	s.world = w
	w.add_child(s)
	s._build()
	return s


func inside(p: Vector3) -> bool:
	return p.x > X0 and p.x < X1 and p.z > Z0 and p.z < Z1 + 0.1


func _build() -> void:
	var w := X1 - X0
	var d := Z1 - Z0
	var c := Vector3((X0 + X1) * 0.5, 0, (Z0 + Z1) * 0.5)
	# Floor: big white tiles, bright like any supermarket.
	Geo.box(self, Vector3(w, 0.3, d + 0.3), Vector3(c.x, -0.13, c.z + 0.15), Geo.std(Color(0.88, 0.88, 0.86), 0.35), true)
	var wall := Geo.std(Color(0.93, 0.93, 0.9), 0.8)
	var outside := Geo.std(Color(0.82, 0.8, 0.76), 0.9)
	Geo.box(self, Vector3(w, H, 0.2), Vector3(c.x, H * 0.5, Z0), wall, true)
	Geo.box(self, Vector3(0.2, H, d), Vector3(X0, H * 0.5, c.z), wall, true)
	Geo.box(self, Vector3(0.2, H, d), Vector3(X1, H * 0.5, c.z), outside, true)
	Geo.box(self, Vector3(w + 0.4, 0.25, d + 0.6), Vector3(c.x, H + 0.12, c.z + 0.1), Geo.std(Color(0.94, 0.9, 0.81), 0.9))
	_facade()
	# Neon tubes.
	for z: float in [Z0 + 3.0, Z0 + 8.5]:
		for x: float in [X0 + 3.0, X1 - 3.0]:
			Geo.box(self, Vector3(1.6, 0.05, 0.12), Vector3(x, H - 0.05, z), Geo.std(Color(1, 1, 1), 0.5, 0.0, Color(1, 1, 1), 2.0))
			Geo.omni(self, Vector3(x, H - 0.4, z), Color(0.95, 0.97, 1.0), 1.2, 8.0)
	_shelves()
	_till()
	_phone_stand()


## The front on the pavement: a modern shop front slipped under an old house (two storeys
## of flats and a mansard roof over the shop), big windows you can see the shelves through,
## the lit sign, a canopy over the sliding doors, fruit crates outside and the trolleys.
func _facade() -> void:
	var r := Rue.new(world, self, 31)
	var alu := Geo.std(Color(0.2, 0.22, 0.26), 0.35, 0.6)
	var blue := Geo.std(Color(0.08, 0.25, 0.62), 0.4)
	var left := DOOR_X - DOOR_W * 0.5 - X0
	var right := X1 - (DOOR_X + DOOR_W * 0.5)
	var glass := Geo.std(Color(0.7, 0.85, 0.95, 0.18), 0.05).duplicate() as StandardMaterial3D
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Front walls: a frame around a big window each side of the door (solid to walk into).
	r.at(Vector3(0, 0, Z1))
	for piece in [[X0, X0 + left], [X1 - right, X1]]:
		var a: float = piece[0]
		var b: float = piece[1]
		var cx := (a + b) * 0.5
		Geo.collider(self, Vector3(b - a, H, 0.2), Vector3(cx, H * 0.5, Z1))
		r.box(Vector3(b - a, 0.35, 0.22), Vector3(cx, 0.175, 0), alu)
		r.box(Vector3(b - a, H - 2.75, 0.22), Vector3(cx, 2.75 + (H - 2.75) * 0.5, 0), alu)
		for x: float in [a + 0.12, b - 0.12]:
			r.box(Vector3(0.24, 2.4, 0.22), Vector3(x, 1.55, 0), alu)
		r.box(Vector3(0.08, 2.4, 0.12), Vector3(cx, 1.55, 0), alu)
		var win := Geo.box(self, Vector3(b - a - 0.24, 2.4, 0.02), Vector3(cx, 1.55, Z1), glass)
		win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.box(Vector3(DOOR_W, H - 2.5, 0.2), Vector3(DOOR_X, 2.5 + (H - 2.5) * 0.5, 0), alu)
	Geo.collider(self, Vector3(DOOR_W, H - 2.5, 0.2), Vector3(DOOR_X, 2.5 + (H - 2.5) * 0.5, Z1))
	# Sliding doors, wide open behind the frame, and the anti-theft gates.
	for sx: float in [-1.0, 1.0]:
		r.box(Vector3(0.1, 2.5, 0.24), Vector3(DOOR_X + sx * (DOOR_W * 0.5 - 0.05), 1.25, 0), alu)
		r.box(Vector3(1.25, 2.4, 0.04), Vector3(DOOR_X + sx * (DOOR_W * 0.5 + 0.55), 1.25, -0.16), alu)
		r.box(Vector3(0.06, 1.5, 0.45), Vector3(DOOR_X + sx * (DOOR_W * 0.5 - 0.2), 0.75, -0.75), Geo.std(Color(0.85, 0.86, 0.88), 0.3, 0.4))
	# Posters stuck on the windows.
	var posters := [
		[X0 + 1.3, 1.75, Color(1.0, 0.88, 0.2), "PROMO !\nLe 2e pack\nau prix\ndu 2e", Color(0.85, 0.1, 0.12)],
		[X0 + 3.1, 2.05, Color(0.9, 0.12, 0.15), "-30 %\nsur les\nchips", Color(1, 1, 1)],
		[X1 - 1.4, 1.9, Color(0.1, 0.25, 0.62), "OUVERT\n7J/7\n8h - 22h", Color(1, 1, 1)],
	]
	for pp: Array in posters:
		r.box(Vector3(0.95, 1.05, 0.01), Vector3(pp[0], pp[1], 0.13), Geo.std(pp[2], 0.8))
		r.text(pp[3], Vector3(pp[0], pp[1], 0.14), 40, pp[4], Rue.sans(), 0)
	# The lit sign across the front: logo, name, slogan.
	var lightbox := Rue.night_glow(Color(0.97, 0.97, 0.96), Color(1, 1, 1), 0.9, world)
	var cx0 := (X0 + X1) * 0.5
	r.box(Vector3(X1 - X0 - 0.2, 1.0, 0.3), Vector3(cx0, H - 0.62, 0.26), lightbox)
	r.box(Vector3(X1 - X0 - 0.1, 0.06, 0.34), Vector3(cx0, H - 0.1, 0.26), alu)
	r.box(Vector3(X1 - X0 - 0.1, 0.06, 0.34), Vector3(cx0, H - 1.14, 0.26), alu)
	var red := Geo.std(Color(0.88, 0.1, 0.14), 0.4)
	var lx := cx0 - 3.6
	r.wedge(Vector3(0.75, 0.42, 0.06), Vector3(lx - 0.24, H - 0.62, 0.43), red, Basis(Vector3.BACK, PI / 2))
	r.wedge(Vector3(0.75, 0.42, 0.06), Vector3(lx + 0.24, H - 0.62, 0.43), blue, Basis(Vector3.BACK, -PI / 2))
	r.text("Carrefourre", Vector3(cx0 + 0.5, H - 0.55, 0.42), 150, Color(0.07, 0.25, 0.65), Rue.sans(), 0)
	r.text("market", Vector3(cx0 + 3.6, H - 0.92, 0.42), 60, Color(0.25, 0.6, 0.2), Rue.sans(), 0)
	r.box(Vector3(X1 - X0 - 0.1, 0.3, 0.06), Vector3(cx0, H - 1.32, 0.12), blue)
	r.text("« On n'est pas chers, on est pas loin »", Vector3(cx0, H - 1.32, 0.16), 44, Color(1, 1, 1), Rue.serif(), 0)
	# Canopy over the doors.
	r.box(Vector3(DOOR_W + 1.0, 0.14, 1.4), Vector3(DOOR_X, 2.58, 0.7), alu)
	r.box(Vector3(DOOR_W + 1.04, 0.1, 0.04), Vector3(DOOR_X, 2.58, 1.41), blue)
	var spot := Geo.std(Color(1, 1, 0.95), 0.3, 0.0, Color(1, 0.95, 0.85), 2.0)
	for sx: float in [-0.9, 0.9]:
		r.cyl(0.08, 0.02, Vector3(DOOR_X + sx, 2.5, 0.8), spot, 10)
	r.text("ENTRÉE", Vector3(DOOR_X, 2.4, 0.13), 40, Color(1, 1, 1), Rue.sans(), 6, Color(0.08, 0.25, 0.62))
	_fruit_stall(r, Vector3(X0 + 1.9, 0, 0.62))
	Geo.collider(self, Vector3(2.4, 1.0, 1.0), Vector3(X0 + 1.9, 0.5, Z1 + 0.62))
	for i in 3:
		_trolley(r, Vector3(X1 - 2.6 + i * 0.32, 0, 0.55))
	Geo.collider(self, Vector3(1.6, 1.0, 0.7), Vector3(X1 - 2.3, 0.5, Z1 + 0.55))
	r.commit(self)
	# The flats over the shop, and their front door in the gap to the hangar.
	r.at(Vector3(X0 - 0.2, 0, Rue.Z_WEST))
	r.building(-18.3 - (X0 - 0.2), {"gh": H + 0.25, "floors": 2, "body_y": H + 0.25, "depth": Z1 - Z0 + 0.25, "ground": "none",
		"plaster": Rue.PLASTERS[2], "shutters": Rue.SHUTTERS[3], "balcony": ["balcon", ""], "roof": "mansard", "quoins": true})
	r.at(Vector3(X1 + 0.1, 0, Rue.Z_WEST))
	var porch := -18.3 - (X1 + 0.1)
	r.box(Vector3(porch, H + 0.3, 13.9), Vector3(porch * 0.5, (H + 0.3) * 0.5, -6.95), Rue.plaster(Rue.PLASTERS[2]))
	r.collide(Vector3(porch, H + 0.3, 13.9), Vector3(porch * 0.5, (H + 0.3) * 0.5, -6.95))
	r._house_door(porch * 0.5, 1.15, 2.7, Color(0.12, 0.32, 0.22), "12")
	r.commit(self)


func _fruit_stall(r: Rue, p: Vector3) -> void:
	var wood := Geo.std(Color(0.72, 0.55, 0.35), 0.85)
	var green := Rue.paint(Color(0.2, 0.45, 0.25))
	r.box(Vector3(2.3, 0.6, 0.9), p + Vector3(0, 0.3, 0), green)
	var fruits := [Color(1.0, 0.55, 0.1), Color(0.85, 0.15, 0.12), Color(0.55, 0.8, 0.25), Color(0.98, 0.85, 0.25)]
	var names := ["Oranges\n2,50 €", "Pommes\n1,99 €", "Poires\n2,20 €", "Citrons\n3 €"]
	for i in 4:
		var cx := -0.86 + i * 0.575
		var tilt := Basis(Vector3.RIGHT, 0.35)
		var c := p + Vector3(cx, 0.78, 0.05)
		r.box(Vector3(0.52, 0.16, 0.8), c, wood, tilt)
		var fm := Geo.std(fruits[i], 0.55)
		for k in 9:
			var lp := Vector3(-0.17 + (k % 3) * 0.17, 0.1, -0.25 + (k / 3) * 0.25)
			r.sphere(0.075, c + tilt * lp, fm, Vector3.ONE, 8, 5)
		r.box(Vector3(0.32, 0.18, 0.01), p + Vector3(cx, 0.45, 0.46), Geo.std(Color(0.98, 0.97, 0.92), 0.8))
		r.text(names[i], p + Vector3(cx, 0.45, 0.47), 18, Color(0.1, 0.1, 0.1), Rue.sans(), 0)


## A shopping trolley, wire basket on wheels, its handle towards +x.
func _trolley(r: Rue, p: Vector3) -> void:
	var chrome := Geo.std(Color(0.82, 0.84, 0.87), 0.25, 0.9)
	var red := Geo.std(Color(0.85, 0.12, 0.12), 0.5)
	var bl := Vector3(0.85, 0.42, 0.52)
	var c := p + Vector3(0, 0.75, 0)
	for sy: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			r.box(Vector3(bl.x, 0.02, 0.02), c + Vector3(0, sy * bl.y * 0.5, sz * bl.z * 0.5), chrome)
		for sx: float in [-1.0, 1.0]:
			r.box(Vector3(0.02, 0.02, bl.z), c + Vector3(sx * bl.x * 0.5, sy * bl.y * 0.5, 0), chrome)
	for k in 7:
		var x := -bl.x * 0.5 + k * bl.x / 6.0
		for sz: float in [-1.0, 1.0]:
			r.box(Vector3(0.012, bl.y, 0.012), c + Vector3(x, 0, sz * bl.z * 0.5), chrome)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			r.box(Vector3(0.02, 0.6, 0.02), p + Vector3(sx * 0.35, 0.3, sz * 0.22), chrome)
			r.cyl(0.05, 0.03, p + Vector3(sx * 0.35, 0.05, sz * 0.22), Geo.std(Color(0.1, 0.1, 0.1), 0.8), 8, Basis(Vector3.RIGHT, PI / 2))
	r.cyl(0.025, 0.56, c + Vector3(bl.x * 0.5 + 0.12, 0.3, 0), red, 8, Basis(Vector3.RIGHT, PI / 2))


## Shelves along the back wall: one per beer, packs on three levels.
func _shelves() -> void:
	var grey := Geo.std(Color(0.75, 0.76, 0.78), 0.5, 0.4)
	var i := 0
	for d: String in Catalog.DRINKS:
		var x := X0 + 0.7 + i * SHELF_W + SHELF_W * 0.5
		var z := Z0 + 0.4
		Geo.box(self, Vector3(SHELF_W - 0.04, 1.7, 0.05), Vector3(x, 0.85, z - 0.2), grey)
		for lv in 4:
			Geo.box(self, Vector3(SHELF_W - 0.04, 0.03, 0.45), Vector3(x, 0.12 + lv * 0.45, z), grey)
		var r := Rayon.new()
		r.shop = self
		r.drink = d
		r.position = Vector3(x, 0.0, z + 0.25)
		add_child(r)
		r.refresh()
		var dd: Dictionary = Catalog.DRINKS[d]
		var tag := Geo.label(self, "%s\n%s le pack de %d" % [dd.marque, Game.fmt(Catalog.pack_price(d)), Catalog.PACK], Vector3(x, 0.07, z + 0.24), 22, Color(0.1, 0.1, 0.1), 0.0, 0)
		tag.pixel_size = 0.0025
		var bg := Geo.box(self, Vector3(SHELF_W - 0.1, 0.09, 0.01), Vector3(x, 0.07, z + 0.23), Geo.std(Color(1, 0.95, 0.4)))
		bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		i += 1
	# Along the left wall, crisps and the rest (just for the look: the beer is at the back).
	var cols := [Color(0.9, 0.2, 0.2), Color(0.95, 0.8, 0.2), Color(0.2, 0.6, 0.9), Color(0.3, 0.75, 0.3)]
	var xc := X0 + 0.45
	Geo.box(self, Vector3(0.6, 1.5, 5.5), Vector3(xc, 0.75, Z0 + 4.2), grey, true)
	for k in 16:
		var b := Geo.box(self, Vector3(0.12, 0.3, 0.25), Vector3(xc + 0.36, 0.35 + (k % 3) * 0.42, Z0 + 1.8 + k * 0.32), Geo.std(cols[k % cols.size()], 0.6))
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A pack of six cans: a cardboard box printed in the beer's colour, its logo on the front
## and the sides, the six 32 cm cans standing 3 x 2 inside (Chope's can). Its two top flaps
## swing on "rabat0"/"rabat1" (open_pack); the cans inside only with `cans` (an opened
## pack: the shop's shelves don't need 6 cans per box).
const PACK_SIZE := Vector3(0.65, 0.34, 0.43)
static var _cardboard: StandardMaterial3D


static func pack_model(d: String, cans := false) -> Node3D:
	var n := Node3D.new()
	n.name = "Pack"
	if not _pack_mats.has(d):
		var col: Color = Catalog.DRINKS[d].get("color", Color(0.8, 0.6, 0.2))
		_pack_mats[d] = Geo.std(col.darkened(0.3), 0.85)
	if _cardboard == null:
		_cardboard = Geo.std(Color(0.62, 0.47, 0.3), 0.95)
	var sx := PACK_SIZE.x
	var sy := PACK_SIZE.y
	var sz := PACK_SIZE.z
	var t := 0.006
	# Four printed walls and a bottom, open at the top: the flaps close it.
	Geo.box(n, Vector3(sx, t, sz), Vector3(0, t * 0.5, 0), _cardboard)
	for side: float in [-1.0, 1.0]:
		Geo.box(n, Vector3(sx, sy, t), Vector3(0, sy * 0.5, side * (sz - t) * 0.5), _pack_mats[d])
		Geo.box(n, Vector3(t, sy, sz - 2 * t), Vector3(side * (sx - t) * 0.5, sy * 0.5, 0), _pack_mats[d])
	var qm := QuadMesh.new()
	qm.size = Vector2(0.26, 0.26)
	for k in 4:
		var q := MeshInstance3D.new()
		q.mesh = qm
		q.material_override = Bar.logo_material(d)
		var ang := k * PI * 0.5
		var r := (sz if k % 2 == 0 else sx) * 0.5 + 0.002
		q.position = Vector3(sin(ang) * r, sy * 0.5, cos(ang) * r)
		q.rotation.y = ang
		n.add_child(q)
	# The flaps, hinged on the long edges, meeting in the middle.
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var hinge := Node3D.new()
		hinge.name = "rabat%d" % k
		hinge.position = Vector3(0, sy, side * sz * 0.5)
		n.add_child(hinge)
		Geo.box(hinge, Vector3(sx - 0.004, t, sz * 0.5), Vector3(0, 0, -side * sz * 0.25), _pack_mats[d])
		Geo.box(hinge, Vector3(sx - 0.03, 0.001, sz * 0.5 - 0.02), Vector3(0, -t * 0.5 - 0.001, -side * sz * 0.25), _cardboard)
	if cans:
		var inside := Node3D.new()
		inside.name = "Canettes"
		n.add_child(inside)
		for k in 6:
			var c := Props.blend("bar/canette")
			c.position = Vector3(-0.212 + (k % 3) * 0.212, Chope.CAN_H * 0.5 + t, -0.106 + (k / 3) * 0.212)
			c.rotation.y = k * 1.3
			Bar.label_keg(c, d)
			inside.add_child(c)
	return n


## Opens a pack's flaps by `f` (0 shut, 1 wide open).
static func open_pack(pack: Node3D, f: float) -> void:
	var e := f * f * (3.0 - 2.0 * f)
	for k in 2:
		var h := pack.get_node_or_null("rabat%d" % k) as Node3D
		if h:
			h.rotation.x = (1.0 if k == 0 else -1.0) * -2.3 * e


## The till by the door, and the cashier behind it.
func _till() -> void:
	var at := Vector3(X0 + 2.6, 0, Z1 - 2.6)
	Geo.box(self, Vector3(2.0, 0.85, 0.7), at + Vector3(0, 0.425, 0), Geo.std(Color(0.25, 0.27, 0.3), 0.6), true)
	Geo.box(self, Vector3(1.4, 0.02, 0.45), at + Vector3(0.2, 0.86, 0), Geo.std(Color(0.08, 0.08, 0.08), 0.9))
	Geo.box(self, Vector3(0.3, 0.3, 0.25), at + Vector3(-0.75, 1.0, -0.1), Geo.std(Color(0.15, 0.15, 0.17), 0.4))
	var t := Caisse.new()
	t.shop = self
	t.position = at + Vector3(0, 0, 0.55)
	add_child(t)
	cashier = PoteBody.create(self, at + Vector3(0.2, 0, -0.75), 0.0, 0.0, 9001, true)
	cashier.show_label = false


func _phone_stand() -> void:
	var at := Vector3(X1 - 1.0, 0, Z1 - 4.0)
	Geo.box(self, Vector3(0.7, 1.0, 0.7), at + Vector3(0, 0.5, 0), Geo.std(Color(0.95, 0.95, 0.95), 0.4), true)
	var ph := Geo.box(self, Vector3(0.08, 0.16, 0.01), at + Vector3(0, 1.12, 0.1), Geo.std(Color(0.05, 0.05, 0.07), 0.2, 0.3, Color(0.3, 0.6, 1.0), 0.8))
	ph.rotation.x = -0.4
	var tag := Geo.label(self, "SMARTPHONE\nreconditionné\n%s" % Game.fmt(Game.PHONE_PRICE), at + Vector3(0, 1.45, 0.0), 40, Color(1, 1, 1), -PI * 0.5, 8)
	tag.pixel_size = 0.004
	tag.outline_modulate = Color(0.1, 0.25, 0.65)
	var st := PhoneStand.new()
	st.position = at + Vector3(-0.55, 0, 0)
	add_child(st)


func _process(dt: float) -> void:
	if cashier:
		_tick += 1
		cashier.tick(dt, [], _tick)
	var p := world.player if world else null
	if p == null:
		return
	var now := inside(p.global_position)
	if _was_in and not now and p.carry_kind() == "packs" and not (p.carry.get("due", {}) as Dictionary).is_empty():
		# Through the gates with packs not paid for: they beep, the packs stay here.
		var items: Dictionary = p.carry.items
		var due: Dictionary = p.carry.due
		for d in due:
			items[d] = int(items.get(d, 0)) - int(due[d])
			if int(items[d]) <= 0:
				items.erase(d)
		var kept := {"kind": "packs", "items": items, "due": {}}
		if p.carry.has("entame") and items.has(p.carry.entame.drink):
			kept["entame"] = p.carry.entame
		p.carry = kept if not items.is_empty() else {}
		Sfx.play("blip", 1.6)
		Sfx.play("blip", 1.9, -2.0)
		Game.toast.emit("BIP BIP ! Les packs pas payés restent au magasin. La caisse est à gauche de l'entrée.", UiTheme.BAD)
		if cashier:
			cashier.say("Monsieur ! La caisse !", Color(1, 0.75, 0.55), 2.0)
	_was_in = now


## The cans in the packs he carries (an opened one counts what is left in it).
static func cans_in(carry: Dictionary) -> int:
	var n := packs_in(carry) * Catalog.PACK
	var ent: Dictionary = carry.get("entame", {})
	if not ent.is_empty():
		n -= Catalog.PACK - int(ent.left)
	return n


static func packs_in(carry: Dictionary) -> int:
	var n := 0
	for d in carry.get("items", {}):
		n += int(carry.items[d])
	return n


## A beer's shelf: [E] takes a pack.
class Rayon extends Node3D:
	var shop: Supermarche
	var drink := ""
	var _packs: Array = []
	var _out: Label3D

	func _ready() -> void:
		add_to_group("holdable")
		# Restocked as the bar gets known.
		Game.reputation_changed.connect(func(_p: float, _l: int) -> void: refresh())

	func refresh() -> void:
		for p in _packs:
			p.queue_free()
		_packs = []
		var out: bool = int(Catalog.DRINKS[drink].level) > Game.level
		if _out == null:
			_out = Geo.label(self, "RUPTURE", Vector3(0, 0.85, -0.2), 40, Color(1, 1, 1), 0.0, 10)
			_out.outline_modulate = Color(0.8, 0.1, 0.1)
			_out.pixel_size = 0.0035
		_out.visible = out
		if out:
			return
		for lv in 3:
			for k in 1:
				var m := Supermarche.pack_model(drink)
				m.position = Vector3(0.0, 0.135 + lv * 0.45, -0.3)
				add_child(m)
				_packs.append(m)

	func hold_action(actor: Node) -> Dictionary:
		if not actor.has_method("carry_kind"):
			return {}
		var dd: Dictionary = Catalog.DRINKS[drink]
		if int(dd.level) > Game.level:
			return {"text": "%s : en rupture (rentrera quand ton bar sera plus connu, niveau %d)" % [dd.marque, int(dd.level)], "job": "hint", "time": 1.0}
		var kind: String = actor.carry_kind()
		if kind != "" and kind != "packs":
			return {"text": "Tu as déjà les mains prises", "job": "hint", "time": 1.0}
		if Supermarche.packs_in(actor.carry) >= Supermarche.MAX_PACKS:
			return {"text": "Tu ne peux pas porter plus de %d packs" % Supermarche.MAX_PACKS, "job": "hint", "time": 1.0}
		return {"text": "Prendre un pack de %s (%d canettes, %s)" % [dd.marque, Catalog.PACK, Game.fmt(Catalog.pack_price(drink))], "job": "pack", "time": 0.0}

	func hold_done(actor: Node, _a: Dictionary) -> void:
		var c: Dictionary = actor.carry if actor.carry_kind() == "packs" else {"kind": "packs", "items": {}, "due": {}}
		var items: Dictionary = c.items
		var due: Dictionary = c.due
		items[drink] = int(items.get(drink, 0)) + 1
		due[drink] = int(due.get(drink, 0)) + 1
		var nc := {"kind": "packs", "items": items, "due": due}
		if c.has("entame"):
			nc["entame"] = c.entame
		actor.carry = nc
		Sfx.play_at("thud", global_position + Vector3(0, 1, 0), 1.6, -10.0)


## The till: [E] pays for the packs in his arms.
class Caisse extends Node3D:
	var shop: Supermarche

	func _ready() -> void:
		add_to_group("holdable")

	func _total(due: Dictionary) -> int:
		var t := 0
		for d in due:
			t += int(due[d]) * Catalog.pack_price(d)
		return t

	func hold_action(actor: Node) -> Dictionary:
		if not actor.has_method("carry_kind"):
			return {}
		var due: Dictionary = actor.carry.get("due", {}) if actor.carry_kind() == "packs" else {}
		if due.is_empty():
			return {"text": "La caisse : « Bonjour, vous avez la carte Carrefourre ? »", "job": "hint", "time": 1.0}
		var n := 0
		for d in due:
			n += int(due[d])
		return {"text": "Payer %s (%d pack%s)" % [Game.fmt(_total(due)), n, "s" if n > 1 else ""], "job": "pay", "time": 0.0}

	func hold_done(actor: Node, _a: Dictionary) -> void:
		var due: Dictionary = actor.carry.get("due", {})
		var names := []
		for d in due:
			names.append("%d×%s" % [int(due[d]), Catalog.DRINKS[d].marque])
		if not Game.groceries(_total(due), "Courses Carrefourre (%s)" % ", ".join(names)):
			if shop.cashier:
				shop.cashier.say("Carte refusée…", Color(1, 0.75, 0.55), 2.0)
			return
		var paid: Dictionary = (actor.carry as Dictionary).duplicate()
		paid["due"] = {}
		actor.carry = paid
		Sfx.play("buy")
		if shop.cashier:
			shop.cashier.say(["Bonne soirée !", "Ticket ? Non ? Bon.", "Vous faites une fête ?", "Encore vous !"][randi() % 4], Color(1, 1, 1), 2.0)
		if Game.tutorial_step == 0:
			Game.tutorial_step = 1


## The smartphone for sale: the phone and its apps, at last.
class PhoneStand extends Node3D:
	func _ready() -> void:
		add_to_group("holdable")

	func hold_action(actor: Node) -> Dictionary:
		if not actor.has_method("carry_kind"):
			return {}
		if Game.phone_unlocked:
			return {"text": "Tu as déjà ton téléphone [Tab]", "job": "hint", "time": 1.0}
		return {"text": "Acheter le smartphone reconditionné (%s) : commandes, fûts, machines…" % Game.fmt(Game.PHONE_PRICE), "job": "phone", "time": 0.0}

	func hold_done(_actor: Node, _a: Dictionary) -> void:
		if Game.phone_unlocked or not Game.spend(Game.PHONE_PRICE, "Smartphone reconditionné"):
			return
		Game.phone_unlocked = true
		Sfx.play("buy")
		Game.toast.emit("Smartphone acheté ! Sors-le avec [Tab].", UiTheme.GOOD)
		Game.notify("Tonton Roger", "Ah, t'as enfin un téléphone ! Avec l'appli Matériel et l'appli Boissons tu commandes des machines et des fûts, livrés devant la porte. La tireuse du zinc marche si tu branches un fût dessous.")
