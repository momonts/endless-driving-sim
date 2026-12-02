extends SceneTree

const Route = preload("res://benchmarks/drive_route.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var app: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	app.start_drive({"seed": 917, "region": 3, "density": 0.0, "weather": 0})
	var drive: Node = app.drive
	drive.test_input = Route.northbound
	var start: float = drive.world.origin_z * 128.0 + drive.car.position.z
	var bad := 0
	var sample_wheels := 4
	for tick in range(13500):
		await physics_frame
		if tick > 230 and tick % 12 == 0:
			sample_wheels = mini(sample_wheels, drive.car.loaded_wheels)
			if not drive.world.safe or drive.car.loaded_wheels == 0 or not drive.car.position.is_finite():
				bad += 1
	var distance: float = start - (drive.world.origin_z * 128.0 + drive.car.position.z)
	var good: bool = distance > 1500.0 and drive.world.rebases >= 2 and bad == 0 and drive.world.retained.size() <= 40
	print("%s: %.0f m of continuous native vehicle travel, %d rebases, %d unsafe samples, min loaded wheels %d, %d urgent tiles" % [
		"PASS" if good else "FAIL", distance, drive.world.rebases, bad, sample_wheels, drive.world.urgent_chunks])
	quit(0 if good else 1)
