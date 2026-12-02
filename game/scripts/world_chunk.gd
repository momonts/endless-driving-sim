extends Node3D

const Streetscape = preload("res://scripts/streetscape.gd")
const Style = preload("res://scripts/hatchback.gd")

var data: Dictionary
var floor_shape: CollisionShape3D
var collision_body: StaticBody3D
var pavement: MeshInstance3D
var props: Node3D
var signals: Array[MeshInstance3D] = []
var defaults: Dictionary
var phase := -1

func build(chunk_data: Dictionary, materials: Dictionary, collide: bool, vegetation := 1) -> void:
	data = chunk_data
	defaults = materials
	mesh(data.ground, materials.ground[data.kind])
	pavement = mesh(data.road, materials.road)
	mesh(data.markings, materials.paint)
	build_props(vegetation)
	if collide:
		load_collision()

func build_props(vegetation: int) -> void:
	if props != null:
		props.hide()
		props.queue_free()
	signals.clear()
	phase = -1
	props = Node3D.new()
	add_child(props)
	Streetscape.instantiate(props, Streetscape.palette(data, vegetation), defaults.street)
	if data.signals:
		build_signals()
	if (int(data.x) + int(data.z)) % 4 == 0:
		build_limit_sign()

func load_collision() -> void:
	if floor_shape != null:
		floor_shape.disabled = false
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(data.ground)
	var body := StaticBody3D.new()
	collision_body = body
	body.collision_layer = 1
	body.collision_mask = 0
	floor_shape = CollisionShape3D.new()
	floor_shape.shape = shape
	body.add_child(floor_shape)
	Streetscape.obstacles(body, data.parcels)
	add_child(body)

func mesh(vertices: PackedVector3Array, material: Material) -> MeshInstance3D:
	if vertices.is_empty():
		return null
	var surface := ArrayMesh.new()
	var attributes := []
	attributes.resize(Mesh.ARRAY_MAX)
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(0, vertices.size(), 3):
		var normal := (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).normalized()
		normals[i] = normal
		normals[i + 1] = normal
		normals[i + 2] = normal
	attributes[Mesh.ARRAY_VERTEX] = vertices
	attributes[Mesh.ARRAY_NORMAL] = normals
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, attributes)
	surface.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = surface
	add_child(instance)
	return instance

func build_signals() -> void:
	var directions := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	var at := Vector3(64, 0, 64)
	# All four approaches use the same terrain datum, which is inside the pad.
	for point: Vector3 in data.ground:
		if is_equal_approx(point.x, 64.0) and is_equal_approx(point.z, 64.0):
			at.y = point.y
			break
	for direction in range(4):
		if data.arms[direction] < 0:
			signals.append(null)
			continue
		var forward: Vector3 = directions[direction]
		var sideways := Vector3(-forward.z, 0, forward.x)
		var pole_at := at + forward * (float(data.pad) + 1.7) - sideways * (5.4 if data.arms[direction] != 3 else 8.3)
		var pole := Node3D.new()
		pole.position = pole_at
		pole.rotation.y = atan2(forward.x, forward.z)
		props.add_child(pole)
		Style.box(pole, Vector3(0.16, 3.94, 0.16), Vector3(0, 1.97, 0), defaults.pole)
		Style.box(pole, Vector3(0.44, 0.83, 0.27), Vector3(0, 3.8, 0.12), defaults.pole)
		var led := Style.box(pole, Vector3(0.28, 0.22, 0.07), Vector3(0, 3.86, 0.29), defaults.red)
		signals.append(led)

func build_limit_sign() -> void:
	var dirs := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	var arms: PackedInt32Array = data.arms
	for index in range(4):
		if arms[index] < 0:
			continue
		var forward: Vector3 = dirs[index]
		var right := Vector3(-forward.z, 0.0, forward.x)
		var base := Vector3(64, 0, 64)
		for point: Vector3 in data.ground:
			if point.x == 64.0 and point.z == 64.0:
				base.y = point.y
				break
		var signpost := Node3D.new()
		signpost.position = base + forward * 27.0 + right * (8.9 if arms[index] == 3 else 5.75)
		signpost.rotation.y = atan2(-forward.x, -forward.z)
		props.add_child(signpost)
		Style.box(signpost, Vector3(0.055, 2.8, 0.055), Vector3(0.0, 0.65, 0.0), defaults.pole)
		Style.box(signpost, Vector3(0.70, 0.62, 0.058), Vector3(0, 1.92, 0), defaults.sign_white)
		var legends := Label3D.new()
		legends.text = ["50", "45", "65", "100"][arms[index]]
		legends.modulate = Color("#2f3937")
		legends.font_size = 42
		legends.outline_size = 0
		legends.pixel_size = 0.010
		legends.position = Vector3(0, 1.92, 0.039)
		signpost.add_child(legends)
		break

func set_signal_phase(value: int) -> void:
	if phase == value:
		return
	phase = value
	for index in range(signals.size()):
		var lamp := signals[index]
		if lamp != null:
			lamp.material_override = defaults.green if (value & (1 << (index % 2))) else defaults.red

static func lamp(color: Color) -> StandardMaterial3D:
	var material := Style.finish(color)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.8
	return material

static func materials() -> Dictionary:
	return {
		"ground": [Style.finish(Color("#7f8977")), Style.finish(Color("#6f825d")),
			Style.finish(Color("#657f58")), Style.finish(Color("#738567"))],
		"road": Style.finish(Color("#434b54")),
		"paint": Style.finish(Color("#d9cfad")),
		"street": Streetscape.assets(), "pole": Style.finish(Color("#383a38")),
		"sign_white": Style.finish(Color("#dcddca")),
		"red": lamp(Color("#ea4e43")), "green": lamp(Color("#77c875")),
	}
