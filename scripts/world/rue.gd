class_name Rue
extends RefCounted

## The street outside the bar, « rue des Potes »: pavements, kerbs and road, the bar's own
## shop front and the flats above it, the neighbours on both sides, the row of houses and
## shops across the road, trees, lamps, bollards, bins and a few parked cars.
## Everything static goes through a little mesh builder that merges it into one surface per
## material, so a whole row of houses costs a handful of draw calls.
## Coordinates: each house is built in its own frame (at()), x along its front from 0 to its
## width, y up, +z out of the front, into the street.

const Z_BAR := 12.34         # the bar's front, just outside the hangar's south wall
const Z_WEST := 11.95        # the supermarket's building and its western neighbours
const Z_KERB := 17.3         # edge of the bar's pavement
const Z_KERB2 := 25.3        # edge of the pavement across the road
const Z_FRONT2 := 28.6       # the row of houses across the road
const END_X := 58.0          # where the street ends, on both sides
const FH := 2.9              # height of a storey

var xf := Transform3D.IDENTITY
var rot_y := 0.0
var rng := RandomNumberGenerator.new()
var world: World
var root: Node3D
var _bufs := {}
var _stack: Array[Transform3D] = []

var stone: Material
var white: Material
var iron: Material
var glass: Material
var lit: Material
var terracotta: Material
var leaf: Material
var gold: Material
var brick: Material
var shop_win: Material
var bar_win: Material
var streak: Material

static var _serif: SystemFont
static var _sans: SystemFont

const PLASTERS := [Color(0.97, 0.87, 0.64), Color(0.96, 0.75, 0.64), Color(0.78, 0.87, 0.9), Color(0.85, 0.91, 0.76), Color(0.98, 0.95, 0.86), Color(0.93, 0.7, 0.54), Color(0.87, 0.83, 0.93), Color(0.96, 0.82, 0.8)]
const SHUTTERS := [Color(0.38, 0.55, 0.68), Color(0.42, 0.6, 0.36), Color(0.6, 0.2, 0.2), Color(0.95, 0.95, 0.9), Color(0.55, 0.37, 0.22), Color(0.26, 0.45, 0.43), Color(0.86, 0.68, 0.3)]


class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		# Godot's front faces wind clockwise seen from outside.
		if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
			v.append(a)
			v.append(c)
			v.append(b)
			n.append(na)
			n.append(nc)
			n.append(nb)
		else:
			v.append(a)
			v.append(b)
			v.append(c)
			n.append(na)
			n.append(nb)
			n.append(nc)


func _init(w: World, parent: Node3D, seed := 7) -> void:
	world = w
	root = parent
	rng.seed = seed
	stone = Geo.std(Color(0.94, 0.9, 0.81), 0.9)
	white = Geo.std(Color(0.96, 0.96, 0.93), 0.55)
	iron = Geo.std(Color(0.11, 0.12, 0.13), 0.45, 0.5)
	glass = Geo.std(Color(0.17, 0.23, 0.31), 0.07, 0.35)
	lit = w._house_win if w else glass
	terracotta = Geo.std(Color(0.78, 0.42, 0.28), 0.85)
	leaf = Geo.std(Color(0.3, 0.56, 0.24), 0.9)
	gold = Geo.std(Color(0.93, 0.74, 0.34), 0.3, 0.75)
	brick = Geo.surf("brique")
	shop_win = night_glow(Color(0.3, 0.34, 0.4), Color(1.0, 0.74, 0.45), 0.6, w, 0.05)
	(shop_win as StandardMaterial3D).roughness = 0.08
	(shop_win as StandardMaterial3D).metallic = 0.35
	bar_win = night_glow(Color(0.22, 0.2, 0.2), Color(1.0, 0.6, 0.3), 0.85, w, 0.03)
	(bar_win as StandardMaterial3D).roughness = 0.08
	(bar_win as StandardMaterial3D).metallic = 0.3
	var st := StandardMaterial3D.new()
	st.albedo_color = Color(1, 1, 1, 0.2)
	st.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	st.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak = st


# ---------------------------------------------------------------- materials

static func plaster(c: Color) -> Material:
	return Geo.surf_from("rue_enduit_" + c.to_html(), {"pattern": 8, "a": c, "b": c.darkened(0.07), "j": c.darkened(0.25), "rough": 0.95, "ao": 0.0})


static func louvres(c: Color) -> Material:
	return Geo.surf_from("rue_volet_" + c.to_html(), {"pattern": 3, "a": c, "b": c.darkened(0.03), "j": c.darkened(0.5), "cell": Vector2(7.0, 0.085), "joint": 0.012, "vary": 0.0, "rough": 0.7, "ao": 0.0})


static func stripes(a: Color, b: Color) -> Material:
	return Geo.surf_from("rue_store_%s_%s" % [a.to_html(), b.to_html()], {"pattern": 6, "a": a, "b": b, "j": b, "cell": Vector2(0.3, 1.0), "joint": 0.0, "rough": 0.9, "ao": 0.0})


static func zinc() -> Material:
	return Geo.surf_from("rue_zinc", {"pattern": 4, "a": Color(0.55, 0.61, 0.68), "cell": Vector2(0.5, 0.5), "rough": 0.45, "metal": 0.25, "ao": 0.0})


static func tiles() -> Material:
	return Geo.surf_from("rue_tuiles", {"pattern": 1, "a": Color(0.8, 0.42, 0.27), "b": Color(0.7, 0.34, 0.22), "j": Color(0.42, 0.19, 0.13), "cell": Vector2(0.26, 0.2), "joint": 0.018, "vary": 0.08, "rough": 0.8, "ao": 0.0})


static func paint(c: Color) -> Material:
	return Geo.std(c, 0.42)


## A material that glows at night only (World._update_daylight drives it).
static func night_glow(c: Color, e: Color, energy: float, w: World, day := 0.12) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission = e
	m.set_meta("glow", energy)
	m.set_meta("day", day)
	if w:
		w._night_glow.append(m)
	return m


static func serif() -> SystemFont:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Georgia", "Cambria", "Times New Roman", "DejaVu Serif", "Serif"])
		_serif.font_weight = 700
	return _serif


static func sans() -> SystemFont:
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["Arial Rounded MT Bold", "Segoe UI Black", "Arial Black", "Arial", "Sans-Serif"])
		_sans.font_weight = 800
	return _sans


# ---------------------------------------------------------------- mesh builder

func at(o: Vector3, ang := 0.0) -> void:
	rot_y = ang
	xf = Transform3D(Basis(Vector3.UP, ang), o)


func push(local: Vector3, ang := 0.0) -> void:
	_stack.append(xf)
	xf = xf * Transform3D(Basis(Vector3.UP, ang), local)


func pop() -> void:
	xf = _stack.pop_back()


func _buf(m: Material) -> Buf:
	if not _bufs.has(m):
		_bufs[m] = Buf.new()
	return _bufs[m]


func _poly(m: Material, p: Array, n: Vector3) -> void:
	var b := _buf(m)
	for i in range(1, p.size() - 1):
		b.tri(p[0], p[i], p[i + 1], n, n, n)


func box(size: Vector3, c: Vector3, m: Material, rot := Basis.IDENTITY) -> void:
	var b := xf.basis * rot
	var o: Vector3 = xf * c
	var ax: Array[Vector3] = [b.x * size.x * 0.5, b.y * size.y * 0.5, b.z * size.z * 0.5]
	var dirs: Array[Vector3] = [b.x, b.y, b.z]
	for i in 3:
		var u: Vector3 = ax[(i + 1) % 3]
		var v: Vector3 = ax[(i + 2) % 3]
		for s: float in [-1.0, 1.0]:
			var fc: Vector3 = o + ax[i] * s
			_poly(m, [fc - u - v, fc - u + v, fc + u + v, fc + u - v], dirs[i] * s)


## A convex solid from its corners (local) and faces (corner indices).
func hull(m: Material, local_pts: Array, faces: Array) -> void:
	var pts: Array[Vector3] = []
	var cen := Vector3.ZERO
	for p: Vector3 in local_pts:
		var q: Vector3 = xf * p
		pts.append(q)
		cen += q
	cen /= pts.size()
	for f: Array in faces:
		var a := pts[f[0]]
		var n := (pts[f[1]] - a).cross(pts[f[2]] - a).normalized()
		if n.dot(a - cen) < 0.0:
			n = -n
		var poly := []
		for i: int in f:
			poly.append(pts[i])
		_poly(m, poly, n)


## A triangular prism: the triangle (w wide, h high, point up) in x/y, d deep along z.
func wedge(size: Vector3, c: Vector3, m: Material, rot := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var p := []
	for z: float in [-h.z, h.z]:
		p.append(c + rot * Vector3(-h.x, -h.y, z))
		p.append(c + rot * Vector3(h.x, -h.y, z))
		p.append(c + rot * Vector3(0, h.y, z))
	hull(m, p, [[0, 1, 2], [3, 4, 5], [0, 1, 4, 3], [1, 2, 5, 4], [2, 0, 3, 5]])


func cyl(r: float, h: float, c: Vector3, m: Material, seg := 10, rot := Basis.IDENTITY, r_top := -1.0) -> void:
	var bas := xf.basis * rot
	var o: Vector3 = xf * c
	var rt := r if r_top < 0.0 else r_top
	var up := bas.y * h * 0.5
	var bf := _buf(m)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := bas.x * cos(a0) + bas.z * sin(a0)
		var d1 := bas.x * cos(a1) + bas.z * sin(a1)
		var p0 := o - up + d0 * r
		var p1 := o + up + d0 * rt
		var p2 := o + up + d1 * rt
		var p3 := o - up + d1 * r
		bf.tri(p0, p1, p2, d0, d0, d1)
		bf.tri(p0, p2, p3, d0, d1, d1)
		bf.tri(o + up, p1, p2, bas.y, bas.y, bas.y)
		bf.tri(o - up, p3, p0, -bas.y, -bas.y, -bas.y)


func sphere(r: float, c: Vector3, m: Material, sc := Vector3.ONE, seg := 10, rings := 6) -> void:
	var bas := xf.basis
	var o: Vector3 = xf * c
	var bf := _buf(m)
	var pts := []
	var nrm := []
	for j in rings + 1:
		var th := PI * j / rings
		var row := []
		var nrow := []
		for i in seg + 1:
			var ph := TAU * i / seg
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			row.append(o + bas * (d * sc * r))
			nrow.append((bas * (d / sc)).normalized())
		pts.append(row)
		nrm.append(nrow)
	for j in rings:
		for i in seg:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j + 1][i]
			var c2: Vector3 = pts[j + 1][i + 1]
			var d2: Vector3 = pts[j][i + 1]
			if j > 0:
				bf.tri(a, b, d2, nrm[j][i], nrm[j + 1][i], nrm[j][i + 1])
			if j < rings - 1:
				bf.tri(b, c2, d2, nrm[j + 1][i], nrm[j + 1][i + 1], nrm[j][i + 1])


