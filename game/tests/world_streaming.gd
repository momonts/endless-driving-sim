extends SceneTree

const World = preload("res://scripts/world_stream.gd")
const Car = preload("res://scripts/player_car.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := World.new()
	root.add_child(stream)
	var spawn := stream.begin(19, 0, 2, 0)
	var car := Car.new()
	car.transform = spawn
	root.add_child(car)
	await physics_frame
	var initial: Dictionary = stream.tile_at(Vector2i.ZERO).data
	var ox := stream.origin_x
	var oz := stream.origin_z
	var good := true
	for _leg in range(7):
		for step in [-640.0, 640.0]:
			car.position = Vector3(step + 10.0, 6.0, step + 10.0)
			car.linear_velocity = Vector3(13, 0, 7)
			var global_before := car.position + Vector3(stream.origin_x * 128.0, 0, stream.origin_z * 128.0)
			var shift := stream.update_for(car)
			var global_after := car.position + Vector3(stream.origin_x * 128.0, 0, stream.origin_z * 128.0)
			good = good and shift.length() >= 610.0 and global_before.is_equal_approx(global_after)
			good = good and car.linear_velocity.is_equal_approx(Vector3(13, 0, 7))
			good = good and stream.safe and stream.retained.size() <= 40 and stream.requested.size() + stream.accepted.size() <= 18
			stream.work_frame()
			await process_frame
	var restore := Vector3((ox - stream.origin_x) * 128.0 + 20.0, 6.0, (oz - stream.origin_z) * 128.0 + 20.0)
	car.position = restore
	stream.update_for(car)
	var revisit: Dictionary = stream.tile_at(stream.coordinate(car.position)).data
	good = good and revisit.x == ox and revisit.z == oz and revisit.road == initial.road and revisit.parcels == initial.parcels
	stream.stop()
	good = good and stream.requested.is_empty() and stream.retained.is_empty()
	print("%s: streaming across %d signed rebases, stable revisit, bounded queues and clean cancellation" % [
		"PASS" if good else "FAIL", stream.rebases])
	quit(0 if good else 1)
