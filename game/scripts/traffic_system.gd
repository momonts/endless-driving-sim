extends Node3D

const Vehicle = preload("res://scripts/traffic_car.gd")
const World = preload("res://scripts/world_stream.gd")

var world: World
var model: Object
var actors: Dictionary = {}
var assets: Dictionary
var clock := 0.0
var logic := 1.0 / 30.0
var signal_clock := 0.0
var blocked := PackedInt32Array()
var density := 1.0
var wetness := 0.0
var darkness := 0.0
var view := 420.0

func begin(seed_number: int, road_world: World, amount: float) -> void:
	world = road_world
	density = amount
	model = ClassDB.instantiate("DrivingTraffic")
	model.configure(seed_number)
	assets = Vehicle.assets()

func update_for(delta: float, player: RigidBody3D, shift: Vector3) -> void:
	if shift != Vector3.ZERO:
		for actor: Vehicle in actors.values():
			actor.position -= shift
			actor.target -= shift
			actor.reset_physics_interpolation()
	clock += delta
	logic += delta
	signal_clock += delta
	if logic >= 1.0 / 30.0:
		var step := minf(logic, 0.1)
		logic = 0.0
		var settings := Vector4(density, wetness, darkness, view)
		var result: Dictionary = model.step(step, world.origin_x, world.origin_z, player.position,
			-player.basis.z, settings, player.linear_velocity.length(), blocked)
		blocked.clear()
		apply(result, player.position)
	if signal_clock >= 0.27:
		signal_clock = 0.0
		for tile in world.active.values():
			if tile.data.signals:
				tile.set_signal_phase(model.signal_phase(tile.data.x, tile.data.z))
	var blink := fmod(clock, 0.9) < 0.46
	for id: int in actors:
		var actor: Vehicle = actors[id]
		if actor.follow(delta, player.position, blink, darkness > 0.5) and not blocked.has(id):
			blocked.append(id)

func apply(packet: Dictionary, player: Vector3) -> void:
	var keep := {}
	var ids: PackedInt32Array = packet.ids
	var values: PackedFloat32Array = packet.poses
	for index in range(ids.size()):
		var slot := index * 8
		var id := ids[index]
		var pos := Vector3(values[slot], values[slot + 1], values[slot + 2])
		var yaw := values[slot + 3]
		if not actors.has(id):
			if pos.distance_squared_to(player) > pow(view + 135.0, 2) or world.tile_at(world.coordinate(pos)) == null:
				continue
			var fresh := Vehicle.new()
			fresh.position = pos
			fresh.rotation.y = yaw
			add_child(fresh)
			fresh.build(values[slot + 7], assets)
			actors[id] = fresh
		var actor: Vehicle = actors[id]
		keep[id] = true
		actor.target = pos
		actor.target_yaw = yaw
		actor.speed = values[slot + 4]
		actor.brake = values[slot + 5] > 0.5
		actor.turn = int(values[slot + 6])
	for id: int in actors.keys():
		if not keep.has(id):
			var body: Vehicle = actors[id]
			body.collision_layer = 0
			body.queue_free()
			actors.erase(id)
