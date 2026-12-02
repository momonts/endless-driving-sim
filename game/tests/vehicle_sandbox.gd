extends SceneTree

const Car = preload("res://scripts/player_car.gd")
const Track = preload("res://scripts/track.gd")

var car: Car
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var test_world := Node3D.new()
	root.add_child(test_world)
	test_world.add_child(Track.new())
	car = Car.new()
	car.position = Vector3(3, 0.65, 33)
	test_world.add_child(car)

	# Tolerances cover a 120 Hz run of the fictional hatchback on the flat strip.
	await ticks(180)
	check(car.loaded_wheels == 4 and car.linear_velocity.length() < 0.14, "four-wheel idle stability")
	check(car.position.y > 0.47 and car.position.y < 0.65, "steady ride height")
	car.controls = input(0.0, 0.85, 0.0)
	await ticks(1190)
	var arrival_speed := car.heading_speed
	print("Acceleration gear %d, engine %.0f rpm at %.2f m/s" % [car.gear, car.rpm, arrival_speed])
	check(arrival_speed > 10.0 and arrival_speed < 41.0, "forward acceleration")
	check(car.gear >= 2, "automatic upshift")
	car.controls = input(0.0, 0.0, 1.0)
	await ticks(700)
	check(absf(car.heading_speed) < 0.25, "service brake stops without reversal")
	print("At rest rpm %.0f, speed %.3f" % [car.rpm, car.heading_speed])
	car.controls = input(0.0, 0.48, 0.0, -1)
	await ticks(320)
	print("Reverse gear %d, rpm %.0f, speed %.3f" % [car.gear, car.rpm, car.heading_speed])
	check(car.gear == -1 and car.heading_speed < -2.0, "reverse drives backwards")
	car.request_recovery(Transform3D(Basis.IDENTITY, Vector3(1, 0.65, 25)))
	await ticks(120)
	car.controls = input(0.73, 0.32, 0.0, 1)
	await ticks(430)
	check(car.position.x > 2.5 and car.global_basis.y.dot(Vector3.UP) > 0.8, "steering turns right while upright")

	car.request_recovery(Transform3D(Basis.IDENTITY, Vector3(3, 0.65, 22)))
	await ticks(100)
	car.controls = PackedFloat32Array([0, 0.7, 0, 1, 0, 2, 0, 0, 1])
	await ticks(90)
	check(car.gear == 2 and absf(car.heading_speed) < 0.2 and car.rpm > 1700, "manual shift and clutch disconnect")
	car.request_recovery(Transform3D(Basis.IDENTITY, Vector3(9.6, 0.82, -53)))
	await ticks(180)
	check(car.global_position.is_finite() and car.loaded_wheels >= 2 and car.global_basis.y.dot(Vector3.UP) > 0.94,
		"settles with two wheels on a low curb")
	var curb_height := car.position.y
	car.request_recovery(Transform3D(Basis.IDENTITY, Vector3(-3, 0.65, 22)))
	await ticks(150)
	var previous_yaw := car.rotation.y
	var yaw_change := 0.0
	var minimum := car.position.x
	var maximum := car.position.x
	for _tick in range(2900):
		var pace := clampf((3.5 - car.heading_speed) * 0.32, 0.06, 0.44)
		var braking := clampf((car.heading_speed - 3.9) * 0.28, 0.0, 0.22)
		car.controls = input(1.0, pace, braking)
		await physics_frame
		minimum = minf(minimum, car.position.x)
		maximum = maxf(maximum, car.position.x)
		yaw_change += wrapf(car.rotation.y - previous_yaw, -PI, PI)
		previous_yaw = car.rotation.y
		if absf(yaw_change) >= TAU:
			break
	var diameter := maximum - minimum
	check(absf(yaw_change) >= TAU and diameter >= 7.0 and diameter <= 13.0, "dry low-speed turning circle")
	print("Dry turning circle at 3.5 m/s target, observed chassis path diameter %.2f m" % diameter)
	print("Vehicle sandbox at 120 Hz, acceleration speed %.2f m/s, curb ride height %.3f m" % [arrival_speed, curb_height])
	quit(1 if failed else 0)

func ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame

func check(condition: bool, label: String) -> void:
	print(("%s: " % ("PASS" if condition else "FAIL")) + label)
	failed = failed or not condition

func input(steer: float, throttle: float, brake: float, request := 127) -> PackedFloat32Array:
	return PackedFloat32Array([steer, throttle, brake, 0, 0, request, 1, 1, 1])
