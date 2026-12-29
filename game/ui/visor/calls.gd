extends "res://ui/visor/mark.gd"
## Bottom right: the last calls between people. Text comes from agents and is only ever drawn as text.

const WIDTH := 430.0
const KEEP := 4
const LIFE := 75.0

var _room := 1.0           ## 0 while the key hints need the space of the older lines
var _calls: Array[Dictionary] = []   ## {from, to, text, color, age, kind}

func _ready() -> void:
	Bus.mail_received.connect(add)

func add(mail: Dictionary) -> void:
	var from: Dictionary = mail.get("from", {})
	var to: Variant = mail.get("to")
	var color := Palette.accent_of(Store.session(mail.get("session", "")))
	var whom: String = to.get("name", "?") if to is Dictionary else "EVERYONE"
	_calls.push_front({"from": str(from.get("name", "?")), "to": whom, "text": str(mail.get("text", "")), "color": color, "age": 0.0, "kind": mail.get("kind", "message")})
	if _calls.size() > KEEP:
		_calls.resize(KEEP)

func _process(delta: float) -> void:
	if _calls.is_empty():
		return
	_room = move_toward(_room, 0.0 if hud.shows_hints() and hud.target["kind"] != "" else 1.0, delta * 5.0)
	for c in _calls:
		c["age"] += delta
	if _calls[-1]["age"] > LIFE:
		_calls.pop_back()
	queue_redraw()

func _draw() -> void:
	var right := size.x - 40
	var y := size.y - 22.0
	draw_line(Vector2(right - 200, y), Vector2(right, y), Glass.FAINT, 1.5, true)
	draw_line(Vector2(right - 46, y), Vector2(right, y), Glass.ORANGE, 3.0, true)
	if _calls.is_empty():
		Glass.text(self, Glass.RAJ, Vector2(right - 200, y - 12), "SWITCHBOARD QUIET", 20, Glass.FAINT, Glass.RIGHT, 200)
		return
	y -= 14
	for i in _calls.size():
		var c := _calls[i]
		var a := (1.0 if i == 0 else (0.86 - i * 0.12) * _room) * clampf(LIFE - c["age"], 0.0, 1.0)
		var slide := (1.0 - smoothstep(0.0, 0.35, c["age"])) * 60.0
		var x := right - WIDTH + slide
		var fresh: float = clampf(1.0 - c["age"] / 6.0, 0.0, 1.0)
		var line := Glass.fit(Glass.RAJ, c["text"], 21, WIDTH - 34)
		Glass.text(self, Glass.RAJ, Vector2(x + 34, y), line, 21, Glass.fade(Glass.PALE if fresh > 0.0 else Glass.DIM, a))
		var from := Glass.fit(Glass.RAJ_BOLD, str(c["from"]).to_upper(), 21, 150)
		var to := Glass.fit(Glass.RAJ_BOLD, str(c["to"]).to_upper(), 21, 150)
		var w := Glass.measure(Glass.RAJ_BOLD, from, 21)
		Glass.text(self, Glass.RAJ_BOLD, Vector2(x + 34, y - 22), from, 21, Glass.fade(Glass.ORANGE, a))
		var ax := x + 34 + w + 10
		draw_line(Vector2(ax, y - 29), Vector2(ax + 16, y - 29), Glass.fade(Glass.ORANGE, a), 2.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(ax + 22, y - 29), Vector2(ax + 13, y - 34), Vector2(ax + 13, y - 24)]), Glass.fade(Glass.ORANGE, a))
		Glass.text(self, Glass.RAJ_BOLD, Vector2(ax + 32, y - 22), to, 21, Glass.fade(Glass.ORANGE, a))
		_handset(Vector2(x + 12, y - 19), Glass.fade(c["color"], a), fresh)
		y -= 56

## A telephone handset; it shakes while the call is new.
func _handset(at: Vector2, c: Color, fresh: float) -> void:
	var tilt := -0.7 + sin(Time.get_ticks_msec() * 0.05) * 0.16 * fresh
	draw_set_transform(at, tilt)
	draw_arc(Vector2(0, 7), 11, PI * 1.12, PI * 1.88, 12, c, 4.5, true)
	draw_rect(Rect2(-13, 0, 7, 8), c)
	draw_rect(Rect2(6, 0, 7, 8), c)
	draw_set_transform(Vector2.ZERO)
