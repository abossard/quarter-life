extends "res://ui/visor/mark.gd"
## What people say, with the name of who says it in their colour.

const WIDTH := 860.0
const SIZE := 27

const LOW := 188.0         ## from the lower edge, so that the keys fit under it

## The same where the keys stand lower and may take two rows.
func low() -> float:
	return LOW if not tight() else maxf(hud.hints.height() + 14.0, 96.0)

var lift := 0.0            ## how far up panels push the lines; less than zero is further down

var _lines: Array[Dictionary] = []   ## {speaker, rows, color, left, age}

func _ready() -> void:
	Bus.subtitle.connect(add)

func add(speaker: String, s: String, seconds: float, color: Color) -> void:
	if not Settings.subtitles:
		return
	_lines = _lines.filter(func(l: Dictionary) -> bool: return l["speaker"] != speaker)
	var real := real_name(speaker)
	_lines.append({"speaker": speaker, "real": real, "rows": _wrap(_name_width(speaker, real), s), "color": color, "left": maxf(seconds, 1.2) + 0.4, "age": 0.0})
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
	var y := size.y - low() - lift + 6.0
	for l in _lines:
		y -= _height(l) + 6.0
	return y

## The lower right corner of what is said. Far to the left when nobody speaks.
func corner() -> Vector2:
	var most := -INF
	for l in _lines:
		most = maxf(most, (size.x + _widest(l)) / 2.0 + 18.0)
	return Vector2(most, size.y - low() - lift)

func _widest(l: Dictionary) -> float:
	var rows: PackedStringArray = l["rows"]
	var widest := _name_width(l["speaker"], l["real"]) + Glass.measure(Glass.RAJ, rows[0], SIZE)
	for k in range(1, rows.size()):
		widest = maxf(widest, Glass.measure(Glass.RAJ, rows[k], SIZE))
	return widest

func _height(line: Dictionary) -> float:
	return line["rows"].size() * 32.0 + 14.0

## Who a speaker is in TUIOS, when their name here is another one. "Ada Rebound (phone)" is Ada Rebound, too.
static func real_name(speaker: String) -> String:
	var given := speaker.get_slice(" (", 0)
	for w in Store.agents():
		if Store.name_of(w["id"]) == given:
			return Words.real_name(w["id"])
	return ""

func _name_width(speaker: String, real: String) -> float:
	return Glass.measure(Glass.RAJ_BOLD, speaker + ":  ", SIZE) + (Glass.measure(Glass.MONO, real, 17) + 10.0 if real != "" else 0.0)

func _most() -> float:
	return minf(WIDTH, size.x - 110.0)

func _wrap(name_w: float, s: String) -> PackedStringArray:
	var rows := PackedStringArray()
	var room := _most() - name_w
	var line := ""
	for word in Glass.one_line(s).split(" ", false):
		var longer := word if line == "" else line + " " + word
		if Glass.measure(Glass.RAJ, longer, SIZE) <= room:
			line = longer
		else:
			if line != "":
				rows.append(line)
				room = _most()
			line = Glass.fit(Glass.RAJ, word, SIZE, room)
	rows.append(line)
	if rows.size() > 3:
		rows.resize(3)
		rows[2] = Glass.fit(Glass.RAJ, rows[2] + " …", SIZE, _most() - 20)
	return rows

func _draw() -> void:
	var y := size.y - low() - lift
	for i in range(_lines.size() - 1, -1, -1):
		var l := _lines[i]
		var a := clampf(l["age"] * 8.0, 0.0, 1.0) * clampf(l["left"] * 4.0, 0.0, 1.0)
		var rows: PackedStringArray = l["rows"]
		var name: String = str(l["speaker"]) + ":  "
		var name_w := _name_width(l["speaker"], l["real"])
		var widest := _widest(l)
		var h := _height(l)
		var x := (size.x - widest) / 2.0
		draw_rect(Rect2(x - 18, y - h, widest + 36, h), Color(0.0, 0.0, 0.0, 0.55 * a))
		draw_rect(Rect2(x - 18, y - h, 4, h), Glass.fade(l["color"], a))
		var base := y - h + 30
		Glass.text(self, Glass.RAJ_BOLD, Vector2(x, base), name, SIZE, Glass.fade((l["color"] as Color).lerp(Color.WHITE, 0.2), a))
		if l["real"] != "":
			var after := Glass.measure(Glass.RAJ_BOLD, name, SIZE)
			Glass.text(self, Glass.MONO, Vector2(x + after, base - 1), l["real"], 17, Glass.fade(Glass.DIM, a))
		for k in rows.size():
			Glass.text(self, Glass.RAJ, Vector2(x + (name_w if k == 0 else 0.0), base + k * 32), rows[k], SIZE, Color(1.0, 0.96, 0.9, a))
		y -= h + 6
