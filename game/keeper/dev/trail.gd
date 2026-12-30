extends Node3D
## The arrows of the guide on a piece of floor with a corner and a flight of steps: a small stage, without a keep.
## tools/shot.sh res://keeper/dev/trail.gd OUT [--only=corner,steps,low]

const STEPS := 9
const RISE := 0.2
const RUN := 0.3

var eye := Camera3D.new()
var trail := GuideTrail.new()
var drone := GuideDrone.new()
var _path := PackedVector3Array([Vector3(0, 0.2, 3.0), Vector3(0, 0.2, -1.6), Vector3(3.0, 0.2, -2.2), Vector3(3.0 + STEPS * RUN, 0.2 + STEPS * RISE, -2.2), Vector3(8.4, 0.2 + STEPS * RISE, -2.2)])

func _ready() -> void:
	Settings.quality = 1
	var air := WorldEnvironment.new()
	air.environment = Moods.make(Level.MOOD)
	add_child(air)
	var k := MeshKit.new()
	k.box(LevelMats.paving(), Vector3(0.5, -0.05, 0), Vector3(9, 0.1, 9), 0.0)
	k.box(LevelMats.wall(), Vector3(1.9, 1.5, 1.0), Vector3(0.3, 3.0, 4.6), 0.0)
	_solid(Vector3(0.5, -0.05, 0), Vector3(9, 0.1, 9))
	for i in STEPS:
		var size := Vector3(RUN if i < STEPS - 1 else 3.0, (i + 1) * RISE, 1.8)
		var at := Vector3(3.0 + i * RUN + size.x * 0.5, size.y * 0.5, -2.2)
		k.box(LevelMats.ashlar(), at, size, 0.01)
		_solid(at, size)
	add_child(k.instance("Stage"))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.4, 2.8, 0.5)
	lamp.omni_range = 9.0
	lamp.light_color = Color(1.0, 0.8, 0.6)
	lamp.light_energy = 1.6
	add_child(lamp)
	add_child(trail)
	add_child(drone)
	drone.build("Research")
	drone.appear()
	add_child(eye)
	eye.current = true

func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	KeepParts.collide_box(body, at, size, Basis.IDENTITY)
	add_child(body)

func _look(from: Vector3, to: Vector3, fov: float, along: float) -> void:
	trail.lay(_path, along, Guide.length_of(_path))
	var goal := Guide.point_at(_path, along + 3.6) + Vector3(0, 1.7, 0)
	drone.global_position = goal
	drone.fly_to(goal, goal + Vector3(1, 0, 0))
	eye.fov = fov
	eye.look_at_from_position(from, to)

func shots() -> Array[Dictionary]:
	return [
		{"name": "corner", "wait": 20, "do": _look.bind(Vector3(0, 1.65, 3.2), Vector3(0.6, 0.6, -1.4), 74.0, 0.0)},
		{"name": "steps", "wait": 20, "do": _look.bind(Vector3(1.0, 1.65, -2.0), Vector3(4.2, 0.9, -2.2), 70.0, 5.6)},
		{"name": "low", "wait": 20, "do": _look.bind(Vector3(2.9, 0.75, 0.2), Vector3(4.4, 0.8, -2.2), 55.0, 5.6)},
	]
