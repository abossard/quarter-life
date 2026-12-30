extends Control
## The keep directory: a section through the keep, every floor, room and desk, and a filter. Enter walks you there.

signal closed()
## window is "" when a room was chosen.
signal chosen(session: String, window: String)

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")

const ROW_ROOM := 50.0
const ROW_DESK := 37.0
const ROW_FLOOR := 44.0

var level: Level
var here := ""                      ## session the person is in

var _panel: PanelContainer
var _filter := LineEdit.new()
var _head: Label
var _list := Control.new()
var _section := Control.new()
var _detail := Control.new()
var _keys := HFlowContainer.new()
var _rows: Array[Dictionary] = []   ## {kind: "floor"|"room"|"desk", session, window, title, y, h, floor}
var _floors: Array = []             ## [{title, sessions}]
var _at := 0
var _scroll := 0.0
var _scroll_goal := 0.0
var _height := 0.0
var _hover := -1
var _opening_key := KEY_NONE
var _time := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Glass.theme()
	_panel = Glass.panel(30, Glass.DIM, 30)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 26)
	box.add_child(head)
	_head = Glass.label("KEEP DIRECTORY", 42, Glass.ORANGE, Glass.wide(Glass.RAJ_BOLD, 2))
	head.add_child(_head)
	_filter.placeholder_text = " Type a name, a room, a state"
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.context_menu_enabled = false
	_filter.text_changed.connect(func(_t: String) -> void: _rebuild())
	_filter.gui_input.connect(_on_key)
	head.add_child(_filter)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 30)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	_section.custom_minimum_size.x = 292
	_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_section.draw.connect(_draw_section)
	body.add_child(_section)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.clip_contents = true
	_list.draw.connect(_draw_list)
	_list.gui_input.connect(_on_list_input)
	_list.mouse_exited.connect(func() -> void: _hover = -1)
	body.add_child(_list)
	_detail.custom_minimum_size.x = 340
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.draw.connect(_draw_detail)
	body.add_child(_detail)
	_keys.add_theme_constant_override("h_separation", 26)
	box.add_child(_keys)
	_keys.add_child(KeyButton.create(Settings.key_label(KEY_ENTER), "WALK THERE", _go))
	_keys.add_child(KeyButton.create("UP / DOWN", "CHOOSE", Callable(), Glass.DIM))
	_keys.add_child(KeyButton.create("ESC", "CLOSE", close, Glass.DIM))
	Bus.world_changed.connect(func(_w: Dictionary) -> void: _again())
	Bus.look_changed.connect(func(_id: String, _look: Dictionary, _by: String) -> void: _again())
	visible = false

func _again() -> void:
	if visible:
		_rebuild(_rows[_at] if _at < _rows.size() else {})

## Large text on a small glass: the list stays, the drawing and the sheet beside it go.
func _lay_out() -> void:
	var edge := 44.0 if size.x > 1240.0 and size.y > 700.0 else 14.0
	_panel.offset_left = edge
	_panel.offset_right = -edge
	_panel.offset_top = edge
	_panel.offset_bottom = -edge
	_section.visible = size.x > 1240.0
	_detail.visible = size.x > 1000.0
	_head.visible = size.x > 1000.0

func open(opened_by := KEY_NONE) -> void:
	_lay_out()
	_opening_key = opened_by
	_filter.text = ""
	_at = 0
	_scroll = 0.0
	visible = true
	_rebuild()
	for i in _rows.size():
		if _rows[i]["kind"] == "room" and _rows[i]["session"] == here:
			_at = i
	_filter.grab_focus()
	_reveal()
	if not _rows.is_empty():
		_scroll_goal = clampf(_rows[maxi(_at - 1, 0)]["y"], 0.0, maxf(_height - _list.size.y, 0.0))
	_scroll = _scroll_goal

func close() -> void:
	if visible:
		visible = false
		_filter.release_focus()
		closed.emit()

func is_open() -> bool:
	return visible

## [{title, sessions: [id]}] from the ground up. The level knows; until it does, the spaces are the floors.
static func floors_of(from: Level) -> Array:
	var out: Array = from.directory() if from else []
	if not out.is_empty():
		return out
	var by := {}
	for s: Dictionary in Store.world.get("sessions", []):
		var name := str(s.get("host", "")) if str(s.get("host", "")) != "" else str(s.get("space", ""))
		if not by.has(name):
			by[name] = {"title": name if name != "" else "Common floor", "sessions": []}
		by[name]["sessions"].append(s["id"])
	return by.values()

