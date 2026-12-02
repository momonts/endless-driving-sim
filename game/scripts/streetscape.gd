extends RefCounted

const Shapes = preload("res://scripts/hatchback.gd")
const MASONRY := [Color("#e9d8bf"), Color("#d3aaa0"), Color("#c7d5d0"), Color("#e2c283"), Color("#a6b0b7")]
const SIDING := [Color("#eee5d5"), Color("#cfac8d"), Color("#b0cbca"), Color("#e8cf98"), Color("#af8581")]
const ROOFS := [Color("#8c5552"), Color("#646c70"), Color("#82675b"), Color("#546d68")]
const LEAVES := [Color("#6a8753"), Color("#577b50"), Color("#4a6e56"), Color("#8e975e")]
const FIELD := [Color("#aa9160"), Color("#b1a970"), Color("#78906a"), Color("#a6865e")]

static func palette(data: Dictionary, vegetation: int) -> Dictionary:
	var batches := {}
	var parcels: PackedFloat32Array = data.parcels
	for i in range(0, parcels.size(), 8):
		var kind := int(parcels[i])
		var at := Vector3(parcels[i + 1], parcels[i + 2], parcels[i + 3])
		var size := Vector3(parcels[i + 4], parcels[i + 5], parcels[i + 6])
		var tone := parcels[i + 7]
		match kind:
			0: city_building(batches, at, size, tone)
			1, 2: house(batches, at, size, tone, kind == 2)
			3, 4:
				if vegetation == 2 or (vegetation == 1 and tone < 0.58):
					tree(batches, at, size, tone, kind == 4)
			5: field(batches, at, size, tone)
	return batches

static func city_building(batches: Dictionary, at: Vector3, size: Vector3, tone: float) -> void:
	var facade := color_at(MASONRY, tone)
	block(batches, "solid", at + Vector3.UP * size.y * 0.5, size, facade)
	block(batches, "solid", at + Vector3.UP * (size.y + 0.28), Vector3(size.x + 0.3, 0.58, size.z + 0.3), facade.darkened(0.25))
	var glass := Color("#59757b")
	for row in range(mini(7, floori(size.y / 3.1))):
		var base := at + Vector3.UP * (2.5 + row * 3.0)
		for side in [-1.0, 1.0]:
			block(batches, "glass", base + Vector3(0, 0, side * (size.z * 0.5 + 0.015)), Vector3(size.x * 0.82, 0.92, 0.07), glass)
			block(batches, "glass", base + Vector3(side * (size.x * 0.5 + 0.015), 0, 0), Vector3(0.07, 0.92, size.z * 0.82), glass)
		if row % 3 == 0:
			block(batches, "solid", base - Vector3.UP * 0.62, Vector3(size.x + 0.09, 0.12, size.z + 0.09), facade.darkened(0.20))
	block(batches, "solid", at + Vector3(0, 0.16, 0), Vector3(size.x + 0.8, 0.37, size.z + 0.8), Color("#b9bcb0"))

static func house(batches: Dictionary, at: Vector3, size: Vector3, tone: float, barn: bool) -> void:
	var facade := Color("#a75e4d") if barn else color_at(SIDING, tone)
	var roof := color_at(ROOFS, tone)
	block(batches, "solid", at + Vector3.UP * (size.y * 0.50 - 0.10), size, facade)
	block(batches, "gable", at + Vector3.UP * (size.y + 0.75), Vector3(size.x + 0.55, 1.8, size.z + 0.55), roof)
	var front := at + Vector3(0, 0, size.z * 0.5 + 0.03)
	block(batches, "solid", front + Vector3.UP * 1.05, Vector3(1.75 if barn else 1.0, 2.1, 0.10), Color("#615d57"))
	for side in [-1.0, 1.0]:
		block(batches, "glass", front + Vector3(size.x * 0.28 * side, size.y * 0.54, 0), Vector3(1.2, 0.86, 0.08), Color("#6a8790"))
	if not barn:
		block(batches, "solid", at + Vector3(size.x * 0.29, size.y + 1.4, -size.z * 0.25), Vector3(0.58, 2.0, 0.56), roof.darkened(0.12))

