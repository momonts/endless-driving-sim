extends RigidBody3D

const DriveInput = preload("res://scripts/drive_input.gd")
const Lamps = preload("res://scripts/player_lamps.gd")
const Hatchback = preload("res://scripts/hatchback.gd")

const GROUND_MASK := 1
const BODY_LAYER := 2

var simulation: Object
var rig: Dictionary
var controls := DriveInput.parking()
var heading_speed := 0.0
var rpm := 860.0
var gear := 1
var slip := PackedFloat32Array([0, 0, 0, 0])
var loaded_wheels := 0
var wetness := 0.0
var steering_torque := 0.0
var force_command := 0.0
var recovery: Variant
var surface_sampler: Callable
var wheel_nodes: Array[Node3D] = []
var wheel_angle := PackedFloat32Array([0, 0, 0, 0])
var wheel_draw: Array[Vector3] = []
var queries: Array[PhysicsRayQueryParameters3D] = []
var contacts := PackedFloat32Array()
var cabin: Node3D
var external: Node3D
var headlights: Array[SpotLight3D] = []
var car_lamps: Lamps
var beams := false

func _ready() -> void:
	simulation = ClassDB.instantiate("DrivingCar")
	rig = simulation.rig()
	mass = rig.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = rig.center
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.02
	angular_damp = 0.12
	can_sleep = false
	continuous_cd = true
	collision_layer = BODY_LAYER
	collision_mask = 1 | 4
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = 0.36
	physics_material.bounce = 0.04
	physics_material_override = physics_material
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.66, 0.61, 3.94)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.045
	add_child(collider)
	external = Hatchback.shell(self, Color("#e5a054"), true)
	var mounts: PackedVector3Array = rig.mounts
	for mount in mounts:
		var wheel := Hatchback.wheel(external, signf(mount.x), rig.radius)
		wheel.position = mount - Vector3.UP * float(rig.rest)
		wheel_nodes.append(wheel)
		wheel_draw.append(wheel.position)
		var query := PhysicsRayQueryParameters3D.new()
		query.collision_mask = GROUND_MASK
		query.exclude = [get_rid()]
		queries.append(query)
	set_visual_layer(external, 2)
	car_lamps = Lamps.new()
	add_child(car_lamps)
	car_lamps.build()
	contacts.resize(24)
	for side in [-1.0, 1.0]:
		var light := SpotLight3D.new()
		light.position = Vector3(side * 0.56, 0.15, -2.10)
		light.rotation_degrees = Vector3(-3.6, side * -1.4, 0.0)
		light.spot_range = 75.0
		light.spot_attenuation = 0.89
		light.spot_angle = 25.0
		light.light_energy = 5.15
		light.light_color = Color("#fff0d3")
		light.visible = false
		add_child(light)
		headlights.append(light)

func set_visual_layer(node: Node, layers: int) -> void:
	if node is GeometryInstance3D:
		node.layers = layers
	for child in node.get_children():
		set_visual_layer(child, layers)

func set_headlights(enabled: bool) -> void:
	beams = enabled
	for light in headlights:
		light.visible = enabled

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if simulation == null:
		return
	if recovery != null:
		state.transform = recovery
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		recovery = null
		simulation.reset()
		heading_speed = 0.0
		gear = 1
		reset_physics_interpolation()

	var chassis := state.transform
	var forward := -chassis.basis.z
	var up := chassis.basis.y
	heading_speed = state.linear_velocity.dot(forward)
	var angles: Vector2 = simulation.steer_angles(controls[0], heading_speed)
	var mounts: PackedVector3Array = rig.mounts
	var space := state.get_space_state()
	var center := chassis * center_of_mass
	var frame: Array[Vector3] = []
	loaded_wheels = 0
	for i in range(4):
		var angle := angles[i] if i < 2 else 0.0
		var mount := chassis * mounts[i]
		var query := queries[i]
		query.from = mount + up * 0.06
		query.to = mount - up * float(rig.ray)
		var hit := space.intersect_ray(query)
		var slot := i * 6
		contacts[slot] = 0.0
		wheel_draw[i] = mounts[i] - Vector3.UP * (float(rig.ray) - float(rig.radius))
		if hit.is_empty() or hit.normal.dot(up) < 0.38:
			frame.append_array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
			continue
		var normal: Vector3 = hit.normal
		var point: Vector3 = hit.position
		var wheel_forward := forward.rotated(up, -angle).slide(normal).normalized()
		var right := wheel_forward.cross(normal).normalized()
		var velocity := state.linear_velocity + state.angular_velocity.cross(point - center)
		var length := (mount - point).dot(up) - float(rig.radius)
		var surface: Object = hit.collider
		var grip := float(surface.get_meta("grip", 1.0)) if is_instance_valid(surface) else 1.0
		if surface_sampler.is_valid():
			grip = float(surface_sampler.call(point))
		contacts[slot] = 1.0
		contacts[slot + 1] = length
		contacts[slot + 2] = velocity.dot(normal)
		contacts[slot + 3] = velocity.dot(wheel_forward)
		contacts[slot + 4] = velocity.dot(right)
		contacts[slot + 5] = grip * (1.0 - wetness * (0.35 if grip < 0.9 else 0.27))
		wheel_draw[i] = mounts[i] - Vector3.UP * clampf(length, 0.10, float(rig.ray) - float(rig.radius))
		frame.append_array([point - chassis.origin, normal, wheel_forward, right])
		loaded_wheels += 1

	var output: PackedFloat32Array = simulation.step(state.step, heading_speed, controls, contacts)
	if output.size() != 25:
		return
	steering_torque = output[23]
	force_command = output[24]
	rpm = output[0]
	gear = int(output[1])
	var air_velocity := state.linear_velocity.slide(up)
	var drag := forward * output[2] + air_velocity.slide(forward) * air_velocity.length() * 0.5
	state.apply_central_force(-drag)
	for i in range(4):
		var slot := 3 + i * 5
		if contacts[i * 6] > 0.0:
			var axes := i * 4
			var force := frame[axes + 1] * output[slot] + frame[axes + 2] * output[slot + 1] + frame[axes + 3] * output[slot + 2]
			state.apply_force(force, frame[axes])
		wheel_angle[i] = fposmod(wheel_angle[i] - output[slot + 3] * state.step, TAU)
		slip[i] = output[slot + 4]
		wheel_nodes[i].position = wheel_draw[i]
		wheel_nodes[i].rotation = Vector3(wheel_angle[i], -angles[i] if i < 2 else 0.0, 0.0)

func request_recovery(pose: Transform3D) -> void:
	controls = DriveInput.parking()
	force_command = 0.0
	recovery = pose
