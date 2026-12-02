extends PanelContainer

signal finished(arm_for_drive: bool)

const InputProfile = preload("res://scripts/wheel_input.gd")

var profile: InputProfile
var allow_arm := true
var device_list: OptionButton
var bind_action: OptionButton
var axis_number: SpinBox
var readout: Label
var status: Label
var consent: CheckBox
var seen := PackedInt32Array()
var rest := 0.0
var negative := 0.0
var learned_rest := false
var learned_left := false
var listening := false
var initial: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)
	label(column, "Wheel and pedals", 26)
	device_list = OptionButton.new()
	column.add_child(device_list)
	device_list.item_selected.connect(_capture_reset)
	bind_action = OptionButton.new()
	for action: String in InputProfile.AXES:
		bind_action.add_item(action.capitalize())
	for action: String in InputProfile.SWITCHES:
		bind_action.add_item(action)
	column.add_child(bind_action)
	bind_action.item_selected.connect(_capture_reset)
	var travel := HBoxContainer.new()
	column.add_child(travel)
	label(travel, "Axis")
	axis_number = SpinBox.new()
	axis_number.max_value = 63
	axis_number.value_changed.connect(func(_value: float) -> void: _capture_reset(0))
	travel.add_child(axis_number)
	action_button(travel, "Capture rest", _rest)
	action_button(travel, "Capture left", _left)
	action_button(travel, "Capture right / pressed", _finish_axis)
	var bindings := HBoxContainer.new()
	column.add_child(bindings)
	action_button(bindings, "Listen for button or hat", _listen)
	action_button(bindings, "Clear mapping", _clear)
	readout = label(column, "")
	status = label(column, "")
	var tuning := HBoxContainer.new()
	column.add_child(tuning)
	number(tuning, "Gain", 0, 1, 0.01, profile.gain, func(value: float) -> void: profile.gain = value)
	number(tuning, "Cap", 0, 0.35, 0.01, profile.cap, func(value: float) -> void: profile.cap = value)
	number(tuning, "Degrees", 180, 1080, 10, profile.rotation, func(value: float) -> void: profile.rotation = value)
	var inverted := CheckBox.new()
	inverted.text = "Reverse force"
	inverted.button_pressed = profile.invert_force
	inverted.toggled.connect(func(value: bool) -> void: profile.invert_force = value; profile.verified_id = -1)
	tuning.add_child(inverted)
	consent = CheckBox.new()
	consent.text = "I consent to a brief, low-force pulse on the selected wheel"
	column.add_child(consent)
	var diagnostic := HBoxContainer.new()
	column.add_child(diagnostic)
	for direction in [-1.0, 1.0]:
		var button := Button.new()
		button.text = "Hold test left" if direction < 0 else "Hold test right"
		button.button_down.connect(_pulse.bind(direction))
		button.button_up.connect(profile.disarm)
		diagnostic.add_child(button)
	action_button(diagnostic, "Both directions and timeout verified", _verified)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	action_button(actions, "Save and close", _close.bind(false))
	if allow_arm:
		action_button(actions, "Arm force for this drive", _close.bind(true))

func _process(_delta: float) -> void:
	if not visible:
		return
	profile.poll()
	profile.tick_diagnostic()
	var ids := PackedInt32Array()
	for device: Dictionary in profile.devices:
		ids.append(device.id)
	if ids != seen:
		var keep := device_list.get_selected_id()
		device_list.clear()
		for device: Dictionary in profile.devices:
			device_list.add_item("%s · #%d%s" % [
				device.name, device.id, " · directional" if device.constant else ""], device.id)
			if device.id == keep:
				device_list.select(device_list.item_count - 1)
		seen = ids
		_capture_reset(0)
	var selected := _device()
	if not selected.is_empty():
		var values := PackedStringArray()
		for index in range(mini(selected.axes.size(), 24)):
			values.append("%d:%+.2f" % [index, selected.axes[index]])
		readout.text = "Axes  " + "  ".join(values)
		if listening:
			_capture_switch(selected)
	else:
		readout.text = "Connect a wheel, pedal set or shifter to map its controls."
	status.text = profile.status()

