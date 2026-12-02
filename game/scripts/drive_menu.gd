extends Control

const Prefs = preload("res://scripts/preferences.gd")
const DriveInput = preload("res://scripts/drive_input.gd")
const INK := Color("#e9e3d3")
const MUTED := Color("#afbec0")
const GOLD := Color("#ecc08a")
const PANEL := Color(0.08, 0.12, 0.15, 0.94)

signal action_requested(action: String)
signal drive_requested(config: Dictionary)
signal preferences_requested(options: Dictionary)

var page := "home"
var controls: VBoxContainer
var settings: Dictionary
var content: Control
var shade: TextureRect
var waiting := ""
var binding_readout: Label
var binding_list: OptionButton
var seed_text: LineEdit
var warning: Label
var active_drive := false

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = make_theme()
	shade = TextureRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.34, 0.79, 1.0])
	fade.colors = PackedColorArray([Color(0.048, 0.079, 0.103, 0.98), Color(0.06, 0.09, 0.112, 0.84),
		Color(0.08, 0.10, 0.12, 0.12), Color(0.15, 0.15, 0.15, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.width = 512
	texture.height = 8
	texture.fill_from = Vector2(0.0, 0)
	texture.fill_to = Vector2(1, 0)
	shade.texture = texture
	add_child(shade)

func transition(next: String, width: float, panel: bool) -> VBoxContainer:
	page = next
	waiting = ""
	if content != null:
		remove_child(content)
		content.queue_free()
	content = PanelContainer.new()
	content.position = Vector2(62, 54 if panel else 88)
	content.custom_minimum_size.x = width
	(content as PanelContainer).add_theme_stylebox_override("panel",
		block(PANEL if panel else Color.TRANSPARENT, 11, 22 if panel else 0))
	add_child(content)
	controls = VBoxContainer.new()
	controls.add_theme_constant_override("separation", 10 if panel else 12)
	content.add_child(controls)
	visible = true
	return controls

func home() -> void:
	var column := transition("home", 372, false)
	var top := label(column, "Endless Driving\nSimulator", 62, INK)
	top.add_theme_constant_override("line_spacing", -10)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 28
	column.add_child(spacer)
	var quick := button(column, "Quick Drive", _quick, true)
	button(column, "New Drive", action_requested.emit.bind("new"))
	button(column, "Settings", action_requested.emit.bind("settings"))
	button(column, "Controls", action_requested.emit.bind("controls"))
	button(column, "Quit", action_requested.emit.bind("quit"))
	quick.grab_focus()

func _quick() -> void:
	drive_requested.emit({})

func new_drive(defaults: Dictionary) -> void:
	var column := transition("new", 470, true)
	label(column, "New Drive", 38, INK)
	var row := field(column, "World seed")
	seed_text = LineEdit.new()
	seed_text.placeholder_text = "Random"
	seed_text.max_length = 24
	row.add_child(seed_text)
	var region := select(column, "Starting area", ["City", "Suburbs", "Countryside", "Highway"], 0)
	var when := select(column, "Time of day", ["Morning", "Midday", "Evening", "Night"], 0)
	var climate := select(column, "Weather", ["Clear", "Overcast", "Rain", "Changing"], 3)
	var transmission := select(column, "Transmission", ["Automatic", "Manual"], 0)
	var assists := toggle(column, "Driving assists", "Auto-clutch and ABS", defaults.assist)
	var density := slider(column, "Traffic", defaults.density, 0.0, 1.15, 0.05)
	warning = label(column, "", 16, GOLD)
	warning.custom_minimum_size.y = 22
	var row_actions := buttons(column)
	button(row_actions, "Start driving", func() -> void:
		var seed: Variant = Prefs.parse_seed(seed_text.text)
		if seed is String:
			warning.text = seed
			return
		var hours: float = [8.5, 12.0, 17.7, 23.5][when.selected]
		drive_requested.emit({"seed": seed, "region": region.selected, "hours": hours, "weather": climate.selected,
			"automatic": transmission.selected == 0, "assist": assists.button_pressed, "density": density.value}), true)
	button(row_actions, "Back", action_requested.emit.bind("back"))

func paused(seed_number: int) -> void:
	var column := transition("paused", 360, true)
	label(column, "Drive paused", 38, INK)
	label(column, "World seed  %d" % seed_number, 17, MUTED)
	var resume := button(column, "Resume", action_requested.emit.bind("resume"), true)
	button(column, "Recover to road", action_requested.emit.bind("recover"))
	button(column, "Wheel and pedals", action_requested.emit.bind("wheel"))
	button(column, "Settings", action_requested.emit.bind("settings"))
	button(column, "Controls", action_requested.emit.bind("controls"))
	button(column, "End drive", action_requested.emit.bind("end"))
	resume.grab_focus()

func settings_page(options: Dictionary) -> void:
	settings = options.duplicate(true)
	var shell := transition("settings", 540, true)
	label(shell, "Settings", 38, INK)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(500, 433)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	scroll.add_child(column)
	option(column, "Resolution", "resolution", ["1280 × 720", "1600 × 900", "1920 × 1080", "2560 × 1440"])
	option(column, "Render scale", "scale", ["60%", "75%", "90%", "100%"])
	check(column, "Display mode", "fullscreen", "Fullscreen")
	option(column, "Draw distance", "draw", ["Near", "Standard", "Far"])
	option(column, "Vegetation", "vegetation", ["Off", "Sparse", "Full"])
	check(column, "Sun shadows", "shadows", "Enabled")
	check(column, "Rain particles", "rain_visuals", "Enabled")
	option(column, "Mirror quality", "mirror_quality", ["Off", "Low · 10 Hz", "High · 15 Hz"])
	for index in range(3):
		var name: String = ["Rear-view mirror", "Left mirror", "Right mirror"][index]
		var selected := toggle(column, name, "Enabled", settings.mirrors[index])
		selected.toggled.connect(func(value: bool) -> void: settings.mirrors[index] = value)
	range_setting(column, "Master volume", "master_volume", 1.0, 0.05)
	range_setting(column, "Engine volume", "engine_volume", 1.0, 0.05)
	range_setting(column, "Ambient volume", "ambient_volume", 1.0, 0.05)
	range_setting(column, "Default traffic", "density", 1.15, 0.05)
	check(column, "Default assists", "assist", "Auto-clutch and ABS")
	var minutes := SpinBox.new()
	minutes.min_value = 3.0
	minutes.max_value = 180.0
	minutes.step = 1.0
	minutes.value = settings.day_minutes
	minutes.value_changed.connect(func(value: float) -> void: settings.day_minutes = value)
	field(column, "Minutes per day").add_child(minutes)
	var actions := buttons(shell)
	button(actions, "Apply", func() -> void: preferences_requested.emit(settings), true)
	button(actions, "Wheel and pedals", action_requested.emit.bind("wheel"))
	button(actions, "Back", action_requested.emit.bind("back"))

func control_page(options: Dictionary) -> void:
	settings = options.duplicate(true)
	var column := transition("controls", 520, true)
	label(column, "Controls", 38, INK)
	for copy in ["W S   Accelerate / brake     A D   Steer",
			"F R N   Drive / reverse / neutral     Q E   Shift",
			"Shift   Clutch     Space   Handbrake     C   Camera",
			"L   Lights     , .   Indicators     H   Hazards",
			"J   Horn     K   Wipers     I   Ignition",
			"Backspace   Recover     Esc   Pause     F3   Diagnostics",
			"F2   Wheel setup     F8   Force off"]:
		label(column, copy, 17, MUTED)
	var bind := HBoxContainer.new()
	column.add_child(bind)
	binding_list = OptionButton.new()
	for name: String in DriveInput.KEYS:
		binding_list.add_item(name.replace("_", " ").capitalize())
	bind.add_child(binding_list)
	button(bind, "Change binding", _listen_binding)
	button(bind, "Restore defaults", _reset_bindings)
	binding_readout = label(column, "", 16, GOLD)
	binding_list.item_selected.connect(_show_binding)
	_show_binding(0)
	var actions := buttons(column)
	button(actions, "Save bindings", func() -> void: preferences_requested.emit(settings), true)
	button(actions, "Back", action_requested.emit.bind("back"))

func _show_binding(index: int) -> void:
	waiting = ""
	var name: String = DriveInput.KEYS.keys()[index]
	var keys: Array = settings.controls.get(name, DriveInput.KEYS[name])
	var key_text := OS.get_keycode_string(keys[0])
	var joy: int = settings.buttons.get(name, DriveInput.JOY_BUTTONS.get(name, -1))
	binding_readout.text = "%s%s" % [key_text, "  ·  Controller button %d" % joy if joy >= 0 else ""]

func _listen_binding() -> void:
	waiting = DriveInput.KEYS.keys()[binding_list.selected]
	binding_readout.text = "Press a key or controller button."

func _reset_bindings() -> void:
	settings.controls.clear()
	settings.buttons.clear()
	_show_binding(binding_list.selected)

func consume_binding(event: InputEvent) -> bool:
	if waiting.is_empty() or page != "controls":
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode != KEY_ESCAPE:
			settings.controls[waiting] = [event.physical_keycode]
		_show_binding(binding_list.selected)
		return true
	if event is InputEventJoypadButton and event.pressed:
		settings.buttons[waiting] = event.button_index
		_show_binding(binding_list.selected)
		return true
	return false

func option(column: VBoxContainer, title: String, key: String, choices: Array) -> void:
	var item := select(column, title, choices, settings[key])
	item.item_selected.connect(func(value: int) -> void: settings[key] = value)

func check(column: VBoxContainer, title: String, key: String, detail: String) -> void:
	var item := toggle(column, title, detail, settings[key])
	item.toggled.connect(func(value: bool) -> void: settings[key] = value)

func range_setting(column: VBoxContainer, title: String, key: String, high: float, step: float) -> void:
	var item := slider(column, title, settings[key], 0.0, high, step)
	item.value_changed.connect(func(value: float) -> void: settings[key] = value)

func field(parent: Control, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var caption := label(row, title, 17, INK)
	caption.custom_minimum_size.x = 172
	return row

func select(parent: Control, title: String, choices: Array, current: int) -> OptionButton:
	var list := OptionButton.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice: String in choices:
		list.add_item(choice)
	list.select(current)
	field(parent, title).add_child(list)
	return list

func toggle(parent: Control, title: String, detail: String, value: bool) -> CheckBox:
	var item := CheckBox.new()
	item.text = detail
	item.button_pressed = value
	field(parent, title).add_child(item)
	return item

func slider(parent: Control, title: String, value: float, low: float, high: float, step: float) -> HSlider:
	var line := field(parent, title)
	var slider_bar := HSlider.new()
	slider_bar.custom_minimum_size.x = 135
	slider_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider_bar.min_value = low
	slider_bar.max_value = high
	slider_bar.step = step
	slider_bar.value = value
	line.add_child(slider_bar)
	var amount := label(line, "%d%%" % roundi(value * 100.0), 16, MUTED)
	amount.custom_minimum_size.x = 56
	slider_bar.value_changed.connect(func(next: float) -> void: amount.text = "%d%%" % roundi(next * 100.0))
	return slider_bar

static func label(parent: Node, caption: String, size: int, color: Color) -> Label:
	var text := Label.new()
	text.text = caption
	text.add_theme_font_size_override("font_size", size)
	text.add_theme_color_override("font_color", color)
	parent.add_child(text)
	return text

static func buttons(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

static func button(parent: Control, text: String, callback: Callable, primary := false) -> Button:
	var item := Button.new()
	item.text = text
	item.custom_minimum_size.y = 42
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.pressed.connect(callback)
	if primary:
		item.add_theme_stylebox_override("normal", block(GOLD, 7, 16))
		item.add_theme_stylebox_override("hover", block(Color("#f8d5a1"), 7, 16))
		item.add_theme_stylebox_override("pressed", block(Color("#cfaa78"), 7, 16))
		for name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			item.add_theme_color_override(name, Color("#20262a"))
	parent.add_child(item)
	return item

static func block(color: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = clampi(padding, 0, 15)
	style.content_margin_bottom = clampi(padding, 0, 15)
	return style

static func make_theme() -> Theme:
	var styling := Theme.new()
	styling.default_font_size = 17
	for item in ["Button", "OptionButton", "LineEdit", "CheckBox", "Label", "SpinBox"]:
		styling.set_color("font_color", item, INK)
		styling.set_color("font_hover_color", item, Color("#fff4df"))
		styling.set_color("font_pressed_color", item, Color("#fff4df"))
	var panel_style := block(Color(0.14, 0.20, 0.23, 0.94), 7, 12)
	var focus := block(Color.TRANSPARENT, 7, 12)
	focus.set_border_width_all(2)
	focus.border_color = GOLD
	for item in ["Button", "OptionButton", "LineEdit"]:
		styling.set_stylebox("normal", item, panel_style)
		styling.set_stylebox("hover", item, block(Color("#39484c"), 7, 12))
		styling.set_stylebox("pressed", item, block(Color("#4b595b"), 7, 12))
		styling.set_stylebox("focus", item, focus)
	return styling