## Merges everything built since the last commit into one mesh under `parent`.
func commit(parent: Node3D, shadows := true) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for m: Material in _bufs:
		var b: Buf = _bufs[m]
		if b.v.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b.v
		arr[Mesh.ARRAY_NORMAL] = b.n
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	_bufs = {}
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func text(t: String, p: Vector3, size: int, col: Color, font: Font = null, outline := 0, ocol := Color(0, 0, 0, 0.6), glow := false, px := 0.004, yaw := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = outline
	l.outline_modulate = ocol
	if font:
		l.font = font
	l.shaded = not glow
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.position = xf * p
	l.rotation.y = rot_y + yaw
	root.add_child(l)
	return l


func collide(size: Vector3, c: Vector3) -> void:
	var body := Geo.collider(solids(), size, xf * c)
	body.rotation.y = rot_y


## Where the street's solid things go: under the navigation region, so that the people's
## paths go round them (out of it, the navmesh never knew of them and clients walked into
## them, stuck in front of the door).
func solids() -> Node3D:
	return world.nav if world and world.nav else root


# ---------------------------------------------------------------- the whole street

static func build(w: World) -> Rue:
	var r := Rue.new(w, w)
	r._ground()
	r.commit(w, false)
	r._bar_front()
	r.commit(w)
	r._bar_upstairs()
	r.commit(w)
	r._neighbours()
	r.commit(w)
	r._across()
	r.commit(w)
	r._furniture()
	r.commit(w)
	r._cars()
	r.commit(w)
	return r


# ---------------------------------------------------------------- pavements and road

func _ground() -> void:
	at(Vector3.ZERO)
	var len := END_X * 2.0
	# The road sits a kerb lower than the pavements.
	var asphalt := Geo.surf_from("rue_asphalte", {"pattern": 8, "a": Color(0.3, 0.31, 0.35), "b": Color(0.27, 0.28, 0.32), "j": Color(0.24, 0.25, 0.28), "rough": 0.92, "ao": 0.0})
	box(Vector3(len, 0.3, Z_KERB2 - Z_KERB), Vector3(0, -0.27, (Z_KERB + Z_KERB2) * 0.5), asphalt)
	var walk := Geo.surf("trottoir")
	box(Vector3(len, 0.3, Z_FRONT2 + 0.6 - Z_KERB2), Vector3(0, -0.15, (Z_KERB2 + Z_FRONT2 + 0.6) * 0.5), walk)
	var kerb := Geo.std(Color(0.72, 0.72, 0.7), 0.85)
	var gutter := Geo.surf_from("rue_caniveau", {"pattern": 5, "a": Color(0.5, 0.5, 0.5), "b": Color(0.45, 0.45, 0.46), "j": Color(0.32, 0.32, 0.33), "cell": Vector2(0.22, 0.14), "joint": 0.012, "vary": 0.08, "rough": 0.9, "ao": 0.0})
	for zk: float in [Z_KERB, Z_KERB2]:
		var s := 1.0 if zk == Z_KERB else -1.0
		box(Vector3(len, 0.14, 0.22), Vector3(0, -0.06, zk - s * 0.11), kerb)
		box(Vector3(len, 0.02, 0.3), Vector3(0, -0.115, zk + s * 0.15), gutter)
	# Zebra crossing, a few steps from the bar's door.
	var paint_w := Geo.std(Color(0.93, 0.93, 0.9), 0.8)
	var z := Z_KERB + 0.5
	while z < Z_KERB2 - 0.4:
		box(Vector3(3.2, 0.012, 0.5), Vector3(-0.6, -0.114, z + 0.25), paint_w)
		z += 1.0
	# Parking bays across the road, and the manholes.
	for x in range(-54, 56, 6):
		if absf(x + 0.6) < 3.0:
			continue
		box(Vector3(0.1, 0.012, 2.0), Vector3(x, -0.114, Z_KERB2 - 1.25), paint_w)
	var cast := Geo.std(Color(0.2, 0.21, 0.23), 0.6, 0.5)
	for x: float in [-37.0, -13.0, 9.5, 31.0, 50.0]:
		cyl(0.36, 0.02, Vector3(x, -0.115, (Z_KERB + Z_KERB2) * 0.5 - 1.0), cast, 16)
	# Something to stand on across the road (the houses close the street).
	var g := Geo.collider(root, Vector3(len, 0.3, Z_FRONT2 + 0.6 - Z_KERB2), Vector3(0, -0.15, (Z_KERB2 + Z_FRONT2 + 0.6) * 0.5))
	g.name = "TrottoirEnFace"
	Geo.collider(root, Vector3(len, 8.0, 1.0), Vector3(0, 4.0, Z_FRONT2 + 0.1))
	for sx: float in [-1.0, 1.0]:
		Geo.collider(root, Vector3(1.0, 8.0, Z_FRONT2 - 10.0), Vector3(sx * (END_X + 0.5), 4.0, (Z_FRONT2 + 10.0) * 0.5))


# ---------------------------------------------------------------- the bar's front

## The bar's shop front on the hangar's south wall: a painted wooden front like any old bar
## of the neighbourhood (green for the bar, wine red for the games room that will open next
## door), shop windows with café curtains, a sign band with gilded letters, striped awnings,
## the folding glass doors open on either side of the entrance, the tobacco « carotte ».
func _bar_front() -> void:
	at(Vector3(0, 0, Z_BAR))
	var green := paint(Color(0.07, 0.3, 0.21))
	var wine := paint(Color(0.45, 0.08, 0.12))
	var dx := World.DOOR_X
	var hw := World.DOOR_W * 0.5
	var bays := [
		[-18.0, -15.7, "panneau", green, ""],
		[-15.7, -12.3, "vitrine", green, "Bières · Vins"],
		[-12.3, dx - hw, "vitrine", green, "Tabac · Loto"],
		[dx - hw, dx + hw, "porte", green, ""],
		[dx + hw, -0.7, "vitrine", green, "Café · Casse-croûte"],
		[-0.7, 2.7, "vitrine", green, "Apéro · Planches"],
		[2.7, 6.3, "vitrine", wine, "Billard"],
		[6.3, 9.7, "vitrine", wine, "Fléchettes"],
		[9.7, 12.3, "porte_jeux", wine, ""],
		[12.3, 15.7, "vitrine", wine, "Baby-foot"],
		[15.7, 18.0, "panneau", wine, ""],
	]
	var red_aw := stripes(Color(0.8, 0.14, 0.13), Color(0.97, 0.93, 0.84))
	var green_aw := stripes(Color(0.12, 0.42, 0.28), Color(0.97, 0.93, 0.84))
	var curtain := Geo.std(Color(0.97, 0.93, 0.84), 0.9)
	for b: Array in bays:
		var x0: float = b[0]
		var x1: float = b[1]
		var kind: String = b[2]
		var pm: Material = b[3]
		var aw := red_aw if pm == green else green_aw
		var a := x0
		var e := x1
		if kind != "porte":
			# A pilaster on the bay's left edge; on its right one too before the door and at
			# the end of the front (the next bay's pilaster covers the other joints).
			var left := x0 + (0.2 if x0 < -17.9 else 0.18)
			_pilaster(left, pm)
			a = left + 0.18
			if absf(x1 - (dx - hw)) < 0.01 or x1 > 17.9:
				var right := x1 - (0.2 if x1 > 17.9 else 0.18)
				_pilaster(right, pm)
				e = right - 0.18
		var bw := e - a
		var cx := (a + e) * 0.5
		match kind:
			"vitrine":
				_vitrine(a, e, pm, curtain, b[4])
				_awning(a + 0.05, e - 0.05, 3.18, aw)
			"panneau":
				box(Vector3(bw, 3.15, 0.07), Vector3(cx, 1.575, 0.035), pm)
				for y: float in [0.85, 2.25]:
					box(Vector3(bw - 0.36, 1.05, 0.04), Vector3(cx, y, 0.08), pm)
					box(Vector3(bw - 0.5, 0.025, 0.012), Vector3(cx, y + 0.5, 0.1), gold)
					box(Vector3(bw - 0.5, 0.025, 0.012), Vector3(cx, y - 0.5, 0.1), gold)
			"porte":
				_entrance(x0, x1, pm)
			"porte_jeux":
				_closed_doors(a, e, pm)
	# Sign band over the whole front, gilded letters.
	var mid := 2.7
	for part in [[-18.0, mid, green], [mid, 18.0, wine]]:
		var p0: float = part[0]
		var p1: float = part[1]
		var c := (p0 + p1) * 0.5
		box(Vector3(p1 - p0, 0.95, 0.18), Vector3(c, 3.675, 0.09), part[2])
		box(Vector3(p1 - p0, 0.035, 0.02), Vector3(c, 3.28, 0.19), gold)
		box(Vector3(p1 - p0, 0.035, 0.02), Vector3(c, 4.07, 0.19), gold)
		box(Vector3(p1 - p0 + 0.04, 0.12, 0.32), Vector3(c, 4.2, 0.16), part[2])
		box(Vector3(p1 - p0 + 0.04, 0.05, 0.36), Vector3(c, 4.285, 0.18), stone)
	var sign_col := Color(1.0, 0.84, 0.45)
	var sign_out := Color(0.25, 0.12, 0.02, 0.9)
	text("L'Entre-Potes", Vector3(dx, 3.68, 0.2), 190, sign_col, serif(), 14, sign_out, true)
	text("BAR · TABAC", Vector3(-14.0, 3.68, 0.2), 110, sign_col, serif(), 10, sign_out, true)
	text("CAFÉ · BRASSERIE", Vector3(0.9, 3.68, 0.2), 100, sign_col, serif(), 10, sign_out, true)
	text("SALLE DE JEUX", Vector3(10.4, 3.68, 0.2), 120, sign_col, serif(), 10, sign_out, true)
	# The tobacco « carotte », red, at the corner.
	_carotte(Vector3(-17.55, 2.95, 0.0))
	# Lanterns either side of the door.
	for sx: float in [-1.0, 1.0]:
		_lantern(Vector3(dx + sx * (hw + 0.18), 2.95, 0.14))
	# Licence IV and the street plate.
	box(Vector3(0.5, 0.32, 0.02), Vector3(dx - hw - 0.18, 1.95, 0.155), paint(Color(0.95, 0.92, 0.82)))
	text("LICENCE IV", Vector3(dx - hw - 0.18, 1.95, 0.168), 22, Color(0.1, 0.1, 0.1), serif(), 0, Color(0, 0, 0, 0), false, 0.004)
	_street_plate(Vector3(17.2, 4.85, 0.0), "RUE DES POTES", "11e Arrt")
	# People walk the pavement, not along the shop windows (only the door lets them in).
	_keep_off(-18.0, dx - hw - 0.1, 0.7)
	_keep_off(dx + hw + 0.1, 18.0, 0.7)
	# Planter by the door.
	_planter(Vector3(dx + hw + 0.75, 0, 0.55), 1.0)
	_planter(Vector3(11.0 - 1.9, 0, 0.45), 0.8)
	_planter(Vector3(11.0 + 1.9, 0, 0.45), 0.8)


## A strip `depth` deep in front of the bar's front, from x0 to x1, carved out of the
## navigation only (nothing solid: the boss still walks up to the windows).
func _keep_off(x0: float, x1: float, depth: float) -> void:
	var ob := NavigationObstacle3D.new()
	ob.affect_navigation_mesh = true
	ob.carve_navigation_mesh = false   # grown by the agents' radius, like a wall
	ob.avoidance_enabled = false
	ob.height = 2.0
	ob.vertices = PackedVector3Array([Vector3(x0, 0, -0.3), Vector3(x1, 0, -0.3), Vector3(x1, 0, depth), Vector3(x0, 0, depth)])
	ob.position = xf.origin
	solids().add_child(ob)


func _pilaster(x: float, pm: Material) -> void:
	box(Vector3(0.36, 3.2, 0.14), Vector3(x, 1.6, 0.07), pm)
	box(Vector3(0.44, 0.45, 0.2), Vector3(x, 0.225, 0.1), pm)
	box(Vector3(0.48, 0.16, 0.22), Vector3(x, 3.1, 0.11), pm)
	box(Vector3(0.04, 2.4, 0.012), Vector3(x, 1.75, 0.146), gold)


func _vitrine(a: float, e: float, pm: Material, curtain: Material, words: String) -> void:
	var bw := e - a
	var cx := (a + e) * 0.5
	box(Vector3(bw, 0.62, 0.08), Vector3(cx, 0.31, 0.04), pm)
	box(Vector3(bw - 0.24, 0.34, 0.03), Vector3(cx, 0.31, 0.09), pm)
	box(Vector3(bw + 0.04, 0.06, 0.17), Vector3(cx, 0.64, 0.085), pm)
	box(Vector3(bw, 2.12, 0.02), Vector3(cx, 1.73, 0.0), bar_win)
	_streaks(a, e, 0.7, 2.75, 0.032)
	var panes := maxi(1, int(round(bw / 1.3)))
	for i in range(1, panes):
		box(Vector3(0.06, 2.12, 0.05), Vector3(a + bw * i / panes, 1.73, 0.045), pm)
	box(Vector3(bw, 0.09, 0.07), Vector3(cx, 2.83, 0.05), pm)
	box(Vector3(bw, 0.36, 0.02), Vector3(cx, 3.05, 0.0), bar_win)
	var k := a + 0.35
	while k < e - 0.1:
		box(Vector3(0.035, 0.36, 0.04), Vector3(k, 3.05, 0.035), pm)
		k += 0.35
	# Café curtain on a brass rod, half way up.
	box(Vector3(bw - 0.06, 0.6, 0.01), Vector3(cx, 0.98, 0.017), curtain)
	cyl(0.012, bw - 0.04, Vector3(cx, 1.29, 0.02), gold, 6, Basis(Vector3.BACK, PI / 2))
	if words != "":
		text(words, Vector3(cx, 1.9, 0.04), 64, Color(1.0, 0.86, 0.5), serif(), 6, Color(0.2, 0.1, 0.0, 0.7))


func _awning(a: float, e: float, y: float, m: Material) -> void:
	var w := e - a
	var cx := (a + e) * 0.5
	var drop := 0.62
	var out := 1.45
	var ang := atan2(drop, out)
	var len := sqrt(drop * drop + out * out)
	box(Vector3(w, 0.03, len), Vector3(cx, y - drop * 0.5, 0.2 + out * 0.5), m, Basis(Vector3.RIGHT, ang))
	var yf := y - drop
	box(Vector3(w, 0.26, 0.02), Vector3(cx, yf - 0.13, 0.2 + out), m)
	box(Vector3(0.02, 0.26, len - 0.1), Vector3(a, yf - 0.06, 0.2 + out * 0.5), m)
	box(Vector3(0.02, 0.26, len - 0.1), Vector3(e, yf - 0.06, 0.2 + out * 0.5), m)
	var n := int(w / 0.3)
	var step := w / n
	for i in n:
		wedge(Vector3(step, 0.1, 0.02), Vector3(a + step * (i + 0.5), yf - 0.31, 0.2 + out), m, Basis(Vector3.BACK, PI))
	cyl(0.025, w, Vector3(cx, yf, 0.22 + out), iron, 6, Basis(Vector3.BACK, PI / 2))
	for x: float in [a + 0.05, e - 0.05]:
		var d := Vector3(0, -drop + 0.5, out)
		box(Vector3(0.03, 0.03, d.length()), Vector3(x, y - 0.75 + d.y * 0.5, 0.2 + out * 0.5), iron, Basis(Vector3.RIGHT, -atan2(d.y, d.z)))


## The entrance: the opening lined with painted wood, a glazed fanlight, and the folding
## glass doors pushed back against the front on both sides.
func _entrance(x0: float, x1: float, pm: Material) -> void:
	var cx := (x0 + x1) * 0.5
	var w := x1 - x0
	for sx: float in [x0 + 0.03, x1 - 0.03]:
		box(Vector3(0.06, 3.2, 0.4), Vector3(sx, 1.6, -0.19), pm)
	box(Vector3(w, 0.03, 0.42), Vector3(cx, 0.015, -0.19), stone)
	box(Vector3(w, 0.1, 0.12), Vector3(cx, 2.72, -0.18), pm)
	box(Vector3(w, 0.42, 0.02), Vector3(cx, 2.98, -0.18), bar_win)
	var k := x0 + 0.45
	while k < x1 - 0.1:
		box(Vector3(0.04, 0.42, 0.05), Vector3(k, 2.98, -0.17), pm)
		k += 0.45
	text("8", Vector3(cx, 2.98, -0.15), 70, Color(1.0, 0.86, 0.5), serif(), 6, Color(0.2, 0.1, 0.0, 0.7))
	# Folding doors: three leaves a side, zig-zag against the front.
	for s: float in [-1.0, 1.0]:
		var hinge := Vector3(cx + s * w * 0.5, 0, 0.16)
		var p := hinge
		for i in 3:
			var q := p + Vector3(s * 0.2, 0, 0.56 if i % 2 == 0 else -0.56)
			var d := q - p
			push((p + q) * 0.5, atan2(-d.z, d.x))
			_leaf(d.length(), pm)
			pop()
			p = q


func _leaf(lw: float, pm: Material) -> void:
	var h := 2.65
	box(Vector3(lw, 0.75, 0.045), Vector3(0, 0.4, 0), pm)
	box(Vector3(lw, 0.1, 0.045), Vector3(0, h - 0.05, 0), pm)
	box(Vector3(0.07, h, 0.045), Vector3(-lw * 0.5 + 0.035, h * 0.5 + 0.02, 0), pm)
	box(Vector3(0.07, h, 0.045), Vector3(lw * 0.5 - 0.035, h * 0.5 + 0.02, 0), pm)
	box(Vector3(lw - 0.1, h - 0.88, 0.012), Vector3(0, 0.78 + (h - 0.88) * 0.5, 0), glass)


func _closed_doors(a: float, e: float, pm: Material) -> void:
	var w := e - a
	var cx := (a + e) * 0.5
	box(Vector3(w, 2.75, 0.06), Vector3(cx, 1.375, 0.03), pm)
	for s: float in [-1.0, 1.0]:
		var lx := cx + s * w * 0.25
		box(Vector3(w * 0.5 - 0.24, 0.7, 0.03), Vector3(lx, 0.6, 0.075), pm)
		box(Vector3(w * 0.5 - 0.3, 1.2, 0.02), Vector3(lx, 1.75, 0.07), glass)
		sphere(0.035, Vector3(cx + s * 0.08, 1.15, 0.1), gold)
	box(Vector3(0.02, 2.75, 0.07), Vector3(cx, 1.375, 0.04), iron)
	box(Vector3(w, 0.42, 0.02), Vector3(cx, 2.98, 0.0), bar_win)
	box(Vector3(w, 0.09, 0.07), Vector3(cx, 2.78, 0.05), pm)
	box(Vector3(0.9, 0.6, 0.01), Vector3(cx, 1.75, 0.085), paint(Color(0.98, 0.86, 0.3)))
	text("BIENTÔT\nICI !", Vector3(cx, 1.75, 0.092), 44, Color(0.55, 0.06, 0.08), sans(), 0)


func _carotte(p: Vector3) -> void:
	var red := night_glow(Color(0.85, 0.12, 0.1), Color(1.0, 0.15, 0.1), 2.2, world)
	box(Vector3(0.06, 0.06, 0.75), Vector3(p.x, p.y + 0.72, 0.38), iron)
	box(Vector3(0.12, 0.2, 0.04), Vector3(p.x, p.y + 0.72, 0.02), iron)
	cyl(0.012, 0.12, Vector3(p.x, p.y + 0.63, 0.55), iron, 5)
	var c := Vector3(p.x, p.y, 0.55)
	hull(red, [c + Vector3(0, 0.55, 0), c + Vector3(0, -0.55, 0), c + Vector3(0, 0, 0.3), c + Vector3(0, 0, -0.3), c + Vector3(0.09, 0, 0), c + Vector3(-0.09, 0, 0)],
		[[0, 2, 4], [0, 4, 3], [0, 3, 5], [0, 5, 2], [1, 2, 4], [1, 4, 3], [1, 3, 5], [1, 5, 2]])
	for s: float in [-1.0, 1.0]:
		var l := text("T\nA\nB\nA\nC", c + Vector3(s * 0.075, -0.02, 0), 30, Color(1, 0.95, 0.85), sans(), 0, Color(0, 0, 0, 0), true, 0.0045, s * PI / 2)
		l.line_spacing = -6.0


func _lantern(p: Vector3) -> void:
	var glow := Geo.std(Color(1.0, 0.85, 0.55), 0.4, 0.0, Color(1.0, 0.7, 0.35), 1.6)
	box(Vector3(0.05, 0.05, 0.3), p + Vector3(0, 0, 0.15), iron)
	box(Vector3(0.12, 0.2, 0.03), p + Vector3(0, 0, 0.0), iron)
	var c := p + Vector3(0, -0.12, 0.32)
	box(Vector3(0.2, 0.26, 0.2), c, glow)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(Vector3(0.025, 0.28, 0.025), c + Vector3(sx * 0.1, 0, sz * 0.1), iron)
	wedge(Vector3(0.3, 0.12, 0.3), c + Vector3(0, 0.19, 0), iron)
	box(Vector3(0.24, 0.03, 0.24), c + Vector3(0, -0.14, 0), iron)
	if world:
		var l := Geo.omni(root, xf * (c + Vector3(0, 0, 0.1)), Color(1, 0.75, 0.45), 0.0, 6.0)
		world._lamps.append(l)


func _street_plate(p: Vector3, name: String, sub: String) -> void:
	box(Vector3(1.5, 0.48, 0.03), p + Vector3(0, 0, 0.02), paint(Color(0.22, 0.4, 0.3)))
	box(Vector3(1.42, 0.4, 0.03), p + Vector3(0, 0, 0.03), paint(Color(0.08, 0.2, 0.48)))
	text(sub, p + Vector3(0, 0.12, 0.05), 22, Color(1, 1, 1), sans())
	text(name, p + Vector3(0, -0.04, 0.05), 42, Color(1, 1, 1), sans())


## A bistro table and its two chairs (the terrace, once bought: none on the first day).
func _bistro_table(p: Vector3) -> void:
	var marble := Geo.std(Color(0.95, 0.94, 0.9), 0.3)
	cyl(0.32, 0.035, p + Vector3(0, 0.74, 0), marble, 16)
	cyl(0.025, 0.72, p + Vector3(0, 0.37, 0), iron, 6)
	cyl(0.22, 0.03, p + Vector3(0, 0.015, 0), iron, 12)
	for s: float in [-1.0, 1.0]:
		push(p + Vector3(s * 0.62, 0, 0.05), -s * PI / 2 + rng.randf_range(-0.3, 0.3))
		_chair()
		pop()


## A bistro chair facing +z (its back on -z).
func _chair() -> void:
	var rattan := Geo.std(Color(0.78, 0.58, 0.32), 0.8)
	cyl(0.2, 0.05, Vector3(0, 0.46, 0), rattan, 12)
	for lx: float in [-0.15, 0.15]:
		for lz: float in [-0.15, 0.15]:
			cyl(0.015, 0.46, Vector3(lx, 0.23, lz), iron, 5)
	for lx: float in [-0.16, 0.16]:
		cyl(0.015, 0.5, Vector3(lx, 0.72, -0.17), iron, 5)
	box(Vector3(0.38, 0.16, 0.03), Vector3(0, 0.88, -0.17), rattan)


func _planter(p: Vector3, s: float) -> void:
	var wood := paint(Color(0.07, 0.3, 0.21))
	box(Vector3(0.55 * s, 0.5 * s, 0.55 * s), p + Vector3(0, 0.25 * s, 0), wood)
	box(Vector3(0.6 * s, 0.05, 0.6 * s), p + Vector3(0, 0.5 * s, 0), wood)
	sphere(0.42 * s, p + Vector3(0, 0.82 * s, 0), leaf, Vector3(1, 1.15, 1))
	var flower := Geo.std(Color(0.95, 0.35, 0.45), 0.8)
	for i in 5:
		var a := i * 1.3
		sphere(0.07 * s, p + Vector3(cos(a) * 0.32 * s, (0.8 + 0.12 * sin(a * 2.0)) * s, sin(a) * 0.32 * s), flower)


# ---------------------------------------------------------------- houses

## The flats above the bar: two houses side by side over the long front.
func _bar_upstairs() -> void:
	at(Vector3(-18.0, 0, Z_BAR))
	building(20.7, {"gh": 4.3, "floors": 2, "body_y": 99.0, "depth": 7.0, "ground": "none",
		"plaster": Color(0.97, 0.86, 0.6), "shutters": Color(0.38, 0.55, 0.68), "balcony": ["balcon", "garde"], "roof": "mansard", "quoins": true})
	at(Vector3(2.7, 0, Z_BAR))
	building(15.3, {"gh": 4.3, "floors": 3, "body_y": 10.2, "depth": 8.0, "ground": "none",
		"plaster": Color(0.95, 0.74, 0.64), "shutters": Color(0.42, 0.6, 0.36), "balcony": ["garde", "", "garde"], "roof": "tuiles"})


## The houses either side of the bar and the supermarket, on the bar's pavement.
func _neighbours() -> void:
	var east := [
		[18.3, 27.5, {"floors": 4, "depth": 25.0, "plaster": PLASTERS[4], "shutters": SHUTTERS[0], "balcony": ["balcon", "garde", "", "balcon"], "roof": "mansard", "quoins": true,
			"shop": {"name": "Au Pain Rassis", "type": "Boulangerie · Pâtisserie", "color": Color(0.55, 0.3, 0.16), "awning": [Color(0.93, 0.78, 0.45), Color(0.98, 0.96, 0.9)], "kind": "pain"}}],
		[27.5, 36.5, {"floors": 3, "plaster": PLASTERS[3], "shutters": SHUTTERS[2], "balcony": ["garde", "", ""], "roof": "tuiles", "ground": "porte", "door": Color(0.15, 0.3, 0.5), "num": "14"}],
		[36.5, 46.5, {"floors": 3, "plaster": PLASTERS[7], "shutters": SHUTTERS[3], "balcony": ["balcon", "", ""], "roof": "mansard",
			"shop": {"name": "L'Effet Fleur", "type": "Fleuriste", "color": Color(0.25, 0.45, 0.3), "awning": [Color(0.3, 0.55, 0.35), Color(0.97, 0.95, 0.88)], "kind": "fleurs"}}],
		[46.5, 58.0, {"floors": 4, "plaster": PLASTERS[2], "shutters": SHUTTERS[4], "balcony": ["", "balcon", "", "garde"], "roof": "mansard", "quoins": true,
			"shop": {"name": "Pharmacie du Coin", "type": "Parapharmacie · Conseils", "color": Color(0.15, 0.5, 0.32), "kind": "pharma"}}],
	]
	for b: Array in east:
		at(Vector3(b[0], 0, Z_BAR))
		var o: Dictionary = b[2]
		if not o.has("depth"):
			o["depth"] = 14.0
		building(b[1] - b[0], o)
	var west := [
		[-58.0, -48.0, {"floors": 3, "plaster": PLASTERS[5], "shutters": SHUTTERS[5], "balcony": ["garde", "garde", ""], "roof": "tuiles",
			"shop": {"name": "Le Roi du Grec", "type": "Kebab · Frites · Sauce blanche", "color": Color(0.75, 0.28, 0.1), "awning": [Color(0.92, 0.6, 0.15), Color(0.97, 0.92, 0.8)], "kind": ""}}],
		[-48.0, -39.5, {"floors": 4, "plaster": PLASTERS[1], "shutters": SHUTTERS[1], "balcony": ["balcon", "", "", ""], "roof": "mansard", "ground": "porte", "door": Color(0.45, 0.1, 0.12), "num": "4"}],
		[-39.5, -31.2, {"floors": 3, "plaster": PLASTERS[6], "shutters": SHUTTERS[6], "balcony": ["", "garde", ""], "roof": "tuiles", "quoins": true,
			"shop": {"name": "Hair du Temps", "type": "Coiffure · Hommes · Femmes", "color": Color(0.12, 0.12, 0.15), "kind": ""}}],
	]
	for b: Array in west:
		at(Vector3(b[0], 0, Z_WEST))
		var o: Dictionary = b[2]
		o["depth"] = 13.0
		building(b[1] - b[0], o)
	# The street ends at two houses facing down it.
	at(Vector3(END_X, 0, Z_BAR - 0.4), -PI / 2)
	building(Z_FRONT2 - Z_BAR + 0.4, {"floors": 3, "depth": 10.0, "plaster": PLASTERS[0], "shutters": SHUTTERS[2], "balcony": ["balcon", "", ""], "roof": "tuiles",
		"shop": {"name": "Le Rival", "type": "Fermé définitivement", "color": Color(0.3, 0.3, 0.3), "kind": "ferme"}})
	at(Vector3(-END_X, 0, Z_FRONT2), PI / 2)
	building(Z_FRONT2 - Z_WEST, {"floors": 4, "depth": 10.0, "plaster": PLASTERS[2], "shutters": SHUTTERS[3], "balcony": ["", "balcon", "", ""], "roof": "mansard", "quoins": true,
		"shop": {"name": "Ciné Pote", "type": "Ce soir : « Le Retour du Patron »", "color": Color(0.5, 0.1, 0.35), "kind": "cine"}})


## The row across the road, all along the street.
func _across() -> void:
	var shops := [
		{"name": "Vu d'Ici", "type": "Opticien", "color": Color(0.2, 0.25, 0.4), "kind": ""},
		{"name": "Lave Story", "type": "Laverie automatique", "color": Color(0.2, 0.45, 0.75), "kind": ""},
		{},
		{"name": "Pizza Mia", "type": "Pizzeria · Sur place · À emporter", "color": Color(0.13, 0.4, 0.2), "awning": [Color(0.78, 0.15, 0.13), Color(0.97, 0.95, 0.9)], "kind": ""},
		{"name": "Feu Orange", "type": "Auto-école", "color": Color(0.92, 0.62, 0.12), "kind": ""},
		{"name": "Chez Bidoche", "type": "Boucherie · Charcuterie", "color": Color(0.55, 0.1, 0.12), "awning": [Color(0.7, 0.12, 0.15), Color(0.98, 0.96, 0.92)], "kind": ""},
		{},
		{"name": "Toit & Moi", "type": "Agence immobilière", "color": Color(0.1, 0.22, 0.42), "kind": ""},
		{"name": "La Page Blanche", "type": "Librairie · Papeterie", "color": Color(0.35, 0.22, 0.4), "awning": [Color(0.4, 0.3, 0.55), Color(0.96, 0.94, 0.9)], "kind": ""},
		{"name": "Net & Sec", "type": "Pressing", "color": Color(0.3, 0.58, 0.68), "kind": ""},
		{},
		{"name": "Le Petit Creux", "type": "Épicerie fine", "color": Color(0.45, 0.35, 0.12), "awning": [Color(0.85, 0.7, 0.25), Color(0.97, 0.95, 0.88)], "kind": ""},
		{"name": "Sushi Wan", "type": "Restaurant japonais", "color": Color(0.1, 0.1, 0.12), "kind": ""},
	]
	var widths := [9.0, 8.0, 10.5, 8.5, 9.5, 8.0, 10.0, 9.0, 8.5, 10.0, 8.0, 9.5]
	var x := END_X
	var i := 0
	while x > -END_X + 0.1:
		var w: float = widths[i % widths.size()]
		if x - w < -END_X + 6.0:
			w = x + END_X
		at(Vector3(x, 0, Z_FRONT2), PI)
		var floors: int = [3, 4, 3, 5, 4, 3][i % 6]
		var balc := ["", "", "", "", ""]
		balc[rng.randi() % 2] = "balcon"
		balc[2 + rng.randi() % 2] = "garde"
		var o := {"floors": floors, "depth": 10.0, "plaster": PLASTERS[(i * 3 + 1) % PLASTERS.size()], "shutters": SHUTTERS[(i * 2 + 3) % SHUTTERS.size()],
			"balcony": balc, "roof": "mansard" if i % 3 != 1 else "tuiles", "quoins": i % 2 == 0}
		var s: Dictionary = shops[i % shops.size()]
		if s.is_empty():
			o["ground"] = "porte"
			o["door"] = [Color(0.15, 0.3, 0.5), Color(0.45, 0.1, 0.12), Color(0.12, 0.32, 0.22)][i % 3]
			o["num"] = str(9 + i * 2)
		else:
			o["shop"] = s
		building(w, o)
		x -= w
		i += 1


## A town house: local x along its front from 0 to w, +z out into the street.
## o: floors, gh (ground floor height), depth, body_y (only a front skin below that height:
## the bar's flats stand on the hangar), plaster/shutters (colours), balcony (per storey:
## "" | "balcon" | "garde"), roof ("mansard" | "tuiles"), quoins, ground ("shop" | "porte"
## | "none"), shop {name, type, color, awning, kind}, door (colour), num.
func building(w: float, o: Dictionary) -> void:
	var gh: float = o.get("gh", 3.6)
	var floors: int = o.get("floors", 3)
	var top := gh + floors * FH
	var depth: float = o.get("depth", 10.0)
	var body_y: float = o.get("body_y", 0.0)
	var pc: Color = o.get("plaster", PLASTERS[0])
	var pl := plaster(pc)
	var sh := louvres(o.get("shutters", SHUTTERS[0]))
	if body_y <= 0.0:
		box(Vector3(w, top, depth), Vector3(w * 0.5, top * 0.5, -depth * 0.5), pl)
		collide(Vector3(w, top, depth), Vector3(w * 0.5, top * 0.5, -depth * 0.5))
	else:
		box(Vector3(w, top - gh + 0.02, 0.1), Vector3(w * 0.5, gh + (top - gh) * 0.5, -0.05), pl)
		if body_y < top:
			box(Vector3(w, top - body_y, depth), Vector3(w * 0.5, (top + body_y) * 0.5, -depth * 0.5 - 0.1), pl)
	var trim := stone
	if o.get("quoins", false):
		var y := gh + 0.05
		var k := 0
		while y + 0.34 < top - 0.35:
			var bw := 0.55 if k % 2 == 0 else 0.34
			box(Vector3(bw, 0.31, 0.05), Vector3(bw * 0.5, y + 0.155, 0.02), trim)
			box(Vector3(bw, 0.31, 0.05), Vector3(w - bw * 0.5, y + 0.155, 0.02), trim)
			y += 0.35
			k += 1
	var n := maxi(1, int(floor(w / 2.6)))
	var pitch := w / n
	var balc: Array = o.get("balcony", [])
	for f in floors:
		var y0 := gh + f * FH
		var kind: String = balc[f] if f < balc.size() else ""
		box(Vector3(w, 0.13, 0.07), Vector3(w * 0.5, y0 + 0.02, 0.035), trim)
		if kind == "balcon":
			_balcony(0.3, w - 0.3, y0)
		for i in n:
			var xc := pitch * (i + 0.5)
			if kind != "":
				_window(xc, y0 + 0.12, 1.0, 2.1, sh, kind == "garde", false)
			else:
				_window(xc, y0 + 0.85, 1.0, 1.45, sh, false, rng.randf() < 0.3)
	_cornice(w, top)
	match o.get("roof", "mansard"):
		"mansard":
			_mansard(w, top, minf(depth, 7.0), n, pitch, pc)
		"tuiles":
			_tiled(w, top, minf(depth, 10.0))
	match o.get("ground", "shop"):
		"shop":
			if o.has("shop"):
				_shop(w, gh, o.shop)
		"porte":
			_house_ground(w, gh, o.get("door", Color(0.15, 0.3, 0.5)), str(o.get("num", "")), sh)


func _window(xc: float, yb: float, ww: float, wh: float, sh: Material, garde: bool, flowers: bool) -> void:
	var on := rng.randf() < 0.4
	var closed := rng.randf() < 0.1
	box(Vector3(ww, wh, 0.02), Vector3(xc, yb + wh * 0.5, 0.01), lit if on else glass)
	box(Vector3(0.16, wh + 0.1, 0.08), Vector3(xc - ww * 0.5 - 0.08, yb + wh * 0.5 + 0.05, 0.04), stone)
	box(Vector3(0.16, wh + 0.1, 0.08), Vector3(xc + ww * 0.5 + 0.08, yb + wh * 0.5 + 0.05, 0.04), stone)
	box(Vector3(ww + 0.36, 0.2, 0.09), Vector3(xc, yb + wh + 0.1, 0.045), stone)
	box(Vector3(0.22, 0.3, 0.12), Vector3(xc, yb + wh + 0.1, 0.06), stone)
	box(Vector3(ww + 0.42, 0.08, 0.2), Vector3(xc, yb - 0.04, 0.1), stone)
	var fr := 0.06
	box(Vector3(ww, fr, 0.04), Vector3(xc, yb + fr * 0.5, 0.03), white)
	box(Vector3(ww, fr, 0.04), Vector3(xc, yb + wh - fr * 0.5, 0.03), white)
	box(Vector3(fr, wh, 0.04), Vector3(xc - ww * 0.5 + fr * 0.5, yb + wh * 0.5, 0.03), white)
	box(Vector3(fr, wh, 0.04), Vector3(xc + ww * 0.5 - fr * 0.5, yb + wh * 0.5, 0.03), white)
	box(Vector3(0.05, wh, 0.045), Vector3(xc, yb + wh * 0.5, 0.03), white)
	for k: float in [1.0, 2.0]:
		box(Vector3(ww, 0.03, 0.035), Vector3(xc, yb + wh * k / 3.0, 0.028), white)
	var lw := ww * 0.5 + 0.03
	if closed:
		for s: float in [-1.0, 1.0]:
			box(Vector3(lw - 0.01, wh, 0.04), Vector3(xc + s * lw * 0.5, yb + wh * 0.5, 0.1), sh)
	else:
		for s: float in [-1.0, 1.0]:
			box(Vector3(lw, wh + 0.02, 0.04), Vector3(xc + s * (ww * 0.5 + 0.17 + lw * 0.5), yb + wh * 0.5, 0.03), sh)
	if garde:
		_railing(xc - ww * 0.5 - 0.05, xc + ww * 0.5 + 0.05, yb + 0.05, 0.15, 0.85)
	elif flowers and not closed:
		box(Vector3(ww * 0.9, 0.17, 0.2), Vector3(xc, yb + 0.085, 0.22), terracotta)
		sphere(0.13, Vector3(xc - ww * 0.25, yb + 0.22, 0.22), leaf, Vector3(1.6, 0.8, 0.8))
		sphere(0.13, Vector3(xc + ww * 0.25, yb + 0.22, 0.22), leaf, Vector3(1.6, 0.8, 0.8))
		var fl := Geo.std([Color(0.92, 0.2, 0.25), Color(0.98, 0.5, 0.65), Color(0.98, 0.85, 0.3)][rng.randi() % 3], 0.8)
		for i in 5:
			sphere(0.055, Vector3(xc - ww * 0.36 + i * ww * 0.18, yb + 0.3 + 0.03 * (i % 2), 0.24 + 0.04 * (i % 2)), fl)


## Wrought-iron railing along x, from y0 up h, at depth z.
func _railing(xa: float, xb: float, y0: float, z: float, h: float) -> void:
	box(Vector3(xb - xa, 0.05, 0.06), Vector3((xa + xb) * 0.5, y0 + h, z), iron)
	box(Vector3(xb - xa, 0.03, 0.03), Vector3((xa + xb) * 0.5, y0 + 0.08, z), iron)
	box(Vector3(xb - xa, 0.025, 0.025), Vector3((xa + xb) * 0.5, y0 + h - 0.16, z), iron)
	var x := xa + 0.06
	var i := 0
	while x < xb - 0.03:
		var thick := i % 4 == 0
		box(Vector3(0.03 if thick else 0.016, h - 0.05, 0.03 if thick else 0.016), Vector3(x, y0 + h * 0.5, z), iron)
		x += 0.11
		i += 1


func _balcony(xa: float, xb: float, y0: float) -> void:
	var cx := (xa + xb) * 0.5
	var w := xb - xa
	box(Vector3(w, 0.13, 0.8), Vector3(cx, y0 + 0.02, 0.4), stone)
	box(Vector3(w - 0.1, 0.06, 0.7), Vector3(cx, y0 - 0.07, 0.35), stone)
	var k := xa + 0.25
	while k < xb:
		box(Vector3(0.14, 0.32, 0.5), Vector3(k, y0 - 0.25, 0.25), stone)
		k += 1.3
	_railing(xa + 0.03, xb - 0.03, y0 + 0.08, 0.76, 0.9)
	for x: float in [xa + 0.04, xb - 0.04]:
		box(Vector3(0.05, 0.05, 0.76), Vector3(x, y0 + 0.98, 0.38), iron)
		for zz: float in [0.15, 0.3, 0.45, 0.6]:
			box(Vector3(0.016, 0.85, 0.016), Vector3(x, y0 + 0.53, zz), iron)
	# A few pots of geraniums.
	var x2 := xa + 0.5 + rng.randf() * 1.5
	var fl := Geo.std(Color(0.92, 0.2, 0.25), 0.8)
	while x2 < xb - 0.4:
		cyl(0.14, 0.26, Vector3(x2, y0 + 0.21, 0.55), terracotta, 8, Basis.IDENTITY, 0.18)
		sphere(0.2, Vector3(x2, y0 + 0.45, 0.55), leaf, Vector3(1, 0.8, 1))
		for j in 3:
			sphere(0.05, Vector3(x2 + (j - 1) * 0.1, y0 + 0.58, 0.58 + 0.04 * (j % 2)), fl)
		x2 += 1.6 + rng.randf() * 2.5


func _cornice(w: float, top: float) -> void:
	box(Vector3(w, 0.12, 0.1), Vector3(w * 0.5, top - 0.36, 0.05), stone)
	box(Vector3(w, 0.18, 0.24), Vector3(w * 0.5, top - 0.18, 0.12), stone)
	box(Vector3(w, 0.1, 0.38), Vector3(w * 0.5, top - 0.04, 0.19), stone)


func _mansard(w: float, top: float, d: float, n: int, pitch: float, pc: Color) -> void:
	var y0 := top + 0.01
	var h := 2.3
	var zm := zinc()
	hull(zm, [Vector3(0, y0, 0.12), Vector3(w, y0, 0.12), Vector3(0, y0 + h, -0.95), Vector3(w, y0 + h, -0.95),
			Vector3(0, y0 + h, -d + 0.95), Vector3(w, y0 + h, -d + 0.95), Vector3(0, y0, -d), Vector3(w, y0, -d)],
		[[0, 1, 3, 2], [2, 3, 5, 4], [4, 5, 7, 6], [6, 7, 1, 0], [0, 2, 4, 6], [1, 3, 5, 7]])
	box(Vector3(w, 0.08, 0.12), Vector3(w * 0.5, y0 + h + 0.03, -0.95), zm)
	var front := plaster(pc.lightened(0.2))
	for i in n:
		if n > 3 and i % 2 == 1:
			continue
		var xc := pitch * (i + 0.5)
		box(Vector3(1.15, 1.45, 1.3), Vector3(xc, y0 + 0.75, -0.42), front)
		box(Vector3(0.7, 0.95, 0.02), Vector3(xc, y0 + 0.78, 0.24), lit if rng.randf() < 0.35 else glass)
		box(Vector3(0.14, 1.1, 0.06), Vector3(xc - 0.42, y0 + 0.8, 0.25), stone)
		box(Vector3(0.14, 1.1, 0.06), Vector3(xc + 0.42, y0 + 0.8, 0.25), stone)
		box(Vector3(0.7, 0.05, 0.04), Vector3(xc, y0 + 0.78, 0.25), white)
		box(Vector3(0.04, 0.95, 0.04), Vector3(xc, y0 + 0.78, 0.25), white)
		box(Vector3(0.96, 0.08, 0.14), Vector3(xc, y0 + 0.28, 0.28), stone)
		wedge(Vector3(1.45, 0.5, 1.5), Vector3(xc, y0 + 1.72, -0.38), zm)
	var chim := 1 + rng.randi() % 2
	for c in chim:
		var cx := w * (c + 0.5) / chim + rng.randf_range(-1.0, 1.0)
		var cz := -d * 0.5
		box(Vector3(0.75, 1.3, 0.5), Vector3(cx, y0 + h + 0.6, cz), brick)
		box(Vector3(0.85, 0.08, 0.6), Vector3(cx, y0 + h + 1.27, cz), stone)
		for k in 2:
			cyl(0.07, 0.3, Vector3(cx - 0.18 + k * 0.36, y0 + h + 1.45, cz), terracotta, 8)


func _tiled(w: float, top: float, d: float) -> void:
	var rh := minf(d * 0.5 * 0.5, 2.8)
	var tm := tiles()
	hull(tm, [Vector3(0, top, 0.45), Vector3(w, top, 0.45), Vector3(0, top + rh, -d * 0.5), Vector3(w, top + rh, -d * 0.5), Vector3(0, top, -d - 0.45), Vector3(w, top, -d - 0.45)],
		[[0, 1, 3, 2], [2, 3, 5, 4], [4, 5, 1, 0], [0, 2, 4], [1, 3, 5]])
	box(Vector3(w, 0.16, 0.2), Vector3(w * 0.5, top + rh, -d * 0.5), tm)
	box(Vector3(w, 0.09, 0.14), Vector3(w * 0.5, top - 0.2, 0.07), terracotta)
	box(Vector3(w, 0.09, 0.26), Vector3(w * 0.5, top - 0.1, 0.13), terracotta)
	cyl(0.07, w, Vector3(w * 0.5, top + 0.02, 0.48), Geo.std(Color(0.6, 0.63, 0.66), 0.5, 0.4), 8, Basis(Vector3.BACK, PI / 2))
	var cx := w * rng.randf_range(0.25, 0.75)
	box(Vector3(0.75, rh + 1.0, 0.5), Vector3(cx, top + (rh + 1.0) * 0.5 + 0.2, -d * 0.5 + 0.5), brick)
	box(Vector3(0.85, 0.08, 0.6), Vector3(cx, top + rh + 1.24, -d * 0.5 + 0.5), stone)


## A shop on the ground floor: painted front, sign band, window, door, maybe an awning;
## the house's own front door at one end when the house is wide enough.
func _shop(w: float, gh: float, s: Dictionary) -> void:
	var col: Color = s.get("color", Color(0.2, 0.3, 0.4))
	var pm := paint(col)
	var sa := 0.0
	var sb := w
	if w >= 8.0:
		sb = w - 1.9
		_house_door(w - 0.95, 1.2, 2.7, col.darkened(0.2), "")
	var c := (sa + sb) * 0.5
	var sw := sb - sa
	var closed: bool = s.get("kind", "") == "ferme"
	for px: float in [sa + 0.17, sb - 0.17]:
		box(Vector3(0.34, gh - 0.3, 0.14), Vector3(px, (gh - 0.3) * 0.5, 0.07), pm)
	box(Vector3(sw, 0.8, 0.16), Vector3(c, gh - 0.6, 0.08), pm)
	box(Vector3(sw + 0.06, 0.1, 0.28), Vector3(c, gh - 0.15, 0.14), pm)
	box(Vector3(sw - 0.5, 0.03, 0.02), Vector3(c, gh - 0.95, 0.165), gold)
	var ga := sa + 0.34
	var gb := sb - 0.34
	var door_x := ga + 0.6 if s.get("kind", "") != "pain" else gb - 0.6
	box(Vector3(gb - ga, gh - 1.0, 0.02), Vector3((ga + gb) * 0.5, (gh - 1.0) * 0.5, 0.0), shop_win if not closed else Geo.std(Color(0.88, 0.88, 0.84), 0.9))
	if not closed:
		_display(ga + 0.1, door_x - 0.6, s.get("kind", ""), col)
		_display(door_x + 0.6, gb - 0.1, s.get("kind", ""), col)
		_streaks(ga, gb, 0.55, gh - 1.1, 0.06)
	box(Vector3(gb - ga, 0.5, 0.08), Vector3((ga + gb) * 0.5, 0.25, 0.04), pm)
	box(Vector3(gb - ga, 0.08, 0.06), Vector3((ga + gb) * 0.5, gh - 1.04, 0.04), pm)
	# The door: frame, glass, handle.
	box(Vector3(0.07, gh - 1.0, 0.08), Vector3(door_x - 0.5, (gh - 1.0) * 0.5, 0.05), pm)
	box(Vector3(0.07, gh - 1.0, 0.08), Vector3(door_x + 0.5, (gh - 1.0) * 0.5, 0.05), pm)
	box(Vector3(0.94, 0.42, 0.09), Vector3(door_x, 0.21, 0.05), pm)
	box(Vector3(0.03, 0.4, 0.03), Vector3(door_x + 0.35, 1.1, 0.1), gold)
	var k := ga + 1.6
	while k < gb - 0.6:
		box(Vector3(0.06, gh - 1.0, 0.06), Vector3(k, (gh - 1.0) * 0.5, 0.04), pm)
		k += 1.5
	text(s.get("name", ""), Vector3(c, gh - 0.6, 0.17), 110 if sw > 5.0 else 90, Color(1.0, 0.95, 0.82) if col.get_luminance() < 0.55 else Color(0.1, 0.08, 0.06), serif(), 8, Color(0, 0, 0, 0.35))
	text(s.get("type", ""), Vector3((ga + gb) * 0.5 + 0.6, gh - 1.35, 0.03), 40, Color(1.0, 0.95, 0.85), serif(), 6, Color(0, 0, 0, 0.6))
	if s.has("awning"):
		var aw: Array = s.awning
		_awning(ga, gb, gh - 1.05, stripes(aw[0], aw[1]))
	match s.get("kind", ""):
		"pharma":
			var cross := night_glow(Color(0.15, 0.75, 0.3), Color(0.2, 1.0, 0.4), 3.0, world)
			var p := Vector3(sb + 0.05, gh + 0.4, 0.0)
			box(Vector3(0.06, 0.06, 0.5), p + Vector3(0, 0, 0.25), iron)
			box(Vector3(0.12, 0.7, 0.22), p + Vector3(0, 0, 0.7), cross)
			box(Vector3(0.12, 0.22, 0.7), p + Vector3(0, 0, 0.7), cross)
		"pain":
			var p := Vector3(sb - 0.3, gh + 0.35, 0.0)
			box(Vector3(0.05, 0.05, 0.7), p + Vector3(0, 0.3, 0.35), iron)
			cyl(0.07, 0.7, p + Vector3(0, -0.05, 0.55), Geo.std(Color(0.85, 0.6, 0.3), 0.7), 8, Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.BACK, 0.25))
			box(Vector3(0.04, 0.4, 0.5), p + Vector3(0, 0.0, 0.55), paint(col))
		"fleurs":
			var cols := [Color(0.95, 0.3, 0.4), Color(0.98, 0.85, 0.3), Color(0.6, 0.4, 0.85), Color(1, 1, 1), Color(0.95, 0.55, 0.2)]
			for i in 7:
				var x := ga + 0.6 + i * 0.75
				if x > gb:
					break
				cyl(0.17, 0.35, Vector3(x, 0.175, 0.45), Geo.std(Color(0.35, 0.4, 0.45), 0.4, 0.6), 10)
				sphere(0.24, Vector3(x, 0.5, 0.45), leaf, Vector3(1, 0.9, 1))
				var fl := Geo.std(cols[i % cols.size()], 0.8)
				for j in 4:
					sphere(0.07, Vector3(x + cos(j * 1.6) * 0.15, 0.62 + 0.05 * (j % 2), 0.45 + sin(j * 1.6) * 0.15), fl)
		"ferme":
			var planks := Geo.std(Color(0.62, 0.48, 0.32), 0.9)
			for i in 3:
				box(Vector3(gb - ga - 0.2, 0.2, 0.04), Vector3((ga + gb) * 0.5, 0.9 + i * 0.55, 0.06), planks, Basis(Vector3.BACK, 0.08 * (i - 1)))
			box(Vector3(1.4, 0.6, 0.01), Vector3((ga + gb) * 0.5 + 1.0, 1.6, 0.1), paint(Color(0.98, 0.9, 0.3)))
			text("À VENDRE", Vector3((ga + gb) * 0.5 + 1.0, 1.6, 0.11), 60, Color(0.7, 0.1, 0.1), sans(), 0)
		"cine":
			var marq := night_glow(Color(0.98, 0.92, 0.75), Color(1.0, 0.85, 0.5), 1.6, world)
			box(Vector3(sw - 0.4, 0.5, 1.2), Vector3(c, gh - 1.1, 0.6), pm)
			box(Vector3(sw - 0.6, 0.06, 1.1), Vector3(c, gh - 1.38, 0.6), marq)


