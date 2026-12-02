extends Node3D

const Shapes = preload("res://scripts/hatchback.gd")
const POSITIONS := [Vector3(0.045, 0.835, -0.56), Vector3(-0.925, 0.54, -1.13), Vector3(0.925, 0.54, -1.13)]
const FEEDS := [Vector3(0, 0.65, 2.02), Vector3(-0.94, 0.515, -0.85), Vector3(0.94, 0.515, -0.85)]
const DIRECTIONS := [Vector3(0, -0.02, 1), Vector3(-0.46, -0.09, 1), Vector3(0.46, -0.09, 1)]
const SIZES := [Vector2(0.297, 0.077), Vector2(0.195, 0.103), Vector2(0.195, 0.103)]

var screens: Array[MeshInstance3D] = []
var targets: Array[SubViewport] = []
var cameras: Array[Camera3D] = []
var cases: Array[Node3D] = []
var enabled := [true, true, true]
var quality := 1
var refresh := 0.0

func build(options: Dictionary) -> void:
	quality = int(options.get("mirror_quality", 1))
	enabled = options.get("mirrors", [true, true, true]).duplicate()
	var frame := Shapes.finish(Color("#292d31"))
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, cull_disabled; uniform sampler2D feed : source_color; void fragment() { ALBEDO = texture(feed, vec2(1.0 - UV.x, UV.y)).rgb; }"
	for index in range(3):
		var housing := Node3D.new()
		housing.position = POSITIONS[index]
		housing.rotation.y = 0.0 if index == 0 else (-0.16 if index == 1 else 0.16)
		add_child(housing)
		cases.append(housing)
		var face: Vector2 = SIZES[index]
		Shapes.box(housing, Vector3(face.x + 0.021, face.y + 0.021, 0.024), Vector3.ZERO, frame, 2)
		var surface := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = face
		surface.mesh = quad
		surface.layers = 2
		surface.position.z = 0.014
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		housing.add_child(surface)
		screens.append(surface)

		var viewport := SubViewport.new()
		viewport.world_3d = get_world_3d()
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		viewport.disable_3d = DisplayServer.get_name() == "headless"
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		add_child(viewport)
		targets.append(viewport)
		var mirror_camera := Camera3D.new()
		mirror_camera.cull_mask = 1
		mirror_camera.fov = 34.0 if index == 0 else 43.0
		mirror_camera.far = 155.0
		mirror_camera.near = 0.075
		viewport.add_child(mirror_camera)
		mirror_camera.current = true
		cameras.append(mirror_camera)
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("feed", viewport.get_texture())
		surface.material_override = material
	configure(options)

func configure(options: Dictionary) -> void:
	quality = int(options.get("mirror_quality", 1))
	enabled = options.get("mirrors", [true, true, true]).duplicate()
	var high := quality == 2
	for index in range(targets.size()):
		targets[index].size = (Vector2i(256, 76) if high else Vector2i(192, 58)) if index == 0 			else (Vector2i(192, 100) if high else Vector2i(128, 68))
		targets[index].render_target_update_mode = SubViewport.UPDATE_DISABLED

func update_feeds(pose: Transform3D, delta: float, cockpit: bool) -> void:
	refresh += delta
	var shoot := refresh >= (1.0 / 15.0 if quality == 2 else 1.0 / 10.0)
	if shoot:
		refresh = 0.0
	for index in range(targets.size()):
		var active: bool = quality > 0 and enabled[index] and cockpit
		cases[index].visible = active
		if not active:
			targets[index].render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif shoot:
			var forward: Vector3 = pose.basis * DIRECTIONS[index]
			cameras[index].global_transform = Transform3D(Basis.looking_at(forward, pose.basis.y), pose * FEEDS[index])
			if not targets[index].disable_3d:
				targets[index].render_target_update_mode = SubViewport.UPDATE_ONCE


func _exit_tree() -> void:
	for screen in screens:
		if is_instance_valid(screen):
			screen.material_override = null
	for target in targets:
		if is_instance_valid(target):
			target.render_target_update_mode = SubViewport.UPDATE_DISABLED
			target.world_3d = null
