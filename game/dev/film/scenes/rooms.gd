extends "res://dev/film/film_scene.gd"
## Eight rooms, two seconds each, while the manager tells about them by radio. The order goes by what the manager says.

## session, from, to and look in the space of the room, field of view
const VIEWS := [
	["s-times", Vector3(1.6, 1.75, -1.2), Vector3(0.9, 1.9, -2.6), Vector3(-0.8, 2.2, -14), 78.0],
	["s-tides", Vector3(-1.5, 1.7, -1.2), Vector3(-0.6, 1.8, -2.6), Vector3(0.8, 2.6, -14), 78.0],
	["s-infra", Vector3(-1.5, 1.8, -1.2), Vector3(-0.7, 2.0, -2.8), Vector3(0.8, 2.0, -14), 78.0],
	["s-tickets", Vector3(-1.4, 1.8, -1.2), Vector3(-0.6, 2.0, -2.6), Vector3(0.6, 1.9, -14), 78.0],
	["s-checkout", Vector3(1.4, 1.75, -1.3), Vector3(0.6, 1.9, -2.5), Vector3(-0.6, 1.8, -13), 78.0],
	["s-kitchen", Vector3(-1.4, 1.75, -1.2), Vector3(-0.5, 1.9, -2.8), Vector3(0.6, 2.0, -14), 78.0],
	["s-radio", Vector3(1.4, 1.75, -1.2), Vector3(0.5, 1.9, -2.4), Vector3(-0.6, 1.8, -13), 78.0],
	["s-manual", Vector3(1.4, 1.75, -1.2), Vector3(0.6, 1.9, -2.5), Vector3(-0.6, 2.0, -13), 78.0],
]
const EACH := 2.0

func set_stage() -> void:
	use_camera()
	_show(VIEWS[0])
	await wait(3.0)

func play() -> void:
	cam.sway = 0.4
	loop_from_here()
	tape.cue("rooms")
	for v: Array in VIEWS:
		_show(v)
		cam.glide(EACH + 0.5, [in_room(v[0], v[2])], [in_room(v[0], v[3])], v[4] - 4.0, 0.0, 0.0)
		if v[0] == "s-tides":
			poster()
		await wait(EACH)

func _show(v: Array) -> void:
	cut(in_room(v[0], v[1]), in_room(v[0], v[3]), v[4])
