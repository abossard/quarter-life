extends "res://dev/film/film_scene.gd"
## The visitor asks the manager for a greenhouse, and the room around them becomes one.

const ROOM := "s-manual"
const WISH := "Could the manual get a greenhouse?"

func rooms() -> Array:
	return [ROOM]

func set_stage() -> void:
	use_eyes()
	stand(in_room(ROOM, Vector3(0.4, 0.05, -1.6)), in_room(ROOM, Vector3(-0.2, 1.9, -14)))
	await wait(6.0)     # until the name of the room has left the visor

func play() -> void:
	await wait(0.8)
	await ask(WISH, KEY_G)
	loop_from_here()
	await until(func() -> bool: return Store.look(ROOM).get("theme", "") == "glasshouse", 8.0)
	await wait(3.2)
	look_at(in_room(ROOM, Vector3(-3.5, 2.6, -8)))
	walk([in_room(ROOM, Vector3(0.1, 0, -3.4))], 0.2)
	await wait(2.6)
	poster()
	look_at(in_room(ROOM, Vector3(3.0, 2.0, -9)))
	await wait(1.0)
	await silence(1.4)
