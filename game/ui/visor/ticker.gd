extends "res://ui/visor/mark.gd"
## One quiet line for a command that ended in a pane you have an eye on: in this room, or where you sat last.

const LIFE := 7.0

var watched := {}              ## window -> true: you have sat there
var _lines: Array[Dictionary] = []   ## {window, text, state, age}

func _ready() -> void:
	Bus.command_finished.connect(_on_finished)
	Bus.terminal_opened.connect(func(w: String) -> void: watched[w] = true)
	Bus.window_removed.connect(func(w: String, _s: String) -> void:
		if not Store.windows.has(w):
			watched.erase(w))

func _on_finished(window: String, exit: int, line: String) -> void:
	var here: bool = hud.directory.here != "" and Store.window(window).get("session", "") == hud.directory.here
	if line.strip_edges() == "" or hud.terminal.window == window or not (here or watched.has(window)):
		return
	var command: Variant = Store.window(window).get("command")
	var known: bool = not (command is Dictionary and str(command.get("line", "")) == line and not command.has("exit"))
	var state := "unknown" if not known else ("done" if exit == 0 else "errored")
	_lines = _lines.filter(func(l: Dictionary) -> bool: return l["window"] != window)
	_lines.append({"window": window, "text": Words.ended(line, exit if known else null), "state": state, "age": 0.0})
	if _lines.size() > 2:
		_lines.pop_front()

func _process(delta: float) -> void:
	if _lines.is_empty():
		return
	for i in range(_lines.size() - 1, -1, -1):
		_lines[i]["age"] += delta
		if _lines[i]["age"] > LIFE:
			_lines.remove_at(i)
	queue_redraw()

func _draw() -> void:
	var x := 34.0 if not tight() else 24.0
	var y := 158.0 if not tight() else 136.0
	var most := size.x * 0.40
	for l in _lines:
		var a := clampf(l["age"] * 5.0, 0.0, 1.0) * clampf((LIFE - l["age"]) * 2.0, 0.0, 1.0)
		var who := Store.name_of(l["window"])
		var text := Glass.fit(Glass.MONO, l["text"], 16, most * 0.66)
		var w := 40.0 + Glass.measure(Glass.MONO, text, 16)
		var tail := Glass.fit(Glass.RAJ, "in the pane of " + who, 18, maxf(most - w, 60.0))
		Glass.plate(self, Rect2(x - 4, y - 20, w + Glass.measure(Glass.RAJ, tail, 18) + 26, 29), 8, Color(0.02, 0.016, 0.012, 0.6 * a))
		Glass.state_mark(self, Vector2(x + 12, y - 5), 7.0, l["state"], Glass.fade(Glass.state_color(l["state"]), a))
		draw_string(Glass.MONO, Vector2(x + 28, y), text, Glass.LEFT, -1, 16, Glass.fade(Glass.PALE, 0.9 * a))
		draw_string(Glass.RAJ, Vector2(x + w, y), tail, Glass.LEFT, -1, 18, Glass.fade(Glass.DIM, a))
		y += 32.0
