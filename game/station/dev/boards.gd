extends "res://station/dev/stage.gd"
## The task board empty, with work on it, over-full and while cards move; the guild banner of four attempts.

const Samples := preload("res://station/dev/samples.gd")

var _board := TaskBoard.new()
var _banner := GuildBanner.new()

func build() -> void:
	room(0.0, 7.0)
	lamp(Vector3(-2.6, 3.3, 2.2), Palette.TORCH, 1.6, 6.5)
	lamp(Vector3(3.2, 3.2, 1.8), Palette.MOON, 2.0, 6.5)
	_world(0)
	_board.position = Vector3(-1.35, 1.72, -1.70)
	add_child(_board)
	_board.setup(Store.session("s-0"))
	_banner.position = Vector3(1.35, 2.75, -1.70)
	add_child(_banner)
	_banner.setup(Store.session("s-0"))
	await frames(80)

func _world(count: int, moved := {}) -> void:
	var sessions := []
	for i in 4:
		var id := "s-%d" % i
		var windows := []
		var names: Array[String] = ["Ada Rebound", "Petra Greenlight", "Otis Nullwell", "Ines Mergeby"]
		for k in 2:
			var w := Samples.window("%s-w%d" % [id, k], "agent", ["working", "needs_input", "done", "errored"][i])
			w["session"] = id
			w["agent"]["display_name"] = names[(i * 2 + k) % 4]
			windows.append(w)
		var tasks := Samples.tasks(count if i == 0 else [0, 8, 13, 5][i], ["%s-w0" % id, "%s-w1" % id] as Array[String])
		for t: Dictionary in tasks:
			if i == 0 and moved.has(t["id"]):
				t["state"] = moved[t["id"]]
			elif i == 2 and t["state"] != "todo":
				t["state"] = "done"
		sessions.append({"id": id, "name": "retry-%d" % i, "group": "retry-with-backoff", "branch": ["fan/retry-1-exponential", "fan/retry-2-token-bucket", "fan/retry-3-give-up-early-and-say-so", "fan/retry-4"][i],
			"windows": windows, "tasks": tasks})
	Store.apply_world({"type": "world", "sessions": sessions})

func shots() -> Array[Dictionary]:
	var three := {"from": Vector3(-1.35, 1.68, 1.42), "look": Vector3(-1.35, 1.72, -1.70), "fov": 62.0, "wait": 4}
	return [
		three.merged({"name": "empty"}),
		three.merged({"name": "tasks", "do": func() -> void:
			_world(13)
			await frames(200)}),
		three.merged({"name": "moving", "do": func() -> void:
			_world(13, {"t5": "review", "t8": "doing", "t3": "done", "t10": "dropped"})
			await frames(13)}),
		three.merged({"name": "full", "do": func() -> void:
			_world(24)
			await frames(200)}),
		{"name": "near", "from": Vector3(-1.05, 1.75, -0.55), "look": Vector3(-1.35, 1.92, -1.70), "fov": 55.0, "wait": 4},
		{"name": "guild", "from": Vector3(1.75, 1.66, 1.30), "look": Vector3(1.85, 1.90, -1.70), "fov": 60.0, "wait": 4},
		{"name": "slate", "from": Vector3(2.35, 1.80, -0.40), "look": Vector3(2.45, 2.10, -1.70), "fov": 45.0, "wait": 4},
		{"name": "both", "from": Vector3(1.2, 1.66, 3.4), "look": Vector3(0.2, 1.75, -1.70), "fov": 62.0, "wait": 4},
	]
