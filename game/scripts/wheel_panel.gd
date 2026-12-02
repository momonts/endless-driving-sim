extends PanelContainer

signal finished(arm_for_drive: bool)

const InputProfile = preload("res://scripts/wheel_input.gd")
const AXIS_LABELS := {
	"steer": "Steering", "accelerate": "Accelerator", "brake": "Brake",
	"clutch": "Clutch", "handbrake": "Handbrake axis",
}
const DETECT_TRAVEL := 0.20

enum Capture { IDLE, AXIS, ENDPOINT, STEER_RIGHT, SWITCH }

var profile: InputProfile
var allow_arm := true
var device_list: OptionButton
var capture_hint: Label
var capture_button: Button
var cancel_button: Button
var clear_confirmation: ConfirmationDialog
var feedback_device: Label
var status: Label
var consent: CheckBox
var pulse_buttons: Array[Button] = []
var enable_button: Button
var disable_button: Button
var rows: Dictionary = {}
var seen: Array[int] = []
var capture := Capture.IDLE
var action := ""
var initial: Dictionary = {}
var axis_device := -1
var axis_index := -1
var rest := 0.0
var left := 0.0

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

	var tabs := TabContainer.new()
	tabs.custom_minimum_size.x = 680.0
	column.add_child(tabs)
	_build_controls(tabs)
	_build_feedback(tabs)
	tabs.tab_changed.connect(_change_tab)

	status = label(column, "")
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	action_button(column, "Save and close", _close.bind(false))
	_refresh_devices()
	_update_panel()

func _build_controls(tabs: TabContainer) -> void:
	var controls := VBoxContainer.new()
	controls.name = "Bindings"
	tabs.add_child(controls)
	var source := HBoxContainer.new()
	controls.add_child(source)
	label(source, "Input device")
	device_list = OptionButton.new()
	device_list.fit_to_longest_item = false
	device_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source.add_child(device_list)
	device_list.item_selected.connect(func(_index: int) -> void: _cancel_capture())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 284.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	controls.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	label(list, "Axes", 18)
	for key: String in InputProfile.AXES:
		_add_binding_row(list, key, AXIS_LABELS[key], true)
	label(list, "Buttons, hats and gears", 18)
	for key: String in InputProfile.SWITCHES:
		_add_binding_row(list, key, "Handbrake button" if key == "Handbrake" else key, false)

	capture_hint = label(controls, "")
	capture_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	capture_hint.custom_minimum_size.y = 44.0
	var actions := HBoxContainer.new()
	controls.add_child(actions)
	capture_button = action_button(actions, "Capture endpoint", _capture_endpoint)
	cancel_button = action_button(actions, "Cancel binding", _cancel_capture)
	clear_confirmation = ConfirmationDialog.new()
	clear_confirmation.title = "Clear wheel bindings?"
	clear_confirmation.dialog_text = "Remove every saved wheel, pedal and shifter binding?"
	clear_confirmation.ok_button_text = "Clear all wheel bindings"
	clear_confirmation.confirmed.connect(_clear_all)
	add_child(clear_confirmation)
	action_button(actions, "Clear all wheel bindings", clear_confirmation.popup_centered)

func _add_binding_row(parent: Control, key: String, caption: String, axis: bool) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	label(row, caption).custom_minimum_size.x = 170.0
	var assigned := label(row, "Unassigned")
	assigned.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	assigned.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bind := action_button(row, "Bind", _start_capture.bind(key, axis))
	var clear := action_button(row, "Clear", _clear.bind(key, axis))
	rows[key] = {"assigned": assigned, "bind": bind, "clear": clear, "caption": caption, "axis": axis}

func _build_feedback(tabs: TabContainer) -> void:
	var feedback := VBoxContainer.new()
	feedback.name = "Force feedback"
	tabs.add_child(feedback)
	feedback_device = label(feedback, "")
	feedback_device.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tuning := HBoxContainer.new()
	feedback.add_child(tuning)
	number(tuning, "Gain", 0, 1, 0.01, profile.gain, func(value: float) -> void: profile.gain = value)
	number(tuning, "Cap", 0, 0.35, 0.01, profile.cap, func(value: float) -> void: profile.cap = value)
	number(tuning, "Degrees", 180, 1080, 10, profile.rotation, func(value: float) -> void: profile.rotation = value)
	var inverted := CheckBox.new()
	inverted.text = "Reverse force"
	inverted.button_pressed = profile.invert_force
	inverted.toggled.connect(func(value: bool) -> void: profile.invert_force = value)
	tuning.add_child(inverted)

	consent = CheckBox.new()
	consent.text = "Allow a brief, low-force test on the steering wheel"
	consent.toggled.connect(func(enabled: bool) -> void:
		if not enabled:
			profile.suspend_feedback())
	feedback.add_child(consent)
	var diagnostic := HBoxContainer.new()
	feedback.add_child(diagnostic)
	for direction in [-1.0, 1.0]:
		var pulse := Button.new()
		pulse.text = "Hold test left" if direction < 0 else "Hold test right"
		pulse.button_down.connect(_pulse.bind(direction))
		pulse.button_up.connect(profile.suspend_feedback)
		diagnostic.add_child(pulse)
		pulse_buttons.append(pulse)
	var actions := HBoxContainer.new()
	feedback.add_child(actions)
	if allow_arm:
		enable_button = action_button(actions, "Enable force feedback", _close.bind(true))
	disable_button = action_button(actions, "Disable force feedback", profile.disarm)
	label(feedback, "F8 stops force immediately.")

