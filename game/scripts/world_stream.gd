extends Node3D

const Tile = preload("res://scripts/world_chunk.gd")
const CHUNK := 128.0
const REBASE_DISTANCE := 600.0
const COLLISION_RADIUS := 2
const CACHE_LIMIT := 40
const QUEUE_LIMIT := 18
const FRAME_BUDGET_USEC := 2300

var network: Object
var seed_value := 0
var origin_x := 0
var origin_z := 0
var materials: Dictionary
var active: Dictionary = {}
var retained: Dictionary = {}
var requested: Dictionary = {}
var accepted: Dictionary = {}
var retention_order: Array[String] = []
var desired: Array[Vector2i] = []
var center := Vector2i.ZERO
var visibility_radius := 3
var vegetation := 1
var rebases := 0
var urgent_chunks := 0
var in_world := false
var safe := true

func begin(seed_number: int, start_kind: int, radius: int = 3, plants: int = 1) -> Transform3D:
	network = ClassDB.instantiate("DrivingWorld")
	network.configure(seed_number)
	seed_value = seed_number
	materials = Tile.materials()
	visibility_radius = clampi(radius, 2, 5)
	vegetation = clampi(plants, 0, 2)
	var start: Dictionary = network.spawn_for(0, 0, start_kind)
	if start.is_empty():
		safe = false
		return Transform3D.IDENTITY
	origin_x = start.x
	origin_z = start.z
	in_world = true
	network.start_stream()
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			urgent(Vector2i(dx, dz))
	urgent_chunks = 0
	_refresh_wanted(Vector3.ZERO)
	enqueue()
	return Transform3D(Basis(Vector3.UP, start.yaw), start.position + Vector3.UP * 0.65)

func configure_graphics(radius: int, plants: int) -> void:
	if vegetation != plants:
		vegetation = plants
		for tile: Tile in active.values():
			tile.build_props(vegetation)
	if visibility_radius != radius:
		visibility_radius = radius
		_refresh_wanted(Vector3.ZERO)
		_trim_tiles()
		enqueue()

func coordinate(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))

func local_offset(x: int, z: int) -> Vector3:
	return Vector3((x - origin_x) * CHUNK, 0, (z - origin_z) * CHUNK)

func key(x: int, z: int) -> String:
	return "%d/%d" % [x, z]

func tile_at(offset: Vector2i) -> Tile:
	return active.get(key(origin_x + offset.x, origin_z + offset.y))

func grip_at(at: Vector3) -> float:
	var cell := coordinate(at)
	var local := at - Vector3(cell.x * CHUNK, 0, cell.y * CHUNK)
	return network.grip_at(origin_x + cell.x, origin_z + cell.y, local)

func collision_ready(offset: Vector2i) -> bool:
	var tile := tile_at(offset)
	return tile != null and tile.collision_body != null and tile.collision_body.collision_layer == 1

func update_for(player: RigidBody3D) -> Vector3:
	var shift := Vector3.ZERO
	var current := coordinate(player.position)
	if maxf(absf(player.position.x), absf(player.position.z)) >= REBASE_DISTANCE:
		shift = Vector3(current.x * CHUNK, 0, current.y * CHUNK)
		origin_x += current.x
		origin_z += current.y
		rebases += 1
		var pose := player.transform
		pose.origin -= shift
		PhysicsServer3D.body_set_state(player.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, pose)
		player.transform = pose
		player.reset_physics_interpolation()
		for tile: Tile in active.values():
			tile.position = local_offset(tile.data.x, tile.data.z)
			tile.reset_physics_interpolation()
		center -= current
		current = coordinate(player.position)
	var motion := player.linear_velocity
	if current != center or shift != Vector3.ZERO:
		center = current
		_refresh_wanted(motion)
		_trim_tiles()
	var ahead := coordinate(player.position + motion * 0.42)
	if not collision_ready(current):
		urgent(current)
	if ahead != current and not collision_ready(ahead):
		urgent(ahead)
	safe = collision_ready(current)
	return shift

func _refresh_wanted(velocity: Vector3) -> void:
	desired.clear()
	var radius := visibility_radius
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			desired.append(center + Vector2i(dx, dz))
	if velocity.length() > 19.0:
		var unit := velocity.normalized()
		var nose := center + Vector2i(roundi(unit.x * (radius + 1)), roundi(unit.z * (radius + 1)))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var extra := nose + Vector2i(dx, dz)
				if not desired.has(extra):
					desired.append(extra)
	desired.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var aa := a - center
		var bb := b - center
		return aa.length_squared() - (aa.x * velocity.x + aa.y * velocity.z) * 0.035 < 			bb.length_squared() - (bb.x * velocity.x + bb.y * velocity.z) * 0.035)

func _process(_delta: float) -> void:
	if in_world:
		work_frame()

