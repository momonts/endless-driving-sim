extends RefCounted

const PATH := "user://preferences.cfg"
const DriveInput = preload("res://scripts/drive_input.gd")
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const DRAW := [290.0, 420.0, 610.0]
const RADII := [2, 3, 5]
const SCALES := [0.60, 0.75, 0.90, 1.0]
const DEFAULTS := {
	"resolution": 0, "fullscreen": false, "scale": 3, "draw": 1, "vegetation": 1,
	"shadows": false, "rain_visuals": true, "mirror_quality": 1, "mirrors": [true, true, true],
	"master_volume": 0.76, "engine_volume": 0.70, "ambient_volume": 0.62,
	"density": 1.0, "assist": true, "day_minutes": 60.0, "controls": {}, "buttons": {},
}

static func defaults() -> Dictionary:
	return DEFAULTS.duplicate(true)

static func read(path := PATH) -> Dictionary:
	var file := ConfigFile.new()
	if file.load(path) != OK or file.get_value("preferences", "version", 0) != 1:
		return defaults()
	var data: Variant = file.get_value("preferences", "values", {})
	return normalize(data) if data is Dictionary else defaults()

static func save(values: Dictionary, path := PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value("preferences", "version", 1)
	file.set_value("preferences", "values", normalize(values))
	var temporary := path + ".new"
	var result := file.save(temporary)
	if result != OK:
		return result
	result = DirAccess.rename_absolute(temporary, path)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result

static func normalize(values: Dictionary) -> Dictionary:
	var settings := defaults()
	var last_option := {"resolution": RESOLUTIONS.size() - 1, "scale": SCALES.size() - 1,
		"draw": DRAW.size() - 1, "vegetation": 2, "mirror_quality": 2}
	for option: String in last_option:
		if values.get(option) is int and values[option] >= 0 and values[option] <= last_option[option]:
			settings[option] = values[option]
	for option in ["fullscreen", "shadows", "rain_visuals", "assist"]:
		if values.get(option) is bool:
			settings[option] = values[option]
	for option in ["master_volume", "engine_volume", "ambient_volume", "density"]:
		var range_max := 1.15 if option == "density" else 1.0
		settings[option] = finite(values.get(option), DEFAULTS[option], 0.0, range_max)
	settings.day_minutes = finite(values.get("day_minutes"), 60.0, 3.0, 180.0)
	if values.get("mirrors") is Array and values.mirrors.size() == 3:
		for index in range(3):
			if values.mirrors[index] is bool:
				settings.mirrors[index] = values.mirrors[index]
	if values.get("controls") is Dictionary:
		for action: String in DriveInput.KEYS:
			var remap: Variant = values.controls.get(action)
			if remap is Array and remap.size() == 1 and remap[0] is int and remap[0] > 0 and remap[0] < (1 << 26):
				settings.controls[action] = remap.duplicate()
	if values.get("buttons") is Dictionary:
		for action: String in DriveInput.KEYS:
			var button: Variant = values.buttons.get(action)
			if button is int and button >= 0 and button < JOY_BUTTON_MAX:
				settings.buttons[action] = button
	return settings

static func finite(value: Variant, fallback: float, low: float, high: float) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), low, high)
	return fallback

static func parse_seed(value: String) -> Variant:
	var text := value.strip_edges()
	if text.is_empty():
		return null
	var negative := text.begins_with("-")
	var digits := text.substr(1) if negative or text.begins_with("+") else text
	if digits.is_empty():
		return "Use a whole number or leave the seed blank."
	for character in digits:
		if character < "0" or character > "9":
			return "Use a whole number or leave the seed blank."
	while digits.length() > 1 and digits.begins_with("0"):
		digits = digits.substr(1)
	var limit := "9223372036854775808" if negative else "9223372036854775807"
	if digits.length() > limit.length() or (digits.length() == limit.length() and digits > limit):
		return "That seed is outside the signed 64-bit range."
	return (("-" if negative else "") + digits).to_int()