## Diagonal glints on a window, the cartoon way to say "glass".
func _streaks(a: float, e: float, y0: float, y1: float, z: float) -> void:
	var h := y1 - y0
	var x := a + 0.4 + rng.randf() * 0.6
	while x < e - 0.3:
		var hh := h * 0.55
		box(Vector3(0.11, hh, 0.004), Vector3(x, y0 + h * 0.5, z), streak, Basis(Vector3.BACK, -0.55))
		box(Vector3(0.05, hh * 0.8, 0.004), Vector3(x + 0.2, y0 + h * 0.5, z), streak, Basis(Vector3.BACK, -0.55))
		x += 1.6 + rng.randf() * 1.2


## What a shop shows in its window: a shelf and its goods, in front of the glass.
func _display(a: float, e: float, kind: String, col: Color) -> void:
	if e - a < 0.5:
		return
	var shelf := Geo.std(col.lightened(0.5), 0.6)
	var cx := (a + e) * 0.5
	box(Vector3(e - a, 0.05, 0.09), Vector3(cx, 0.95, 0.05), shelf)
	box(Vector3(e - a, 0.04, 0.07), Vector3(cx, 1.55, 0.04), shelf)
	var goods := [Color(0.95, 0.35, 0.3), Color(0.98, 0.85, 0.35), Color(0.35, 0.6, 0.9), Color(0.95, 0.95, 0.92), Color(0.45, 0.75, 0.4), col.lightened(0.3)]
	if kind == "pain":
		goods = [Color(0.88, 0.62, 0.3), Color(0.8, 0.5, 0.25), Color(0.95, 0.75, 0.45), Color(0.6, 0.3, 0.2)]
	for y: float in [0.975, 1.57]:
		var x := a + 0.12
		while x < e - 0.12:
			var g := Geo.std(goods[rng.randi() % goods.size()], 0.6)
			if kind == "pain" or rng.randf() < 0.4:
				sphere(0.09, Vector3(x, y + 0.08, 0.06), g, Vector3(1.2, 0.8, 0.5), 8, 5)
				x += 0.24
			else:
				var hb := rng.randf_range(0.14, 0.32)
				box(Vector3(0.14, hb, 0.05), Vector3(x, y + hb * 0.5, 0.06), g)
				x += 0.18 + rng.randf() * 0.1


