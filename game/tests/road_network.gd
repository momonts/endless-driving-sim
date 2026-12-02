extends SceneTree

const Tile = preload("res://scripts/world_chunk.gd")
const Car = preload("res://scripts/player_car.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var area := Node3D.new()
	root.add_child(area)
	var network: Object = ClassDB.instantiate("DrivingWorld")
	network.configure(917)
	var materials := Tile.materials()
	for z in range(-2, 2):
		for x in range(-1, 2):
			var tile := Tile.new()
			tile.position = Vector3(x * 128, 0, z * 128)
			area.add_child(tile)
			tile.build(network.build_chunk(x, z), materials, true)
	var start: Dictionary = network.spawn_for(0, 0, -1)
	var car := Car.new()
	car.position = start.position + Vector3.UP * 0.65
	car.rotation.y = start.yaw
	area.add_child(car)
	for _i in range(164):
		await physics_frame
	var grounded: bool = car.loaded_wheels == 4
	# Traverse the seam between z = 0 and z = -1 on the northbound road.
	car.controls = PackedFloat32Array([0, 0.60, 0, 0, 0, 127, 1, 1, 1])
	for _i in range(1090):
		await physics_frame
	var crosses := car.position.z < -4.0 and car.loaded_wheels == 4
	print("%s: procedural road collision across a chunk edge (z %.2f, y %.2f)" % [
		"PASS" if crosses and grounded else "FAIL", car.position.z, car.position.y])
	quit(0 if crosses and grounded else 1)
