extends SceneTree

const Route = preload("res://benchmarks/drive_route.gd")
var duration := 720
var session: Node
var metrics: Object

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seconds="):
			duration = clampi(argument.trim_prefix("--seconds=").to_int(), 5, 7200)
	var app: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	app.settings.draw = 0
	app.settings.vegetation = 0
	app.settings.day_minutes = 6.0
	app.start_drive({"seed": 917, "region": 3, "density": 0.0, "weather": 3})
	session = app.drive
	session.test_input = Route.northbound
	metrics = ClassDB.instantiate("DrivingNative")
	var start := Time.get_ticks_msec()
	var invalid := 0
	var peak := 0
	for tick in range(duration * 120):
		await physics_frame
		if tick % 60 == 0:
			if not session.world.safe or not session.car.position.is_finite() or session.car.loaded_wheels == 0 and tick >= 180:
				invalid += 1
			peak = maxi(peak, metrics.resident_kib())
		if tick > 0 and (tick % 7200 == 0 or tick == duration * 120 - 1):
			print(JSON.stringify({
				"seconds": tick / 120.0, "origin_z": session.world.origin_z, "rebases": session.world.rebases,
				"rss_kib": metrics.resident_kib(), "peak_rss_kib": peak, "active": session.world.active.size(),
				"queue": session.world.requested.size() + session.world.accepted.size(),
				"cache": session.world.retained.size(), "urgent": session.world.urgent_chunks,
				"speed": session.car.heading_speed, "wetness": session.weather.wetness, "unsafe": invalid,
				"wall_seconds": (Time.get_ticks_msec() - start) / 1000.0,
			}))
	var complete: bool = invalid == 0 and session.world.rebases > 4 and session.world.retained.size() <= 40
	print("PASS: Continuous offscreen highway endurance" if complete else "FAIL: highway endurance")
	quit(0 if complete else 1)
