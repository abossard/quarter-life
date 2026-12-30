extends "res://dev/film/film_scene.gd"
## Night, a bridge, a castle with a sign, and a gate that opens.

func rooms() -> Array:
	return ["s-times"]

func set_stage() -> void:
	use_camera()
	cam.cut(Vector3(-6.5, 5.6, 71.0), Vector3(0, 11.0, 30), 56.0)
	film.curtain(1.0, 0.0)
	await wait(0.5)
	# Her chime comes first, and rings while the picture opens.
	Settings.announcer = true
	roll(0, 2)
	director.announcer.welcome()
	await wait(1.7)

func play() -> void:
	film.curtain(0.0, 1.2)
	cam.glide(9.5, [Vector3(-3.6, 3.4, 60), Vector3(-1.6, 2.0, 50), Vector3(-0.4, 1.75, 41), Vector3(0, 1.7, 34.5)], [Vector3(0, 11.5, 30), Vector3(0, 9.5, 32), Vector3(0, 4.0, 24), Vector3(0, 3.0, 0)], 62.0, 0.3, 0.25)
	await wait(1.4)
	loop_from_here()         # not out of the dark: the animation would keep black squares of it in the sky
	await wait(2.4)
	poster()
	await wait(4.4)
	show_card(true)
	await wait(3.8)