func _process(_delta: float) -> void:
	if not visible:
		return
	profile.poll()
	profile.tick_diagnostic()
	_refresh_devices()
	if capture == Capture.AXIS:
		_detect_axis()
	elif capture == Capture.SWITCH:
		_detect_switch()
	_update_panel()

func _refresh_devices() -> void:
	var ids: Array[int] = []
	for device: Dictionary in profile.devices:
		ids.append(device.id)
	if ids == seen and device_list.item_count > 0:
		return
	var keep := device_list.get_selected_id()
	device_list.clear()
	device_list.add_item("All connected devices", 0)
	device_list.select(0)
	for device: Dictionary in profile.devices:
		device_list.add_item("%s · #%d" % [device.name, device.id], device.id)
		if device.id == keep:
			device_list.select(device_list.item_count - 1)
	seen = ids
	if capture != Capture.IDLE:
		_cancel_capture("Devices changed. Choose Bind to try again.")

func _start_capture(key: String, axis: bool) -> void:
	_cancel_capture()
	profile.notice = ""
	action = key
	for device: Dictionary in profile.devices:
		if device_list.selected == 0 or device.id == device_list.get_selected_id():
			initial[device.id] = device.duplicate(true)
	if initial.is_empty():
		_cancel_capture("Connect a wheel, pedal set or shifter to bind a control.")
		return
	capture = Capture.AXIS if axis else Capture.SWITCH
	capture_hint.text = "Press the button or move the hat for %s." % rows[action].caption
	if axis:
		capture_hint.text = "Turn the wheel to the left." if action == "steer" else "Press %s." % rows[action].caption.to_lower()
	cancel_button.show()
	cancel_button.grab_focus()

func _cancel_capture(message := "") -> void:
	capture = Capture.IDLE
	initial.clear()
	axis_device = -1
	axis_index = -1
	capture_hint.text = message if not message.is_empty() else "Center the wheel and release the pedals before choosing Bind."

func _detect_axis() -> void:
	var strongest := DETECT_TRAVEL
	for id: int in initial:
		var device := profile.device_by_id(id)
		if device.is_empty():
			continue
		var before: PackedFloat32Array = initial[id].axes
		for i in range(mini(device.axes.size(), before.size())):
			var travel := absf(device.axes[i] - before[i])
			if travel > strongest:
				strongest = travel
				axis_device = id
				axis_index = i
				rest = before[i]
	if axis_index >= 0:
		capture = Capture.ENDPOINT
		capture_hint.text = "Hold the wheel at full left and choose Capture full left." if action == "steer" 			else "Hold %s fully pressed and choose Capture full press." % rows[action].caption.to_lower()

func _capture_endpoint() -> void:
	var sample := _axis_sample()
	if not _can_capture_endpoint(sample):
		return
	if action == "steer" and capture == Capture.ENDPOINT:
		left = sample
		capture = Capture.STEER_RIGHT
		capture_hint.text = "Hold the wheel at full right and choose Capture full right."
		return
	var device := profile.device_by_id(axis_device)
	var binding := profile.selector(device)
	binding.merge({"axis": axis_index, "range": Vector4(rest, left if action == "steer" else rest, sample, 0.035)})
	if action == "steer":
		profile.disarm()
	profile.axes[action] = binding
	_binding_saved()

func _axis_sample() -> float:
	var device := profile.device_by_id(axis_device)
	if device.is_empty() or axis_index < 0 or axis_index >= device.axes.size():
		return NAN
	return device.axes[axis_index]

func _can_capture_endpoint(sample: float) -> bool:
	if not is_finite(sample) or absf(sample - rest) < DETECT_TRAVEL:
		return false
	return capture == Capture.ENDPOINT or (capture == Capture.STEER_RIGHT and (sample - rest) * (left - rest) < 0)

