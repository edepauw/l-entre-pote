class_name Thumbs
extends RefCounted

## Small pictures of the real models for the phone's shop, rendered once each in their
## own little world (three-quarter view, soft light, transparent background).

const SIZE := 160

static var _cache := {}


static func texture(id: String, host: Node) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	if host == null or not host.is_inside_tree():
		return null
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(vp)
	var model := Props.build(id)
	vp.add_child(model)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := mi.get_aabb()
		b = _xform_to(model, mi) * b
		box = b if first else box.merge(b)
		first = false
	var centre := box.get_center()
	var radius := maxf(box.size.length() * 0.5, 0.3)
	var cam := Camera3D.new()
	cam.fov = 30.0
	var dir := Vector3(0.75, 0.55, 1.0).normalized()
	cam.position = centre + dir * radius / sin(deg_to_rad(cam.fov * 0.5)) * 0.95
	vp.add_child(cam)
	cam.look_at(centre, Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var tex := vp.get_texture()
	_cache[id] = tex
	return tex


static func _xform_to(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