## stay: the row that keeps the choice, wherever it is now. A desk that is gone leaves it to its room.
func _rebuild(stay := {}) -> void:
	_floors = floors_of(level)
	_rows.clear()
	var y := 0.0
	var needle := _filter.text.strip_edges().to_lower()
	for f in range(_floors.size() - 1, -1, -1):
		var floor_row := {"kind": "floor", "session": "", "window": "", "title": str(_floors[f]["title"]), "y": y, "h": ROW_FLOOR, "floor": f}
		var added := false
		for id: String in _floors[f]["sessions"]:
			var s := Store.session(id)
			if s.is_empty():
				continue
			var label := Looks.name_of(s)
			var whole := _match(needle, [label, s.get("label", ""), s.get("name", ""), s.get("space", ""), s.get("dir", "")])
			var desks: Array = s.get("windows", []).filter(func(w: Dictionary) -> bool: return whole or _match(needle, _words(w)))
			if desks.is_empty() and not whole:
				continue
			if not added:
				_rows.append(floor_row)
				y += ROW_FLOOR
				added = true
			_rows.append({"kind": "room", "session": id, "window": "", "title": label, "y": y, "h": ROW_ROOM, "floor": f})
			y += ROW_ROOM
			desks = desks.duplicate()
			desks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b))
			for w: Dictionary in desks:
				_rows.append({"kind": "desk", "session": id, "window": w["id"], "title": Store.name_of(w["id"]), "y": y, "h": ROW_DESK, "floor": f})
				y += ROW_DESK
			y += 8
	_height = y
	var kept := _row_of(stay)
	if kept >= 0:
		_at = kept
		# The list moves round the choice and not the choice over the glass.
		_scroll_goal += _rows[kept]["y"] - float(stay["y"])
	elif needle != "":
		_at = 0
		for i in _rows.size():
			if _rows[i]["kind"] == "desk" or (_rows[i]["kind"] == "room" and _match(needle, [_rows[i]["title"]])):
				_at = i
				break
	_at = clampi(_at, 0, maxi(_rows.size() - 1, 0))
	if not _rows.is_empty() and _rows[_at]["kind"] == "floor":
		_move(1)
	_reveal()
	_scroll = _scroll_goal

func _row_of(was: Dictionary) -> int:
	var room := -1
	for i in _rows.size() if not was.is_empty() else 0:
		if _rows[i]["kind"] == was["kind"] and (_rows[i]["window"] == was["window"] if was["kind"] == "desk" else _rows[i]["session"] == was["session"]):
			return i
		if _rows[i]["kind"] == "room" and _rows[i]["session"] == was["session"]:
			room = i
	return room

static func _match(needle: String, words: Array) -> bool:
	if needle == "":
		return true
	var hay := " ".join(PackedStringArray(words)).to_lower()
	for part in needle.split(" ", false):
		if not part in hay:
			return false
	return true

static func _words(w: Dictionary) -> Array:
	var out: Array = [w.get("title", ""), _running(w).get("name", "")]
	var a: Variant = w.get("agent")
	if a is Dictionary:
		out.append_array([a.get("name", ""), a.get("display_name", ""), a.get("title", ""), a.get("pronouns", ""), "asleep" if People.is_asleep(a) else "", a.get("harness_label", ""), Palette.state_label(a.get("state", "")), a.get("state", ""), a.get("message", ""), a.get("now", "")])
	return out

static func _rank(w: Dictionary) -> int:
	return {"agent": 0, "process": 1}.get(w.get("kind", ""), 2)

# --- keys and mouse ---------------------------------------------------------------------------------------------------

