extends SceneTree

const DeviceRuntime = preload("res://scripts/device_runtime.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not ClassDB.can_instantiate("DrivingDevices"):
		printerr("Build and import the native extension first.")
		quit(1)
		return
	var devices := DeviceRuntime.open()
	print(devices.status())
	var samples: Array = devices.poll()
	if samples.is_empty():
		print("No SDL3 joystick appeared in this scan.")
	for device: Dictionary in samples:
		print("%s (instance %s): %d axes, %d buttons, %d hats, constant force: %s" % [
			device.name, device.id, device.axes.size(), device.buttons.size(), device.hats.size(), device.constant])
	devices.shutdown()
	quit(0)
