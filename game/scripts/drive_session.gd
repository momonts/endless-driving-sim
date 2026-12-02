extends Node3D

signal pause_requested

const Car = preload("res://scripts/player_car.gd")
const DriverCabin = preload("res://scripts/cockpit.gd")
const Audio = preload("res://scripts/drive_audio.gd")
const Weather = preload("res://scripts/drive_weather.gd")
const Traffic = preload("res://scripts/traffic_system.gd")
const World = preload("res://scripts/world_stream.gd")
const DriveInput = preload("res://scripts/drive_input.gd")
const WheelInput = preload("res://scripts/wheel_input.gd")
const Prefs = preload("res://scripts/preferences.gd")

var car: Car
var world: World
var traffic: Traffic
var weather: Weather
var cabin: DriverCabin
var audio: Audio
var camera: Camera3D
var driver := DriveInput.new()
var hardware: WheelInput
var automatic := true
var assist := true
var ignition := true
var cockpit := false
var wipers := false
var debugging := false
var signal_lamps := 0
var lamp_mode := 0
var neutral_required := true
var recovery_camera := false
var message := ""
var density := 1.0
var preset: Dictionary
var test_input: Callable

func begin(config: Dictionary, preferences: Dictionary, wheel: WheelInput) -> bool:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	hardware = wheel
	automatic = bool(config.get("automatic", true))
	assist = bool(config.get("assist", preferences.assist))
	density = float(config.get("density", preferences.density))
	cockpit = bool(config.get("cockpit", false))
	world = World.new()
	add_child(world)
	var origin := world.begin(config.seed, config.get("region", 0), Prefs.RADII[preferences.draw], preferences.vegetation)
	if not world.safe:
		set_physics_process(false)
		set_process(false)
		return false
	weather = Weather.new()
	add_child(weather)
	var options := graphics_options(preferences)
	weather.begin(config.seed, config.get("hours", 8.5), config.get("weather", Weather.AUTOMATIC), options, world.materials)
	car = Car.new()
	car.transform = origin
	car.surface_sampler = world.grip_at
	add_child(car)
	cabin = DriverCabin.new()
	car.add_child(cabin)
	cabin.build(options)
	audio = Audio.new()
	add_child(audio)
	audio.begin(options)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.begin(world.seed_value, world, density)
	camera = Camera3D.new()
	camera.cull_mask = 7
	camera.current = true
	camera.near = 0.055
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	apply_preferences(preferences)
	tune_wheel()
	camera_step(1.0)
	return true

func graphics_options(preferences: Dictionary) -> Dictionary:
	var options := preferences.duplicate()
	options.draw_distance = Prefs.DRAW[preferences.draw]
	return options

func apply_preferences(preferences: Dictionary) -> void:
	preset = graphics_options(preferences)
	world.configure_graphics(Prefs.RADII[preferences.draw], preferences.vegetation)
	camera.far = preset.draw_distance
	weather.draw_distance = preset.draw_distance
	weather.rain_enabled = preferences.rain_visuals
	weather.day_seconds = preferences.day_minutes * 60.0
	weather.sunlight.shadow_enabled = preferences.shadows
	traffic.view = preset.draw_distance
	cabin.mirror_bank.configure(preset)
	audio.master = preferences.master_volume
	audio.motor_volume = preferences.engine_volume
	audio.ambience = preferences.ambient_volume

func tune_wheel() -> void:
	car.simulation.tune_feedback(hardware.gain, hardware.cap, hardware.rotation, hardware.invert_force)

func park() -> void:
	hardware.disarm()
	car.controls = DriveInput.parking()
	neutral_required = true
	driver.steering = 0.0

func stop() -> void:
	if hardware != null:
		hardware.disarm()
	if world != null:
		world.stop()
	set_physics_process(false)
	set_process(false)

func recover() -> void:
	hardware.disarm()
	var destination: Variant = world.recovery(car)
	if destination is Transform3D:
		neutral_required = true
		car.request_recovery(destination)
		recovery_camera = true
		message = ""
	else:
		message = "Road occupied. Move the car or try recovery again."