func work_frame() -> void:
	var started := Time.get_ticks_usec()
	for _i in range(QUEUE_LIMIT):
		var result: Dictionary = network.take_chunk()
		if result.is_empty():
			break
		var identifier := key(result.x, result.z)
		requested.erase(identifier)
		if active.has(identifier):
			continue
		if _wanted(result.x, result.z):
			accepted[identifier] = result
		else:
			remember(result)
	var built := 0
	for offset: Vector2i in desired:
		var identifier := key(origin_x + offset.x, origin_z + offset.y)
		if active.has(identifier):
			var tile: Tile = active[identifier]
			var collide := distance(offset) <= COLLISION_RADIUS
			if collide and tile.floor_shape == null:
				tile.load_collision()
			elif tile.collision_body != null:
				tile.collision_body.collision_layer = (1 if collide else 0)
			continue
		var data: Dictionary = accepted.get(identifier, retained.get(identifier, {}))
		if not data.is_empty() and built < 2 and (built == 0 or Time.get_ticks_usec() - started < FRAME_BUDGET_USEC):
			accepted.erase(identifier)
			retained.erase(identifier)
			retention_order.erase(identifier)
			activate(data, distance(offset) <= COLLISION_RADIUS)
			built += 1
	enqueue()

func distance(cell: Vector2i) -> int:
	var delta := cell - center
	return maxi(absi(delta.x), absi(delta.y))

func enqueue() -> void:
	for offset: Vector2i in desired:
		if requested.size() + accepted.size() >= QUEUE_LIMIT:
			break
		var x := origin_x + offset.x
		var z := origin_z + offset.y
		var identifier := key(x, z)
		if active.has(identifier) or requested.has(identifier) or retained.has(identifier) or accepted.has(identifier):
			continue
		if network.queue_chunk(x, z):
			requested[identifier] = true

func activate(data: Dictionary, collide: bool) -> Tile:
	var tile := Tile.new()
	tile.position = local_offset(data.x, data.z)
	add_child(tile)
	tile.build(data, materials, collide, vegetation)
	active[key(data.x, data.z)] = tile
	return tile

func urgent(offset: Vector2i) -> void:
	var previous := tile_at(offset)
	if previous != null:
		previous.load_collision()
		previous.collision_body.collision_layer = 1
		return
	var x := origin_x + offset.x
	var z := origin_z + offset.y
	var identifier := key(x, z)
	var data: Dictionary = accepted.get(identifier, retained.get(identifier, {}))
	accepted.erase(identifier)
	retained.erase(identifier)
	retention_order.erase(identifier)
	if data.is_empty():
		data = network.build_chunk(x, z)
	urgent_chunks += 1
	activate(data, true)

func _wanted(x: int, z: int) -> bool:
	return desired.has(Vector2i(x - origin_x, z - origin_z))

func _trim_tiles() -> void:
	for identifier: String in active.keys():
		var tile: Tile = active[identifier]
		if not _wanted(tile.data.x, tile.data.z):
			active.erase(identifier)
			if tile.collision_body != null:
				tile.collision_body.collision_layer = 0
			remember(tile.data)
			tile.queue_free()
	for identifier: String in accepted.keys():
		var data: Dictionary = accepted[identifier]
		if not _wanted(data.x, data.z):
			accepted.erase(identifier)
			remember(data)

func remember(data: Dictionary) -> void:
	var identifier := key(data.x, data.z)
	retained[identifier] = data
	retention_order.erase(identifier)
	retention_order.append(identifier)
	while retention_order.size() > CACHE_LIMIT:
		retained.erase(retention_order.pop_front())

func recovery(player: RigidBody3D) -> Variant:
	var cell := coordinate(player.position)
	var candidates := [cell, cell + Vector2i(0, -1), cell + Vector2i(1, 0), cell + Vector2i(0, 1), cell + Vector2i(-1, 0)]
	var space := player.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(1.82, 1.25, 4.30)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 1 | 4
	query.exclude = [player.get_rid()]
	for candidate: Vector2i in candidates:
		var start: Dictionary = network.spawn_for(origin_x + candidate.x, origin_z + candidate.y, -1)
		if start.is_empty():
			continue
		var offset := Vector2i(start.x - origin_x, start.z - origin_z)
		urgent(offset)
		var basis := Basis(Vector3.UP, start.yaw)
		for extra in [0.0, 5.0, -5.0, 9.0, -9.0]:
			var local: Vector3 = start.position - basis.z * extra
			local.y = network.height_at(start.x, start.z, local)
			var at := local_offset(start.x, start.z) + local + Vector3.UP * 0.67
			query.transform = Transform3D(basis, at + Vector3.UP * 0.17)
			if space.intersect_shape(query, 1).is_empty():
				return Transform3D(basis, at)
	return null

func stop() -> void:
	in_world = false
	if network != null:
		network.cancel_stream()
	requested.clear()
	accepted.clear()
	retained.clear()
	retention_order.clear()

func _exit_tree() -> void:
	stop()
