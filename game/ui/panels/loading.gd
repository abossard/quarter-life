extends Control
## The build as theatre: a plotter draws the keep on blueprint paper, line by line, from what TUIOS really runs.

signal finished()

const Glass := preload("res://ui/glass.gd")
const Directory := preload("res://ui/panels/directory.gd")

const LINE := Color("#BFDDFF")
const FAINT := Color(0.75, 0.87, 1.0, 0.34)
const PAPER := Color("#0C2138")
const SECONDS := 8.0             ## for the whole drawing, when nothing hurries it
const HALL := 14.0               ## half the hall, in metres
const SHAFT := 8.0
const ROOM_HALF := 6.4
const ROOM_LONG := 19.5
const WALL := 3.0
const STOREY := 27.0             ## between floors on the drawing; less when there are many
const LONGEST_LOG := 11
const TIPS := [
	"The castle was here first. The mainframe is grandfathered in.",
	"If a colleague stands up and waves, it is never good news and always your turn.",
	"The crowbar is for crates. Human Resources reads the logs.",
	"A brass drone is a subagent. Do not feed it. Do not name it.",
	"Relay Room 4 is not on this drawing. Neither is what lives in it.",
	"A red light over a desk means an error. Smoke means the same error, again.",
	"{directory} opens the directory. It is faster than the stairs and less good for you.",
	"{call_manager} calls the office from anywhere. The office knows. The office always knows.",
	"The lift was inspected in 1994. The inspector is still very proud of it.",
	"Hold ESC to get up from a terminal. Tapping it just annoys whoever sits there.",
	"The cat in the hall is a statue. We have checked twice.",
	"Violet light: somebody ran out of tokens. Offer tea.",
	"Approving things in a hurry is how the west wing got its hole.",
	"Closing the game does not send anyone home.",
]
## What is only true of a TUIOS of one's own, and of a recorded evening.
const LIVE_TIPS := ["Hold {talk} and speak. They have heard worse prompts.", "Every phone call you overhear is real mail. Knock before you listen."]
const TAPE_TIPS := ["This evening is recorded. Everybody here has said it all before, and still means it.", "Press {type} and write to somebody. They are on tape, but they are polite about it."]

var level: Level

var _paper := ColorRect.new()
var _dry := Control.new()        ## strokes that are done; redrawn only when there are more of them
var _notes := Control.new()      ## words and their lines, over every floor
var _wet := Control.new()        ## the stroke under the pen, the pen, the words
var _strokes: Array[Dictionary] = []   ## {kind: "line"|"fill"|"text", points, color, width, ink, at}
var _total := 0.0
var _ink := 0.0
var _done := 0
var _pen := Vector2.ZERO
var _time := 0.0
var _closing := -1.0
var _log: Array[Dictionary] = []   ## {stage, detail}
var _fraction := 0.0
var _tip := 0
var _tip_time := 0.0
var _planned := ""
var _scale := 8.0
var _apart := STOREY
var _center := Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://ui/panels/paper.gdshader")
	m.set_shader_parameter("paper", PAPER)
	_paper.material = m
	for c: Control in [_paper, _dry, _notes, _wet]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_dry.draw.connect(_draw_done.bind(_dry, false))
	_notes.draw.connect(_draw_done.bind(_notes, true))
	_wet.draw.connect(_draw_wet)
	Bus.build_progress.connect(_on_progress)
	Bus.world_changed.connect(func(_w: Dictionary) -> void: _plan_if_new())
	resized.connect(func() -> void:
		_planned = ""
		_plan_if_new())
	visible = false

func begin() -> void:
	visible = true
	modulate.a = 1.0
	_time = 0.0
	_ink = 0.0
	_done = 0
	_closing = -1.0
	_log.clear()
	_fraction = 0.0
	_planned = ""
	_tip = randi() % TIPS.size()
	_plan_if_new()

## Draws what is left in a hurry, then goes dark and gives way.
func end() -> void:
	if visible and _closing < 0.0:
		_closing = 0.0

