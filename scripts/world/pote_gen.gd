class_name PoteGen
extends RefCounted

## Random characters from the kit (models/potes/pote-kit.glb, built by
## tools/blender/characters.py). The kit holds every body part as a skinned mesh named
## "<category>__<option>[__b<belly>][h<head>]"; a spec picks one option per category and a
## colour per material slot.
##
## Model strings understood by Avatar: "rnd:<seed>" (client), "rnd_t:<seed>" (troublemaker),
## or a preset name from PRESETS (staff, the boss).

const KIT := "res://models/potes/pote-kit.glb"

const SKINS := [Color(1.0, 0.82, 0.68), Color(0.96, 0.72, 0.56), Color(0.86, 0.6, 0.42), Color(0.7, 0.47, 0.3), Color(0.52, 0.34, 0.22), Color(0.38, 0.25, 0.17)]
const SHIRTS := [Color(0.95, 0.3, 0.3), Color(0.25, 0.55, 0.95), Color(0.3, 0.78, 0.45), Color(1.0, 0.8, 0.2), Color(0.95, 0.55, 0.15), Color(0.65, 0.35, 0.85), Color(0.95, 0.5, 0.65), Color(0.2, 0.75, 0.75), Color(0.95, 0.95, 0.92), Color(0.2, 0.2, 0.25), Color(0.55, 0.6, 0.65), Color(0.6, 0.4, 0.25), Color(0.15, 0.3, 0.6), Color(0.75, 0.85, 0.3)]
const PANTS := [Color(0.2, 0.28, 0.45), Color(0.15, 0.15, 0.18), Color(0.4, 0.3, 0.22), Color(0.55, 0.55, 0.58), Color(0.85, 0.8, 0.65), Color(0.25, 0.4, 0.3), Color(0.5, 0.15, 0.2), Color(0.3, 0.45, 0.75)]
const SHOES := [Color(0.15, 0.1, 0.08), Color(0.95, 0.95, 0.95), Color(0.9, 0.25, 0.25), Color(0.25, 0.25, 0.3), Color(0.55, 0.35, 0.2), Color(0.95, 0.8, 0.2), Color(0.3, 0.5, 0.9)]
const HAIRS := [Color(0.1, 0.07, 0.05), Color(0.3, 0.18, 0.08), Color(0.55, 0.35, 0.15), Color(0.9, 0.75, 0.4), Color(0.85, 0.4, 0.12), Color(0.85, 0.85, 0.88), Color(0.5, 0.5, 0.52)]
const FUNKY_HAIRS := [Color(1.0, 0.4, 0.7), Color(0.3, 0.9, 0.4), Color(0.3, 0.6, 1.0), Color(0.7, 0.4, 1.0)]
const HATS := [Color(0.1, 0.1, 0.14), Color(0.9, 0.2, 0.2), Color(0.2, 0.45, 0.9), Color(0.95, 0.75, 0.15), Color(0.3, 0.7, 0.4), Color(0.95, 0.95, 0.92), Color(0.6, 0.3, 0.7), Color(0.95, 0.5, 0.2)]

