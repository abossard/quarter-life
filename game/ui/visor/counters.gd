extends "res://ui/visor/mark.gd"
## Bottom left: how many people work, wait for you, and have failed, in the whole keep.

const CELL := 126.0

var _n := [0, 0, 0]
var _flash := [0.0, 0.0, 0.0]
var _time := 0.0

func _ready() -> void:
	Bus.agent_changed.connect(func(_w: String, _a: Dictionary, _s: String) -> void: _count())
	Bus.world_changed.connect(func(_w: Dictionary) -> void: _count())
	_count()

func _count() -> void:
	var n := [0, 0, 0]
	for w in Store.agents():
		var a: Dictionary = w["agent"]
		match a.get("state", ""):
			"working": n[0] += 1
			"needs_input": n[1] += 1
			"errored": n[2] += 1
			_:
				if a.get("needs_you", false):
					n[1] += 1
	for i in 3:
		if n[i] != _n[i]:
			_flash[i] = 1.0
	_n = n
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	for i in 3:
		_flash[i] = move_toward(_flash[i], 0.0, delta * 0.8)
	queue_redraw()

func _draw() -> void:
	var base := Vector2(40, size.y - 40)
	if tight():
		_small(Vector2(24, size.y - 24))
		return
	var names := ["WORKING", "WAITING", "FAILED"]
	var colors := [Glass.ORANGE, Palette.state_color("needs_input"), Glass.RED]
	for i in 3:
		var x := base.x + i * CELL
		var live: bool = _n[i] > 0
		var c: Color = colors[i] if live else Glass.FAINT
		if live and i > 0:
			c = Glass.fade(c, Glass.beat(5.0, 0.44))
		if _flash[i] > 0.0:
			draw_rect(Rect2(x - 8, base.y - 74, CELL - 14, 84), Glass.fade(colors[i], 0.22 * _flash[i]))
		Glass.text(self, Glass.RAJ_BOLD, Vector2(x + 36, base.y - 16), str(_n[i]), 64, c)
		Glass.text(self, Glass.RAJ, Vector2(x, base.y + 8), names[i], 20, Glass.DIM if live else Glass.FAINT)
		var icon := Vector2(x + 14, base.y - 38)
		_icon(i, icon, c, live)
	draw_line(Vector2(base.x, base.y + 18), Vector2(base.x + CELL * 3 - 26, base.y + 18), Glass.FAINT, 1.5, true)
	draw_line(Vector2(base.x, base.y + 18), Vector2(base.x + 46, base.y + 18), Glass.ORANGE, 3.0, true)

func _icon(i: int, at: Vector2, c: Color, live: bool) -> void:
	match i:
		0: _cog(at, c, _time * 1.4 if live and not Settings.calm else 0.0)
		1: _hand(at, c)
		2: _bolt(at, c)

## Icon and number only, for large text on a small glass.
func _small(at: Vector2) -> void:
	for i in 3:
		var live: bool = _n[i] > 0
		var c: Color = [Glass.ORANGE, Palette.state_color("needs_input"), Glass.RED][i] if live else Glass.FAINT
		_icon(i, at + Vector2(14, -12), c, live)
		Glass.text(self, Glass.RAJ_BOLD, at + Vector2(36, 0), str(_n[i]), 36, c)
		at.x += 88.0

func _cog(at: Vector2, c: Color, turn: float) -> void:
	draw_arc(at, 9, 0, TAU, 24, c, 3.4, true)
	for k in 8:
		var d := Vector2.from_angle(turn + k * TAU / 8)
		draw_line(at + d * 10, at + d * 14.5, c, 4.0, true)

## A raised hand.
func _hand(at: Vector2, c: Color) -> void:
	for k in 4:
		var x := -7.5 + k * 5.0
		var top: float = [-9.0, -13.0, -12.0, -8.0][k]
		draw_line(at + Vector2(x, 2), at + Vector2(x, top), c, 3.6, true)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-9.5, 0), at + Vector2(9.5, 0), at + Vector2(8, 10), at + Vector2(4, 14), at + Vector2(-5, 14), at + Vector2(-9, 9)]), c)
	draw_line(at + Vector2(8, 7), at + Vector2(14, -1), c, 4.0, true)

func _bolt(at: Vector2, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(3, -15), at + Vector2(-9, 3), at + Vector2(-1, 3), at + Vector2(-4, 15), at + Vector2(9, -4), at + Vector2(1, -4)]), c)
