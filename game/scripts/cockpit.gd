extends Node3D

const Shapes = preload("res://scripts/hatchback.gd")
const Mirrors = preload("res://scripts/mirrors.gd")

var wheel: Node3D
var wiper_left: Node3D
var wiper_right: Node3D
var mirror_bank: Mirrors
var speed_text: Label3D
var rpm_text: Label3D
var shift_text: Label3D
var status_text: Label3D
var rain_film: ShaderMaterial
var wiper_position := 0.0

func build(options: Dictionary) -> void:
	var charcoal := Shapes.finish(Color("#272e31"))
	var woven := Shapes.finish(Color("#3e4747"))
	var oak := Shapes.finish(Color("#a07854"))
	var metal := Shapes.finish(Color("#9da6a3"), 0.42)
	var luma := Shapes.finish(Color("#f2a755"))
	Shapes.box(self, Vector3(1.52, 0.16, 0.46), Vector3(0, 0.40, -0.64), charcoal, 2)
	Shapes.box(self, Vector3(1.56, 0.12, 2.10), Vector3(0.0, -0.23, 0.25), charcoal, 2)
	var hood := Shapes.box(self, Vector3(1.47, 0.09, 1.12), Vector3(0, 0.277, -1.49), Shapes.finish(Color("#d8a162")), 2)
	hood.rotation.x = -0.09
	Shapes.box(self, Vector3(1.48, 0.065, 0.13), Vector3(0, 0.432, -0.398), oak, 2)
	Shapes.box(self, Vector3(1.52, 0.16, 0.062), Vector3(0, 0.28, -0.41), woven, 2)
	Shapes.box(self, Vector3(0.29, 0.43, 1.17), Vector3(0.015, 0.03, 0.08), charcoal, 2)
	Shapes.box(self, Vector3(0.20, 0.018, 0.27), Vector3(0.015, 0.255, 0.18), metal, 2)
	for side in [-1.0, 1.0]:
		var pillar := Shapes.box(self, Vector3(0.045, 0.53, 0.049), Vector3(side * 0.734, 0.632, -0.731), charcoal, 2)
		pillar.rotation.x = 0.71
		Shapes.box(self, Vector3(0.15, 0.29, 1.78), Vector3(side * 0.75, 0.087, 0.47), woven, 2)
		seat(side, woven, charcoal)
		for slot in range(4):
			Shapes.box(self, Vector3(0.128, 0.011, 0.026), Vector3(side * 0.55, 0.42 + slot * 0.015, -0.395), charcoal, 2)
	Shapes.box(self, Vector3(0.47, 0.155, 0.088), Vector3(-0.33, 0.573, -0.533), charcoal, 2)
	Shapes.box(self, Vector3(0.405, 0.122, 0.024), Vector3(-0.33, 0.583, -0.481), Shapes.finish(Color("#1c2727")), 2)
	speed_text = display("000", Vector3(-0.355, 0.602, -0.466), 0.00145, Color("#efddac"), 48)
	rpm_text = display("850 rpm", Vector3(-0.035, 0.529, -0.460), 0.00077, Color("#8ebaba"), 34)
	shift_text = display("1", Vector3(-0.196, 0.599, -0.464), 0.00130, Color("#f4b46b"), 38)
	status_text = display("", Vector3(0.17, 0.519, -0.455), 0.00069, Color("#b7d7c0"), 32)

	wheel = Node3D.new()
	wheel.position = Vector3(-0.36, 0.423, -0.235)
	add_child(wheel)
	var hoop := MeshInstance3D.new()
	var rim := TorusMesh.new()
	rim.inner_radius = 0.139
	rim.outer_radius = 0.168
	rim.rings = 20
	rim.ring_segments = 8
	rim.material = charcoal
	hoop.mesh = rim
	hoop.rotation.x = PI * 0.5
	hoop.layers = 2
	wheel.add_child(hoop)
	Shapes.box(wheel, Vector3(0.293, 0.036, 0.040), Vector3.ZERO, woven, 2)
	Shapes.box(wheel, Vector3(0.039, 0.144, 0.042), Vector3(0, -0.07, 0), woven, 2)
	Shapes.box(wheel, Vector3(0.10, 0.075, 0.055), Vector3.ZERO, charcoal, 2)
	Shapes.box(wheel, Vector3(0.035, 0.012, 0.005), Vector3(0, 0, 0.031), luma, 2)
	Shapes.box(wheel, Vector3(0.018, 0.019, 0.023), Vector3(0, 0.157, 0), oak, 2)

	wiper_left = make_wiper(Vector3(-0.45, 0.441, -0.943), charcoal)
	wiper_right = make_wiper(Vector3(0.21, 0.439, -0.943), charcoal)
	mirror_bank = Mirrors.new()
	add_child(mirror_bank)
	mirror_bank.build(options)
	build_wet_glass()

