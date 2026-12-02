extends SceneTree

const Prefs = preload("res://scripts/preferences.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var app: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	var good: bool = app.drive == null and app.scene_menu.page == "home"
	for count in range(3):
		app.start_drive({"seed": -917 + count, "region": count, "density": 0.0, "weather": 0, "automatic": false})
		await process_frame
		good = good and app.drive != null and app.drive.world.seed_value == -917 + count
		good = good and not app.drive.automatic and app.drive.traffic.actors.is_empty()
		app.pause_drive()
		var before: float = app.drive.weather.hours
		await process_frame
		await process_frame
		good = good and paused and app.scene_menu.page == "paused" and app.drive.weather.hours == before
		app.resume()
		good = good and not paused and app.drive.neutral_required
		var step: Node = app.drive
		app.end_drive()
		await process_frame
		await process_frame
		good = good and app.drive == null and not is_instance_valid(step) and app.scene_menu.page == "home"
	for _round in range(2):
		app.open_wheel()
		await process_frame
		good = good and is_instance_valid(app.calibration)
		app.close_wheel(false)
		await process_frame
		good = good and app.calibration == null and app.scene_menu.page == "home"
	var path := "user://test-preferences-roundtrip.cfg"
	var edited := Prefs.defaults()
	edited.resolution = 2
	edited.mirrors = [false, true, false]
	edited.master_volume = 0.34
	edited.controls = {"horn": [KEY_V]}
	edited.day_minutes = INF
	edited.seed = 889013131
	good = good and Prefs.save(edited, path) == OK
	var loaded := Prefs.read(path)
	good = good and loaded.resolution == 2 and loaded.mirrors == [false, true, false] and loaded.controls.horn == [KEY_V]
	good = good and is_equal_approx(loaded.master_volume, 0.34) and loaded.day_minutes == 60.0 and not loaded.has("seed")
	var invalid := ConfigFile.new()
	invalid.set_value("preferences", "version", 99)
	invalid.save(path)
	good = good and Prefs.read(path) == Prefs.defaults() and Prefs.parse_seed("9223372036854775808") is String
	good = good and Prefs.parse_seed("  -0031  ") == -31 and Prefs.parse_seed(" ") == null
	DirAccess.remove_absolute(path)
	print("PASS: Three session cycles, pause freeze, repeated wheel panels, settings round trip and invalid data recovery" if good else "FAIL: session flow")
	quit(0 if good else 1)
