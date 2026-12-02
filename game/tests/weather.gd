extends SceneTree

const Weather = preload("res://scripts/drive_weather.gd")
const Tile = preload("res://scripts/world_chunk.gd")
const Track = preload("res://scripts/track.gd")
const Car = preload("res://scripts/player_car.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var climate := Weather.new()
	root.add_child(climate)
	climate.begin(422, 5.0, Weather.CLEAR, {"day_minutes": 3.0}, Tile.materials())
	var first_light := climate.daylight
	for _i in range(450):
		climate.advance(1.0 / 30.0)
	var daylight_ok := climate.daylight > first_light + 0.15
	climate.set_weather(Weather.RAIN)
	for _i in range(36 * 30):
		climate.advance(1.0 / 30.0)
	var soaked := climate.wetness
	climate.set_weather(Weather.CLEAR)
	for _i in range(3 * 30):
		climate.advance(1.0 / 30.0)
	var lingering := climate.wetness
	for _i in range(65 * 30):
		climate.advance(1.0 / 30.0)
	var drying_ok := soaked > 0.5 and lingering > 0.5 and climate.wetness < lingering * 0.7
	root.add_child(Track.new())
	var dry := await braking(0.0, 3.0)
	var wet := await braking(1.0, -3.0)
	var good := daylight_ok and drying_ok and dry > 9.0 and dry < 24.0 and wet / dry > 1.13
	print("%s: daylight, wetness retention/drying; 15 m/s full-brake distances %.2f m dry / %.2f m wet" % [
		"PASS" if good else "FAIL", dry, wet])
	quit(0 if good else 1)

func braking(wetness: float, side: float) -> float:
	var car := Car.new()
	car.position = Vector3(side, 0.61, 17)
	car.wetness = wetness
	root.add_child(car)
	for _i in range(140):
		await physics_frame
	var start := car.position.z
	car.linear_velocity = Vector3(0, 0, -15)
	car.controls = PackedFloat32Array([0, 0, 1, 1, 0, 127, 1, 1, 0])
	for _i in range(420):
		await physics_frame
	var distance := start - car.position.z
	car.queue_free()
	return distance