## Ground floor of a house without a shop: two barred windows and the front door.
func _house_ground(w: float, gh: float, door: Color, num: String, sh: Material) -> void:
	_house_door(w * 0.5, 1.3, 2.75, door, num)
	for xc: float in [w * 0.2, w * 0.8]:
		var yb := 1.0
		var wh := 1.6
		box(Vector3(1.0, wh, 0.02), Vector3(xc, yb + wh * 0.5, 0.01), lit if rng.randf() < 0.4 else glass)
		box(Vector3(1.32, 0.18, 0.09), Vector3(xc, yb + wh + 0.09, 0.045), stone)
		box(Vector3(1.4, 0.08, 0.2), Vector3(xc, yb - 0.04, 0.1), stone)
		for s: float in [-1.0, 1.0]:
			box(Vector3(0.16, wh, 0.08), Vector3(xc + s * 0.58, yb + wh * 0.5, 0.04), stone)
		var bx := xc - 0.42
		while bx < xc + 0.45:
			box(Vector3(0.025, wh - 0.05, 0.025), Vector3(bx, yb + wh * 0.5, 0.12), iron)
			bx += 0.14
		box(Vector3(1.0, 0.03, 0.03), Vector3(xc, yb + 0.2, 0.12), iron)
		box(Vector3(1.0, 0.03, 0.03), Vector3(xc, yb + wh - 0.2, 0.12), iron)
	box(Vector3(w, 0.5, 0.05), Vector3(w * 0.5, 0.25, 0.025), stone)


