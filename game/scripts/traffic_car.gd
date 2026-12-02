extends CharacterBody3D

const Shapes = preload("res://scripts/hatchback.gd")
const PAINT := [Color("#b9c5cc"), Color("#c9a979"), Color("#728e8d"), Color("#956e77"),
	Color("#7f91a4"), Color("#bab4a6"), Color("#6c746b")]

var target: Vector3
var target_yaw := 0.0
var speed := 0.0
var brake := false
var turn := 0
var lights: Array[MeshInstance3D] = []
var light_materials: Dictionary
var shape: CollisionShape3D
var last_lights := -1

func build(tone: float, shared: Dictionary) -> void:
	light_materials = shared
	collision_layer = 0
	collision_mask = 2
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var hitbox := BoxShape3D.new()
	hitbox.size = Vector3(1.70, 1.34, 3.86)
	shape = CollisionShape3D.new()
	shape.position.y = 0.13
	shape.shape = hitbox
	add_child(shape)
	var color: Color = PAINT[clampi(floori(tone * PAINT.size()), 0, PAINT.size() - 1)]
	var main: StandardMaterial3D = shared.palettes[color] if shared.palettes.has(color) else Shapes.finish(color)
	shared.palettes[color] = main
	var shell := MeshInstance3D.new()
	shell.mesh = shared.shell
	shell.material_override = main
	add_child(shell)
	var glass := MeshInstance3D.new()
	glass.mesh = shared.glass
	add_child(glass)
	for left in [-1.0, 1.0]:
		for axle in [-1.25, 1.25]:
			var tire := MeshInstance3D.new()
			tire.mesh = shared.tire
			tire.visibility_range_end = 150.0
			tire.rotation.z = PI * 0.5
			tire.position = Vector3(left * 0.76, -0.29, axle)
			add_child(tire)
		lights.append(Shapes.box(self, Vector3(0.27, 0.14, 0.08), Vector3(left * 0.58, 0.13, 1.92), shared.tail))
		lights.append(Shapes.box(self, Vector3(0.27, 0.115, 0.08), Vector3(left * 0.57, 0.11, -1.97), shared.front))

func follow(delta: float, player: Vector3, blink: bool, night: bool) -> bool:
	var nearby := global_position.distance_squared_to(player) < 92.0 * 92.0
	var distance := global_position.distance_to(target)
	var maximum := maxf(3.0, speed + 4.5) * delta
	var next := global_position.move_toward(target, maximum)
	var change := next - global_position
	var blocked := false
	collision_layer = 4 if nearby else 0
	if nearby:
		blocked = move_and_collide(change, false, 0.012) != null
	else:
		global_position = next
	if not blocked or distance < 0.12:
		rotation.y = rotate_toward(rotation.y, target_yaw, delta * 3.1)
	var code := int(brake) + 2 * int(night) + 4 * int(blink) + 8 * (turn + 1)
	if code != last_lights:
		last_lights = code
		for side in range(2):
			var flashes := blink and ((turn < 0 and side == 0) or (turn > 0 and side == 1))
			lights[side * 2].material_override = light_materials.turn if flashes else (light_materials.brake if brake else light_materials.tail)
			lights[side * 2 + 1].material_override = light_materials.turn if flashes else (light_materials.low if night else light_materials.front)
	return blocked and distance > 0.16

static func assets() -> Dictionary:
	var shell := loft_mesh([
		Vector4(-1.97, 0.71, -0.30, 0.16), Vector4(-1.58, 0.86, -0.31, 0.27),
		Vector4(1.65, 0.86, -0.31, 0.29), Vector4(1.95, 0.75, -0.22, 0.16),
	], Shapes.finish(Color.WHITE))
	var glass := loft_mesh([
		Vector4(-1.08, 0.75, 0.28, 0.35), Vector4(-0.41, 0.66, 0.28, 0.79),
		Vector4(1.03, 0.66, 0.28, 0.81), Vector4(1.65, 0.73, 0.23, 0.39),
	], Shapes.finish(Color("#354851"), 0.38))
	var tire := CylinderMesh.new()
	tire.top_radius = 0.29
	tire.bottom_radius = 0.29
	tire.height = 0.175
	tire.radial_segments = 10
	tire.rings = 0
	tire.material = Shapes.finish(Color("#263137"))
	return {"shell": shell, "glass": glass, "tire": tire, "palettes": {}, "tail": lit(Color("#a34a43"), 0.1),
		"brake": lit(Color("#f04b48"), 1.6), "turn": lit(Color("#ffb449"), 1.6),
		"front": lit(Color("#dedcd0"), 0.08), "low": lit(Color("#f9e7c4"), 1.3)}

static func loft_mesh(sections: Array, material: Material) -> Mesh:
	var template := Node3D.new()
	Shapes.loft(template, sections, material)
	var result: Mesh = template.get_child(0).mesh
	template.free()
	return result

static func lit(color: Color, energy: float) -> StandardMaterial3D:
	var material := Shapes.finish(color)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material
