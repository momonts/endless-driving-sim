extends SceneTree

const WheelPanel = preload("res://scripts/wheel_panel.gd")

class MemoryProfile extends "res://scripts/wheel_input.gd":
	func save_profile() -> void:
		pass

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var profile := MemoryProfile.new()
	profile.devices = [
		{"id": 13, "key": "wheel", "name": "Test Wheel", "constant": true,
			"axes": PackedFloat32Array([0.0, 0.0]), "buttons": PackedInt32Array([0])},
		{"id": 42, "key": "pedals", "name": "Test Pedals", "constant": false,
			"axes": PackedFloat32Array([1.0]), "buttons": PackedInt32Array([0]),
			"hats": PackedInt32Array([0])},
	]
	var panel := WheelPanel.new()
	panel.profile = profile
	root.add_child(panel)
	_check(profile.axes.is_empty() and profile.switches.is_empty(), "Default bindings must be empty")
	_check(panel.rows.steer.assigned.text == "Unassigned", "Unmapped axes must show as unassigned")

	panel._start_capture("steer", true)
	profile.devices[0].axes = PackedFloat32Array([0.02, 0.88])
	panel._process(0.0)
	_check(panel.capture == WheelPanel.Capture.ENDPOINT and panel.axis_index == 1, "Detect the strongest moved axis")
	panel._capture_endpoint()
	_check(panel.capture == WheelPanel.Capture.STEER_RIGHT, "Steering needs separate left and right endpoints")
	panel._capture_endpoint()
	_check(profile.axes.is_empty(), "Reject two steering endpoints on the same side")
	profile.devices[0].axes = PackedFloat32Array([0.02, -0.96])
	panel._capture_endpoint()
	var steer: Dictionary = profile.axes.get("steer", {})
	_check(steer.get("axis") == 1 and steer.get("key") == "wheel", "Save the detected steering device and axis")
	var steer_range: Vector4 = steer.get("range", Vector4.ZERO)
	_check(steer_range.is_equal_approx(Vector4(0.0, 0.88, -0.96, 0.035)), "Save the inverted steering travel")

	panel.device_list.select(2)
	panel._start_capture("brake", true)
	profile.devices[0].axes = PackedFloat32Array([0.02, 1.0])
	profile.devices[1].axes = PackedFloat32Array([-1.0])
	panel._process(0.0)
	panel._capture_endpoint()
	var brake: Dictionary = profile.axes.get("brake", {})
	_check(brake.get("axis") == 0 and brake.get("key") == "pedals", "Respect the explicit input device selection")
	var brake_range: Vector4 = brake.get("range", Vector4.ZERO)
	_check(brake_range.is_equal_approx(Vector4(1.0, 1.0, -1.0, 0.035)), "Capture released and fully pressed pedal values")

	panel.device_list.select(0)
	panel._start_capture("Gear 1", false)
	profile.devices[0].buttons = PackedInt32Array([1])
	panel._process(0.0)
	var gear: Dictionary = profile.switches.get("Gear 1", {})
	_check(gear.get("index") == 0 and gear.get("hat") == 0, "Capture the pressed gear button")
	panel._start_capture("Camera", false)
	profile.devices[1].hats = PackedInt32Array([2])
	panel._process(0.0)
	var camera: Dictionary = profile.switches.get("Camera", {})
	_check(camera.get("key") == "pedals" and camera.get("hat") == 2, "Capture the moved hat")

	panel._clear("brake", true)
	_check(profile.axes.has("steer") and not profile.axes.has("brake"), "Clear only the selected action")
	panel.clear_confirmation.confirmed.emit()
	_check(profile.axes.is_empty() and profile.switches.is_empty(), "Clear every binding after explicit confirmation")
	panel.queue_free()

	if failures.is_empty():
		print("PASS: manual steering, pedal, button and hat capture and clearing")
	else:
		for message in failures:
			printerr("FAIL: " + message)
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