## A house's front door: panelled leaves, a barred fanlight, a stone surround and its number.
func _house_door(xc: float, wd: float, hd: float, col: Color, num: String) -> void:
	var pm := paint(col)
	var hl := hd - 0.6
	box(Vector3(wd, hl, 0.05), Vector3(xc, hl * 0.5, 0.025), pm)
	for s: float in [-1.0, 1.0]:
		var lx := xc + s * wd * 0.25
		box(Vector3(wd * 0.5 - 0.2, 0.75, 0.03), Vector3(lx, 0.6, 0.06), pm)
		box(Vector3(wd * 0.5 - 0.2, 0.9, 0.03), Vector3(lx, 1.55, 0.06), pm)
		sphere(0.035, Vector3(xc + s * 0.07, 1.1, 0.08), gold)
	box(Vector3(0.02, hl, 0.06), Vector3(xc, hl * 0.5, 0.03), iron)
	box(Vector3(wd, 0.55, 0.02), Vector3(xc, hl + 0.3, 0.01), glass)
	box(Vector3(wd, 0.06, 0.06), Vector3(xc, hl + 0.03, 0.04), pm)
	for i in 5:
		box(Vector3(0.02, 0.55, 0.02), Vector3(xc - wd * 0.4 + i * wd * 0.2, hl + 0.3, 0.04), iron)
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.22, hd + 0.2, 0.1), Vector3(xc + s * (wd * 0.5 + 0.11), (hd + 0.2) * 0.5, 0.05), stone)
	box(Vector3(wd + 0.6, 0.3, 0.12), Vector3(xc, hd + 0.15, 0.06), stone)
	box(Vector3(0.3, 0.36, 0.14), Vector3(xc, hd + 0.13, 0.08), stone)
	box(Vector3(wd + 0.5, 0.12, 0.35), Vector3(xc, 0.06, 0.17), stone)
	if num != "":
		box(Vector3(0.24, 0.18, 0.02), Vector3(xc + wd * 0.5 + 0.45, 2.1, 0.02), paint(Color(0.08, 0.2, 0.48)))
		text(num, Vector3(xc + wd * 0.5 + 0.45, 2.1, 0.035), 40, Color(1, 1, 1), sans())


