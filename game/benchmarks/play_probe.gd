extends Node

const FrameTimes = preload("res://benchmarks/frame_times.gd")
const Route = preload("res://benchmarks/drive_route.gd")
const Track = preload("res://scripts/track.gd")
const PREFS = preload("res://scripts/preferences.gd")
const SCENARIOS := {
	"empty": {"density": 0.0, "weather": 0},
	"city": {"density": 0.0, "weather": 0},
	"city-30": {"density": 30.0 / 46.0, "weather": 0},
	"city-50": {"density": 50.0 / 46.0, "weather": 0},
	"highway": {"region": 3, "density": 1.0, "weather": 0},
	"rain": {"region": 2, "density": 0.52, "weather": 2},
	"night": {"density": 0.65, "hours": 23.0, "weather": 0},
	"mirrors-off": {"density": 0.65, "hours": 23.0, "weather": 2, "cockpit": true},
	"mirrors-on": {"density": 0.65, "hours": 23.0, "weather": 2, "cockpit": true},
	"cockpit": {"density": 0.7, "hours": 9.5, "weather": 0, "cockpit": true},
}

var app: Node
var scenario := "city"
var screenshot := ""
var resolution := 2
var seconds := 6.0
var warmup := 3.0
var start := 0
var last := 0
var times := PackedFloat64Array()
var peak_traffic := 0
var peak_tiles := 0
var peak_queue := 0
var peak_rss := 0
var peak_draws := 0
var physics_sum := 0.0
var finish_pending := false
var metrics: Object

func begin(game: Node) -> void:
	app = game
	var tree := get_tree()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--scenario="):
			scenario = argument.trim_prefix("--scenario=")
		elif argument.begins_with("--seconds="):
			seconds = maxf(1.0, argument.trim_prefix("--seconds=").to_float())
		elif argument.begins_with("--warmup="):
			warmup = maxf(0.0, argument.trim_prefix("--warmup=").to_float())
		elif argument.begins_with("--capture="):
			screenshot = argument.trim_prefix("--capture=")
		elif argument.begins_with("--resolution-index="):
			resolution = clampi(argument.trim_prefix("--resolution-index=").to_int(), 0, 3)
	if scenario != "menu" and not SCENARIOS.has(scenario):
		printerr("Unknown scenario " + scenario)
		tree.quit(2)
		return
	metrics = ClassDB.instantiate("DrivingNative")
	app.settings = PREFS.defaults()
	app.settings.resolution = resolution
	app.settings.mirror_quality = 0 if scenario == "mirrors-off" else 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	app.apply_settings()
	if scenario != "menu":
		var setup: Dictionary = SCENARIOS[scenario].duplicate()
		setup.seed = 917
		app.start_drive(setup)
		if app.drive == null:
			printerr("Scenario did not start")
			tree.quit(1)
			return
		if scenario == "highway":
			app.drive.test_input = Route.northbound
		if scenario.begins_with("mirrors-"):
			app.drive.wipers = true
		if scenario == "empty":
			var drive: Node = app.drive
			drive.world.stop()
			for tile: Node3D in drive.world.active.values():
				drive.world.remove_child(tile)
				tile.queue_free()
			drive.world.active.clear()
			drive.add_child(Track.new())
			drive.car.surface_sampler = Callable()
			drive.car.request_recovery(Transform3D(Basis.IDENTITY, Vector3(4, 0.65, 10)))
			drive.set_physics_process(false)
			drive.camera_step(1.0)
	tree.process_frame.connect(_sample)
	start = Time.get_ticks_usec()
	last = start

func _sample() -> void:
	var now := Time.get_ticks_usec()
	var elapsed := (now - start) / 1000000.0
	var frame_ms := (now - last) / 1000.0
	last = now
	if elapsed < warmup or finish_pending:
		return
	times.append(frame_ms)
	if app.drive != null:
		peak_traffic = maxi(peak_traffic, app.drive.traffic.actors.size())
		peak_tiles = maxi(peak_tiles, app.drive.world.active.size())
		peak_queue = maxi(peak_queue, app.drive.world.accepted.size() + app.drive.world.requested.size())
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	peak_draws = maxi(peak_draws, draws)
	physics_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	if times.size() % 16 == 1:
		peak_rss = maxi(peak_rss, metrics.resident_kib())
	if elapsed >= seconds + warmup:
		finish_pending = true
		_finish.call_deferred()

func _finish() -> void:
	var tree := get_tree()
	if not screenshot.is_empty():
		await RenderingServer.frame_post_draw
		var result := tree.root.get_texture().get_image().save_png(screenshot)
		if result != OK:
			printerr("Screenshot save failed: ", result)
			tree.quit(1)
			return
	var report := FrameTimes.summarize(times)
	report.merge({"scenario": scenario, "seed": 917, "resolution": str(DisplayServer.window_get_size()), "render_size": str(app.viewport.size),
		"renderer": RenderingServer.get_current_rendering_method(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "peak_traffic": peak_traffic, "peak_tiles": peak_tiles,
		"peak_queue": peak_queue, "sample_peak_rss_kib": peak_rss, "peak_draw_calls": peak_draws,
		"mean_physics_ms": physics_sum / times.size(), "warmup_seconds": warmup,
		"simulation_seconds": app.drive.weather.elapsed if app.drive != null else 0.0})
	print(JSON.stringify(report))
	app.stop_for_probe()
	await tree.process_frame
	await tree.process_frame
	tree.quit(0)