func is_open() -> bool:
	return visible

## For pictures: how much is drawn, from 0 to 1.
func jump(part: float) -> void:
	_ink = _total * part
	_time = SECONDS * part
	_done = 0
	_redraw_done()

func _on_progress(stage: String, fraction: float, detail: String) -> void:
	if not visible:
		return
	_fraction = clampf(fraction, 0.0, 1.0)
	if _log.is_empty() or _log[-1]["stage"] != stage:
		_log.append({"stage": stage, "detail": ""})
	_log[-1]["detail"] = Glass.one_line(detail)
	while _log.size() > LONGEST_LOG:
		_log.pop_front()

func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_tip_time += delta
	if _tip_time > 6.0:
		_tip_time = 0.0
		_tip += 1
	var speed := _total / SECONDS
	if _closing >= 0.0:
		speed = maxf(_total, 1.0) / 0.9
	_ink = minf(_ink + speed * delta, _total)
	var done := _done
	while done < _strokes.size() and _strokes[done]["at"] + _strokes[done]["ink"] <= _ink:
		done += 1
	if done != _done:
		_done = done
		_redraw_done()
	_wet.queue_redraw()
	if _closing >= 0.0 and _ink >= _total:
		_closing += delta
		modulate = Color(1, 1, 1, 1).lerp(Color(0, 0, 0, 1), smoothstep(0.35, 0.9, _closing))
		if _closing > 1.0:
			visible = false
			modulate = Color.WHITE
			finished.emit()

# --- the drawing ------------------------------------------------------------------------------------------------------

func _iso(p: Vector3) -> Vector2:
	return _center + Vector2((p.x - p.z) * 0.866, (p.x + p.z) * 0.44 - p.y) * _scale

func _plan_if_new() -> void:
	if not visible:
		return
	var key := "%s|" % size
	for s: Dictionary in Store.world.get("sessions", []):
		key += "%s:%d," % [s["id"], (s.get("windows", []) as Array).size()]
	if key == _planned:
		return
	_planned = key
	var part := _ink / _total if _total > 0.0 else 0.0
	_strokes.clear()
	_total = 0.0
	_plan()
	_ink = _total * part
	_done = 0
	_redraw_done()

func _add(kind: String, points: PackedVector2Array, color: Color, width := 1.5, ink := -1.0, extra := {}) -> void:
	if ink < 0.0:
		ink = 0.0
		for i in points.size() - 1:
			ink += points[i].distance_to(points[i + 1])
	var s := {"kind": kind, "points": points, "color": color, "width": width, "ink": maxf(ink, 1.0), "at": _total}
	s.merge(extra)
	_strokes.append(s)
	_total += s["ink"]

func _path(points: Array, color: Color, width := 1.5, closed := false) -> void:
	var out := PackedVector2Array()
	for p: Vector3 in points:
		out.append(_iso(p))
	if closed:
		out.append(out[0])
	_add("line", out, color, width)