# ---------------------------------------------------------------- street furniture

func _furniture() -> void:
	at(Vector3.ZERO)
	# Lamps on both pavements, lit at night.
	var lamps1 := [-50.0, -39.0, -28.0, -20.0, -10.0, 4.0, 16.0, 28.0, 40.0, 52.0]
	var lamps2 := [-44.0, -32.0, -20.0, -8.0, 10.0, 22.0, 34.0, 46.0]
	for side in 2:
		for x: float in (lamps1 if side == 0 else lamps2):
			var z := Z_KERB - 0.6 if side == 0 else Z_KERB2 + 0.6
			var sl := Props.kenney("deco/reverbere", 1.15)
			sl.position = Vector3(x, 0, z)
			sl.rotation.y = PI if side == 0 else 0.0
			root.add_child(sl)
			if world:
				var l := Geo.omni(root, Vector3(x, 4.3, z - 0.4 if side == 0 else z + 0.4), Color(1, 0.8, 0.5), 0.0, 10.0)
				world._lamps.append(l)
	# Plane trees in their iron grates.
	var trees := [-44.5, -34.0, -15.0, 10.0, 22.0, 34.5, 46.0]
	for x: float in trees:
		_tree(Vector3(x, 0, Z_KERB - 1.1))
	# Bollards along the kerbs.
	var bol := paint(Color(0.16, 0.24, 0.2))
	for side in 2:
		var z := Z_KERB - 0.3 if side == 0 else Z_KERB2 + 0.3
		var x := -END_X + 1.0
		while x < END_X - 1.0:
			var clear := absf(x + 0.6) > 2.0
			for t: float in trees + lamps1 if side == 0 else lamps2:
				if absf(x - t) < 1.2:
					clear = false
			if side == 0 and absf(x - Supermarche.DOOR_X) < 1.5:
				clear = false
			if clear:
				cyl(0.065, 0.85, Vector3(x, 0.425, z), bol, 8)
				sphere(0.075, Vector3(x, 0.86, z), bol)
				cyl(0.08, 0.04, Vector3(x, 0.7, z), gold, 8)
			x += 1.7
	# Bins on posts by some lamps, with their green bags.
	var bag := Geo.std(Color(0.45, 0.72, 0.4), 0.4)
	for x: float in [-10.6, 16.6, 28.6, -38.4]:
		var p := Vector3(x + 0.0, 0, Z_KERB - 0.6)
		cyl(0.035, 1.0, p + Vector3(0.7, 0.5, 0), bol, 6)
		cyl(0.23, 0.04, p + Vector3(0.7, 0.95, 0), bol, 14)
		sphere(0.23, p + Vector3(0.7, 0.72, 0), bag, Vector3(1, 1.2, 1))
	# A bench under a tree, a Morris column with its posters.
	for bx: float in [-17.0, 24.0]:
		_bench(Vector3(bx, 0, Z_KERB - 1.2))
	_morris(Vector3(30.5, 0, Z_KERB - 1.4))
	# Wheelie bins by the supermarket's neighbour.
	for i in 2:
		var p := Vector3(-33.1 + i * 0.75, 0, Z_WEST + 0.45)
		var cm := paint([Color(0.2, 0.5, 0.25), Color(0.95, 0.8, 0.2)][i])
		box(Vector3(0.6, 0.95, 0.7), p + Vector3(0, 0.5, 0), cm)
		box(Vector3(0.64, 0.06, 0.76), p + Vector3(0, 1.0, 0.02), cm)
		for s: float in [-1.0, 1.0]:
			cyl(0.08, 0.05, p + Vector3(s * 0.26, 0.08, -0.3), iron, 10, Basis(Vector3.BACK, PI / 2))


