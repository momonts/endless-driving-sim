extends Node3D

const Shapes = preload("res://scripts/hatchback.gd")
const Visual = preload("res://scripts/traffic_car.gd")

var lights: Array[MeshInstance3D] = []
var colors: Dictionary
var reversing: Array[MeshInstance3D] = []
var last := -1

func build() -> void:
	colors = {"brake": Visual.lit(Color("#ff513b"), 1.75), "tail": Visual.lit(Color("#a8433d"), 0.10),
		"front": Visual.lit(Color("#e8dbbf"), 0.10), "beam": Visual.lit(Color("#ffefcd"), 1.85),
		"reverse": Visual.lit(Color("#e5f2ee"), 1.5), "indicator": Visual.lit(Color("#ffb445"), 1.8),
		"idle": Shapes.finish(Color("#6e6253"))}
	for side in [-1.0, 1.0]:
		lights.append(Shapes.box(self, Vector3(0.258, 0.099, 0.04), Vector3(side * 0.56, 0.119, 2.032), colors.tail, 2))
		lights.append(Shapes.box(self, Vector3(0.245, 0.092, 0.05), Vector3(side * 0.55, 0.11, -2.055), colors.front, 2))
		lights.append(Shapes.box(self, Vector3(0.092, 0.086, 0.04), Vector3(side * 0.745, 0.112, 2.022), colors.idle, 2))
		lights.append(Shapes.box(self, Vector3(0.092, 0.086, 0.04), Vector3(side * 0.741, 0.104, -2.04), colors.idle, 2))
		reversing.append(Shapes.box(self, Vector3(0.105, 0.079, 0.041), Vector3(side * 0.40, 0.055, 2.031), colors.front, 2))

func update_lamps(brake: bool, reverse: bool, beam: bool, indicator: int, flash: bool) -> void:
	var code := int(brake) + 2 * int(reverse) + 4 * int(beam) + 8 * (indicator + 1) + 32 * int(flash)
	if code == last:
		return
	last = code
	for side in range(2):
		var turn := flash and (indicator == 2 or indicator == (side * 2 - 1))
		lights[side * 4].material_override = colors.brake if brake else colors.tail
		reversing[side].material_override = colors.reverse if reverse else colors.front
		lights[side * 4 + 1].material_override = colors.beam if beam else colors.front
		lights[side * 4 + 2].material_override = colors.indicator if turn else colors.idle
		lights[side * 4 + 3].material_override = colors.indicator if turn else colors.idle
