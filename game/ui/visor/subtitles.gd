extends "res://ui/visor/mark.gd"
## What people say, with the name of who says it in their colour.

const WIDTH := 860.0
const SIZE := 27

const LOW := 188.0         ## from the lower edge, so that the keys fit under it

var lift := 0.0            ## how far up panels push the lines; less than zero is further down

var _lines: Array[Dictionary] = []   ## {speaker, rows, color, left, age}

func _ready() -> void:
	Bus.subtitle.connect(add)

func add(speaker: String, s: String, seconds: float, color: Color) -> void:
	if not Settings.subtitles:
		return
	_lines = _lines.filter(func(l: Dictionary) -> bool: return l["speaker"] != speaker)
	_lines.append({"speaker": speaker, "rows": _wrap(speaker, s), "color": color, "left": maxf(seconds, 1.2) + 0.4, "age": 0.0})
	if _lines.size() > 2:
		_lines.pop_front()

func _process(delta: float) -> void:
	if _lines.is_empty():
		return
	for i in range(_lines.size() - 1, -1, -1):
		_lines[i]["left"] -= delta
		_lines[i]["age"] += delta
		if _lines[i]["left"] <= 0.0:
			_lines.remove_at(i)
	queue_redraw()

## Where the uppermost line begins. The lower edge of the screen when nobody speaks.
func top() -> float:
	if _lines.is_empty():
		return size.y
	var y := size.y - LOW - lift + 6.0
	for l in _lines:
		y -= _height(l) + 6.0
	return y

func _height(line: Dictionary) -> float:
	return line["rows"].size() * 32.0 + 14.0

func _wrap(speaker: String, s: String) -> PackedStringArray:
	var rows := PackedStringArray()
	var room := WIDTH - Glass.measure(Glass.RAJ_BOLD, speaker + ":  ", SIZE)
	var line := ""
	for word in Glass.one_line(s).split(" ", false):
		var longer := word if line == "" else line + " " + word
		if Glass.measure(Glass.RAJ, longer, SIZE) <= room:
			line = longer
		else:
			if line != "":
				rows.append(line)
				room = WIDTH
			line = Glass.fit(Glass.RAJ, word, SIZE, room)
	rows.append(line)
	if rows.size() > 3:
		rows.resize(3)
		rows[2] = Glass.fit(Glass.RAJ, rows[2] + " …", SIZE, WIDTH - 20)
	return rows

func _draw() -> void:
	var y := size.y - LOW - lift
	for i in range(_lines.size() - 1, -1, -1):
		var l := _lines[i]
		var a := clampf(l["age"] * 8.0, 0.0, 1.0) * clampf(l["left"] * 4.0, 0.0, 1.0)
		var rows: PackedStringArray = l["rows"]
		var name: String = str(l["speaker"]) + ":  "
		var name_w := Glass.measure(Glass.RAJ_BOLD, name, SIZE)
		var widest := name_w + Glass.measure(Glass.RAJ, rows[0], SIZE)
		for k in range(1, rows.size()):
			widest = maxf(widest, Glass.measure(Glass.RAJ, rows[k], SIZE))
		var h := _height(l)
		var x := (size.x - widest) / 2.0
		draw_rect(Rect2(x - 18, y - h, widest + 36, h), Color(0.0, 0.0, 0.0, 0.55 * a))
		draw_rect(Rect2(x - 18, y - h, 4, h), Glass.fade(l["color"], a))
		var base := y - h + 30
		Glass.text(self, Glass.RAJ_BOLD, Vector2(x, base), name, SIZE, Glass.fade((l["color"] as Color).lerp(Color.WHITE, 0.2), a))
		for k in rows.size():
			Glass.text(self, Glass.RAJ, Vector2(x + (name_w if k == 0 else 0.0), base + k * 32), rows[k], SIZE, Color(1.0, 0.96, 0.9, a))
		y -= h + 6
