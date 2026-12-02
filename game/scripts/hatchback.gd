extends RefCounted

static func finish(color: Color, roughness: float = 0.82) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

static func box(parent: Node3D, size: Vector3, at: Vector3, material: Material, layers: int = 1) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = at
	instance.layers = layers
	parent.add_child(instance)
	return instance

static func shell(parent: Node3D, paint: Color, player_glass := false) -> Node3D:
	var model := Node3D.new()
	parent.add_child(model)
	var trim := finish(Color("#252b33"))
	var body := finish(paint, 0.54)
	var glass := finish(Color("#334c57"), 0.34)
	if player_glass:
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color = Color(0.33, 0.45, 0.48, 0.24)
	var metal := finish(Color("#a4b1b1"))
	loft(model, [
		Vector4(-2.04, 0.72, -0.29, 0.14), Vector4(-1.84, 0.88, -0.31, 0.29),
		Vector4(-0.96, 0.88, -0.31, 0.36), Vector4(0.95, 0.89, -0.31, 0.36),
		Vector4(1.80, 0.86, -0.31, 0.31), Vector4(2.01, 0.74, -0.25, 0.18),
	], body)
	loft(model, [
		Vector4(-0.99, 0.78, 0.34, 0.39), Vector4(-0.43, 0.69, 0.34, 0.86),
		Vector4(1.16, 0.69, 0.34, 0.89), Vector4(1.66, 0.74, 0.30, 0.47),
	], glass)
	var roof := box(model, Vector3(1.37, 0.07, 1.70), Vector3(0, 0.88, 0.39), body)
	roof.rotation.x = -0.016
	box(model, Vector3(1.47, 0.115, 0.14), Vector3(0, -0.20, -2.00), trim)
	box(model, Vector3(1.50, 0.12, 0.14), Vector3(0, -0.18, 1.98), trim)
	box(model, Vector3(0.43, 0.12, 0.03), Vector3(0, 0.02, 2.02), metal)
	box(model, Vector3(0.54, 0.10, 0.036), Vector3(0, 0.04, -2.03), trim)
	for side in [-1.0, 1.0]:
		box(model, Vector3(0.31, 0.12, 0.08), Vector3(side * 0.55, 0.12, -2.01), finish(Color("#e6efe5")))
		box(model, Vector3(0.32, 0.14, 0.08), Vector3(side * 0.58, 0.12, 1.98), finish(Color("#b93939")))
		box(model, Vector3(0.035, 0.48, 0.09), Vector3(side * 0.71, 0.62, 0.25), trim)
		box(model, Vector3(0.043, 0.032, 0.17), Vector3(side * 0.887, 0.22, 0.39), trim)
	return model

static func loft(parent: Node3D, sections: Array, material: Material) -> void:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(sections.size() - 1):
		var a := section(sections[i])
		var b := section(sections[i + 1])
		for side in range(4):
			var next := (side + 1) % 4
			for point in [a[side], b[next], a[next], a[side], b[side], b[next]]:
				builder.add_vertex(point)
	var first := section(sections.front())
	var last := section(sections.back())
	for point in [first[0], first[1], first[2], first[0], first[2], first[3],
		last[0], last[2], last[1], last[0], last[3], last[2]]:
		builder.add_vertex(point)
	builder.generate_normals()
	builder.set_material(material)
	var instance := MeshInstance3D.new()
	instance.mesh = builder.commit()
	parent.add_child(instance)

static func section(data: Vector4) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-data.y, data.z, data.x), Vector3(data.y, data.z, data.x),
		Vector3(data.y, data.w, data.x), Vector3(-data.y, data.w, data.x)])

static func wheel(parent: Node3D, side: float, radius: float) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	var tire := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.19
	mesh.radial_segments = 16
	mesh.rings = 0
	mesh.material = finish(Color("#20282c"))
	tire.mesh = mesh
	tire.rotation.z = PI / 2
	pivot.add_child(tire)
	var rim := MeshInstance3D.new()
	var hub := CylinderMesh.new()
	hub.top_radius = radius * 0.62
	hub.bottom_radius = radius * 0.62
	hub.height = 0.025
	hub.radial_segments = 10
	hub.rings = 0
	hub.material = finish(Color("#79858a"))
	rim.mesh = hub
	rim.rotation.z = PI / 2
	rim.position.x = side * 0.103
	pivot.add_child(rim)
	return pivot