func _fill(points: Array, color: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector3 in points:
		out.append(_iso(p))
	_add("fill", out, color, 0.0, 60.0)

func _say(at: Vector2, s: String, fs: int, color: Color, font: Font, right := false) -> void:
	_add("text", PackedVector2Array([at]), color, 0.0, s.length() * 9.0, {"text": s, "size": fs, "font": font, "right": right, "note": true})

func _plan() -> void:
	var floors: Array = Directory.floors_of(level)
	if floors.is_empty():
		floors = [{"title": "Ground floor", "sessions": []}]
	# More than eight rooms do not fit on one floor.
	var plates: Array = []
	for f: Dictionary in floors:
		var ids: Array = f["sessions"].filter(func(id: String) -> bool: return Store.sessions.has(id))
		var first := true
		while first or not ids.is_empty():
			var room := 6 if plates.is_empty() else 8
			plates.append({"title": f["title"], "sessions": ids.slice(0, room)})
			ids = ids.slice(room)
			first = false
	while plates.size() < 2:
		plates.append({"title": "", "sessions": []})   # the keep always has an upper floor
	var n := plates.size()
	var area := Rect2(486, 62, size.x - 540, size.y - 190)
	_apart = STOREY if n <= 3 else 19.0
	_scale = minf((area.size.x - 400.0) / 82.0, area.size.y / (45.0 + (n - 1) * _apart))
	var middle := area.get_center()
	# Rooms do not stand on every side, and labels keep their size. So: draw, measure, and fit it to the sheet.
	for attempt in 3:
		_strokes.clear()
		_total = 0.0
		for i in n:
			_center = middle + Vector2(0, ((n - 1) / 2.0 - i) * _apart * _scale)
			_plan_floor(i, plates[i], i == n - 1)
		var b := _bounds()
		var grow := minf(area.size.x / b.size.x, area.size.y / b.size.y)
		middle = area.get_center() + (middle - b.get_center()) * grow
		if attempt < 2:
			_scale = minf(_scale * grow, 11.0)

func _bounds() -> Rect2:
	var out := Rect2(_strokes[0]["points"][0], Vector2.ZERO)
	for s in _strokes:
		for p: Vector2 in s["points"]:
			out = out.expand(p)
		if s["kind"] == "text":
			out = out.expand(s["points"][0] + Vector2(Glass.measure(s["font"], s["text"], s["size"]) * (-1.0 if s["right"] else 1.0), 0))
	return out

func _box(x0: float, z0: float, x1: float, z1: float, y := 0.0) -> Array:
	return [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]

func _plan_floor(index: int, plate: Dictionary, last: bool) -> void:
	var ids: Array = plate["sessions"]
	var slots := _slots(index == 0)
	var used: Array = []
	for i in ids.size():
		used.append({"slot": slots[i], "session": Store.session(ids[i])})
	# The far rooms first, so that the near ones lie over them.
	used.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _depth(a["slot"]) < _depth(b["slot"]))
	for u: Dictionary in used:
		if _depth(u["slot"]) < 0.0:
			_plan_room(u["slot"], u["session"])
	_path(_box(-HALL, -HALL, HALL, HALL), LINE, 2.4, true)
	if index > 0:
		# Once the edge is there the floor hides what is under it. The edge comes again, on top.
		_fill(_box(-HALL, -HALL, HALL, HALL), Color(PAPER, 0.94))
		_add("line", _strokes[-2]["points"], LINE, 2.4, 1.0)
	_path(_box(-HALL + 0.9, -HALL + 0.9, HALL - 0.9, HALL - 0.9), FAINT, 1.0, true)
	_path(_box(-SHAFT, -SHAFT, SHAFT, SHAFT), LINE, 1.8, true)
	for k in range(-3, 4):
		_path([Vector3(k * SHAFT / 4, 0, -SHAFT), Vector3(k * SHAFT / 4, 1.0, -SHAFT)], FAINT, 1.0)
		_path([Vector3(-SHAFT, 0, k * SHAFT / 4), Vector3(-SHAFT, 1.0, k * SHAFT / 4)], FAINT, 1.0)
	if index == 0:
		_path([Vector3(-SHAFT, 0, -SHAFT), Vector3(SHAFT, 0, SHAFT)], FAINT, 1.0)
		_path([Vector3(SHAFT, 0, -SHAFT), Vector3(-SHAFT, 0, SHAFT)], FAINT, 1.0)
		var ring: Array = []
		for k in 33:
			ring.append(Vector3(cos(k * TAU / 32) * 4.2, 0, sin(k * TAU / 32) * 4.2))
		_path(ring, Color(Palette.ORANGE, 0.9), 2.0)
	var tip := _iso(Vector3(-HALL, 0, HALL)) + Vector2(-12, 7)
	_say(tip, str(index), 34, LINE, Glass.RAJ_BOLD, true)
	if str(plate["title"]) != "":
		_say(tip + Vector2(-28, -3), Glass.fit(Glass.RAJ, str(plate["title"]).to_upper(), 19, 150), 19, Color(LINE, 0.8), Glass.RAJ, true)
	for u: Dictionary in used:
		if _depth(u["slot"]) >= 0.0:
			_plan_room(u["slot"], u["session"])
	if index == 0:
		_plan_gate()
	if last:
		_dimension()

