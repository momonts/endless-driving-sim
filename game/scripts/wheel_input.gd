extends RefCounted

const Runtime = preload("res://scripts/device_runtime.gd")
const DATA := "user://wheel-profile.cfg"
const AXES := {"steer": 0, "accelerate": 1, "brake": 2, "clutch": 3, "handbrake": 4}
const SWITCHES := {
	"Shift up": "gear_up", "Shift down": "gear_down", "Reverse": -1, "Neutral": 0,
	"Gear 1": 1, "Gear 2": 2, "Gear 3": 3, "Gear 4": 4, "Gear 5": 5,
	"Headlights": "lamp", "Horn": "horn", "Wipers": "wipers", "Handbrake": "handbrake",
	"Left indicator": "left_indicator", "Right indicator": "right_indicator",
	"Hazards": "hazards", "Ignition": "ignition", "Pause": "pause", "Recover": "recover",
	"Camera": "camera", "Stop force": "force_off",
}

var backend: Object
var devices: Array = []
var axes: Dictionary = {}
var switches: Dictionary = {}
var events: Dictionary = {}
var flags: Dictionary = {}
var previous: Dictionary = {}
var gain := 0.45
var cap := 0.18
var rotation := 900.0
var invert_force := false
var verified_id := -1
var armed_id := -1
var pulse_until := 0
var pulse_force := 0.0
var notice := ""

func open() -> void:
	load_profile()
	if DisplayServer.get_name() != "headless":
		backend = Runtime.open()

func close() -> void:
	if backend != null:
		backend.shutdown()
	backend = null

func poll() -> void:
	if backend != null:
		devices = backend.poll()
		if armed_id >= 0 and device_by_id(armed_id).is_empty():
			verified_id = -1
			disarm()
		if verified_id >= 0 and device_by_id(verified_id).is_empty():
			verified_id = -1

func device_by_id(id: int) -> Dictionary:
	for device: Dictionary in devices:
		if device.id == id:
			return device
	return {}

func selector(device: Dictionary) -> Dictionary:
	var slot := 0
	for next: Dictionary in devices:
		if next.id == device.id:
			return {"key": device.key, "slot": slot}
		if next.key == device.key:
			slot += 1
	return {}

func device_for(binding: Dictionary) -> Dictionary:
	var slot := int(binding.get("slot", 0))
	for device: Dictionary in devices:
		if device.key == binding.get("key", ""):
			if slot == 0:
				return device
			slot -= 1
	return {}

func captures_controller() -> bool:
	for binding: Dictionary in axes.values():
		if not device_for(binding).is_empty():
			return true
	for binding: Dictionary in switches.values():
		if not device_for(binding).is_empty():
			return true
	return false

func merge(input: PackedFloat32Array, gear: int) -> PackedFloat32Array:
	events.clear()
	flags.clear()
	var steering_id := -1
	var valid_for_force := true
	for action: String in axes:
		var binding: Dictionary = axes[action]
		var device := device_for(binding)
		var i := int(binding.get("axis", -1))
		var steering := action == "steer"
		if device.is_empty() or i < 0 or i >= device.axes.size():
			if steering:
				valid_for_force = false
			continue
		var value: float = backend.calibrate(device.axes[i], binding.range, steering, binding.get("inverted", false))
		if not is_finite(value):
			valid_for_force = false
			continue
		input[AXES[action]] = value if steering else maxf(input[AXES[action]], value)
		if steering:
			steering_id = int(device.id)
	var h_pattern := false
	for i in range(1, 6):
		var selector_binding: Dictionary = switches.get("Gear %d" % i, {})
		if not selector_binding.is_empty() and not device_for(selector_binding).is_empty():
			h_pattern = true
			break
	var selected_gear := 127
	for action: String in switches:
		var binding: Dictionary = switches[action]
		var device := device_for(binding)
		if device.is_empty():
			previous[action] = false
			continue
		var index := int(binding.get("index", -1))
		var hat := int(binding.get("hat", 0))
		var pressed: bool
		if hat > 0:
			pressed = index >= 0 and index < device.hats.size() and (int(device.hats[index]) & hat) == hat
		else:
			pressed = index >= 0 and index < device.buttons.size() and device.buttons[index] != 0
		flags[action] = pressed
		var edge: bool = pressed and not previous.get(action, false)
		previous[action] = pressed
		var command: Variant = SWITCHES[action]
		if command is int:
			if pressed and (edge or h_pattern or int(command) > 0):
				selected_gear = int(command)
		elif edge:
			events[command] = true
	if flags.get("Handbrake", false):
		input[4] = 1.0
	if input[6] < 0.5:
		if events.has("gear_up"):
			selected_gear = mini(gear + 1, 5)
		elif events.has("gear_down"):
			selected_gear = maxi(gear - 1, 0)
		elif h_pattern and selected_gear == 127 and input[5] == 127 and gear != 0:
			selected_gear = 0
		if selected_gear != 127:
			input[5] = selected_gear
	elif selected_gear >= -1 and selected_gear <= 1:
		input[5] = selected_gear
	if armed_id >= 0 and pulse_until == 0 and (not valid_for_force or steering_id != armed_id):
		disarm()
		notice = "Steering input interrupted · force off"
	return input

