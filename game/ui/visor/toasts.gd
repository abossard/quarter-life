extends "res://ui/visor/mark.gd"
## Top right: short messages, and progress of long jobs that the bridge reports.

const WIDTH := 400.0
const LIFE := 5.5

var aside := false         ## nobody can see this corner now: the messages wait

var _list: Array[Dictionary] = []   ## {text, level, age, progress, key}

func _ready() -> void:
	Bus.toast.connect(func(s: String, level: String) -> void: add(s, level, -1.0))
	Bus.notice.connect(func(level: String, s: String, progress: float) -> void: add(s, level, progress))
	Bus.disconnected.connect(func(reason: String) -> void: add("LOST TUIOS. " + reason, "error", -1.0))

func add(s: String, level: String, progress: float) -> void:
	var key := s.get_slice("%", 0).rstrip("0123456789 .") if progress >= 0.0 else s
	for t in _list:
		if t["key"] == key:
			t["text"] = s
			t["progress"] = progress
			t["level"] = level
			t["age"] = minf(t["age"], 0.4)
			return
	_list.push_front({"text": s, "level": level, "age": 0.0, "progress": progress, "key": key})
	if _list.size() > 5:
		_list.resize(5)

func _process(delta: float) -> void:
	modulate.a = move_toward(modulate.a, 0.0 if aside else 1.0, delta * 6.0)
	if _list.is_empty() or aside:
		return
	for i in range(_list.size() - 1, -1, -1):
		var t := _list[i]
		if t["progress"] < 0.0 or t["progress"] >= 1.0 or t["age"] < 0.5:
			t["age"] += delta
		if t["age"] > LIFE:
			_list.remove_at(i)
	queue_redraw()

func _draw() -> void:
	var y := 26.0
	for t in _list:
		var a := clampf(t["age"] * 6.0, 0.0, 1.0) * clampf((LIFE - t["age"]) * 2.5, 0.0, 1.0)
		var color: Color = {"error": Glass.RED, "warn": Palette.state_color("needs_input")}.get(t["level"], Glass.ORANGE)
		var s := Glass.one_line(t["text"])
		var tall := 2 if Glass.measure(Glass.RAJ, s, 22) > WIDTH - 44 else 1
		var h := 20.0 + tall * 25.0 + (10.0 if t["progress"] >= 0.0 else 0.0)
		var x := size.x - 34 - WIDTH + (1.0 - a) * 40.0
		var r := Rect2(x, y, WIDTH, h)
		Glass.plate(self, r, 12, Color(0.02, 0.018, 0.016, 0.72 * a), Glass.fade(color, 0.45 * a))
		draw_rect(Rect2(x, y, 5, h - 12), Glass.fade(color, a))
		var lines := _wrap(s, WIDTH - 44, tall)
		for i in lines.size():
			Glass.text(self, Glass.RAJ, Vector2(x + 20, y + 26 + i * 25), lines[i], 22, Glass.fade(Glass.PALE if t["level"] == "info" else color, a))
		if t["progress"] >= 0.0:
			var bar := Rect2(x + 20, y + h - 13, WIDTH - 44, 5)
			draw_rect(bar, Glass.fade(Glass.FAINT, a))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(t["progress"], 0.0, 1.0), 5)), Glass.fade(color, a))
		y += h + 8

func _wrap(s: String, width: float, most: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	var words := s.split(" ", false)
	for i in words.size():
		var longer := words[i] if line == "" else line + " " + words[i]
		if Glass.measure(Glass.RAJ, longer, 22) <= width:
			line = longer
		elif out.size() == most - 1:
			out.append(Glass.fit(Glass.RAJ, line + " " + " ".join(words.slice(i)), 22, width))
			return out
		else:
			out.append(line)
			line = words[i]
	out.append(Glass.fit(Glass.RAJ, line, 22, width))
	return out
