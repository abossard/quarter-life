extends Control
## The mark, the name and what it is: as the title of the first scene, and with the address and a word of honesty as the last picture.

const Glass := preload("res://ui/glass.gd")

var opening := false       ## a title only

var _age := -1.0

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func appear() -> void:
	_age = 0.0

func _process(delta: float) -> void:
	if _age >= 0.0:
		_age += delta
		queue_redraw()

func _draw() -> void:
	if _age < 0.0:
		return
	var a := smoothstep(0.0, 0.9, _age)
	var mid := size / 2.0
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.02, (0.30 if opening else 0.46) * a))
	Glass.mark(self, Vector2(mid.x, mid.y - 178), 74.0, Color(Palette.ORANGE, a))
	var name_font := Glass.wide(Glass.RAJ_BOLD, 12)
	_line(name_font, "QUARTER-LIFE", mid.y + 6, 104, Color("#FFF1DE"), a)
	var w := Glass.measure(name_font, "QUARTER-LIFE", 104) * smoothstep(0.2, 1.4, _age)
	draw_rect(Rect2(mid.x - w / 2.0, mid.y + 30, w, 3), Color(Palette.ORANGE, a))
	_line(Glass.wide(Glass.RAJ, 3), "Your agents, in person.", mid.y + 88, 46, Color("#FFC98A"), smoothstep(0.7, 1.5, _age))
	if opening:
		return
	_line(Glass.MONO, "github.com/abossard/quarter-life", mid.y + 158, 28, Color("#FFF1DE"), smoothstep(1.3, 2.1, _age))
	_line(Glass.wide(Glass.RAJ, 1), "Filmed in the game. The sessions, the people and the visitor's voice are made up.", size.y - 46, 22, Color("#C9B79C"), smoothstep(1.7, 2.5, _age))

func _line(font: Font, text: String, y: float, height: int, color: Color, a: float) -> void:
	Glass.text(self, font, Vector2(size.x / 2.0 - Glass.measure(font, text, height) / 2.0, y), text, height, Color(color, color.a * a))