## [door, way out] of each room, in the order in which the level gives them away: N1 N2 E1 W2 W1 E2 S1 S2.
func _slots(ground: bool) -> Array:
	var h := HALL / 2.0
	var all: Array = [
		[Vector3(-h, 0, -HALL), Vector3(0, 0, -1)], [Vector3(h, 0, -HALL), Vector3(0, 0, -1)],
		[Vector3(HALL, 0, -h), Vector3(1, 0, 0)], [Vector3(-HALL, 0, -h), Vector3(-1, 0, 0)],
		[Vector3(-HALL, 0, h), Vector3(-1, 0, 0)], [Vector3(HALL, 0, h), Vector3(1, 0, 0)]]
	if not ground:
		all.append_array([[Vector3(h, 0, HALL), Vector3(0, 0, 1)], [Vector3(-h, 0, HALL), Vector3(0, 0, 1)]])
	return all

static func _depth(slot: Array) -> float:
	var out: Vector3 = slot[1]
	return out.x + out.z

func _plan_room(slot: Array, s: Dictionary) -> void:
	var door: Vector3 = slot[0]
	var out: Vector3 = slot[1]
	var side := Vector3(out.z, 0, -out.x)
	var accent := Looks.accent_of(s)
	var up := Vector3.UP * WALL
	var a := door - side * ROOM_HALF
	var b := door + side * ROOM_HALF
	var c := b + out * ROOM_LONG
	var d := a + out * ROOM_LONG
	_fill([a, b, c, d], Color(accent.r * 0.16 + PAPER.r * 0.8, accent.g * 0.16 + PAPER.g * 0.8, accent.b * 0.16 + PAPER.b * 0.8, 0.95))
	_path([a, d, c, b], LINE, 1.8)
	_path([d, d + up, c + up, c], LINE, 1.3)
	_path([a, a + up, d + up], LINE, 1.0)
	_path([b, b + up, c + up], LINE, 1.0)
	_path([door - side * 1.2, door - side * 1.2 + up * 0.8, door + side * 1.2 + up * 0.8, door + side * 1.2], Palette.ORANGE, 1.6)
	var desks: Array = s.get("windows", [])
	for i in mini(desks.size(), 9):
		var at := door + out * (4.6 + int(i / 3.0) * 4.9) + side * ((i % 3) - 1) * 4.1
		_path([at - side * 1.1 - out * 0.6, at + side * 1.1 - out * 0.6, at + side * 1.1 + out * 0.6, at - side * 1.1 + out * 0.6], Color(LINE, 0.75), 1.1, true)
		if desks[i].get("agent") is Dictionary:
			var head := _iso(at - out * 1.5 + Vector3.UP * 0.8)
			_add("dot", PackedVector2Array([head]), Palette.state_color(desks[i]["agent"].get("state", "")), maxf(_scale * 0.62, 3.2), 14.0)
	_label(slot, s, (c + d) / 2.0 + up * 0.5, accent)

func _label(slot: Array, s: Dictionary, from: Vector3, accent: Color) -> void:
	var out: Vector3 = slot[1]
	var start := _iso(from)
	var left := out.x - out.z < 0.0
	var dir := -1.0 if left else 1.0
	var knee := start + Vector2(dir * 16.0, -10.0 if out.x + out.z < 0.0 else 10.0)
	var end := knee + Vector2(dir * 22.0, 0)
	_add("line", PackedVector2Array([start, knee, end]), accent, 1.4, -1.0, {"note": true})
	var at := end + Vector2(dir * 7.0, 2.0)
	_say(at, Glass.fit(Glass.RAJ_BOLD, Looks.name_of(s).to_upper(), 23, 190), 23, accent.lerp(Color.WHITE, 0.35), Glass.RAJ_BOLD, left)
	var names := PackedStringArray()
	for w: Dictionary in s.get("windows", []):
		if w.get("agent") is Dictionary:
			names.append(str(w["agent"].get("name", w.get("title", ""))))
	var line := ", ".join(names) if not names.is_empty() else "nobody on shift"
	_say(at + Vector2(0, 19), Glass.fit(Glass.RAJ, line, 18, 200), 18, Color(LINE, 0.8), Glass.RAJ, left)

