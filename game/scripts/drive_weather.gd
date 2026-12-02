extends Node3D

const CLEAR := 0
const OVERCAST := 1
const RAIN := 2
const AUTOMATIC := 3
const NIGHT_SKY := Color("#172039")
const DAY_SKY := Color("#6199b5")
const DAY_HAZE := Color("#b5c5be")
const DAWN := Color("#d19269")
const CLOUD_SKY := Color("#63727c")

var hours := 8.0
var day_seconds := 3600.0
var daylight := 1.0
var mode := CLEAR
var target := CLEAR
var moisture := 0.0
var clouds := 0.0
var wetness := 0.0
var elapsed := 0.0
var interval := 0.0
var render_wait := 0.0
var random := RandomNumberGenerator.new()
var sunlight: DirectionalLight3D
var sky: ShaderMaterial
var surround: Environment
var streaks: CPUParticles3D
var rain_material: StandardMaterial3D
var road: StandardMaterial3D
var windows: StandardMaterial3D
var rain_enabled := true
var draw_distance := 420.0

func begin(seed_number: int, when: float, selected: int, options: Dictionary, materials: Dictionary) -> void:
	random.seed = seed_number ^ 971303752
	hours = fposmod(when, 24.0)
	day_seconds = clampf(float(options.get("day_minutes", 60.0)), 3.0, 180.0) * 60.0
	draw_distance = float(options.get("draw_distance", 420.0))
	rain_enabled = bool(options.get("rain_visuals", true))
	road = materials.road
	windows = materials.street.window_material
	sunlight = DirectionalLight3D.new()
	sunlight.shadow_enabled = bool(options.get("shadows", false))
	sunlight.directional_shadow_max_distance = 80.0
	add_child(sunlight)
	var node := WorldEnvironment.new()
	surround = Environment.new()
	surround.background_mode = Environment.BG_COLOR
	sky = ShaderMaterial.new()
	sky.shader = preload("res://assets/sky.gdshader")
	var horizon := MeshInstance3D.new()
	var fill := QuadMesh.new()
	fill.size = Vector2(2, 2)
	horizon.mesh = fill
	horizon.material_override = sky
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))
	add_child(horizon)
	surround.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	surround.fog_enabled = true
	surround.fog_sky_affect = 0.0
	node.environment = surround
	add_child(node)
	if DisplayServer.get_name() != "headless":
		make_rain()
	set_weather(selected, true)
	apply_visuals()

func set_weather(value: int, snap := false) -> void:
	mode = clampi(value, CLEAR, AUTOMATIC)
	target = random.randi_range(CLEAR, RAIN) if mode == AUTOMATIC else mode
	interval = random.randf_range(78, 155)
	if snap:
		clouds = [0.04, 0.82, 1.0][target]
		moisture = 0.86 if target == RAIN else 0.0
		wetness = 0.72 if target == RAIN else 0.0

func advance(delta: float) -> void:
	elapsed += delta
	hours = fposmod(hours + 24.0 * delta / day_seconds, 24.0)
	interval -= delta
	if mode == AUTOMATIC and interval <= 0.0:
		target = (target + random.randi_range(1, 2)) % 3
		interval = random.randf_range(80.0, 150.0)
	var rain_target := 0.91 if target == RAIN else 0.0
	var cloud_target: float = [0.04, 0.82, 1.0][target]
	moisture = move_toward(moisture, rain_target, delta / 14.0)
	clouds = move_toward(clouds, cloud_target, delta / 23.0)
	wetness = clampf(wetness + delta * (0.051 * moisture * (1.0 - wetness) - 0.016 * (1.0 - moisture) * wetness), 0.0, 1.0)
	if wetness < 0.001:
		wetness = 0.0
	render_wait -= delta
	if render_wait <= 0.0:
		render_wait = 0.075
		apply_visuals()

func apply_visuals() -> void:
	var angle := TAU * (hours / 24.0 - 0.25)
	var elevation := sin(angle)
	daylight = smoothstep(-0.14, 0.33, elevation)
	var twilight := (1.0 - smoothstep(0.0, 0.35, absf(elevation))) * (1.0 - clouds * 0.72)
	var haze := NIGHT_SKY.lerp(DAY_HAZE, daylight).lerp(DAWN, 0.52 * twilight)
	var overcast := CLOUD_SKY.lerp(NIGHT_SKY, (1.0 - daylight) * 0.85)
	var sky_top := NIGHT_SKY.lerp(DAY_SKY, daylight).lerp(overcast, clouds * 0.72)
	var sky_horizon := haze.lerp(overcast.lightened(0.26), clouds * daylight * 0.43)
	sky.set_shader_parameter("zenith", sky_top)
	sky.set_shader_parameter("horizon", sky_horizon)
	surround.background_color = sky_horizon
	surround.ambient_light_color = Color("#8ca9d0").lerp(Color("#d5e1df"), daylight).lerp(Color("#efd0b0"), twilight * 0.35)
	surround.ambient_light_energy = lerpf(0.22, 0.68, daylight) * (1.0 - clouds * 0.24)
	surround.fog_light_color = sky_horizon
	surround.fog_density = clampf((0.25 + 0.70 * moisture) / draw_distance, 0.0001, 0.005)
	sunlight.rotation_degrees = Vector3(-maxf(5.0, elevation * 76.0), -34.0 + (hours - 12.0) * 5.0, 0.0)
	sunlight.light_energy = 1.15 * smoothstep(-0.03, 0.20, elevation) * (1.0 - clouds * 0.69)
	sunlight.light_color = Color("#fff2df").lerp(Color("#ffb378"), twilight * 0.66)
	sky.set_shader_parameter("sunlight", sunlight.light_color)
	sky.set_shader_parameter("sun_direction", sunlight.global_basis.z.normalized())
	sky.set_shader_parameter("sun_strength", sunlight.light_energy * (1.0 - clouds * 0.82))
	road.albedo_color = Color("#485059").lerp(Color("#273a43"), wetness * 0.73)
	road.roughness = lerpf(0.93, 0.61, wetness)
	windows.emission_energy_multiplier = lerpf(0.48, 0.045, daylight)
	if streaks != null:
		streaks.emitting = rain_enabled and moisture > 0.04
		rain_material.albedo_color.a = moisture * 0.46

func make_rain() -> void:
	streaks = CPUParticles3D.new()
	streaks.amount = 390
	streaks.lifetime = 0.78
	streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	streaks.emission_box_extents = Vector3(8.2, 3.0, 9.4)
	streaks.direction = Vector3(0.12, -1.0, 0.04)
	streaks.gravity = Vector3(0.5, -4.2, 0.0)
	streaks.spread = 2.1
	streaks.initial_velocity_min = 8.2
	streaks.initial_velocity_max = 11.0
	streaks.local_coords = false
	rain_material = StandardMaterial3D.new()
	rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	rain_material.albedo_color = Color(0.74, 0.86, 0.91, 0.36)
	var drop := BoxMesh.new()
	drop.size = Vector3(0.011, 0.30, 0.011)
	drop.material = rain_material
	streaks.mesh = drop
	streaks.layers = 4
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streaks.emitting = false
	add_child(streaks)

func move_rain(camera: Camera3D) -> void:
	if streaks != null:
		streaks.global_position = camera.global_position - camera.global_basis.z * 7.0 + Vector3.UP * 4.7
