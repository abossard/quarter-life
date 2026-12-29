extends "res://dev/film/film_scene.gd"
## Not for the public: one picture from each of many places around a desk, to choose from. --desk=w-counter

const PLACES := [
	[Vector3(0.75, 1.72, -0.75), 38.0], [Vector3(-0.75, 1.72, -0.75), 38.0], [Vector3(0.95, 1.36, -0.15), 38.0], [Vector3(-0.95, 1.36, -0.15), 38.0],
	[Vector3(1.0, 1.55, -0.55), 38.0], [Vector3(-1.0, 1.55, -0.55), 38.0], [Vector3(0.0, 1.95, -1.1), 34.0], [Vector3(1.6, 1.5, 0.1), 34.0],
	[Vector3(-1.6, 1.5, 0.1), 34.0], [Vector3(1.9, 1.7, 1.2), 44.0], [Vector3(-1.9, 1.7, 1.2), 44.0], [Vector3(0.62, 1.42, -0.42), 44.0],
]

func rooms() -> Array:
	return [str(Net.user_arg("room"))]

func set_stage() -> void:
	use_camera()
	cut(by_desk(Net.user_arg("desk"), Vector3(0, 1.8, 2.0)), person(Net.user_arg("desk")), 50.0)
	await wait(2.5)

func play() -> void:
	cam.sway = 0.0
	var who := Net.user_arg("desk")
	for p: Array in PLACES:
		cut(by_desk(who, p[0]), person(who), p[1])
		for i in 3:
			await get_tree().process_frame
