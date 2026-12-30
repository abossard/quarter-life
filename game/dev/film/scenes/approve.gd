extends "res://dev/film/film_scene.gd"
## Somebody needs a decision: an amber light, a wave, the question on the visor, and a deliberate key.

const A := "w-ship"

func rooms() -> Array:
	return ["s-infra"]

func set_stage() -> void:
	use_eyes()
	stand(in_room("s-infra", Vector3(-0.9, 0.05, -5.4)), in_room("s-infra", Vector3(1.5, 1.6, -12)))
	await wait(6.0)     # until the name of the room has left the visor

func play() -> void:
	tape.cue("approve")
	await wait(0.6)
	look_at(person(A))
	loop_from_here()
	await wait(1.9)
	poster()
	await walk([by_desk(A, Vector3(1.0, 0, 2.5))], 0.4)
	await until(func() -> bool: return hud.target.get("window", "") == A, 4.0)
	await tap(KEY_Y)
	look_at(person(A).head_position() - Vector3(0, 0.78, 0))     # so that he looks over the edge of what he asks
	await wait(2.4)          # read it first
	await tap(KEY_Y)
	look_at(person(A).head_position() - Vector3(0, 0.2, 0))
	tape.cue("shipped")
	await speaks(A, 4.0)
	await silence(0.2)
	await wait(2.4)
