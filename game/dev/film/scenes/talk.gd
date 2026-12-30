extends "res://dev/film/film_scene.gd"
## With the eyes of the visitor: walk up to somebody, hold V, ask, and hear the answer from their own mouth.

const A := "w-planner"
const QUESTION := "Zuri, are the ferry times right?"

func rooms() -> Array:
	return ["s-times"]

func set_stage() -> void:
	use_eyes()
	stand(in_room("s-times", Vector3(1.9, 0.05, -1.5)), in_room("s-times", Vector3(-0.5, 1.7, -12)))
	await wait(6.0)     # until the name of the room has left the visor

func play() -> void:
	await wait(0.7)
	look_at(person(A))
	# To the side of the desk, where she sees who it is without getting up.
	await walk([by_desk(A, Vector3(-1.5, 0, 0.75))], 0.42)
	await until(func() -> bool: return hud.target.get("window", "") == A, 4.0)
	await wait(0.25)
	loop_from_here()
	await ask(QUESTION)
	await until(func() -> bool: return not hud.talk.is_open(), 8.0)
	await speaks(A)
	await silence(0.2)
	look_at(desk(A).screen)
	await until(func() -> bool: return Store.agent(A).get("state", "") == "done", 12.0)
	look_at(person(A))
	await speaks(A)
	walk([by_desk(A, Vector3(-0.75, 0, 1.35))], 0.25)
	await wait(1.5)
	poster()
	await silence(1.0)