func _device() -> Dictionary:
	return profile.device_by_id(device_list.get_selected_id())

func _capture_reset(_index: int) -> void:
	learned_rest = false
	learned_left = false
	listening = false
	profile.notice = ""
	consent.button_pressed = false
	profile.disarm()

func _rest() -> void:
	var sample := _axis()
	if is_finite(sample):
		rest = sample
		learned_rest = true
		profile.notice = "Rest captured"
	else:
		profile.notice = "Select a connected axis"

func _left() -> void:
	var sample := _axis()
	if learned_rest and is_finite(sample) and absf(sample - rest) > 0.075:
		negative = sample
		learned_left = true
		profile.notice = "Left travel captured"

func _finish_axis() -> void:
	if bind_action.selected >= InputProfile.AXES.size():
		profile.notice = "Choose an axis action"
		return
	var action: String = InputProfile.AXES.keys()[bind_action.selected]
	var positive := _axis()
	if not learned_rest or not is_finite(positive) or absf(positive - rest) < 0.075:
		profile.notice = "Capture the rest and full-travel positions"
		return
	if action == "steer" and (not learned_left or (negative - rest) * (positive - rest) >= 0):
		profile.notice = "Capture full left and right on either side of center"
		return
	var binding := profile.selector(_device())
	binding.merge({"axis": int(axis_number.value), "range": Vector4(rest, negative, positive, 0.035)})
	profile.axes[action] = binding
	if action == "steer":
		profile.verified_id = -1
	profile.notice = "%s mapped" % action.capitalize()
	profile.save_profile()

func _axis() -> float:
	var device := _device()
	var i := int(axis_number.value)
	return float(device.axes[i]) if not device.is_empty() and i < device.axes.size() else NAN

func _listen() -> void:
	initial = _device()
	if bind_action.selected < InputProfile.AXES.size() or initial.is_empty():
		profile.notice = "Select a button or hat action and connected device"
		return
	listening = true
	profile.notice = "Move the hat or press the control"

func _capture_switch(device: Dictionary) -> void:
	var binding := profile.selector(device)
	for i in range(device.buttons.size()):
		if device.buttons[i] != 0 and initial.buttons[i] == 0:
			binding.merge({"index": i, "hat": 0})
			break
	if not binding.has("index"):
		for i in range(device.hats.size()):
			if device.hats[i] != 0 and device.hats[i] != initial.hats[i]:
				binding.merge({"index": i, "hat": device.hats[i]})
				break
	if binding.has("index"):
		var action := bind_action.get_item_text(bind_action.selected)
		profile.switches[action] = binding
		listening = false
		profile.notice = "%s mapped" % action
		profile.save_profile()

func _clear() -> void:
	if bind_action.selected < InputProfile.AXES.size():
		profile.axes.erase(InputProfile.AXES.keys()[bind_action.selected])
		profile.verified_id = -1
	else:
		profile.switches.erase(bind_action.get_item_text(bind_action.selected))
	profile.disarm()
	profile.notice = "Mapping cleared"
	profile.save_profile()

func _pulse(direction: float) -> void:
	if consent.button_pressed and get_window().has_focus() and device_list.selected >= 0:
		profile.start_diagnostic(device_list.get_selected_id(), direction)

func _verified() -> void:
	var device := _device()
	if consent.button_pressed and not device.is_empty() and device.constant:
		profile.verified_id = device.id
		profile.notice = "Driver check confirmed for this connection"

func _close(arm: bool) -> void:
	profile.disarm()
	profile.save_profile()
	finished.emit(arm)

func label(parent: Control, caption: String, size := 16) -> Label:
	var text := Label.new()
	text.text = caption
	text.add_theme_font_size_override("font_size", size)
	parent.add_child(text)
	return text

func action_button(parent: Control, caption: String, handler: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(handler)
	parent.add_child(button)

func number(parent: Control, caption: String, low: float, high: float, step: float, value: float, handler: Callable) -> void:
	label(parent, caption)
	var input := SpinBox.new()
	input.min_value = low
	input.max_value = high
	input.step = step
	input.value = value
	input.value_changed.connect(handler)
	parent.add_child(input)
