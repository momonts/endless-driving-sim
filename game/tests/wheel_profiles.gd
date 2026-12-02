extends SceneTree

const WheelInput = preload("res://scripts/wheel_input.gd")

func _initialize() -> void:
	var profile := WheelInput.new()
	profile.backend = ClassDB.instantiate("DrivingDevices")
	var unbound := {"id": 2, "key": "similar", "axes": PackedFloat32Array([-0.6]), "buttons": PackedInt32Array([0])}
	var wheel := {"id": 3, "key": "similar", "axes": PackedFloat32Array([0.4]), "buttons": PackedInt32Array([0])}
	var pedals := {"id": 5, "key": "pedals", "axes": PackedFloat32Array([-0.6]), "buttons": PackedInt32Array([1])}
	profile.devices = [unbound, wheel, pedals]
	profile.axes["steer"] = {"key": "similar", "slot": 1, "axis": 0, "range": Vector4(0, -1, 1, 0)}
	profile.axes["brake"] = {"key": "pedals", "slot": 0, "axis": 0, "range": Vector4(0, 0, -1, 0)}
	profile.switches["Gear 3"] = {"key": "pedals", "slot": 0, "index": 0, "hat": 0}
	var fallback := PackedFloat32Array([-0.2, 0.8, 0, 0, 0, 127, 0, 1, 1])
	var input := profile.merge(fallback.duplicate(), 2)
	var good := profile.captures_controller() and absf(input[0] - 0.4) < 0.001 and absf(input[2] - 0.6) < 0.001 and input[5] == 3
	profile.devices = []
	input = profile.merge(fallback.duplicate(), 2)
	good = good and not profile.captures_controller() and input == fallback
	print("PASS: Separate SDL control profiles, duplicate device selection, gear and fallback" if good else "FAIL: SDL control profiles")
	quit(0 if good else 1)
