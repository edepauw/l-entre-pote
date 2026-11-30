extends Node

## Root: switches between the menus and a running hangar.

var world: World
var hud: Hud
var menus: Menus
var ui: CanvasLayer
var _test := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui = CanvasLayer.new()
	ui.layer = 10
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	menus = Menus.new()
	ui.add_child(menus)
	menus.play_pressed.connect(_on_play)
	menus.resume_pressed.connect(_resume)
	menus.quit_to_menu_pressed.connect(_quit_to_menu)
	get_tree().auto_accept_quit = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test="):
			_test = a.substr(7)
	if _test != "":
		Tests.run.call_deferred(self, _test)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if world and _test == "":
			world.save_game()
		get_tree().quit()


func _on_play(load_save: bool) -> void:
	if load_save:
		if not Game.load_game():
			Game.reset()
	else:
		Game.reset()
	await start_world(load_save)


func start_world(load_save: bool) -> void:
	if world:
		return
	menus.show_loading("On remonte le rideau de fer…")
	await get_tree().process_frame
	await get_tree().process_frame
	world = World.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	await world.build_world(load_save)
	hud = Hud.new()
	ui.add_child(hud)
	ui.move_child(hud, 0)
	hud.attach(world)
	world.hud = hud
	world.night_over.connect(func(r: Dictionary) -> void: hud.show_report(r))
	hud.next_day_pressed.connect(func() -> void: world.next_day())
	menus.hide_loading()
	menus.hide_all()
	Game.paused = false
	Game.money_changed.emit(Game.money, 0)
	Game.reputation_changed.emit(Game.reputation, Game.level)


func _input(event: InputEvent) -> void:
	if world == null or hud == null:
		return
	if event.is_action_pressed("phone") and not menus.visible and not Game.paused:
		get_viewport().set_input_as_handled()
		if world.builder.mode == "build":
			world.builder.close()
		hud.phone.toggle()


func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if menus.visible:
			_resume()
		elif hud.phone.visible:
			hud.phone.close()
		elif world.builder.placing != "":
			world.builder.cancel_place()
		elif world.builder.mode == "build":
			world.builder.close()
		else:
			Game.paused = true
			get_tree().paused = true
			menus.show_pause()
		return
	if menus.visible or Game.paused:
		return
	if event.is_action_pressed("build"):
		get_viewport().set_input_as_handled()
		if world.builder.mode == "build":
			world.builder.close()
		else:
			hud.phone.close()
			world.builder.open()


func _resume() -> void:
	menus.hide_all()
	Game.paused = false
	get_tree().paused = false


func _quit_to_menu() -> void:
	if world:
		world.save_game()
	teardown()
	menus.show_main()


func teardown() -> void:
	if world:
		world.queue_free()
		world = null
	if hud:
		hud.queue_free()
		hud = null
	Game.paused = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