func _tree(p: Vector3) -> void:
	var bark := Geo.std(Color(0.62, 0.6, 0.47), 0.9)
	var grate := Geo.std(Color(0.2, 0.2, 0.2), 0.6, 0.5)
	box(Vector3(1.3, 0.02, 1.3), p + Vector3(0, 0.005, 0), grate)
	var k := -0.55
	while k < 0.6:
		box(Vector3(0.03, 0.03, 1.3), p + Vector3(k, 0.02, 0), grate)
		k += 0.1
	cyl(0.17, 3.6, p + Vector3(0, 1.8, 0), bark, 10, Basis.IDENTITY, 0.12)
	cyl(0.08, 1.6, p + Vector3(0.45, 3.7, 0.1), bark, 8, Basis(Vector3.BACK, -0.55))
	cyl(0.08, 1.6, p + Vector3(-0.4, 3.8, -0.1), bark, 8, Basis(Vector3.BACK, 0.6))
	var greens := [Geo.std(Color(0.33, 0.58, 0.24), 0.9), Geo.std(Color(0.4, 0.66, 0.28), 0.9), Geo.std(Color(0.28, 0.5, 0.22), 0.9)]
	var blobs := [[0, 5.0, 0, 1.5], [1.1, 4.5, 0.3, 1.15], [-1.1, 4.6, -0.2, 1.2], [0.3, 4.4, 1.0, 1.05], [-0.2, 4.5, -1.0, 1.05], [0.5, 5.8, -0.3, 1.0], [-0.6, 5.6, 0.4, 0.95]]
	for i in blobs.size():
		var b: Array = blobs[i]
		sphere(b[3], p + Vector3(b[0], b[1], b[2]), greens[i % 3], Vector3(1, 0.85, 1), 12, 8)


