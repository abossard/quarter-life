extends BaseButton
## A key cap with a label. It shows which key does it, and the mouse can press it too.

const Glass := preload("res://ui/glass.gd")

var key := ""
var label := ""
var color := Glass.ORANGE
var held := 0.0:           ## 0 to 1 for a key that must be held
	set(v):
		held = v
		queue_redraw()

static func create(key_name: String, text: String, action: Callable, tint := Glass.ORANGE) -> BaseButton:
	var b: BaseButton = new()
	b.set("key", key_name)
	b.set("label", text)
	b.set("color", tint)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if action.is_valid():
		b.pressed.connect(action)
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	return b

func _get_minimum_size() -> Vector2:
	return Vector2(_cap_width() + 10 + Glass.measure(Glass.RAJ_BOLD, label, 23) + 12, 40)

func _cap_width() -> float:
	return maxf(Glass.measure(Glass.RAJ_BOLD, key, 23) + 16, 32)

func _draw() -> void:
	var c := Glass.fade(color, 0.3) if disabled else color
	if is_hovered() and not disabled:
		Glass.plate(self, Rect2(Vector2(-5, 0), size + Vector2(5, 0)), 8, Glass.fade(color, 0.22))
		c = color.lerp(Color.WHITE, 0.35)
	var w := Glass.key_cap(self, Vector2(2, 4), key, 32, c, held)
	Glass.text(self, Glass.RAJ_BOLD, Vector2(w + 12, 28), label, 23, c)
