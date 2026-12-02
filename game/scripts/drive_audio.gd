extends Node

var engine: AudioStreamPlayer
var tires: AudioStreamPlayer
var rain: AudioStreamPlayer
var wind: AudioStreamPlayer
var horn: AudioStreamPlayer
var master := 0.75
var motor_volume := 0.72
var ambience := 0.60

func begin(options: Dictionary) -> void:
	master = options.get("master_volume", 0.75)
	motor_volume = options.get("engine_volume", 0.72)
	ambience = options.get("ambient_volume", 0.60)
	if DisplayServer.get_name() == "headless":
		return
	engine = channel("engine")
	tires = channel("tires")
	rain = channel("rain")
	wind = channel("wind")
	horn = channel("horn")
	for player: AudioStreamPlayer in [engine, tires, rain, wind]:
		player.play()

func channel(clip: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var source := load("res://assets/audio/%s.wav" % clip) as AudioStreamWAV
	var loop := source.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(source.get_length() * source.mix_rate)
	player.stream = loop
	player.volume_db = -75.0
	add_child(player)
	return player

func update_mix(rpm: float, speed: float, throttle: float, slip: float, rain_amount: float, signal_horn: bool) -> void:
	if engine == null:
		return
	engine.pitch_scale = clampf(rpm / 2160.0, 0.38, 3.25)
	engine.volume_db = volume(master * motor_volume * smoothstep(340.0, 1100.0, rpm) * (0.37 + throttle * 0.57))
	tires.pitch_scale = clampf(0.75 + speed / 37.0, 0.75, 1.65)
	tires.volume_db = volume(master * ambience * clampf(speed / 41.0 + absf(slip) * 0.48, 0.0, 0.8))
	wind.volume_db = volume(master * ambience * (0.14 + clampf(speed / 60.0, 0.0, 0.57)))
	rain.volume_db = volume(master * ambience * rain_amount * 0.72)
	horn.volume_db = volume(master * 0.42)
	if signal_horn and not horn.playing:
		horn.play()
	elif not signal_horn and horn.playing:
		horn.stop()

static func volume(amount: float) -> float:
	return linear_to_db(maxf(0.00016, amount))
