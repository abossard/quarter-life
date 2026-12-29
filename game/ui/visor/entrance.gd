extends "res://ui/visor/mark.gd"
## The name of a place, large, for the first moments in it.

const LIFE := 4.6

var _title := ""
var _sub := ""
var _accent := Glass.ORANGE
var _age := 99.0
var _reach := 0.0          ## half the width of what is written
var _on_glass := false
var _seen := {}

func _ready() -> void:
	Bus.room_entered.connect(func(id: String) -> void:
		var s := Store.session(id)
		if not s.is_empty() and _is_news(id):
			show_title(str(s.get("label", s.get("name", ""))), _staff_line(s), Palette.accent_of(s)))
	Bus.floor_changed.connect(func(index: int, title: String) -> void:
		if _is_news("floor%d" % index):
			show_title(title if title != "" else "Floor %d" % index, "THE MULTIPLEX", Glass.ORANGE))

## Coming back within two minutes needs no introduction.
func _is_news(id: String) -> bool:
	var now := int(Store.played * 1000.0)
	var news: bool = now - int(_seen.get(id, -999999)) > 120000
	_seen[id] = now
	return news

func show_title(title: String, sub: String, accent: Color) -> void:
	_title = title.to_upper()
	_sub = sub
	_accent = accent
	_age = 0.0

func _staff_line(s: Dictionary) -> String:
	var people := 0
	var machines := 0
	for w: Dictionary in s.get("windows", []):
		if w.get("agent") is Dictionary:
			people += 1
		elif w.get("kind", "") == "process":
			machines += 1
	var parts := PackedStringArray()
	if people > 0:
		parts.append(Glass.count(people, "PERSON", "PEOPLE") + " ON SHIFT")
	if machines > 0:
		parts.append(Glass.count(machines, "MACHINE") + " RUNNING")
	return "   ".join(parts) if parts.size() > 0 else "NOBODY ON SHIFT"

func _process(delta: float) -> void:
	if hud.mode != "play" and _age > 0.2:
		_age = maxf(_age, LIFE - 0.4)   # a panel has the stage now
	if _age <= LIFE:
		_age += delta
	if _age <= LIFE or _on_glass:
		_on_glass = _age <= LIFE   # once more after the end, to wipe it off
		queue_redraw()

## Where the glass has to be darker for it: half the width, the height on the canvas, the strength.
func patch() -> Vector3:
	return Vector3(_reach, size.y * 0.27 + 14.0, _strength())

func _strength() -> float:
	return smoothstep(0.0, 0.5, _age) * (1.0 - smoothstep(LIFE - 1.1, LIFE, _age))

func _draw() -> void:
	if _age > LIFE:
		return
	var a := _strength()
	var c := Vector2(size.x / 2.0, size.y * 0.27)
	var font := Glass.wide(Glass.CINZEL, 7, 700)
	var fs := 66 if not tight() else 44
	var w := Glass.measure(font, _title, fs)
	while w > size.x * 0.62 and fs > 22:
		fs -= 4
		w = Glass.measure(font, _title, fs)
	_reach = maxf(w, Glass.measure(Glass.wide(Glass.RAJ_BOLD, 4), _sub, 24)) / 2.0
	# Letters appear from the middle out.
	var x := c.x - w / 2.0
	for i in _title.length():
		var ch := _title[i]
		var cw := Glass.measure(font, ch, fs)
		var far := absf(x + cw / 2.0 - c.x) / maxf(w / 2.0, 1.0)
		var k := smoothstep(far * 0.5, far * 0.5 + 0.55, _age) if not Settings.calm else 1.0
		Glass.text(self, font, Vector2(x, c.y + (1.0 - k) * 10.0), ch, fs, Color(1.0, 0.93, 0.83, a * k))
		x += cw
	var reach := (w / 2.0 + 60.0) * smoothstep(0.1, 1.0, _age)
	for s: float in [-1.0, 1.0]:
		draw_line(c + Vector2(26 * s, 28), c + Vector2(reach * s, 28), Glass.fade(_accent, a * 0.8), 2.0, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, 20), c + Vector2(8, 28), c + Vector2(0, 36), c + Vector2(-8, 28)]), Glass.fade(_accent, a))
	var sub_a := a * smoothstep(0.5, 1.1, _age)
	Glass.text(self, Glass.wide(Glass.RAJ_BOLD, 4), Vector2(20, c.y + 64), _sub, 24, Glass.fade(Glass.ORANGE, sub_a), Glass.CENTER, size.x - 40.0)
