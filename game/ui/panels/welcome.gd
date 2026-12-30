extends Control
## The first minutes: four things one can do here, each with its key. A thing is ticked off when you have done it. It is a
## strip over the keys, not a panel: you can walk, talk and leave it standing, and Escape sends it away. It gives way to
## whatever has to do with a person, and comes back.

signal done(id: String)
signal finished(skipped: bool)

const Glass := preload("res://ui/glass.gd")

const WIDTH := 660.0          ## between the errands on the left and the calls on the right
const HIGH := 152.0
const STAYS := 3.2            ## seconds after the last tick
const WALK := 3.0             ## metres that count as a walk
const RETURNS := 0.7          ## seconds until it comes back, so that it does not flicker while you look about

var hud: Hud: get = _find_hud
var aside := false

var _open := false
var _ticks := {}              ## id -> seconds since it was done
var _shown := 0.0
var _clear := 0.0             ## seconds since nothing was in its place
var _from := Vector3.INF
var _left := 0.0

const THINGS: Array[String] = ["walk", "find", "talk", "sit"]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Bus.terminal_opened.connect(func(_w: String) -> void: tick("sit"))
	hud.directory.chosen.connect(func(_session: String, _window: String) -> void: tick("find"))
	hud.talk.sent.connect(func(_req: String, window: String, _text: String) -> void:
		if window != "manager":
			tick("talk"))

func _find_hud() -> Hud:
	var n := get_parent()
	while n and not n is Hud:
		n = n.get_parent()
	return n as Hud

## It stands on the glass, so Escape is meant for it.
func is_open() -> bool:
	return _open and _clear >= RETURNS and not _gives_way()

func is_over() -> bool:
	return not _open

func open() -> void:
	_open = true
	_ticks.clear()
	_from = Vector3.INF
	_left = STAYS
	_clear = RETURNS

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

## Whom you look at and what they answer come first, and where the glass is narrow, what you have asked for as well.
func _gives_way() -> bool:
	return aside or hud.target["kind"] != "" or hud.answer.is_open() or hud.errands.place().intersects(_box())

func height() -> float:
	return (HIGH + 12.0) * smoothstep(0.0, 1.0, _shown)

func _box() -> Rect2:
	var wide := minf(WIDTH, size.x - 40.0)
	return Rect2((size.x - wide) / 2.0, size.y - hud.subtitles.low() - HIGH, wide, HIGH)

## Where it lies on the glass, or an empty one.
func place() -> Rect2:
	return _box() if _shown > 0.0 else Rect2()

func _process(delta: float) -> void:
	_clear = 0.0 if _gives_way() else _clear + delta
	_shown = move_toward(_shown, 1.0 if _open and _clear >= RETURNS else 0.0, delta * 4.0)
	visible = _shown > 0.0
	if _open:
		_watch(delta)
	if visible:
		queue_redraw()

func _watch(delta: float) -> void:
	for id: String in _ticks:
		_ticks[id] += delta
	if hud and hud.player and hud.player.is_held():
		_from = Vector3.INF      # what takes you somewhere now is no walk
	elif hud and hud.player:
		var at := hud.player.global_position
		if _from == Vector3.INF:
			_from = at
		elif at.distance_to(_from) > WALK:
			tick("walk")
	# The last tick is there to be seen.
	if _ticks.size() == THINGS.size() and _shown >= 1.0:
		_left -= delta
		if _left <= 0.0:
			close()

func _draw() -> void:
	var a := smoothstep(0.0, 1.0, _shown)
	var r := _box()
	Glass.plate(self, r, 16, Color(0.024, 0.020, 0.018, 0.86 * a), Glass.fade(Glass.FAINT, a))
	var cell := Vector2(r.size.x / 2.0, (HIGH - 34.0) / 2.0)
	for i in 4:
		_thing(Rect2(r.position + Vector2((i % 2) * cell.x, (i / 2) * cell.y), cell), THINGS[i], a)
	var w := Glass.measure(Glass.RAJ_BOLD, "SKIP THIS", 18)
	Glass.text(self, Glass.wide(Glass.RAJ_BOLD, 1), Vector2(r.position.x + 22, r.end.y - 11), Glass.fit(Glass.wide(Glass.RAJ_BOLD, 1), _foot(), 18, r.size.x - 116.0 - w), 18, Glass.fade(Glass.DIM, a))
	Glass.text(self, Glass.RAJ_BOLD, Vector2(r.end.x - 22 - w, r.end.y - 11), "SKIP THIS", 18, Glass.fade(Glass.ORANGE, a))
	Glass.key_cap(self, Vector2(r.end.x - 72 - w, r.end.y - 28), "ESC", 22, Glass.fade(Glass.ORANGE, a))

func _foot() -> String:
	return "%s.  %s CALLS THE OFFICE" % [hud.web_mouse.what_looks() if hud.web_mouse else "THE MOUSE LOOKS AROUND", Glass.key_name("call_manager")]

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
		for action: String in KEYS_OF[id] if id != "talk" or not Store.is_recorded() else ["type"]:
			x += Glass.key_cap(self, Vector2(x, at.y + 3), Glass.key_name(action), 29, c) + 4.0
		x += 6.0
	var words := _words(id)
	var room := box.end.x - x - 8.0
	Glass.text(self, Glass.RAJ_BOLD, Vector2(x, at.y + 16), Glass.fit(Glass.RAJ_BOLD, words[0], 21, room), 21, c)
	Glass.text(self, Glass.RAJ, Vector2(x, at.y + 36), Glass.fit(Glass.RAJ, words[1], 20, room), 20, Glass.fade(Glass.PALE if not is_done else Glass.DIM, a))

const KEYS_OF := {"walk": ["move_forward", "move_left", "move_back", "move_right"], "find": ["directory"], "talk": ["talk"], "sit": ["use"]}

static func _words(id: String) -> Array[String]:
	match id:
		"walk": return ["WALK AROUND", "%s runs" % Settings.key_word("sprint")]
		"find": return ["FIND ANYBODY", "it takes you there"]
		"talk": return ["WRITE TO ANYBODY" if Store.is_recorded() else "TALK TO ANYBODY", "look at them first"]
	return ["SIT DOWN AT A DESK", "hold Esc to get up"]