func _bench(p: Vector3) -> void:
	var wood := Geo.std(Color(0.56, 0.36, 0.2), 0.7)
	var bol := paint(Color(0.16, 0.24, 0.2))
	for i in 3:
		box(Vector3(1.8, 0.04, 0.12), p + Vector3(0, 0.45, -0.16 + i * 0.15), wood)
	for i in 2:
		box(Vector3(1.8, 0.11, 0.03), p + Vector3(0, 0.62 + i * 0.15, -0.28), wood, Basis(Vector3.RIGHT, -0.15))
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.06, 0.45, 0.45), p + Vector3(s * 0.75, 0.225, -0.05), bol)
		box(Vector3(0.06, 0.5, 0.05), p + Vector3(s * 0.75, 0.68, -0.27), bol)


func _morris(p: Vector3) -> void:
	var g := paint(Color(0.16, 0.3, 0.22))
	cyl(0.62, 0.35, p + Vector3(0, 0.175, 0), g, 16)
	var posters := [Color(0.95, 0.85, 0.3), Color(0.85, 0.25, 0.25), Color(0.3, 0.55, 0.85), Color(0.98, 0.96, 0.9)]
	cyl(0.55, 2.3, p + Vector3(0, 1.5, 0), Geo.std(posters[3], 0.8), 16)
	for i in 4:
		var a := i * TAU / 4.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		push(p + d * 0.56 + Vector3(0, 1.5, 0), atan2(d.x, d.z))
		box(Vector3(0.75, 1.0, 0.02), Vector3.ZERO, Geo.std(posters[i], 0.8))
		pop()
		var l := text(["CIRQUE\nPINDER", "LOTO\nGÉANT", "FÊTE DU\nQUARTIER", "CONCERT\nDE KAZOO"][i], p + d * 0.58 + Vector3(0, 1.55, 0), 34, Color(0.12, 0.1, 0.1), sans(), 0, Color(0, 0, 0, 0), false, 0.004, atan2(d.x, d.z))
		l.rotation.y = atan2(d.x, d.z)
	cyl(0.66, 0.12, p + Vector3(0, 2.7, 0), g, 16)
	sphere(0.6, p + Vector3(0, 2.75, 0), g, Vector3(1, 0.55, 1), 16, 8)
	sphere(0.1, p + Vector3(0, 3.1, 0), g)


# ---------------------------------------------------------------- parked cars

func _cars() -> void:
	var cols := [Color(0.55, 0.85, 0.75), Color(0.98, 0.8, 0.3), Color(0.88, 0.3, 0.28), Color(0.5, 0.7, 0.92), Color(0.97, 0.93, 0.82), Color(0.95, 0.55, 0.25)]
	var xs := [-43.0, -27.0, -15.5, 6.5, 19.0, 33.5, 47.0]
	for i in xs.size():
		var dir := PI if i % 3 == 1 else 0.0
		at(Vector3(xs[i], -0.12, Z_KERB2 - 1.25), dir)
		_car(cols[i % cols.size()])
		collide(Vector3(3.9, 1.5, 1.8), Vector3(0, 0.75, 0))


## A round little cartoon car, along local x.
func _car(c: Color) -> void:
	var body := Geo.std(c, 0.3, 0.1)
	var tyre := Geo.std(Color(0.08, 0.08, 0.09), 0.8)
	var chrome := Geo.std(Color(0.85, 0.86, 0.88), 0.2, 0.9)
	var lamp := Geo.std(Color(1.0, 0.97, 0.85), 0.2, 0.0, Color(1.0, 0.95, 0.8), 0.3)
	var rear := Geo.std(Color(0.9, 0.15, 0.1), 0.3)
	sphere(1.0, Vector3(0, 0.62, 0), body, Vector3(1.95, 0.45, 0.84), 18, 10)
	box(Vector3(3.3, 0.36, 1.6), Vector3(0, 0.52, 0), body)
	sphere(1.0, Vector3(-0.2, 1.02, 0), glass, Vector3(1.1, 0.46, 0.72), 16, 8)
	sphere(1.0, Vector3(-0.2, 1.12, 0), body, Vector3(1.0, 0.42, 0.66), 16, 8)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			cyl(0.32, 0.24, Vector3(sx * 1.15, 0.32, sz * 0.72), tyre, 14, Basis(Vector3.RIGHT, PI / 2))
			cyl(0.15, 0.26, Vector3(sx * 1.15, 0.32, sz * 0.72), chrome, 10, Basis(Vector3.RIGHT, PI / 2))
		box(Vector3(0.1, 0.12, 1.55), Vector3(sx * 1.88, 0.42, 0), chrome)
	for sz: float in [-1.0, 1.0]:
		sphere(0.13, Vector3(1.78, 0.68, sz * 0.5), lamp)
		sphere(0.09, Vector3(-1.82, 0.66, sz * 0.55), rear)
		box(Vector3(0.15, 0.04, 0.04), Vector3(0.1, 0.8, sz * 0.82), chrome)
