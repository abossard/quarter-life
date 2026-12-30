extends "res://dev/film/film_scene.gd"
## One agent rings another, two floors away. Both close by, each at their own end of the line.

const A := "w-counter"
const B := "w-watch"

func rooms() -> Array:
	return ["s-tickets", "s-infra"]

func set_stage() -> void:
	use_camera()
	cut(by_desk(A, Vector3(1.75, 1.6, 0.75)), person(A), 44.0)
	await wait(3.0)

func play() -> void:
	tape.cue("call")
	cam.focus = person(A)
	cam.blur = 0.5
	cam.glide(5.0, [by_desk(A, Vector3(1.35, 1.5, -0.15))], [person(A)], 40.0, 0.3, 0.3)
	await until(func() -> bool: return desk(B).phone.ringing, 9.0)
	await wait(0.5)
	# At the other end the telephone rings.
	cut(by_desk(B, Vector3(1.3, 1.2, 0.2)), desk(B).phone, 40.0, desk(B).phone)
	cam.glide(2.6, [by_desk(B, Vector3(1.25, 1.42, -0.2))], [desk(B).phone, person(B)], 40.0, 0.2, 0.4)
	await until(func() -> bool: return not desk(B).phone.ringing, 9.0)
	cam.focus = person(B)
	await wait(1.1)
	cut(by_desk(A, Vector3(1.0, 1.52, -0.5)), person(A), 36.0, person(A))
	cam.glide(8.0, [by_desk(A, Vector3(0.72, 1.44, -0.45))], [person(A)], 34.0, 0.1, 0.1)
	loop_from_here()
	await speaks(A)
	tape.cue("call_2")
	await wait(1.4)
	poster()
	await until(func() -> bool: return not person(A).face.talking())
	await wait(0.12)
	cut(by_desk(B, Vector3(1.0, 1.52, -0.5)), person(B), 37.0, person(B))
	cam.glide(11.0, [by_desk(B, Vector3(0.72, 1.44, -0.45))], [person(B)], 33.0, 0.1, 0.1)
	await speaks(B)
	tape.cue("call_3")
	await until(func() -> bool: return not person(B).face.talking())
	await wait(1.0)      # it is her turn, and one hears her out of his telephone
	tape.cue("call_4")
	await speaks(B)
	await until(func() -> bool: return not person(B).face.talking())
	await wait(0.9)
