extends RefCounted

static func library_path() -> String:
	if OS.get_name() == "Windows":
		if OS.has_feature("editor"):
			return ProjectSettings.globalize_path("res://native/SDL3.dll")
		return OS.get_executable_path().get_base_dir().path_join("SDL3.dll")
	return ProjectSettings.globalize_path("res://native/libSDL3.so.0")

static func open() -> Object:
	var devices: Object = ClassDB.instantiate("DrivingDevices")
	devices.initialize(library_path())
	return devices
