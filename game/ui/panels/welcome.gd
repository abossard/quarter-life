extends Control
## The first minutes: four things one can do here, each with its key. A thing is ticked off when you have done it. It is a
## strip over the keys, not a panel: you can walk, talk and leave it standing, and Escape sends it away.

signal done(id: String)
signal finished(skipped: bool)

const Glass := preload("res://ui/glass.gd")

const HIGH := 86.0
const STAYS := 3.2            ## seconds after the last tick
const WALK := 3.0             ## metres that count as a walk

var hud: Hud: get = _find_hud
var aside := false

var _open := false
var _ticks := {}              ## id -> seconds since it was done
var _shown := 0.0
var _from := Vector3.INF
var _left := 0.0

const THINGS: Array[String] = ["walk", "talk", "sit", "call"]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Bus.talk_started.connect(func(window: String) -> void: tick("call" if window == "manager" else "talk"))
	Bus.terminal_opened.connect(func(_w: String) -> void: tick("sit"))

func _find_hud() -> Hud:
	var n := get_parent()
	while n and not n is Hud:
		n = n.get_parent()
	return n as Hud

func is_open() -> bool:
	return _open

func open() -> void:
	_open = true
	_ticks.clear()
	_from = Vector3.INF
	_left = STAYS

func close() -> void:
	if not _open:
		return
	_open = false
	Settings.put("welcomed", true)
	finished.emit(_ticks.size() < THINGS.size())

func tick(id: String) -> void:
	if not _open or _ticks.has(id):
		return
	_ticks[id] = 0.0
	Sfx.play("ui_select")
	done.emit(id)

## The next thing to try, or "".
func next() -> String:
	for id in THINGS:
		if not _ticks.has(id):
			return id
	return ""

func height() -> float:
	return _high() + 12.0 if _open else 0.0

func _process(delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if _open and not aside else 0.0, delta * 4.0)
	visible = _shown > 0.0
	if _open:
		_watch(delta)
	if visible:
		queue_redraw()

func _watch(delta: float) -> void:
	for id: String in _ticks:
		_ticks[id] += delta
	if hud and hud.player and not hud.player.is_held():
		var at := hud.player.global_position
		if _from == Vector3.INF:
			_from = at
		elif at.distance_to(_from) > WALK:
			tick("walk")
	if _ticks.size() == THINGS.size():
		_left -= delta
		if _left <= 0.0:
			close()

func _columns() -> int:
	return 4 if size.x > 1240.0 else 2

func _high() -> float:
	return HIGH if _columns() == 4 else HIGH * 2.0 - 30.0

func _draw() -> void:
	var a := smoothstep(0.0, 1.0, _shown)
	var wide := minf(1120.0, size.x - 40.0)
	var r := Rect2((size.x - wide) / 2.0, size.y - hud.subtitles.low() - _high(), wide, _high())
	Glass.plate(self, r, 16, Color(0.024, 0.020, 0.018, 0.86 * a), Glass.fade(Glass.FAINT, a))
	var cols := _columns()
	var cell := Vector2(wide / cols, (_high() - 26.0) / (4 / cols))
	for i in 4:
		_thing(Rect2(r.position + Vector2((i % cols) * cell.x, (i / cols) * cell.y), cell), THINGS[i], a)
	var foot := "FOUR THINGS ONE CAN DO HERE. TRY THEM IN ANY ORDER"
	Glass.text(self, Glass.wide(Glass.RAJ_BOLD, 1), Vector2(r.position.x + 22, r.end.y - 11), Glass.fit(Glass.RAJ_BOLD, foot, 17, wide - 230.0), 17, Glass.fade(Glass.DIM, a))
	var w := Glass.measure(Glass.RAJ_BOLD, "SKIP THIS", 18)
	Glass.text(self, Glass.RAJ_BOLD, Vector2(r.end.x - 22 - w, r.end.y - 11), "SKIP THIS", 18, Glass.fade(Glass.ORANGE, a))
	Glass.key_cap(self, Vector2(r.end.x - 72 - w, r.end.y - 28), "ESC", 22, Glass.fade(Glass.ORANGE, a))

func _thing(box: Rect2, id: String, a: float) -> void:
	var is_done := _ticks.has(id)
	var up := id == next()
	var c := Glass.fade(Palette.state_color("done").lerp(Color.WHITE, 0.2) if is_done else (Glass.ORANGE if up else Glass.DIM), a)
	var at := box.position + Vector2(22, 12)
	if up:
		draw_rect(Rect2(box.position + Vector2(6, 10), Vector2(4, 40)), c)
	var x := at.x
	if is_done:
		Glass.state_mark(self, at + Vector2(12, 18), 12.0, "done", c)
		x += 38.0
	else:
		for key: String in _keys_of(id):
			x += Glass.key_cap(self, Vector2(x, at.y + 3), key, 29, c) + 4.0
		x += 6.0
	var words: Array = {"walk": ["WALK AROUND", "%s runs" % Settings.key_word("sprint")], "talk": ["TALK TO ANYBODY", "look at them first"], "sit": ["SIT DOWN", "hold Esc to get up"], "call": ["CALL THE OFFICE", "from anywhere"]}[id]
	var room := box.end.x - x - 8.0
	Glass.text(self, Glass.RAJ_BOLD, Vector2(x, at.y + 16), Glass.fit(Glass.RAJ_BOLD, words[0], 21, room), 21, c)
	Glass.text(self, Glass.RAJ, Vector2(x, at.y + 35), Glass.fit(Glass.RAJ, words[1], 18, room), 18, Glass.fade(Glass.PALE if not is_done else Glass.DIM, a))

func _keys_of(id: String) -> Array:
	match id:
		"walk": return ["move_forward", "move_left", "move_back", "move_right"].map(func(x: String) -> String: return Glass.key_name(x)) if _columns() == 4 else [Glass.key_name("move_forward") + Glass.key_name("move_left") + Glass.key_name("move_back") + Glass.key_name("move_right")]
		"talk": return [Glass.key_name("talk")]
		"sit": return [Glass.key_name("use")]
	return [Glass.key_name("call_manager")]