## Fixed looks. Unlisted categories are left empty; colours by slot.
const PRESETS := {
	"pote-patron": {"legs": "chaussure", "belly": 2, "head": 1, "arms": "court", "top": "tablier", "eyes": "rond", "brows": "neutre", "mouth": "sourire", "nose": "gros", "facehair": "moustache", "hair": "raie",
		"colors": {"skin": Color(0.96, 0.72, 0.56), "shirt": Color(0.95, 0.95, 0.92), "pants": Color(0.25, 0.25, 0.3), "shoes": Color(0.15, 0.1, 0.08), "hair": Color(0.3, 0.18, 0.08), "accent": Color(0.15, 0.2, 0.32)}},
	"pote-sophie": {"legs": "basket", "belly": 1, "head": 1, "arms": "court", "top": "tablier", "eyes": "rond", "brows": "neutre", "mouth": "sourire", "nose": "petit", "hair": "queue",
		"colors": {"skin": Color(1.0, 0.82, 0.68), "shirt": Color(0.95, 0.95, 0.95), "pants": Color(0.15, 0.15, 0.2), "shoes": Color(0.95, 0.95, 0.95), "hair": Color(0.35, 0.2, 0.1), "accent": Color(0.85, 0.2, 0.25)}},
	"pote-serge": {"legs": "botte", "belly": 2, "head": 1, "arms": "long", "top": "bande", "eyes": "mi_clos", "brows": "neutre", "mouth": "sourire", "nose": "long", "facehair": "moustache", "hair": "bonnet",
		"colors": {"skin": Color(0.7, 0.47, 0.3), "shirt": Color(0.2, 0.55, 0.85), "pants": Color(0.2, 0.55, 0.85), "shoes": Color(0.95, 0.8, 0.2), "hair": Color(0.1, 0.08, 0.06), "hat": Color(0.95, 0.6, 0.15), "hat2": Color(0.2, 0.2, 0.25), "accent": Color(0.95, 0.85, 0.2)}},
	"pote-gege": {"legs": "botte", "belly": 3, "head": 1, "arms": "court", "top": "badge", "eyes": "rond", "brows": "neutre", "mouth": "plat", "nose": "gros", "facehair": "moustache", "hair": "casquette",
		"colors": {"skin": Color(0.96, 0.72, 0.56), "shirt": Color(0.95, 0.5, 0.1), "pants": Color(0.95, 0.5, 0.1), "shoes": Color(0.25, 0.25, 0.3), "hair": Color(0.4, 0.25, 0.1), "hat": Color(0.2, 0.3, 0.5), "hat2": Color(0.2, 0.3, 0.5), "accent": Color(0.95, 0.95, 0.95)}},
	"pote-bruno": {"legs": "chaussure", "belly": 3, "head": 1, "arms": "long", "top": "badge", "eyes": "rond", "brows": "colere", "mouth": "plat", "nose": "petit", "glasses": "noires", "extra": "oreillette",
		"colors": {"skin": Color(0.38, 0.25, 0.17), "shirt": Color(0.08, 0.08, 0.1), "pants": Color(0.08, 0.08, 0.1), "shoes": Color(0.05, 0.05, 0.05), "hair": Color(0.1, 0.07, 0.05), "accent": Color(0.95, 0.85, 0.2)}},
}

static var _scene: PackedScene
static var _options := {}   # category -> Array of option names present in the kit
static var _mats := {}


static func kit() -> PackedScene:
	if _scene == null:
		_scene = load(KIT)
		var n := _scene.instantiate()
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var p := String(mi.name).split("__")
			if p.size() < 2:
				continue
			if not _options.has(p[0]):
				_options[p[0]] = []
			if not (p[1] in _options[p[0]]):
				_options[p[0]].append(p[1])
		n.free()
	return _scene


static func options(category: String) -> Array:
	kit()
	return _options.get(category, [])


static func _pick(rng: RandomNumberGenerator, arr: Array, fallback := "") -> String:
	return arr[rng.randi() % arr.size()] if arr.size() > 0 else fallback


static func _maybe(rng: RandomNumberGenerator, chance: float, category: String, prefer := []) -> String:
	if rng.randf() >= chance:
		return ""
	var have := options(category)
	var pref := prefer.filter(func(o: String) -> bool: return o in have)
	if pref.size() > 0 and rng.randf() < 0.7:
		return _pick(rng, pref)
	return _pick(rng, have)


static func spec(model: String) -> Dictionary:
	if PRESETS.has(model):
		return PRESETS[model]
	var trouble := model.begins_with("rnd_t:")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(model)
	var s := {}
	s.legs = _pick(rng, options("legs"), "chaussure")
	s.belly = rng.randi_range(1, 3)
	s.head = 1 if rng.randf() < 0.6 else 2
	s.arms = "court" if rng.randf() < 0.6 else "long"
	s.top = _maybe(rng, 0.5, "top", ["mariniere", "cravate", "echarpe", "noeud", "bande", "gilet"])
	s.eyes = "rond" if rng.randf() < 0.75 else "mi_clos"
	s.brows = _pick(rng, ["colere", "colere", "neutre"]) if trouble else _pick(rng, ["neutre", "neutre", "triste"])
	s.mouth = _pick(rng, ["plat", "oh", "sourire"]) if trouble else _pick(rng, ["sourire", "sourire", "plat", "oh"])
	s.nose = _pick(rng, options("nose"), "petit")
	s.facehair = _maybe(rng, 0.35, "facehair")
	s.glasses = _maybe(rng, 0.25, "glasses")
	s.hair = _maybe(rng, 0.85, "hair", ["crete", "herisse", "casquette_envers"] if trouble else [])
	s.extra = _maybe(rng, 0.2, "extra", ["clope", "joues"])
	var skin: Color = SKINS[rng.randi() % SKINS.size()]
	var funky := rng.randf() < (0.35 if trouble else 0.08)
	var hair: Color = FUNKY_HAIRS[rng.randi() % FUNKY_HAIRS.size()] if funky else HAIRS[rng.randi() % HAIRS.size()]
	s.colors = {
		"skin": skin,
		"nose": skin.darkened(0.08) if rng.randf() < 0.8 else Color(0.95, 0.45, 0.4),
		"shirt": SHIRTS[rng.randi() % SHIRTS.size()],
		"pants": PANTS[rng.randi() % PANTS.size()],
		"shoes": SHOES[rng.randi() % SHOES.size()],
		"hair": hair,
		"hat": HATS[rng.randi() % HATS.size()],
		"hat2": HATS[rng.randi() % HATS.size()],
		"accent": SHIRTS[rng.randi() % SHIRTS.size()],
	}
	return s


