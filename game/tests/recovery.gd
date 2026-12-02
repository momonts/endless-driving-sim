extends SceneTree

const Track = preload("res://scripts/track.gd")
const Car = preload("res://scripts/player_car.gd")
const Other = preload("res://scripts/traffic_car.gd")
const World = preload("res://scripts/world_stream.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sandbox := Track.new()
	root.add_child(sandbox)
	var barrier := StaticBody3D.new()
	barrier.position = Vector3(3, 0.76, -6)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6.0, 1.5, 1.0)
	collider.shape = shape
	barrier.add_child(collider)
	sandbox.add_child(barrier)
	var car := Car.new()
	car.position = Vector3(3, 0.65, 4.0)
	sandbox.add_child(car)
	for _i in range(160):
		await physics_frame
	car.controls = PackedFloat32Array([0, 0.87, 0, 0, 0, 127, 1, 1, 1])
	for _i in range(1040):
		await physics_frame
	var hit := car.position.z < -2.8 and car.position.z > -3.9 and car.linear_velocity.length() < 0.7
	sandbox.queue_free()
	await process_frame

	var world := World.new()
	root.add_child(world)
	var pose := world.begin(917, 3, 2, 0)
	var player := Car.new()
	player.transform = pose
	root.add_child(player)
	await physics_frame
	var first: Transform3D = world.recovery(player)
	var obstacle := Other.new()
	obstacle.transform = first
	root.add_child(obstacle)
	obstacle.build(0.2, Other.assets())
	obstacle.collision_layer = 4
	for _i in range(4):
		await physics_frame
	var alternate: Variant = world.recovery(player)
	var safe: bool = alternate is Transform3D and alternate.origin.distance_to(first.origin) >= 4.3
	if safe:
		player.request_recovery(alternate)
		for _i in range(120):
			await physics_frame
		safe = player.loaded_wheels == 4 and player.linear_velocity.length() < 0.2
	print("%s: solid barrier and occupied recovery avoidance" % ["PASS" if hit and safe else "FAIL"])
	quit(0 if hit and safe else 1)
