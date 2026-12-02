extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not ClassDB.can_instantiate("DrivingNative"):
		printerr("The native extension did not register DrivingNative.")
		quit(1)
		return
	var native = ClassDB.instantiate("DrivingNative")
	if native.protocol_version() != 1:
		printerr("Unexpected native simulation protocol.")
		quit(1)
		return
	var main := load("res://scenes/main.tscn") as PackedScene
	root.add_child(main.instantiate())
	await process_frame
	print("PASS: Main 3D scene and native simulation protocol")
	quit(0)