func _plan_gate() -> void:
	for s: float in [-1.0, 1.0]:
		var ring: Array = []
		var top: Array = []
		for k in 17:
			var p := Vector3(s * 6.6 + cos(k * TAU / 16) * 2.7, 0, HALL + 3.0 + sin(k * TAU / 16) * 2.7)
			ring.append(p)
			top.append(p + Vector3.UP * 7.0)
		_path(ring, LINE, 1.4)
		_path(top, LINE, 1.4)
		_path([ring[12], top[12]], LINE, 1.0)
		_path([ring[4], top[4]], LINE, 1.0)
		_path([ring[14], top[14]], LINE, 1.0)
	_path([Vector3(-3.8, 0, HALL + 3), Vector3(-3.8, 5, HALL + 3), Vector3(3.8, 5, HALL + 3), Vector3(3.8, 0, HALL + 3)], LINE, 1.8)
	for k in range(-2, 3):
		_path([Vector3(k * 1.3, 0, HALL + 3), Vector3(k * 1.3, 5, HALL + 3)], FAINT, 1.0)
	_path([Vector3(-3.8, 0, HALL + 3), Vector3(-3.8, 0, HALL + 12), Vector3(3.8, 0, HALL + 12), Vector3(3.8, 0, HALL + 3)], LINE, 1.2)
	_say(_iso(Vector3(4.2, 0, HALL + 12.5)) + Vector2(0, 24), "GATEHOUSE", 18, Color(LINE, 0.8), Glass.RAJ, true)

## A measure over the far wall, when no rooms stand there.
func _dimension() -> void:
	if not Store.sessions.is_empty():
		return
	var a := Vector3(-HALL, 4.2, -HALL)
	var b := Vector3(HALL, 4.2, -HALL)
	_path([a, b], FAINT, 1.0)
	_say((_iso(a) + _iso(b)) / 2.0 + Vector2(0, -8), "28 000", 18, Color(LINE, 0.8), Glass.RAJ)

func _draw_stroke(to: Control, s: Dictionary, part: float) -> void:
	var p: PackedVector2Array = s["points"]
	var c: Color = s["color"]
	match s["kind"]:
		"fill":
			to.draw_colored_polygon(p, Color(c, c.a * part))
		"dot":
			to.draw_circle(p[0], s["width"] * part * 1.7, Color(c, 0.22), true, -1.0, true)
			to.draw_circle(p[0], s["width"] * part, c, true, -1.0, true)
		"text":
			var full: String = s["text"]
			var shown := full.left(ceili(full.length() * part))
			var x: float = p[0].x - (Glass.measure(s["font"], full, s["size"]) if s["right"] else 0.0)
			to.draw_string_outline(s["font"], Vector2(x, p[0].y), shown, Glass.LEFT, -1, s["size"], 6, Color(PAPER, 0.85))
			to.draw_string(s["font"], Vector2(x, p[0].y), shown, Glass.LEFT, -1, s["size"], c)
			_pen = Vector2(x + Glass.measure(s["font"], shown, s["size"]), p[0].y - 6)
		"line":
			if part >= 1.0:
				to.draw_polyline(p, c, s["width"], true)
				return
			var left: float = s["ink"] * part
			var out := PackedVector2Array([p[0]])
			for i in p.size() - 1:
				var d := p[i].distance_to(p[i + 1])
				if d >= left:
					out.append(p[i].lerp(p[i + 1], left / maxf(d, 0.001)))
					break
				out.append(p[i + 1])
				left -= d
			_pen = out[-1]
			if out.size() > 1:
				to.draw_polyline(out, c.lerp(Color.WHITE, 0.5), s["width"] + 0.8, true)

