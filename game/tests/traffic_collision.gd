extends SceneTree

const Car = preload("res://scripts/player_car.gd")
const Npc = preload("res://scripts/traffic_car.gd")
const Track = preload("res://scripts/track.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.add_child(Track.new())
	var player := Car.new()
	player.position = Vector3(1, 0.65, 9)
	root.add_child(player)
	var other := Npc.new()
	other.position = Vector3(1, 0.61, 16)
	root.add_child(other)
	other.build(0.4, Npc.assets())
	other.target = Vector3(1, 0.61, 6)
	other.speed = 10.0
	var stopped := false
	for _tick in range(180):
		await physics_frame
		stopped = other.follow(1.0 / 120.0, player.position, false, false) or stopped
	var gap := other.position.z - player.position.z
	var good := stopped and gap > 3.65 and gap < 5.2 and player.linear_velocity.length() < 0.8
	print("%s: nearby traffic collision proxy stopped on the player, gap %.2f m" % ["PASS" if good else "FAIL", gap])
	quit(0 if good else 1)