static func tree(batches: Dictionary, at: Vector3, size: Vector3, tone: float, conifer: bool) -> void:
	var leaves := color_at(LEAVES, tone)
	block(batches, "solid", at + Vector3.UP * size.y * 0.30, Vector3(0.25, size.y * 0.60, 0.27), Color("#635846"))
	if conifer:
		for layer in range(3):
			var width := 1.0 - layer * 0.20
			block(batches, "cone", at + Vector3.UP * size.y * (0.45 + layer * 0.19),
				Vector3(size.x * width, size.y * 0.46, size.z * width), leaves.lightened(layer * 0.10))
	else:
		block(batches, "crown", at + Vector3.UP * size.y * 0.65, Vector3(size.x, size.y * 0.80, size.z), leaves)
		block(batches, "crown", at + Vector3(size.x * 0.28, size.y * 0.58, 0.10),
			Vector3(size.x * 0.74, size.y * 0.57, size.z * 0.64), leaves.lightened(0.14))

static func field(batches: Dictionary, at: Vector3, size: Vector3, tone: float) -> void:
	for line in range(5):
		var stripe := at + Vector3(0, 0.055, (line - 2) * size.z * 0.19)
		block(batches, "solid", stripe, Vector3(size.x, 0.085, size.z * 0.15), color_at(FIELD, tone).darkened((line % 2) * 0.07))

static func color_at(colors: Array, tone: float) -> Color:
	return colors[clampi(floori(tone * colors.size()), 0, colors.size() - 1)]

static func block(batches: Dictionary, group: String, at: Vector3, size: Vector3, color: Color) -> void:
	if not batches.has(group):
		batches[group] = []
	batches[group].append([Transform3D(Basis.from_scale(size), at), color])

static func assets() -> Dictionary:
	var shared := Shapes.finish(Color.WHITE)
	shared.vertex_color_use_as_albedo = true
	var window := Shapes.finish(Color.WHITE, 0.48)
	window.vertex_color_use_as_albedo = true
	window.emission_enabled = true
	window.emission = Color("#bca080")
	window.emission_energy_multiplier = 0.04
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = shared
	var pane := BoxMesh.new()
	pane.size = Vector3.ONE
	pane.material = window
	var roof := PrismMesh.new()
	roof.size = Vector3.ONE
	roof.material = shared
	var cone := CylinderMesh.new()
	cone.top_radius = 0
	cone.bottom_radius = 0.5
	cone.height = 1
	cone.radial_segments = 5
	cone.rings = 0
	cone.material = shared
	var crown := SphereMesh.new()
	crown.radius = 0.5
	crown.height = 1
	crown.radial_segments = 6
	crown.rings = 3
	crown.material = shared
	return {"solid": box, "glass": pane, "gable": roof, "cone": cone, "crown": crown, "window_material": window}

static func instantiate(parent: Node3D, batches: Dictionary, shared: Dictionary) -> void:
	for key: String in batches:
		var entries: Array = batches[key]
		var shape := MultiMesh.new()
		shape.transform_format = MultiMesh.TRANSFORM_3D
		shape.use_colors = true
		shape.mesh = shared[key]
		shape.instance_count = entries.size()
		for i in range(entries.size()):
			shape.set_instance_transform(i, entries[i][0])
			shape.set_instance_color(i, entries[i][1])
		var group := MultiMeshInstance3D.new()
		group.multimesh = shape
		parent.add_child(group)

static func obstacles(body: StaticBody3D, parcels: PackedFloat32Array) -> void:
	for i in range(0, parcels.size(), 8):
		if parcels[i] >= 3.0:
			continue
		var size := Vector3(parcels[i + 4], parcels[i + 5], parcels[i + 6])
		var shape := BoxShape3D.new()
		shape.size = size
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3(parcels[i + 1], parcels[i + 2] + size.y * 0.5 - 0.14, parcels[i + 3])
		body.add_child(collider)
