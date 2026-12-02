extends RefCounted

# This driver is used only by validation fixtures. The player never receives test controls.
static func northbound(session: Node, target_speed := 24.0) -> PackedFloat32Array:
	var car: RigidBody3D = session.car
	var world: Node3D = session.world
	var cell: Vector2i = world.coordinate(car.position)
	var tile: Vector3 = car.position - Vector3(cell.x * 128.0, 0, cell.y * 128.0)
	var look := 7.0 + absf(car.heading_speed) * 0.75
	var aim: Vector3 = world.network.lane_ahead(world.origin_x + cell.x, world.origin_z + cell.y, tile, 0, look)
	var forward := (car.basis.inverse() * (aim - tile)).normalized()
	var steer := clampf(atan2(forward.x, -forward.z) * 1.65, -0.64, 0.64)
	var throttle := clampf((target_speed - car.heading_speed) * 0.16, 0.17, 0.96)
	var brake := clampf((car.heading_speed - target_speed - 1.0) * 0.17, 0.0, 0.35)
	return PackedFloat32Array([steer, throttle if brake < 0.01 else 0.0, brake, 0, 0, 127, 1, 1, 1])
