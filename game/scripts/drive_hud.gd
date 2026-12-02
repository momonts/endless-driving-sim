extends Control

const UI = preload("res://scripts/drive_menu.gd")

var plate: PanelContainer
var digits: Label
var gear_readout: Label
var debug_readout: Label
var note: Label
var cooldown := 0.0

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UI.make_theme()
	plate = PanelContainer.new()
	plate.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	plate.offset_left = -268
	plate.offset_right = -23
	plate.offset_top = -111
	plate.offset_bottom = -23
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", UI.block(Color(0.06, 0.10, 0.12, 0.83), 10, 13))
	add_child(plate)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	plate.add_child(row)
	var speed_box := VBoxContainer.new()
	row.add_child(speed_box)
	digits = UI.label(speed_box, "000", 33, UI.INK)
	UI.label(speed_box, "km/h", 14, UI.MUTED)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	gear_readout = UI.label(details, "D  1", 19, UI.GOLD)
	note = UI.label(self, "", 17, UI.GOLD)
	note.position = Vector2(22, 21)
	debug_readout = UI.label(self, "", 15, UI.INK)
	debug_readout.position = Vector2(22, 60)
	debug_readout.add_theme_constant_override("outline_size", 6)
	debug_readout.add_theme_color_override("font_outline_color", Color("#202528"))
	hide()

func update_for(session: Node, delta: float) -> void:
	if session == null:
		hide()
		return
	plate.visible = not session.cockpit
	note.text = session.message
	if note.text.is_empty():
		if session.hardware.armed_id >= 0:
			note.text = "Wheel force active · F8 stops output"
		elif not session.hardware.feedback_issue.is_empty():
			note.text = session.hardware.feedback_issue
		elif session.hardware.feedback_requested():
			note.text = session.hardware.status()
	debug_readout.visible = session.debugging
	cooldown -= delta
	if cooldown > 0.0:
		return
	cooldown = 0.10
	var car: RigidBody3D = session.car
	digits.text = "%03d" % roundi(absf(car.heading_speed) * 3.6)
	var gear: String = ["R", "N", "1", "2", "3", "4", "5"][car.gear + 1]
	gear_readout.text = gear + "\n%04d rpm" % roundi(car.rpm)
	if session.debugging:
		var world: Node3D = session.world
		var cell: Vector2i = world.coordinate(car.position)
		debug_readout.text = "%d FPS · %.1f ms\nSeed %d  ·  chunk %d, %d\nTiles %d  ·  queue %d  ·  cache %d  ·  rebases %d\nTraffic %d  ·  time %05.2f  ·  wet %.2f\nSlip %+.2f / %+.2f  ·  aligning %+.2f Nm  ·  output %+.3f\n%s" % [
			Engine.get_frames_per_second(), delta * 1000.0, world.seed_value,
			world.origin_x + cell.x, world.origin_z + cell.y, world.active.size(),
			world.requested.size() + world.accepted.size(), world.retained.size(), world.rebases,
			session.traffic.actors.size(), session.weather.hours, session.weather.wetness,
			car.slip[0], car.slip[1], car.steering_torque, car.force_command, session.hardware.status()]
