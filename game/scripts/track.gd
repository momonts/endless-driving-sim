extends Node3D

const Shapes = preload("res://scripts/hatchback.gd")

func _ready() -> void:
	var soil := Shapes.finish(Color("#526850"))
	var pavement := Shapes.finish(Color("#3c4651"))
	var concrete := Shapes.finish(Color("#9a9690"))
	var paint := Shapes.finish(Color("#d5bc77"))
	surface(Vector3(420, 0.25, 580), Vector3(0, -0.244, -170), soil, 0.67)
	surface(Vector3(28, 0.15, 554), Vector3(0, -0.075, -170), pavement, 1.0)
	for x in [-13.4, 13.4]:
		Shapes.box(self, Vector3(0.10, 0.014, 554), Vector3(x, 0.007, -170), paint)
	for index in range(-12, 56):
		Shapes.box(self, Vector3(0.14, 0.014, 3.5), Vector3(0, 0.007, -index * 8.0), paint)
	surface(Vector3(1.2, 0.115, 82), Vector3(9.0, 0.0375, -82), concrete, 0.93)
	surface(Vector3(2.0, 0.80, 27), Vector3(-13.8, 0.4, -52), concrete, 0.95)
	surface(Vector3(27.0, 0.80, 1.0), Vector3(0, 0.4, -438), concrete, 0.95)
	for side in [-1, 1]:
		for index in range(10):
			var at := Vector3(side * (18.0 + (index % 3) * 3.0), 0.0, 20.0 - index * 43.0)
			Shapes.box(self, Vector3(0.38, 4.6, 0.38), at + Vector3.UP * 2.3, concrete)
			Shapes.box(self, Vector3(1.2, 0.24, 0.5), at + Vector3.UP * 4.55, paint)

func surface(size: Vector3, at: Vector3, material: Material, grip: float) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("grip", grip)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	Shapes.box(body, size, Vector3.ZERO, material)
