extends SceneTree

const FrameTimes = preload("res://benchmarks/frame_times.gd")
const SEED := 190522
const BLOCKS := 11
const CARS := 36

var camera: Camera3D
var cars: Array[MeshInstance3D] = []
var seconds := 6.0
var warmup := 2.0
var started: int
var last_tick: int
var samples := PackedFloat64Array()

func _initialize() -> void:
	call_deferred("_setup")

func _setup() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			seconds = maxf(arg.trim_prefix("--seconds=").to_float(), 1.0)
		if arg.begins_with("--warmup="):
			warmup = maxf(arg.trim_prefix("--warmup=").to_float(), 0.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	sun.rotation_degrees = Vector3(-49, -35, 0)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800, 1800)
	plane.material = material(Color("#557168"))
	ground.mesh = plane
	world.add_child(ground)
	var building := BoxMesh.new()
	building.material = material(Color.WHITE)
	var random := RandomNumberGenerator.new()
	random.seed = SEED
	for x in range(-BLOCKS / 2, BLOCKS / 2 + 1):
		for z in range(-BLOCKS / 2, BLOCKS / 2 + 1):
			var batch := MultiMeshInstance3D.new()
			var instances := MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.use_colors = true
			instances.mesh = building
			instances.instance_count = 20
			for i in range(20):
				var height := random.randf_range(6.0, 58.0)
				var position := Vector3(x * 92 + 12 + i % 5 * 12, height / 2, z * 92 + 12 + i / 5 * 14)
				var size := Vector3(8, height, 10)
				instances.set_instance_transform(i, Transform3D(Basis.from_scale(size), position))
				instances.set_instance_color(i, Color.from_hsv(random.randf_range(0.04, 0.54), 0.24, 0.73))
			batch.multimesh = instances
			world.add_child(batch)
	var car := BoxMesh.new()
	car.size = Vector3(1.7, 1.3, 4.2)
	car.material = material(Color("#e4a965"))
	for _index in range(CARS):
		var mesh := MeshInstance3D.new()
		mesh.mesh = car
		world.add_child(mesh)
		cars.append(mesh)
	camera = Camera3D.new()
	camera.far = 800
	world.add_child(camera)
	camera.position = Vector3(-3, 3.6, 460)
	camera.rotation_degrees.x = -6.5
	process_frame.connect(_sample)
	started = Time.get_ticks_usec()
	last_tick = started

func _sample() -> void:
	var now := Time.get_ticks_usec()
	var elapsed := (now - started) / 1000000.0
	var frame_ms := (now - last_tick) / 1000.0
	last_tick = now
	camera.position.z = 460.0 - elapsed * 24.0
	for i in range(cars.size()):
		cars[i].position = Vector3((i % 3 - 1) * 3.1, 0.66, 480.0 - fposmod(i * 32.0 + elapsed * 12.0, 1024.0))
	if elapsed >= warmup:
		samples.append(frame_ms)
	if elapsed >= warmup + seconds:
		var report := FrameTimes.summarize(samples)
		report.merge({
			"fixture": "city-blocks",
			"seed": SEED,
			"cars": CARS,
			"blocks": BLOCKS * BLOCKS,
			"renderer": RenderingServer.get_current_rendering_method(),
			"driver": RenderingServer.get_current_rendering_driver_name(),
			"adapter": RenderingServer.get_video_adapter_name(),
			"resolution": str(root.size),
			"godot": Engine.get_version_info().string,
			"warmup_seconds": warmup,
		})
		print(JSON.stringify(report))
		quit(0)

func material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.vertex_color_use_as_albedo = true
	return result