func _on_key(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null:
		return
	if _opening_key != KEY_NONE and k.physical_keycode == _opening_key and not k.pressed:
		_opening_key = KEY_NONE
	if not k.pressed:
		return
	match k.keycode:
		KEY_UP: _move(-1)
		KEY_DOWN: _move(1)
		KEY_PAGEUP: _move(-8)
		KEY_PAGEDOWN: _move(8)
		KEY_ENTER, KEY_KP_ENTER: _go()
		KEY_ESCAPE: close()
		KEY_TAB:
			if not k.echo and _opening_key == KEY_NONE:
				close()
		_: return
	accept_event()
	get_viewport().set_input_as_handled()

func _move(by: int) -> void:
	if _rows.is_empty():
		return
	var i := _at
	for step in absi(by):
		var next := i + signi(by)
		while next >= 0 and next < _rows.size() and _rows[next]["kind"] == "floor":
			next += signi(by)
		if next < 0 or next >= _rows.size():
			break
		i = next
	if i != _at:
		_at = i
		Sfx.play("ui_move")
	_reveal()

func _reveal() -> void:
	if _rows.is_empty():
		return
	var r := _rows[_at]
	# The headings over a row come into view with it.
	var first := _at
	while first > 0 and _rows[first - 1]["kind"] != "desk":
		first -= 1
	if first == _at:
		first = maxi(_at - 1, 0)
	var top: float = _rows[first]["y"]
	_scroll_goal = clampf(_scroll_goal, r["y"] + r["h"] + 40.0 - _list.size.y, maxf(top, 0.0))
	_scroll_goal = clampf(_scroll_goal, 0.0, maxf(_height - _list.size.y, 0.0))

func _go() -> void:
	if _rows.is_empty() or _rows[_at]["kind"] == "floor":
		return
	var r := _rows[_at]
	close()
	Sfx.play("ui_send")
	chosen.emit(r["session"], r["window"])

func _on_list_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_hover = _row_at((e as InputEventMouse).position.y)
	var b := e as InputEventMouseButton
	if b == null or not b.pressed:
		return
	match b.button_index:
		MOUSE_BUTTON_WHEEL_UP: _scroll_goal = maxf(_scroll_goal - 90.0, 0.0)
		MOUSE_BUTTON_WHEEL_DOWN: _scroll_goal = minf(_scroll_goal + 90.0, maxf(_height - _list.size.y, 0.0))
		MOUSE_BUTTON_LEFT:
			if _hover >= 0 and _rows[_hover]["kind"] != "floor":
				var again := _hover == _at
				_at = _hover
				if b.double_click or again:
					_go()
	_filter.grab_focus()

func _row_at(y: float) -> int:
	for i in _rows.size():
		if y + _scroll >= _rows[i]["y"] and y + _scroll < _rows[i]["y"] + _rows[i]["h"]:
			return i
	return -1

func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_scroll = lerpf(_scroll, _scroll_goal, 1.0 - exp(-18.0 * delta))
	_list.queue_redraw()
	_section.queue_redraw()
	_detail.queue_redraw()

# --- drawing ----------------------------------------------------------------------------------------------------------

func _draw_list() -> void:
	var w := _list.size.x - 14
	if _rows.is_empty():
		Glass.text(_list, Glass.RAJ, Vector2(0, 40), "Nobody by that name in the keep.", 26, Glass.DIM)
		return
	for i in _rows.size():
		var r := _rows[i]
		var y: float = r["y"] - _scroll
		if y + r["h"] < 0 or y > _list.size.y:
			continue
		var box := Rect2(0, y, w, r["h"] - 3)
		if i == _at:
			Glass.plate(_list, box, 10, Color(1, 0.6, 0.2, 0.22), Glass.ORANGE, 1.5)
		elif i == _hover and r["kind"] != "floor":
			Glass.plate(_list, box, 10, Color(1, 0.6, 0.2, 0.09))
		match r["kind"]:
			"floor":
				var name := "FLOOR %d   %s" % [r["floor"], str(r["title"]).to_upper()]
				Glass.text(_list, Glass.wide(Glass.RAJ_BOLD, 2), Vector2(2, y + 31), name, 21, Glass.DIM)
				var nw := Glass.measure(Glass.wide(Glass.RAJ_BOLD, 2), name, 21)
				_list.draw_line(Vector2(nw + 18, y + 24), Vector2(w, y + 24), Glass.FAINT, 1.0)
			"room": _draw_room(r, y, w)
			"desk": _draw_desk(r, y, w)
	if _height > _list.size.y:
		var h := _list.size.y * _list.size.y / _height
		_list.draw_rect(Rect2(_list.size.x - 6, 0, 6, _list.size.y), Color(1, 0.6, 0.2, 0.07))
		_list.draw_rect(Rect2(_list.size.x - 6, _scroll / _height * _list.size.y, 6, h), Glass.DIM)

func _draw_room(r: Dictionary, y: float, w: float) -> void:
	var s := Store.session(r["session"])
	_list.draw_rect(Rect2(12, y + 10, 6, 26), Looks.accent_of(s))
	Glass.text(_list, Glass.RAJ_BOLD, Vector2(30, y + 34), Glass.fit(Glass.RAJ_BOLD, str(r["title"]).to_upper(), 30, w * 0.55), 30, Glass.ORANGE)
	if r["session"] == here:
		var x := 40 + Glass.measure(Glass.RAJ_BOLD, Glass.fit(Glass.RAJ_BOLD, str(r["title"]).to_upper(), 30, w * 0.55), 30)
		Glass.plate(_list, Rect2(x, y + 13, 112, 24), 6, Glass.ORANGE)
		_list.draw_string(Glass.RAJ_BOLD, Vector2(x, y + 32), "YOU ARE HERE", Glass.CENTER, 112, 18, Palette.INK)
	var x2 := w - 14.0
	var counts := {}
	for d: Dictionary in s.get("windows", []):
		if d.get("agent") is Dictionary:
			var st: String = d["agent"].get("state", "unknown")
			counts[st] = int(counts.get(st, 0)) + 1
	for st: String in ["unknown", "limit_reached", "idle", "done", "working", "errored", "needs_input"]:
		if counts.has(st):
			var n := str(counts[st])
			x2 -= Glass.measure(Glass.RAJ_BOLD, n, 24)
			Glass.text(_list, Glass.RAJ_BOLD, Vector2(x2, y + 33), n, 24, Palette.state_color(st).lerp(Color.WHITE, 0.15))
			x2 -= 14
			Glass.state_mark(_list, Vector2(x2, y + 25), 8.0, st)
			x2 -= 20

func _draw_desk(r: Dictionary, y: float, w: float) -> void:
	var win := Store.window(r["window"])
	var a := Store.agent(r["window"])
	var on := Glass.PALE if not a.is_empty() else Color(0.85, 0.75, 0.62, 0.62)
	var x := 46.0
	var state := Glass.shown_state(a)
	if a.is_empty():
		_list.draw_rect(Rect2(x - 6, y + 12, 11, 11), Glass.DIM if win.get("kind", "") == "process" else Glass.FAINT, win.get("kind", "") == "process", -1.0 if win.get("kind", "") == "process" else 1.5)
	else:
		Glass.state_mark(_list, Vector2(x, y + 17), 8.5, state)
	var col := w * (0.40 if w > 760.0 else 0.56)
	var name_font: Font = Glass.RAJ_BOLD if not a.is_empty() else Glass.RAJ
	var real := Words.real_name(r["window"])
	var name := Glass.fit(name_font, r["title"], 24, (col - x - 34) * (0.66 if real != "" else 1.0))
	Glass.text(_list, name_font, Vector2(x + 20, y + 25), name, 24, on)
	if real != "":
		var nx := x + 29 + Glass.measure(name_font, name, 24)
		Glass.text(_list, Glass.MONO, Vector2(nx, y + 24), Glass.fit(Glass.MONO, real, 15, col - nx - 8), 15, Glass.DIM)
	var kind := str(a.get("harness_label", "")) if not a.is_empty() else ("machine" if win.get("kind", "") == "process" else "empty desk")
	if w <= 760.0:
		var word := Glass.state_label(state) if not a.is_empty() else kind.to_upper()
		Glass.text(_list, Glass.RAJ_BOLD, Vector2(col, y + 25), Glass.fit(Glass.RAJ_BOLD, word, 20, w - col - 8), 20, Glass.state_color(state).lerp(Color.WHITE, 0.15) if not a.is_empty() else Glass.DIM)
		return
	Glass.text(_list, Glass.RAJ, Vector2(col, y + 25), Glass.fit(Glass.RAJ, kind, 21, 112), 21, Glass.DIM if not a.is_empty() else Glass.fade(Glass.DIM, 0.75))
	if a.is_empty():
		return
	var what := str(a.get("message", "")) if str(a.get("message", "")) != "" else str(a.get("now", ""))
	Glass.text(_list, Glass.RAJ_BOLD, Vector2(col + 120, y + 25), Glass.state_label(state), 20, Glass.state_color(state).lerp(Color.WHITE, 0.15))
	Glass.text(_list, Glass.RAJ, Vector2(col + 222, y + 25), Glass.fit(Glass.RAJ, what, 22, w - col - 232), 22, Glass.fade(Glass.PALE, 0.8))

## The keep cut open: a tower with one storey for each floor, a window for each room, a light for each person.
func _draw_section() -> void:
	var n := maxi(_floors.size(), 1)
	var ground := _section.size.y - 40.0
	var h := minf((ground - 90.0) / n, 128.0)
	var w := 208.0
	var x := 56.0
	var top := ground - n * h
	var line := Glass.DIM
	var sel := _rows[_at] if _at < _rows.size() else {}
	# Ground, gate towers, battlements.
	_section.draw_line(Vector2(0, ground), Vector2(_section.size.x, ground), line, 2.0, true)
	for k in 22:
		_section.draw_line(Vector2(k * 16, ground), Vector2(k * 16 - 9, ground + 10), Glass.FAINT, 1.0, true)
	for side: float in [-1.0, 1.0]:
		var cx := x + w / 2 + side * (w / 2 + 17)
		var tower := Rect2(cx - 17, top - 20, 34, ground - top + 20)
		_section.draw_rect(tower, Color(1, 0.6, 0.2, 0.05))
		_section.draw_rect(tower, line, false, 1.5)
		_section.draw_colored_polygon(PackedVector2Array([Vector2(cx - 24, top - 20), Vector2(cx, top - 66), Vector2(cx + 24, top - 20)]), Color(1, 0.6, 0.2, 0.12))
		_section.draw_polyline(PackedVector2Array([Vector2(cx - 24, top - 20), Vector2(cx, top - 66), Vector2(cx + 24, top - 20), Vector2(cx - 24, top - 20)]), line, 1.5, true)
		for k in n:
			_section.draw_rect(Rect2(cx - 3, ground - (k + 0.62) * h, 6, 16), Glass.FAINT)
	for k in 8:
		_section.draw_rect(Rect2(x + k * (w / 8) + 3, top - 12, w / 8 - 10, 12), Glass.fade(line, 0.7), false, 1.4)
	var mast := Vector2(x + w / 2, top - 12)
	_section.draw_line(mast, mast - Vector2(0, 52), line, 1.5, true)
	var wave := 0.0 if Settings.calm else sin(_time * 3.0) * 4.0
	_section.draw_colored_polygon(PackedVector2Array([mast - Vector2(0, 52), mast + Vector2(38, -46 + wave), mast + Vector2(34, -38 + wave), mast + Vector2(38, -30 + wave), mast - Vector2(0, 30)]), Glass.ORANGE)
	for f in n:
		var y := ground - (f + 1) * h
		var storey := Rect2(x, y, w, h)
		var lit: bool = sel.get("floor", -1) == f
		_section.draw_rect(storey, Color(1, 0.6, 0.2, 0.13 if lit else 0.04))
		_section.draw_rect(storey, Glass.ORANGE if lit else line, false, 2.0 if lit else 1.2)
		if f < _floors.size():
			var ids: Array = _floors[f]["sessions"]
			var cols := 4 if ids.size() > 3 else maxi(ids.size(), 1)
			var rows := ceili(ids.size() / float(cols))
			for i in ids.size():
				var cw := (w - 16) / cols
				var ch := (h - 14) / maxi(rows, 1)
				_draw_cell(Rect2(x + 8 + (i % cols) * cw, y + 7 + (i / cols) * ch, cw, ch).grow(-3), ids[i], sel.get("session", "") == ids[i])
		_section.draw_string(Glass.RAJ_BOLD, Vector2(0, y + h / 2 + 8), str(f), Glass.CENTER, 26, 24, Glass.ORANGE if lit else line)

func _draw_cell(r: Rect2, id: String, chosen_one: bool) -> void:
	var s := Store.session(id)
	var accent := Looks.accent_of(s)
	_section.draw_rect(r, Glass.fade(accent, 0.55 if chosen_one else 0.17))
	_section.draw_rect(r, accent.lerp(Color.WHITE, 0.6) if chosen_one else Glass.fade(accent, 0.8), false, 2.5 if chosen_one else 1.0)
	var people: Array = s.get("windows", []).filter(func(w: Dictionary) -> bool: return w.get("agent") is Dictionary)
	for i in mini(people.size(), 9):
		var at := r.position + Vector2(11 + (i % 3) * 14, r.size.y - 11 - (i / 3) * 14)
		if at.x < r.end.x - 4 and at.y > r.position.y + 4:
			_section.draw_circle(at, 4.5, Color(0, 0, 0, 0.7), true, -1.0, true)
			_section.draw_circle(at, 3.6, Palette.state_color(people[i]["agent"].get("state", "")), true, -1.0, true)
	if id == here:
		var tip := Vector2(r.get_center().x, r.position.y + 14 + (0.0 if Settings.calm else sin(_time * 4.0) * 2.0))
		_section.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, -11), tip + Vector2(7, -11)]), Color.WHITE)

