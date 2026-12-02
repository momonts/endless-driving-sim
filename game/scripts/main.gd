extends Node

const Probe = preload("res://benchmarks/play_probe.gd")
const Drive = preload("res://scripts/drive_session.gd")
const Prefs = preload("res://scripts/preferences.gd")
const DriveInput = preload("res://scripts/drive_input.gd")
const UI = preload("res://scripts/drive_menu.gd")
const HUD = preload("res://scripts/drive_hud.gd")
const WheelInput = preload("res://scripts/wheel_input.gd")
const WheelPanel = preload("res://scripts/wheel_panel.gd")
const Shapes = preload("res://scripts/hatchback.gd")
const Chunk = preload("res://scripts/world_chunk.gd")
const Weather = preload("res://scripts/drive_weather.gd")

var settings: Dictionary
var viewport: SubViewport
var picture: TextureRect
var scene_menu: UI
var hud: HUD
var hardware := WheelInput.new()
var gamepads := PackedInt32Array()
var drive: Drive
var background: Node3D
var calibration: WheelPanel
var open_from := "home"
var window_focused := true
var banner: Label
var automated := "--automated" in OS.get_cmdline_user_args()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings = Prefs.read()
	picture = TextureRect.new()
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = DisplayServer.get_name() == "headless"
	add_child(viewport)
	picture.texture = viewport.get_texture()
	hud = HUD.new()
	add_child(hud)
	hud.build()
	scene_menu = UI.new()
	add_child(scene_menu)
	scene_menu.build()
	scene_menu.drive_requested.connect(start_drive)
	scene_menu.action_requested.connect(route)
	scene_menu.preferences_requested.connect(save_preferences)
	banner = UI.label(self, "", 17, UI.GOLD)
	banner.position = Vector2(62, 640)
	banner.add_theme_constant_override("outline_size", 6)
	banner.add_theme_color_override("font_outline_color", Color("#202a30"))
	apply_settings()
	get_window().size_changed.connect(resize_view)
	get_window().focus_exited.connect(lose_focus)
	get_window().focus_entered.connect(func() -> void: window_focused = true)
	DriveInput.install(settings.controls, settings.buttons, gamepads)
	if not ClassDB.can_instantiate("DrivingNative") or not ClassDB.can_instantiate("DrivingWorld"):
		banner.text = "Native simulation unavailable. Build the shared library before launching."
		scene_menu.hide()
		return
	if not automated:
		hardware.open()
	show_home()
	if automated and "--benchmark" in OS.get_cmdline_user_args():
		var probe := Probe.new()
		add_child(probe)
		probe.begin.call_deferred(self)
	elif "--quick-drive" in OS.get_cmdline_user_args():
		start_drive({"seed": 917})

func apply_settings(window := true) -> void:
	if window and DisplayServer.get_name() != "headless":
		var resolution: Vector2i = Prefs.RESOLUTIONS[settings.resolution]
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		if not settings.fullscreen:
			DisplayServer.window_set_size(resolution)
	resize_view()
	if drive != null:
		drive.apply_preferences(settings)

func resize_view() -> void:
	var scale: float = Prefs.SCALES[settings.scale]
	var size := DisplayServer.window_get_size() if DisplayServer.get_name() != "headless" else Vector2i(1280, 720)
	viewport.size = Vector2i(maxi(160, roundi(size.x * scale)), maxi(90, roundi(size.y * scale)))

func backdrop() -> void:
	background = Node3D.new()
	viewport.add_child(background)
	var world: Object = ClassDB.instantiate("DrivingWorld")
	world.configure(10598)
	var origin: Dictionary = world.spawn_for(0, 0, 3)
	var materials := Chunk.materials()
	for z in range(-2, 2):
		for x in range(-1, 2):
			var piece := Chunk.new()
			piece.position = Vector3(x * 128.0, 0, z * 128.0)
			background.add_child(piece)
			piece.build(world.build_chunk(origin.x + x, origin.z + z), materials, false, 2)
	var environment := Weather.new()
	background.add_child(environment)
	environment.begin(10598, 17.18, Weather.CLEAR, {"draw_distance": 520.0}, materials)
	var parked := Shapes.shell(background, Color("#dc985b"))
	parked.position = origin.position + Vector3(2.7, 0.65, -8.5)
	parked.rotation.y = origin.yaw
	for side in [-1.0, 1.0]:
		for axle in [-1.30, 1.30]:
			var wheel := Shapes.wheel(parked, side, 0.305)
			wheel.position = Vector3(side * 0.75, -0.35, axle)
	var hero := Camera3D.new()
	hero.position = origin.position + Vector3(-10.5, 3.9, 13)
	background.add_child(hero)
	hero.look_at(origin.position + Vector3(8, 1.4, -91), Vector3.UP)
	hero.fov = 57
	hero.far = 519
	hero.current = true

func show_home() -> void:
	if background == null:
		backdrop()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	scene_menu.home()
	hud.hide()

