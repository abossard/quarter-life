extends Control
## For a time lapse: the name of somebody and how long they have been here, in the same words as on the card of the visor.

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")

var window := ""

var _shown := 0.0

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if window != "" else 0.0, delta * 3.0)
	queue_redraw()

func _draw() -> void:
	var agent := Store.agent(window)
	if _shown <= 0.0 or agent.is_empty():
		return
	var at := Vector2(96, size.y - 190)
	draw_rect(Rect2(at.x - 26, at.y - 40, 4, 112), Color(Palette.ORANGE, _shown))
	Glass.text(self, Glass.wide(Glass.RAJ_BOLD, 3), at, Store.name_of(window).to_upper(), 34, Color(Glass.ORANGE, _shown))
	Glass.text(self, Glass.wide(Glass.RAJ_BOLD, 1), at + Vector2(0, 42), Words.served(agent), 40, Color(1.0, 0.95, 0.87, _shown))
	Glass.text(self, Glass.wide(Glass.RAJ, 1), at + Vector2(0, 78), Words.age(agent), 30, Color(1.0, 0.95, 0.87, _shown * 0.75))
