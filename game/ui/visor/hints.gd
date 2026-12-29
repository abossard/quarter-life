extends "res://ui/visor/mark.gd"
## Bottom centre: the keys that do something now.

var actions: Array = []    ## [{action, label, hold}]
var held := ""             ## the action whose key is down, and how far
var held_for := 0.0

var _shown := 0.0

func _process(delta: float) -> void:
	var want: Array = hud.target.get("actions", []) if hud.shows_hints() else []
	if not want.is_empty():
		actions = want
	_shown = move_toward(_shown, 0.0 if want.is_empty() else 1.0, delta * 7.0)
	queue_redraw()

func _draw() -> void:
	if _shown <= 0.0 or actions.is_empty():
		return
	var h := 32.0
	var total := 0.0
	var parts: Array = []
	for a: Dictionary in actions:
		var key := Glass.key_name(a["action"])
		var label: String = a["label"]
		if a.get("hold", false):
			label = "HOLD: " + label
		var w := maxf(Glass.measure(Glass.RAJ_BOLD, key, int(h * 0.72)) + h * 0.5, h) + 9 + Glass.measure(Glass.RAJ_BOLD, label, 23)
		parts.append([key, label, a["action"], w])
		total += w + 26
	total -= 26
	var x := (size.x - total) / 2.0
	var y := size.y - 158.0 + (1.0 - _shown) * 12.0
	Glass.plate(self, Rect2(x - 22, y - 10, total + 44, h + 20), 12, Color(0.02, 0.016, 0.012, 0.58 * _shown), Glass.fade(Glass.FAINT, _shown))
	for p: Array in parts:
		var c := Glass.ORANGE
		if p[2] == "approve":
			c = Palette.state_color("working")
		elif p[2] in ["deny", "interrupt"]:
			c = Glass.RED.lerp(Glass.ORANGE, 0.25)
		c = Glass.fade(c, _shown)
		var w := Glass.key_cap(self, Vector2(x, y), p[0], h, c, held_for if held == p[2] else 0.0)
		Glass.text(self, Glass.RAJ_BOLD, Vector2(x + w + 9, y + 24), p[1], 23, c)
		x += float(p[3]) + 26
