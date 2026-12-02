extends SceneTree

const Tile = preload("res://scripts/world_chunk.gd")
const Car = preload("res://scripts/player_car.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var level := Node3D.new()
	root.add_child(level)
	var net: Object = ClassDB.instantiate("DrivingWorld")
	net.configure(917)
	var materials := Tile.materials()
	for z in range(-1, 2):
		for x in range(-1, 2):
			var patch := Tile.new()
			patch.position = Vector3(x * 128.0, 0, z * 128.0)
			level.add_child(patch)
			patch.build(net.build_chunk(x, z), materials, true, 0)
	var car := Car.new()
	car.position = Vector3(65.625, 0, 105)
	car.position.y = net.height_at(0, 0, car.position) + 0.65
	level.add_child(car)
	var points := PackedVector3Array()
	for z in range(105, 70, -1):
		points.append(Vector3(65.625, 0, z))
	for index in range(1, 26):
		var angle := index * PI / 50.0
		points.append(Vector3(71.0 - cos(angle) * 5.375, 0, 71.0 - sin(angle) * 5.375))
	for x in range(72, 114):
		points.append(Vector3(x, 0, 65.625))
	var waypoint := 2
	var selected := 0
	for _step in range(2100):
		await physics_frame
		var position := Vector3(car.position.x, 0, car.position.z)
		var speed: float = car.heading_speed
		while waypoint < points.size() - 1 and position.distance_to(points[waypoint]) < 4.4:
			waypoint += 1
		var offset := car.basis.inverse() * (points[waypoint] - position)
		var steering := clampf(atan2(offset.x, -offset.z) * 1.40, -0.95, 0.95)
		var throttle := clampf((6.7 - speed) * 0.24, 0.10, 0.68)
		var brake := clampf((speed - 7.4) * 0.15, 0.0, 0.30)
		car.controls = PackedFloat32Array([steering, throttle, brake, 0, 0, 127, 1, 1, 1])
		if car.loaded_wheels == 4 and net.grip_at(0, 0, position) > 0.9:
			selected += 1
		if position.x > 107.0:
			break
	var good: bool = car.position.x > 107.0 and absf(car.position.z - 65.625) < 2.9 		and (-car.basis.z).dot(Vector3.RIGHT) > 0.82 and selected > 650
	print("%s: real-car right turn through the procedural highway junction, (%.2f, %.2f)" % [
		"PASS" if good else "FAIL", car.position.x, car.position.z])
	quit(0 if good else 1)