## Names of the kit meshes a spec shows.
static func part_names(s: Dictionary) -> Array:
	var b := "__b%d" % int(s.get("belly", 2))
	var h := "__h%d" % int(s.get("head", 1))
	var out := ["legs__" + str(s.get("legs", "chaussure")), "body__base" + b, "arms__%s%s" % [s.get("arms", "court"), b], "head__base" + h]
	for c in ["top"]:
		if str(s.get(c, "")) != "":
			out.append("%s__%s%s" % [c, s[c], b])
	for c in ["eyes", "brows", "mouth", "nose", "facehair", "glasses", "hair", "extra"]:
		if str(s.get(c, "")) != "":
			out.append("%s__%s%s" % [c, s[c], h])
	return out


static func material(slot_name: String, c: Color) -> StandardMaterial3D:
	var key := slot_name + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.25 if slot_name == "dark" else (0.75 if slot_name in ["hair", "hat", "pants"] else 0.55)
		_mats[key] = m
	return _mats[key]


## Builds a character: the kit scene with only the chosen parts, recoloured.
static func build(model: String) -> Node3D:
	var s := spec(model)
	var inst := kit().instantiate() as Node3D
	var keep := part_names(s)
	# Second mouth, hidden, for PoteLife to flap while talking.
	var alt_mouth := "mouth__%s__h%d" % ["plat" if str(s.get("mouth", "")) == "oh" else "oh", int(s.get("head", 1))]
	keep.append(alt_mouth)
	inst.set_meta("alt_mouth", alt_mouth)
	var colors: Dictionary = s.get("colors", {})
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if not (String(mi.name) in keep):
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		if String(mi.name).begins_with("arms__"):
			mi.mesh = _short_sleeves(mi)
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var slot_name := src.resource_name if src else ""
			if colors.has(slot_name):
				mi.set_surface_override_material(i, material(slot_name, colors[slot_name]))
		if String(mi.name) == alt_mouth:
			mi.visible = false
	return inst


## How far the sleeve may run past the shoulder joint, inside the chest (skeleton units).
const SLEEVE_STUB := 0.02
static var _trimmed := {}


## The kit arms run deep into the chest, hidden while they stick out. Hanging down they
## turn about the shoulder and that hidden end comes up beside the neck: cut it short.
static func _short_sleeves(mi: MeshInstance3D) -> Mesh:
	var src := mi.mesh as ArrayMesh
	if src == null or mi.skin == null:
		return mi.mesh
	if _trimmed.has(src):
		return _trimmed[src]
	var binds := {}   # skin bind index -> bind pose, for the two arms
	for i in mi.skin.get_bind_count():
		if String(mi.skin.get_bind_name(i)) in ["arm-left", "arm-right"]:
			binds[i] = mi.skin.get_bind_pose(i)
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones = arr[Mesh.ARRAY_BONES]
		var weights = arr[Mesh.ARRAY_WEIGHTS]
		if bones != null and verts.size() > 0:
			var per: int = bones.size() / verts.size()
			# Which way each arm points in its bone space: away from the chest.
			var reach := {}
			for v in verts.size():
				var bi: int = bones[v * per]
				if binds.has(bi) and weights[v * per] > 0.5:
					reach[bi] = reach.get(bi, 0.0) + (binds[bi] * verts[v]).x
			for v in verts.size():
				var bi: int = bones[v * per]
				if not (binds.has(bi) and weights[v * per] > 0.5):
					continue
				var p: Vector3 = binds[bi] * verts[v]
				var out_x := signf(reach[bi])
				if p.x * out_x < -SLEEVE_STUB:
					p.x = -SLEEVE_STUB * out_x
					verts[v] = binds[bi].affine_inverse() * p
			arr[Mesh.ARRAY_VERTEX] = verts
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arr, [], {}, src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, src.surface_get_material(s))
		out.surface_set_name(s, src.surface_get_name(s))
	_trimmed[src] = out
	return out