func start_drive(options: Dictionary) -> void:
	if drive != null:
		return
	var config := options.duplicate()
	if config.get("seed") == null:
		var random := RandomNumberGenerator.new()
		random.randomize()
		config.seed = (int(random.randi()) << 32) | int(random.randi())
	remove_background()
	hardware.suspend_feedback()
	drive = Drive.new()
	viewport.add_child(drive)
	if not drive.begin(config, settings, hardware):
		banner.text = "Could not find a starting road for that seed."
		end_drive()
		return
	drive.pause_requested.connect(pause_drive)
	get_tree().paused = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	banner.text = ""
	scene_menu.hide()
	hud.show()

func remove_background() -> void:
	if background != null:
		viewport.remove_child(background)
		background.queue_free()
		background = null

func pause_drive() -> void:
	if drive == null or get_tree().paused:
		return
	drive.park()
	get_tree().paused = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	scene_menu.paused(drive.world.seed_value)
	hud.hide()

func resume() -> void:
	if drive == null or not window_focused:
		return
	get_tree().paused = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	scene_menu.hide()
	hud.show()

func end_drive() -> void:
	hardware.disarm()
	if drive != null:
		drive.stop()
		viewport.remove_child(drive)
		drive.queue_free()
		drive = null
	get_tree().paused = false
	show_home()

func lose_focus() -> void:
	window_focused = false
	hardware.suspend_feedback()
	if drive != null and not automated:
		pause_drive()

func route(action: String) -> void:
	match action:
		"new": scene_menu.new_drive(settings)
		"settings": scene_menu.settings_page(settings)
		"controls": scene_menu.control_page(settings)
		"resume": resume()
		"recover":
			resume()
			drive.recover.call_deferred()
		"wheel":
			open_from = scene_menu.page
			open_wheel()
		"end": end_drive()
		"back": go_back()
		"quit": get_tree().quit()

func go_back() -> void:
	if drive != null:
		scene_menu.paused(drive.world.seed_value)
	else:
		show_home()

func open_wheel() -> void:
	if is_instance_valid(calibration):
		return
	hardware.suspend_feedback()
	if drive != null:
		pause_drive()
	calibration = WheelPanel.new()
	calibration.profile = hardware
	calibration.position = Vector2(62, 62)
	calibration.theme = UI.make_theme()
	calibration.add_theme_stylebox_override("panel", UI.block(UI.PANEL, 9, 10))
	add_child(calibration)
	calibration.finished.connect(close_wheel)
	scene_menu.hide()

func close_wheel(enable: bool) -> void:
	hardware.suspend_feedback()
	if enable:
		if not window_focused or (drive != null and (absf(drive.car.heading_speed) >= 0.3 or not drive.ignition)):
			hardware.notice = "Stop the car with the ignition on before enabling force feedback."
			return
		if not hardware.request_feedback():
			return
	calibration.queue_free()
	calibration = null
	if drive != null:
		drive.tune_wheel()
		if enable:
			resume()
			return
	if open_from == "settings":
		scene_menu.settings_page(settings)
	else:
		go_back()

func _physics_process(_delta: float) -> void:
	if calibration != null:
		return
	hardware.poll()
	var connected := PackedInt32Array()
	for id in Input.get_connected_joypads():
		var raw_name: String = Input.get_joy_info(id).get("raw_name", Input.get_joy_name(id))
		if Input.is_joy_known(id) and hardware.allows_gamepad(Input.get_joy_guid(id), raw_name):
			connected.append(id)
	if gamepads != connected:
		gamepads = connected
		DriveInput.install(settings.controls, settings.buttons, gamepads)

func save_preferences(updated: Dictionary) -> void:
	settings = Prefs.normalize(updated)
	DriveInput.install(settings.controls, settings.buttons, gamepads)
	var result := Prefs.save(settings)
	banner.text = "" if result == OK else "Settings could not be saved."
	apply_settings()
	go_back()

func _input(event: InputEvent) -> void:
	if scene_menu == null:
		return
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and not gamepads.has(event.device):
		get_viewport().set_input_as_handled()
		return
	if scene_menu.consume_binding(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F2 and calibration == null:
			open_from = "paused" if drive != null else "home"
			open_wheel()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_F8:
			hardware.disarm()
			get_viewport().set_input_as_handled()
	if event.is_action_pressed("pause") and not event.is_echo() and (drive != null or calibration != null or scene_menu.page != "home"):
		if calibration != null:
			close_wheel(false)
		elif drive != null and not get_tree().paused:
			pause_drive()
		elif scene_menu.page == "paused":
			resume.call_deferred()
		else:
			go_back()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if drive != null and not get_tree().paused:
		hud.update_for(drive, delta)

func _exit_tree() -> void:
	if is_instance_valid(picture):
		picture.texture = null
	hardware.close()


func stop_for_probe() -> void:
	if drive != null:
		drive.stop()
		viewport.remove_child(drive)
		drive.queue_free()
		drive = null
	remove_background()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	picture.texture = null
