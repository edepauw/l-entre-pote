class_name Avatar
extends Node3D

## One of our characters, assembled by PoteGen from the kit (random or preset), with
## walk / idle animations and an optional name tag.

const SCALE := 2.6

var anim: AnimationPlayer
var life: PoteLife
var tag: Label3D
var _current := ""
var _hold := 0.0


func setup(model_name: String, tag_text := "", tag_color := Color(1, 1, 1)) -> void:
	var inst := PoteGen.build(model_name)
	inst.scale = Vector3.ONE * SCALE
	add_child(inst)
	for ap: AnimationPlayer in inst.find_children("*", "AnimationPlayer", true, false):
		anim = ap
	life = PoteLife.new()
	var alt: String = inst.get_meta("alt_mouth", "")
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var n := String(mi.name)
		if n.begins_with("eyes__"):
			life.eyes.append(mi)
		elif n == alt:
			life.mouth_alt = mi
		elif n.begins_with("mouth__"):
			life.mouth = mi
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if skels.size() > 0:
		skels[0].add_child(life)
	if tag_text != "":
		tag = Label3D.new()
		tag.text = tag_text
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 40
		tag.outline_size = 10
		tag.modulate = tag_color
		tag.pixel_size = 0.006
		tag.position = Vector3(0, 2.15, 0)
		tag.no_depth_test = true
		tag.visibility_range_end = 16.0
		tag.visibility_range_end_margin = 3.0
		tag.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(tag)
	play("idle")


func play(anim_name: String, blend := 0.2) -> void:
	if anim == null or _current == anim_name or _hold > 0.0:
		return
	if not anim.has_animation(anim_name):
		return
	_current = anim_name
	if life:
		if anim_name in ["idle", "walk", "sprint", "crouch"]:
			life.relaxed_target = Vector2(1, 1)
		elif anim_name in ["holding-right", "interact-right", "attack-melee-right", "holding-right-shoot"]:
			life.relaxed_target = Vector2(0, 1)
		elif anim_name in ["holding-left", "interact-left", "attack-melee-left"]:
			life.relaxed_target = Vector2(1, 0)
		else:
			life.relaxed_target = Vector2(0, 0)
	var a := anim.get_animation(anim_name)
	if anim_name in ["idle", "walk", "sprint", "crouch", "holding-right"]:
		a.loop_mode = Animation.LOOP_LINEAR
	anim.play(anim_name, blend)


## Play a one-shot gesture, then go back to the locomotion animation.
func gesture(anim_name: String, duration := 1.0) -> void:
	_hold = 0.0
	_current = ""
	play(anim_name, 0.1)
	_hold = duration


## speed in m/s on the ground.
func locomote(speed: float, crouched := false) -> void:
	if life:
		life.speed = speed
	if crouched:
		play("crouch")
	elif speed > 4.0:
		play("sprint")
	elif speed > 0.3:
		play("walk")
	else:
		play("idle")


func _process(delta: float) -> void:
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0:
			_current = ""
