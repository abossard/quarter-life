extends "res://station/dev/stage.gd"
## Eight desks of one room that differ in furniture, in state and in what lies on them: a parent with two children, one who sleeps,
## one whose pane is held, a dev server, a shell.

const Samples := preload("res://station/dev/samples.gd")
const PEOPLE: Array[Array] = [["Ada Rebound", "working"], ["Petra Greenlight", "needs_input"], ["Otis Nullwell", "idle"], ["vite", ""], ["Ines Mergeby", "done"], ["Ravi Overflow", "errored"], ["Mae Backoff", "limit_reached"], ["me@keep: ~/src", ""]]

func build() -> void:
	room(8.6, 17.0)
	for i in 12:
		lamp(Vector3(i * 2.4 - 4.0, 3.2, 1.5), Palette.TORCH if i % 2 else Palette.MOON, 2.0, 5.0, i % 3 == 0)
	var windows := []
	var styles := {}
	var n := 0
	for i in PEOPLE.size():
		var kind: String = "agent" if PEOPLE[i][1] != "" else ("process" if i == 3 else "shell")
		var w := Samples.window("", kind, PEOPLE[i][1])
		# Names that give every kind of desk at least once.
		while true:
			w["id"] = "row-%d" % n
			n += 1
			var style := DeskSet.new(Palette.hash_of(w["id"])).style
			if not styles.has(style) or styles.size() >= 7:
				styles[style] = true
				break
		w["session"] = "row"
		w["title"] = PEOPLE[i][0]
		if kind == "agent":
			w["agent"].merge({"display_name": PEOPLE[i][0], "name": (PEOPLE[i][0] as String).get_slice(" ", 0).to_lower(), "queued": [2, 0, 0, 0, 0, 1, 5, 0][i], "unread": [0, 3, 0, 0, 1, 0, 0, 0][i],
				"context_percent": [22, 48, 5, -1, 81, 93, 60, -1][i], "parent": ["", "ada", "ada", "", "", "", "", ""][i]}, true)
		windows.append(w)
	windows[2]["agent"]["state_since"] = Store.now_ms() - 4.0e5
	windows[1]["hold"] = {"by": "otis", "reason": "I am in the middle of a merge", "since": 0}
	windows[3]["recording"] = true
	windows[4]["checkpoints"] = 7
	windows[7]["command"] = {"line": "go test ./...", "exit": 0, "ended": 0}
	windows[5]["command"] = {"line": "make release", "exit": 2, "ended": 0}
	Store.apply_world({"type": "world", "sessions": [{"id": "row", "name": "castle-api", "branch": "feat/retry", "windows": windows,
		"ports": [{"port": 5173, "window": windows[3]["id"], "program": "vite"}, {"port": 24678, "window": windows[3]["id"], "program": "vite"}]}]})
	for i in windows.size():
		var ws := Workstation.new()
		add_child(ws)
		ws.position = Vector3(i * 2.45, 0, 0)
		ws.setup(windows[i], Color("#4FC3F7"))
		ws.screen.show_screen(Samples.dense() if i % 2 == 0 else Samples.wide(60, 60))
	await frames(160)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"name": "row", "from": Vector3(-1.9, 2.0, 3.3), "look": Vector3(6.0, 0.9, -0.6), "fov": 62.0, "wait": 14})
	out.append({"name": "row_right", "from": Vector3(19.4, 1.9, 3.1), "look": Vector3(12.0, 0.9, -0.6), "fov": 62.0, "wait": 4})
	for i in 4:
		out.append({"name": "pair_%d" % i, "from": Vector3(i * 4.9 + 1.2, 1.7, 2.35), "look": Vector3(i * 4.9 + 1.2, 1.15, -0.5), "fov": 68.0, "wait": 4})
	out.append({"name": "team", "from": Vector3(1.6, 1.75, 1.5), "look": Vector3(1.75, 2.25, -0.95), "fov": 58.0, "wait": 4})
	return out
