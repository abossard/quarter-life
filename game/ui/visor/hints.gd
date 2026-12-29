extends "res://ui/visor/mark.gd"
## Bottom centre: the keys that do something now.

const HIGH := 32.0
const GAP := 26.0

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

## How much of the lower edge the keys take.
func height() -> float:
	return size.y - _base() + _rows().size() * 42.0 if _shown > 0.0 and not actions.is_empty() else 0.0

func _base() -> float:
	return size.y - (62.0 if tight() else 116.0)

## [[key, label, action, width]…] for each row that fits the glass.
func _rows() -> Array:
	var most := size.x - 100.0
	var rows: Array = [[]]
	var used := 0.0
	for a: Dictionary in actions:
		var key := Glass.key_name(a["action"])
		var label: String = Glass.held(a["action"], a["label"]) if a.get("hold", false) else str(a["label"])
		var w := maxf(Glass.measure(Glass.RAJ_BOLD, key, int(HIGH * 0.72)) + HIGH * 0.5, HIGH) + 9 + Glass.measure(Glass.RAJ_BOLD, label, 23)
		if used + w > most and not rows[-1].is_empty():
			rows.append([])
			used = 0.0
		rows[-1].append([key, label, a["action"], w])
		used += w + GAP
	return rows

func _draw() -> void:
	if _shown <= 0.0 or actions.is_empty():
		return
	var rows := _rows()
	var y := _base() - rows.size() * 42.0 + (1.0 - _shown) * 12.0
	var widest := 0.0
	for row: Array in rows:
		widest = maxf(widest, _width(row))
	Glass.plate(self, Rect2((size.x - widest) / 2.0 - 22, y - 10, widest + 44, rows.size() * 42.0 + 10), 12, Color(0.02, 0.016, 0.012, 0.58 * _shown), Glass.fade(Glass.FAINT, _shown))
	for row: Array in rows:
		var x := (size.x - _width(row)) / 2.0
		for p: Array in row:
			var c := Glass.ORANGE
			if p[2] == "approve":
				c = Palette.state_color("working")
			elif p[2] in ["deny", "interrupt"]:
				c = Glass.RED.lerp(Glass.ORANGE, 0.25)
			c = Glass.fade(c, _shown)
			var w := Glass.key_cap(self, Vector2(x, y), p[0], HIGH, c, held_for if held == p[2] else 0.0)
			Glass.text(self, Glass.RAJ_BOLD, Vector2(x + w + 9, y + 24), p[1], 23, c)
			x += float(p[3]) + GAP
		y += 42.0

func _width(row: Array) -> float:
	return row.reduce(func(sum: float, p: Array) -> float: return sum + float(p[3]) + GAP, -GAP)