func _redraw_done() -> void:
	_dry.queue_redraw()
	_notes.queue_redraw()

func _draw_done(to: Control, notes: bool) -> void:
	for i in _done:
		if _strokes[i].get("note", false) == notes:
			_draw_stroke(to, _strokes[i], 1.0)

func _draw_wet() -> void:
	if _done < _strokes.size():
		var s := _strokes[_done]
		_draw_stroke(_wet, s, clampf((_ink - s["at"]) / s["ink"], 0.0, 1.0))
		# The plotter's rails, and its pen.
		_wet.draw_line(Vector2(470, _pen.y), Vector2(size.x - 40, _pen.y), Color(LINE, 0.10), 1.0)
		_wet.draw_line(Vector2(_pen.x, 40), Vector2(_pen.x, size.y - 40), Color(LINE, 0.10), 1.0)
		_wet.draw_circle(_pen, 11, Color(Palette.ORANGE, 0.16), true, -1.0, true)
		_wet.draw_circle(_pen, 5, Color(Palette.ORANGE, 0.5), true, -1.0, true)
		_wet.draw_circle(_pen, 2.4, Color.WHITE, true, -1.0, true)
	_draw_frame()
	_draw_words()

func _draw_frame() -> void:
	var c := _wet
	var r := Rect2(24, 24, size.x - 48, size.y - 48)
	c.draw_rect(r, Color(LINE, 0.55), false, 1.6)
	c.draw_rect(r.grow(-7), Color(LINE, 0.25), false, 1.0)
	# Title block.
	var b := Rect2(r.end.x - 7 - 380, r.end.y - 7 - 92, 380, 92)
	c.draw_rect(b, Color(PAPER, 0.92))
	c.draw_rect(b, Color(LINE, 0.55), false, 1.4)
	c.draw_line(b.position + Vector2(0, 50), b.position + Vector2(380, 50), Color(LINE, 0.4), 1.0)
	for x: float in [140.0, 262.0]:
		c.draw_line(b.position + Vector2(x, 50), b.position + Vector2(x, 92), Color(LINE, 0.4), 1.0)
	c.draw_string(Glass.wide(Glass.RAJ_BOLD, 2), b.position + Vector2(14, 34), "THE MULTIPLEX, AS RECORDED" if Store.is_recorded() else "THE MULTIPLEX, AS RUNNING", Glass.LEFT, -1, 24, LINE)
	var sheet := [["SHEET", "1 OF 1"], ["REVISION", str(int(Store.world.get("rev", 0)))], ["SCALE", "NOT TO"]]
	for i in 3:
		var x: float = b.position.x + [14.0, 152.0, 274.0][i]
		c.draw_string(Glass.RAJ, Vector2(x, b.position.y + 66), sheet[i][0], Glass.LEFT, -1, 14, Color(LINE, 0.6))
		c.draw_string(Glass.RAJ_BOLD, Vector2(x, b.position.y + 85), sheet[i][1], Glass.LEFT, -1, 19, LINE)
	# North, as the castle has it: up and to the right.
	var o := Vector2(r.end.x - 74, r.position.y + 78)
	var north := Vector2(0.866, -0.44).normalized()
	c.draw_arc(o, 27, 0, TAU, 40, Color(LINE, 0.5), 1.3, true)
	var wing := north.orthogonal() * 9.0
	c.draw_colored_polygon(PackedVector2Array([o + north * 34, o - north * 16 + wing, o - north * 8]), LINE)
	c.draw_polyline(PackedVector2Array([o + north * 34, o - north * 16 - wing, o - north * 8]), LINE, 1.2, true)
	c.draw_string(Glass.RAJ_BOLD, o + north * 48 + Vector2(-8, 8), "N", Glass.CENTER, 16, 20, LINE)