func status() -> String:
	return notice if not notice.is_empty() else (str(backend.status()) if backend != null else "Keyboard/controller available")

func arm_game() -> bool:
	var device := device_for(axes.get("steer", {}))
	if backend == null or device.is_empty() or device.id != verified_id or not device.constant:
		notice = "Calibrate steering and confirm the low-force check first"
		return false
	notice = ""
	if backend.arm(device.id):
		armed_id = device.id
		return true
	return false

func play(force: float) -> void:
	if backend != null and armed_id >= 0 and pulse_until == 0:
		if not backend.submit(force, is_finite(force)):
			armed_id = -1

func start_diagnostic(id: int, direction: float) -> void:
	disarm()
	var device := device_by_id(id)
	if backend != null and not device.is_empty() and device.constant and backend.arm(id):
		armed_id = id
		pulse_force = signf(direction) * 0.055
		pulse_until = Time.get_ticks_msec() + 320

func tick_diagnostic() -> void:
	if pulse_until > 0:
		if Time.get_ticks_msec() >= pulse_until or not backend.submit(pulse_force, true):
			disarm()

func disarm() -> void:
	if backend != null:
		backend.stop()
	armed_id = -1
	pulse_until = 0

func save_profile() -> void:
	var config := ConfigFile.new()
	config.set_value("profile", "version", 1)
	config.set_value("profile", "axes", axes)
	config.set_value("profile", "switches", switches)
	config.set_value("force", "gain", gain)
	config.set_value("force", "cap", cap)
	config.set_value("force", "rotation", rotation)
	config.set_value("force", "invert", invert_force)
	var temporary := DATA + ".tmp"
	if config.save(temporary) == OK:
		if DirAccess.rename_absolute(temporary, DATA) != OK:
			notice = "Could not replace the wheel profile"

func load_profile() -> void:
	var config := ConfigFile.new()
	if config.load(DATA) != OK or config.get_value("profile", "version", 0) != 1:
		return
	var raw: Variant = config.get_value("profile", "axes", {})
	if raw is Dictionary:
		for action: String in AXES:
			var binding: Variant = raw.get(action)
			if binding is Dictionary and valid_selector(binding) and binding.get("range") is Vector4:
				var travel: Vector4 = binding.range
				if travel.is_finite() and binding.get("axis") is int and binding.axis >= 0 and binding.axis < 64:
					axes[action] = binding
	raw = config.get_value("profile", "switches", {})
	if raw is Dictionary:
		for action: String in SWITCHES:
			var binding: Variant = raw.get(action)
			if binding is Dictionary and valid_selector(binding) and binding.get("index") is int and binding.get("hat", 0) is int:
				switches[action] = binding
	gain = number(config.get_value("force", "gain", gain), gain, 0.0, 1.0)
	cap = number(config.get_value("force", "cap", cap), cap, 0.0, 0.35)
	rotation = number(config.get_value("force", "rotation", rotation), rotation, 180.0, 1080.0)
	invert_force = config.get_value("force", "invert", false) == true

static func valid_selector(binding: Dictionary) -> bool:
	return binding.get("key") is String and binding.get("slot") is int and binding.slot >= 0 and binding.slot < 64

static func number(value: Variant, fallback: float, low: float, high: float) -> float:
	if value is float or value is int:
		if is_finite(float(value)):
			return clampf(float(value), low, high)
	return fallback
