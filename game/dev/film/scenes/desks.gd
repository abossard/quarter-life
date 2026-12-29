extends "res://dev/film/film_scene.gd"
## What the terminal knows lies on the desks, and a bell rings when a command is done.

const SHELL := "w-times-tests"
const BUSY := "w-tests"
const SERVER := "w-server"

func rooms() -> Array:
	return ["s-times", "s-infra"]

func set_stage() -> void:
	use_camera()
	cut(by_desk(SHELL, Vector3(0.28, 1.25, 0.62)), desk(SHELL).screen, 40.0)
	await wait(4.0)

func play() -> void:
	loop_from_here()
	tape.cue("desks")
	cam.glide(4.6, [by_desk(SHELL, Vector3(0.05, 1.18, 0.42)), by_desk(SHELL, Vector3(0.42, 1.12, 0.36))], [desk(SHELL).screen, desk(SHELL).screen, by_desk(SHELL, Vector3(0.45, 0.85, -0.12))], 36.0, 0.2, 0.3)
	await wait(4.5)
	# Disks, a tape that runs, and a rope: somebody measures and wants quiet.
	cut(by_desk(BUSY, Vector3(-1.0, 1.35, -0.2)), by_desk(BUSY, Vector3(-0.4, 0.9, -0.5)), 38.0)
	cam.glide(3.6, [by_desk(BUSY, Vector3(-0.35, 1.32, 0.35)), by_desk(BUSY, Vector3(0.5, 1.3, 0.35))], [by_desk(BUSY, Vector3(-0.45, 0.85, -0.45)), by_desk(BUSY, Vector3(0.0, 0.82, -0.05)), by_desk(BUSY, Vector3(0.52, 0.9, -0.6))], 38.0, 0.1, 0.2)
	await wait(1.6)
	poster()
	await wait(1.8)
	# The tube of a port, and the board with the cards.
	cut(by_desk(SERVER, Vector3(1.3, 1.5, 0.5)), by_desk(SERVER, Vector3(0.48, 1.1, -0.9)), 40.0)
	cam.glide(2.4, [by_desk(SERVER, Vector3(0.95, 1.4, 0.2))], [by_desk(SERVER, Vector3(0.48, 1.05, -0.9))], 34.0, 0.0, 0.1)
	await wait(2.0)
	var board := _board()
	if board:
		cut(board.global_transform * Vector3(0.9, 0.35, 2.4), board, 46.0)
		cam.glide(3.0, [board.global_transform * Vector3(0.1, 0.1, 1.7)], [board], 42.0, 0.0, 0.3)
		await wait(2.4)

func _board() -> Node3D:
	var found := level.room("s-infra").find_children("*", "TaskBoard", true, false)
	return found[0] as Node3D if not found.is_empty() else null
