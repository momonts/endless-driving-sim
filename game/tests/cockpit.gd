extends SceneTree

const Cabin = preload("res://scripts/cockpit.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var cabin := Cabin.new()
	root.add_child(cabin)
	cabin.build({"mirrors": [true, false, true], "mirror_quality": 2})
	var pose := Transform3D.IDENTITY
	cabin.update_view(pose, 0.1, true, 71.0, 4210.0, 3, 0.61, 900.0, "LOW", true, 0.4)
	var mirrors := cabin.mirror_bank
	var unique := mirrors.cameras[0].position != mirrors.cameras[2].position and mirrors.cameras[2].basis.z.x != 0.0
	var masks := true
	for camera in mirrors.cameras:
		masks = masks and camera.cull_mask == 1
	var good := unique and masks and mirrors.cases[0].visible and not mirrors.cases[1].visible and mirrors.cases[2].visible
	good = good and cabin.speed_text.text == "071" and cabin.rpm_text.text == "4210 rpm" and cabin.shift_text.text == "3"
	good = good and absf(cabin.wheel.rotation.z) > 1.0 and cabin.wiper_left.rotation.z > 0.1
	cabin.update_view(pose, 0.1, false, 0.0, 0.0, 0, 0.0, 900.0, "", false, 0.0)
	good = good and not mirrors.cases[0].visible
	for name in ["engine", "tires", "rain", "wind", "horn"]:
		var sound := load("res://assets/audio/%s.wav" % name) as AudioStreamWAV
		good = good and sound != null and sound.get_length() >= 0.9
	print("PASS: Dashboard, wiper, steering, mirror states and original audio streams" if good else "FAIL: cockpit")
	quit(0 if good else 1)