func _physics_process(delta: float) -> void:
	if car == null:
		return
	var shift := world.update_for(car)
	if shift != Vector3.ZERO:
		camera.position -= shift
		camera.reset_physics_interpolation()
	weather.advance(delta)
	car.wetness = weather.wetness
	traffic.wetness = weather.wetness
	traffic.darkness = 1.0 - weather.daylight
	traffic.update_for(delta, car, shift)
	hardware.poll()
	var wheel_in_use := hardware.captures_controller()
	var sample := hardware.merge(driver.sample(delta, car.gear, automatic, assist, ignition, wheel_in_use), car.gear)
	if neutral_required and sample[1] < 0.05 and sample[4] < 0.05:
		neutral_required = false
	if hardware.events.has("pause"):
		pause_requested.emit()
		return
	if pressed("recover", wheel_in_use):
		recover()
	if not world.safe:
		park()
		message = "Road data interrupted. Use Recover to return to a loaded road."
		return
	if pressed("force_off", wheel_in_use):
		hardware.disarm()
	if pressed("ignition", wheel_in_use):
		ignition = not ignition
		if not ignition:
			hardware.disarm()
	if pressed("lamp", wheel_in_use):
		lamp_mode = (lamp_mode + 1) % 3
	if pressed("wipers", wheel_in_use):
		wipers = not wipers
	if pressed("left_indicator", wheel_in_use):
		signal_lamps = 0 if signal_lamps == -1 else -1
	if pressed("right_indicator", wheel_in_use):
		signal_lamps = 0 if signal_lamps == 1 else 1
	if pressed("hazards", wheel_in_use):
		signal_lamps = 0 if signal_lamps == 2 else 2
	if pressed("camera", wheel_in_use):
		cockpit = not cockpit
		camera_step(1.0)
	if pressed("debug", wheel_in_use):
		debugging = not debugging
	car.controls = DriveInput.parking() if neutral_required or car.recovery != null else sample
	if test_input.is_valid():
		car.controls = test_input.call(self)
	car.controls[8] = float(ignition)
	car.set_headlights(lamp_mode == 1 or (lamp_mode == 0 and weather.daylight < 0.39))
	var flash := fmod(weather.elapsed, 0.94) < 0.46
	car.car_lamps.update_lamps(car.controls[2] > 0.12 or car.controls[4] > 0.2, car.gear == -1, car.beams, signal_lamps, flash)
	if ignition and not neutral_required and car.recovery == null:
		hardware.play(car.force_command)

func pressed(action: String, keyboard_only: bool) -> bool:
	return driver.just_pressed(action, keyboard_only) or hardware.events.has(action)

func _process(delta: float) -> void:
	if car == null:
		return
	var weight := 1.0 - exp(-delta * 10.0)
	if recovery_camera and car.recovery == null:
		weight = 1.0
		recovery_camera = false
	camera_step(weight)
	weather.move_rain(camera)
	var pose := car.get_global_transform_interpolated()
	var indicator: String = ["‹", "", "›", "‹  ›"][signal_lamps + 1]
	var dashboard := (indicator if fmod(weather.elapsed, 0.94) < 0.46 else "") + ("  LOW" if car.beams else "")
	car.external.visible = not cockpit
	car.car_lamps.visible = not cockpit
	cabin.update_view(pose, delta, cockpit, absf(car.heading_speed) * 3.6, car.rpm, car.gear,
		car.controls[0], hardware.rotation, dashboard, wipers, weather.elapsed, weather.moisture)
	audio.update_mix(car.rpm, absf(car.heading_speed), car.controls[1], car.slip[0], weather.moisture,
		driver.strength("horn", hardware.captures_controller()) > 0.0 or hardware.flags.get("Horn", false))

func camera_step(weight: float) -> void:
	var pose := car.get_global_transform_interpolated()
	if cockpit:
		camera.fov = 73.0
		camera.global_transform = pose * Transform3D(Basis.IDENTITY, Vector3(-0.31, 0.69, 0.37))
	else:
		camera.fov = 62.0
		var wanted := pose * Vector3(0.0, 2.75, 6.65)
		var query := PhysicsRayQueryParameters3D.create(pose.origin + Vector3.UP * 0.60, wanted, 1 | 4, [car.get_rid()])
		var hit := car.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			wanted = hit.position + hit.normal * 0.20
		camera.global_position = camera.global_position.lerp(wanted, weight)
		var look := pose.origin + Vector3.UP * 0.35 - pose.basis.z * 5.5
		if camera.global_position.distance_squared_to(look) > 0.01:
			camera.look_at(look, Vector3.UP)
