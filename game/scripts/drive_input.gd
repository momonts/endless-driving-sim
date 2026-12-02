extends RefCounted

const NO_SHIFT := 127
const KEYS := {
	"steer_left": [KEY_A, KEY_LEFT], "steer_right": [KEY_D, KEY_RIGHT],
	"accelerate": [KEY_W, KEY_UP], "brake": [KEY_S, KEY_DOWN],
	"clutch": [KEY_SHIFT], "handbrake": [KEY_SPACE],
	"forward": [KEY_F], "reverse": [KEY_R], "neutral": [KEY_N],
	"gear_up": [KEY_E], "gear_down": [KEY_Q], "camera": [KEY_C],
	"recover": [KEY_BACKSPACE], "pause": [KEY_ESCAPE], "ignition": [KEY_I],
	"lamp": [KEY_L], "left_indicator": [KEY_COMMA], "right_indicator": [KEY_PERIOD],
	"hazards": [KEY_H], "horn": [KEY_J], "wipers": [KEY_K], "force_off": [KEY_F8],
	"debug": [KEY_F3],
}
const JOY_BUTTONS := {
	"handbrake": JOY_BUTTON_A, "camera": JOY_BUTTON_X, "recover": JOY_BUTTON_Y,
	"gear_up": JOY_BUTTON_RIGHT_SHOULDER, "gear_down": JOY_BUTTON_LEFT_SHOULDER,
	"reverse": JOY_BUTTON_DPAD_DOWN, "forward": JOY_BUTTON_DPAD_UP,
	"pause": JOY_BUTTON_START, "lamp": JOY_BUTTON_DPAD_LEFT, "horn": JOY_BUTTON_B,
}

var steering := 0.0

static func install(remapped: Dictionary = {}, buttons: Dictionary = {}, gamepads := PackedInt32Array()) -> void:
	for name: String in KEYS:
		if not InputMap.has_action(name):
			InputMap.add_action(name, 0.08)
		InputMap.action_erase_events(name)
		for key: int in remapped.get(name, KEYS[name]):
			var key_event := InputEventKey.new()
			key_event.physical_keycode = key
			InputMap.action_add_event(name, key_event)
		for device in gamepads:
			if buttons.has(name) or JOY_BUTTONS.has(name):
				var button := InputEventJoypadButton.new()
				button.device = device
				button.button_index = buttons.get(name, JOY_BUTTONS.get(name, JOY_BUTTON_INVALID))
				InputMap.action_add_event(name, button)
	for device in gamepads:
		axis("steer_left", JOY_AXIS_LEFT_X, -1.0, device)
		axis("steer_right", JOY_AXIS_LEFT_X, 1.0, device)
		axis("accelerate", JOY_AXIS_TRIGGER_RIGHT, 1.0, device)
		axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0, device)

static func axis(action: String, index: int, value: float, device: int) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = index
	event.axis_value = value
	InputMap.action_add_event(action, event)

func sample(delta: float, gear: int, automatic: bool, assist: bool, ignition: bool) -> PackedFloat32Array:
	var target := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	steering = move_toward(steering, target, delta * (5.5 if absf(target) < absf(steering) else 2.6))
	var request := NO_SHIFT
	if Input.is_action_just_pressed("reverse"):
		request = -1
	elif Input.is_action_just_pressed("neutral"):
		request = 0
	elif Input.is_action_just_pressed("forward"):
		request = 1
	elif not automatic:
		if Input.is_action_just_pressed("gear_up"):
			request = mini(gear + 1, 5)
		elif Input.is_action_just_pressed("gear_down"):
			request = maxi(gear - 1, 0)
	return PackedFloat32Array([steering, Input.get_action_strength("accelerate"), Input.get_action_strength("brake"),
		Input.get_action_strength("clutch"), Input.get_action_strength("handbrake"),
		request, float(automatic), float(assist), float(ignition)])

static func parking() -> PackedFloat32Array:
	return PackedFloat32Array([0, 0, 1, 1, 1, NO_SHIFT, 1, 1, 1])