func seat(side: float, fabric: Material, trim: Material) -> void:
	var x := side * 0.35
	Shapes.box(self, Vector3(0.47, 0.15, 0.60), Vector3(x, -0.06, 0.43), fabric, 2)
	var back := Shapes.box(self, Vector3(0.44, 0.62, 0.15), Vector3(x, 0.24, 0.77), fabric, 2)
	back.rotation.x = 0.14
	Shapes.box(self, Vector3(0.25, 0.19, 0.13), Vector3(x, 0.63, 0.82), fabric, 2)
	Shapes.box(self, Vector3(0.35, 0.057, 0.03), Vector3(x, 0.32, 0.67), trim, 2)

func make_wiper(at: Vector3, trim: Material) -> Node3D:
	var hinge := Node3D.new()
	hinge.position = at
	add_child(hinge)
	var blade := Shapes.box(hinge, Vector3(0.61, 0.016, 0.021), Vector3(0.38, 0, 0), trim, 2)
	blade.rotation.y = -0.02
	Shapes.box(hinge, Vector3(0.185, 0.026, 0.022), Vector3(0.091, -0.014, 0.013), trim, 2)
	return hinge

func display(value: String, at: Vector3, pixel: float, color: Color, font_size: int) -> Label3D:
	var text := Label3D.new()
	text.text = value
	text.font_size = font_size
	text.pixel_size = pixel
	text.position = at
	text.layers = 2
	text.modulate = color
	text.outline_size = 0
	text.shaded = false
	add_child(text)
	return text

func update_view(pose: Transform3D, delta: float, in_cabin: bool, kmh: float, rpm: float, gear: int,
		steering: float, rotation: float, indicator: String, wipers: bool, clock: float, rain := 0.0) -> void:
	visible = in_cabin
	mirror_bank.update_feeds(pose, delta, in_cabin)
	if not in_cabin:
		return
	speed_text.text = "%03d" % roundi(kmh)
	rpm_text.text = "%04d rpm" % roundi(rpm)
	shift_text.text = ["R", "N", "1", "2", "3", "4", "5"][gear + 1]
	status_text.text = indicator
	wheel.rotation.z = -steering * deg_to_rad(rotation * 0.5)
	var sweep := sin(fposmod(clock * 0.92, 1.0) * PI)
	wiper_position = move_toward(wiper_position, sweep * 1.38 if wipers else 0.02, delta * 5.5)
	wiper_left.rotation.z = wiper_position
	wiper_right.rotation.z = wiper_position * 0.91
	rain_film.set_shader_parameter("wet", rain)
	rain_film.set_shader_parameter("seconds", clock)
	rain_film.set_shader_parameter("sweep", wiper_position if wipers else -1.0)


func build_wet_glass() -> void:
	var screen := MeshInstance3D.new()
	var pane := QuadMesh.new()
	pane.size = Vector2(1.42, 0.48)
	screen.mesh = pane
	screen.layers = 2
	screen.position = Vector3(0, 0.642, -0.695)
	screen.rotation.x = 0.66
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float wet = 0.0;
uniform float seconds = 0.0;
uniform float sweep = -1.0;
void fragment() {
	vec2 uv = UV;
	vec2 lattice = vec2(uv.x * 88.0, uv.y * 34.0 - seconds * 0.59);
	vec2 cell = floor(lattice);
	float random = fract(sin(dot(cell, vec2(129.8, 873.6))) * 4375.54);
	vec2 drop = fract(lattice) - vec2(0.17 + 0.65 * random, 0.5);
	float water = (1.0 - smoothstep(0.075, 0.19, length(drop * vec2(1.75, 0.64))));
	float wiper = atan((1.0 - uv.y) * 0.50, uv.x - 0.19);
	float clear = sweep < 0.0 ? 1.0 : mix(0.15, 1.0, smoothstep(0.0, 0.23, abs(wiper - sweep)));
	ALBEDO = vec3(0.74, 0.84, 0.92);
	ALPHA = wet * water * clear * step(0.80, random) * 0.48;
}
"""
	rain_film = ShaderMaterial.new()
	rain_film.shader = shader
	screen.material_override = rain_film
	add_child(screen)