func _draw_detail() -> void:
	if _rows.is_empty() or _rows[_at]["kind"] == "floor":
		return
	var r := _rows[_at]
	var w := _detail.size.x
	Glass.plate(_detail, Rect2(Vector2.ZERO, _detail.size), 18, Color(0, 0, 0, 0.30), Glass.FAINT)
	var x := 24.0
	var inner := w - 48
	var s := Store.session(r["session"])
	var y := 50.0
	Glass.text(_detail, Glass.RAJ_BOLD, Vector2(x, y), Glass.fit(Glass.RAJ_BOLD, str(r["title"]).to_upper(), 36, inner), 36, Glass.ORANGE)
	y += 30
	var a := Store.agent(r["window"])
	var win := Store.window(r["window"])
	var lines: Array = []
	if r["kind"] == "room":
		Glass.text(_detail, Glass.RAJ, Vector2(x, y), "Room on floor %d" % r["floor"], 23, Glass.DIM)
		_detail.draw_rect(Rect2(x, y + 14, 60, 4), Looks.accent_of(s))
		var desks: Array = s.get("windows", [])
		var people := desks.filter(func(d: Dictionary) -> bool: return d.get("agent") is Dictionary).size()
		lines = [["IN TUIOS", Looks.real_name_of(s) if Looks.real_name_of(s) != str(r["title"]) else ""], ["DESKS", str(desks.size())], ["PEOPLE", str(people)], ["FOLDER", str(s.get("dir", ""))],
			["SPACE", str(s.get("space", ""))], ["HOST", str(s.get("host", ""))],
			["YOU ARE", "attached" if s.get("attached", false) else "not attached in TUIOS"]]
	elif not a.is_empty():
		var state := Glass.shown_state(a)
		var c := Glass.state_color(state)
		Glass.state_mark(_detail, Vector2(x + 9, y - 8), 9.0, state, c.lerp(Color.WHITE, 0.15))
		Glass.text(_detail, Glass.RAJ_BOLD, Vector2(x + 28, y), Glass.state_label(state) + ("  " + Glass.ago(float(a.get("state_since", 0)))), 24, c.lerp(Color.WHITE, 0.15))
		_detail.draw_rect(Rect2(x, y + 14, 60, 4), c)
		var ctx := int(a.get("context_percent", -1))
		var unread := int(a.get("unread", 0))
		var life := "  ·  ".join(Array([str(a.get("pronouns", "")), Words.age(a)]).filter(func(p: String) -> bool: return p != ""))
		lines = [["TITLE", Words.title_of(r["window"])], ["IN TUIOS", str(a.get("name", ""))], ["ABOUT", life], ["WITH", ("%s  %s" % [a.get("harness_label", ""), a.get("model", "")]).strip_edges()], ["ROOM", Words.room(s)],
			["NOW", str(a.get("now", ""))], ["SAYS", str(a.get("message", ""))], ["CONTEXT", "%d%%" % ctx if ctx >= 0 else ""],
			["HELD", Words.hold_of(r["window"])],
			["QUEUE", str(int(a.get("queued", 0)))], ["MAIL", "%d unread" % unread if unread > 0 else ""]]
		if Store.prompts.has(r["window"]):
			lines.append(["ASKS", str(Store.prompts[r["window"]].get("summary", ""))])
	else:
		Glass.text(_detail, Glass.RAJ, Vector2(x, y), "A machine that runs" if win.get("kind", "") == "process" else "An empty desk, shell at its prompt", 23, Glass.DIM)
		lines = [["RUNS", str(_running(win).get("cmdline", "")) if win.get("kind", "") == "process" else ""], ["ROOM", Words.room(s)], ["FOLDER", str(win.get("cwd", ""))]]
	y += 54
	for l: Array in lines:
		if str(l[1]).strip_edges() == "" or y > _detail.size.y - 40.0:
			continue
		Glass.text(_detail, Glass.RAJ_BOLD, Vector2(x, y), l[0], 19, Glass.DIM)
		var mono: bool = l[0] in ["NOW", "FOLDER", "RUNS", "ASKS", "IN TUIOS"]
		var font: Font = Glass.MONO if mono else Glass.RAJ
		var size := 17 if mono else 24
		_detail.draw_multiline_string(font, Vector2(x, y + 25), Glass.one_line(l[1]), Glass.LEFT, inner, size, 2, Glass.PALE)
		var used := font.get_multiline_string_size(Glass.one_line(l[1]), Glass.LEFT, inner, size, 2).y
		y += used + (42 if mono else 33)

## The program in a window. TUIOS may say null.
static func _running(w: Dictionary) -> Dictionary:
	var p: Variant = w.get("process")
	return p if p is Dictionary else {}
