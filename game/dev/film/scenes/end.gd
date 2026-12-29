extends "res://dev/film/film_scene.gd"
## The keep from outside, and what it is called.

func rooms() -> Array:
	return ["s-times"]

func set_stage() -> void:
	use_camera()
	cut(Vector3(-2.2, 2.4, 52), Vector3(0, 9.0, 32), 58.0)
	await wait(2.0)

func play() -> void:
	cam.sway = 0.3
	loop_from_here()
	cam.glide(9.0, [Vector3(-5.0, 6.0, 66), Vector3(-6.5, 9.0, 78)], [Vector3(0, 10.0, 32), Vector3(0, 12.0, 32)], 58.0, 0.2, 0.3)
	await wait(0.7)
	show_card(false)
	tape.cue("end")
	await wait(2.6)
	poster()
	await wait(2.9)
	await film.curtain(1.0, 0.8)
