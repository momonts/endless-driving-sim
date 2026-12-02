extends SceneTree

const WheelInput = preload("res://scripts/wheel_input.gd")
const DriveInput = preload("res://scripts/drive_input.gd")

class FakeBackend:
	var samples: Array = []
	var arm_calls: Array[int] = []
	var forces: Array[float] = []
	var running := false
	var fail_output := false
	var calibration: Object = ClassDB.instantiate("DrivingDevices")

	func poll() -> Array:
		return samples

	func calibrate(value: float, travel: Vector4, steering: bool, inverted: bool) -> float:
		return calibration.calibrate(value, travel, steering, inverted)

	func arm(id: int) -> bool:
		arm_calls.append(id)
		running = true
		return true

	func stop() -> void:
		running = false

	func submit(force: float, valid: bool) -> bool:
		if not running or not valid or fail_output:
			return false
		forces.append(force)
		return true

	func status() -> String:
		return "Test output failed" if fail_output else "Test backend"

func _initialize() -> void:
	var profile := WheelInput.new()
	var backend := FakeBackend.new()
	profile.backend = backend
	var unbound := {"id": 2, "key": "similar", "name": "Test wheel", "axes": PackedFloat32Array([-0.6]), "buttons": PackedInt32Array([0])}
	var wheel := {"id": 3, "key": "similar", "name": "Test wheel", "constant": true, "axes": PackedFloat32Array([0.4]), "buttons": PackedInt32Array([0])}
	var pedals := {"id": 5, "key": "pedals", "name": "Test pedals", "axes": PackedFloat32Array([-0.6]), "buttons": PackedInt32Array([1])}
	var pad := {"id": 8, "key": "pad", "name": "Test gamepad", "gamepad": true}
	backend.samples = [unbound, wheel, pedals, pad]
	profile.poll()
	var fallback := PackedFloat32Array([-0.2, 0.8, 0, 0, 0, 127, 0, 1, 1])
	var good := profile.merge(fallback.duplicate(), 2) == fallback and not profile.request_feedback()
	good = good and not profile.allows_gamepad("similar", "Test wheel")
	good = good and not profile.allows_gamepad("pedals", "Test pedals")
	good = good and profile.allows_gamepad("pad", "Test gamepad")

	DriveInput.install({}, {}, PackedInt32Array([8]))
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = 1.0
	motion.device = 3
	good = good and not InputMap.event_is_action(motion, "steer_right")
	motion.device = 8
	good = good and InputMap.event_is_action(motion, "steer_right")

	profile.axes["steer"] = {"key": "similar", "slot": 1, "axis": 0, "range": Vector4(0, -1, 1, 0)}
	profile.axes["brake"] = {"key": "pedals", "slot": 0, "axis": 0, "range": Vector4(0, 0, -1, 0)}
	profile.switches["Gear 3"] = {"key": "pedals", "slot": 0, "index": 0, "hat": 0}
	var input := profile.merge(fallback.duplicate(), 2)
	good = good and absf(input[0] - 0.4) < 0.001 and absf(input[2] - 0.6) < 0.001 and input[5] == 3

	profile.play(0.1)
	good = good and backend.forces.is_empty() and backend.arm_calls.is_empty()
	good = good and profile.request_feedback()
	profile.merge(fallback.duplicate(), 2)
	profile.play(0.1)
	good = good and backend.arm_calls == [3] and backend.forces.is_empty()
	profile.play(0.1)
	good = good and backend.forces == [0.1]

	profile.suspend_feedback()
	profile.play(0.1)
	good = good and profile.feedback_requested() and not backend.running
	profile.merge(fallback.duplicate(), 2)
	profile.play(0.1)
	profile.play(0.1)
	good = good and backend.arm_calls == [3, 3] and backend.forces.size() == 2
	backend.samples = []
	profile.poll()
	input = profile.merge(fallback.duplicate(), 2)
	good = good and not profile.feedback_requested() and not backend.running and input == fallback
	backend.samples = [unbound, wheel, pedals]
	profile.poll()
	profile.merge(fallback.duplicate(), 2)
	profile.play(0.1)
	good = good and backend.arm_calls == [3, 3] and backend.forces.size() == 2

	good = good and profile.request_feedback()
	profile.merge(fallback.duplicate(), 2)
	profile.play(0.1)
	backend.fail_output = true
	profile.play(0.1)
	good = good and not profile.feedback_requested() and profile.status() == "Test output failed"

	print("PASS: Manual wheel assignment, gamepad isolation and force feedback lifecycle" if good else "FAIL: Wheel input and force feedback")
	quit(0 if good else 1)
