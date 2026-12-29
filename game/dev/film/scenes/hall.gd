extends "res://dev/film/film_scene.gd"
## Through the hall, around the core, and up the well past every floor.

func set_stage() -> void:
	use_camera()
	cut(Vector3(0, 1.7, 33.0), Vector3(0, 3.0, 0), 66.0)
	await wait(4.0)          # the gate is open by now

func play() -> void:
	cam.sway = 0.3
	loop_from_here()
	cam.glide(13.5, [Vector3(0.5, 1.7, 24), Vector3(1.6, 1.9, 14.5), Vector3(4.4, 2.6, 9.4), Vector3(5.6, 4.6, 6.4), Vector3(5.6, 9.0, 6.0), Vector3(5.5, 13.5, 6.0), Vector3(5.2, 17.2, 5.6)],
		[Vector3(0, 3.0, 0), Vector3(0, 4.0, 0), Vector3(0, 6.5, 0), Vector3(-1.0, 9.5, -3.0), Vector3(-2.0, 15.0, -6.0)], 78.0, 0.15, 0.3)
	await wait(4.0)
	roll(1, 3)
	Settings.announcer = true
	tape.cue("smoke")
	await wait(1.6)
	poster()
	await wait(8.0)