func _detect_switch() -> void:
	for id: int in initial:
		var device := profile.device_by_id(id)
		var before: Dictionary = initial[id]
		if device.is_empty():
			continue
		for i in range(mini(device.buttons.size(), before.buttons.size())):
			if device.buttons[i] != 0 and before.buttons[i] == 0:
				_set_switch(device, i, 0)
				return
		var hats: PackedInt32Array = device.get("hats", PackedInt32Array())
		var old_hats: PackedInt32Array = before.get("hats", PackedInt32Array())
		for i in range(mini(hats.size(), old_hats.size())):
			if hats[i] != 0 and hats[i] != old_hats[i]:
				_set_switch(device, i, hats[i])
				return

func _set_switch(device: Dictionary, index: int, hat: int) -> void:
	var binding := profile.selector(device)
	binding.merge({"index": index, "hat": hat})
	profile.switches[action] = binding
	_binding_saved()

func _binding_saved() -> void:
	var caption: String = rows[action].caption
	_cancel_capture("%s assigned." % caption)
	profile.save_profile()

func _clear(key: String, axis: bool) -> void:
	_cancel_capture("%s cleared." % rows[key].caption)
	if axis:
		profile.axes.erase(key)
		if key == "steer":
			profile.disarm()
	else:
		profile.switches.erase(key)
	profile.save_profile()

func _clear_all() -> void:
	_cancel_capture("All wheel, pedal and shifter bindings cleared.")
	profile.disarm()
	profile.axes.clear()
	profile.switches.clear()
	profile.save_profile()

func _change_tab(_index: int) -> void:
	_cancel_capture()
	consent.button_pressed = false
	profile.suspend_feedback()

func _update_panel() -> void:
	for key: String in rows:
		var row: Dictionary = rows[key]
		var binding: Dictionary = profile.axes.get(key, {}) if row.axis else profile.switches.get(key, {})
		row.assigned.text = _binding_label(key, binding, row.axis)
		row.assigned.tooltip_text = row.assigned.text
		row.bind.disabled = profile.devices.is_empty()
		row.clear.disabled = binding.is_empty()
	capture_button.visible = capture == Capture.ENDPOINT or capture == Capture.STEER_RIGHT
	capture_button.disabled = not _can_capture_endpoint(_axis_sample())
	capture_button.text = "Capture full right" if capture == Capture.STEER_RIGHT 		else ("Capture full left" if action == "steer" else "Capture full press")
	cancel_button.visible = capture != Capture.IDLE

	var device := profile.steering_device()
	var supports_force: bool = not device.is_empty() and device.constant
	feedback_device.text = "Bind steering to a connected wheel." if device.is_empty() 		else ("Steering wheel · %s" % device.name)
	if not device.is_empty():
		var fallback := "Directional force available" if supports_force else "Directional force is unavailable on this device."
		feedback_device.text += "\n" + str(device.get("haptic_status", fallback))
	var requested := profile.feedback_requested()
	consent.disabled = not supports_force
	for pulse in pulse_buttons:
		pulse.disabled = not supports_force or not consent.button_pressed
	if enable_button != null:
		enable_button.text = "Apply force feedback settings" if requested else "Enable force feedback"
		enable_button.disabled = not supports_force
	disable_button.disabled = not requested
	status.text = profile.status()
	status.tooltip_text = status.text

func _binding_label(key: String, binding: Dictionary, axis: bool) -> String:
	if binding.is_empty():
		return "Unassigned"
	var device := profile.device_for(binding)
	if device.is_empty():
		return "Assigned · device disconnected"
	if axis:
		var value := NAN
		if profile.backend != null and binding.axis < device.axes.size():
			value = profile.backend.calibrate(device.axes[binding.axis], binding.range, key == "steer", binding.get("inverted", false))
		var live := " · %d%%" % roundi(value * 100.0) if is_finite(value) else ""
		return "%s · Axis %d%s" % [device.name, binding.axis + 1, live]
	var control := "Hat" if binding.get("hat", 0) > 0 else "Button"
	return "%s · %s %d" % [device.name, control, binding.index + 1]

func _pulse(direction: float) -> void:
	var device := profile.steering_device()
	if consent.button_pressed and get_window().has_focus() and not device.is_empty():
		profile.start_diagnostic(device.id, -direction if profile.invert_force else direction)

func _close(enable: bool) -> void:
	profile.suspend_feedback()
	profile.save_profile()
	finished.emit(enable)

func label(parent: Control, caption: String, size := 16) -> Label:
	var text := Label.new()
	text.text = caption
	text.add_theme_font_size_override("font_size", size)
	parent.add_child(text)
	return text

func action_button(parent: Control, caption: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(handler)
	parent.add_child(button)
	return button

func number(parent: Control, caption: String, low: float, high: float, step: float, value: float, handler: Callable) -> void:
	label(parent, caption)
	var input := SpinBox.new()
	input.min_value = low
	input.max_value = high
	input.step = step
	input.value = value
	input.value_changed.connect(handler)
	parent.add_child(input)