func _tip_text() -> String:
	var all := TIPS + (TAPE_TIPS if Store.is_recorded() else LIVE_TIPS)
	return str(all[_tip % all.size()]).format({"type": Settings.key_name("type"), "talk": Settings.key_name("talk"), "directory": Settings.key_word("directory"), "call_manager": Settings.key_name("call_manager")})

func _draw_words() -> void:
	var c := _wet
	var x := 66.0
	Glass.mark(c, Vector2(x + 34, 104), 34, Palette.ORANGE)
	Glass.text(c, Glass.wide(Glass.RAJ_BOLD, 4), Vector2(x + 84, 112), "QUARTER-LIFE", 46, Color("#FFF1DE"))
	var from := "" if Store.hello.is_empty() else (" from a recorded evening" if Store.is_recorded() else " from your sessions")
	Glass.text(c, Glass.RAJ, Vector2(x + 86, 138), "Building the keep" + from, 21, Color(LINE, 0.85))
	var y := 230.0
	Glass.text(c, Glass.wide(Glass.RAJ_BOLD, 3), Vector2(x, y), "WORK LOG", 19, Color(LINE, 0.7))
	c.draw_line(Vector2(x, y + 10), Vector2(x + 360, y + 10), Color(LINE, 0.35), 1.0)
	y += 42
	for i in range(maxi(_log.size() - (LONGEST_LOG if Settings.text_scale < 1.2 else 5), 0), _log.size()):
		var last := i == _log.size() - 1
		var line := Glass.fit(Glass.VT, str(_log[i]["stage"]).to_upper(), 25, 318)
		c.draw_string(Glass.VT, Vector2(x, y), line, Glass.LEFT, -1, 25, Palette.HUD if last else Color(LINE, 0.85))
		if not last:
			c.draw_string(Glass.VT, Vector2(x + 338, y), "OK", Glass.LEFT, -1, 25, Color(LINE, 0.55))
		elif fmod(_time, 0.8) < 0.5:
			c.draw_rect(Rect2(x + Glass.measure(Glass.VT, line, 25) + 5, y - 16, 10, 18), Palette.HUD)
		y += 28
	if not _log.is_empty():
		c.draw_string(Glass.VT, Vector2(x, y - 3), Glass.fit(Glass.VT, _log[-1]["detail"], 22, 360), Glass.LEFT, -1, 22, Color(Palette.HUD, 0.7))
	if _log.is_empty():
		c.draw_string(Glass.VT, Vector2(x, y), "WAITING FOR TUIOS" + ".".repeat(int(_time * 2.0) % 4), Glass.LEFT, -1, 25, Palette.HUD)
	# Large text gets its room from the work log.
	var big := clampf(Settings.text_scale, 1.0, 1.7)
	var by := size.y - 214.0 - (big - 1.0) * 230.0
	const CELLS := 30
	for i in CELLS:
		var on := clampf(_fraction * CELLS - i, 0.0, 1.0)
		var cell := Rect2(x + i * 12.0, by, 9.0, 16)
		c.draw_rect(cell, Color(LINE, 0.16))
		if on > 0.0:
			c.draw_rect(Rect2(cell.position, Vector2(9.0 * on, 16)), Palette.HUD)
	Glass.text(c, Glass.RAJ_BOLD, Vector2(x + 370, by + 15), "%d%%" % roundi(_fraction * 100.0), 23, Palette.HUD)
	var a := clampf(_tip_time * 3.0, 0.0, 1.0) * clampf((6.0 - _tip_time) * 3.0, 0.0, 1.0)
	Glass.text(c, Glass.wide(Glass.RAJ_BOLD, 3), Vector2(x, by + 58), "NOTICE TO STAFF", 19, Color(LINE, 0.7))
	c.draw_multiline_string(Glass.RAJ, Vector2(x, by + 62 + 24 * big), _tip_text(), Glass.LEFT, 396, int(24 * big), 5, Color(1.0, 0.95, 0.87, a))
