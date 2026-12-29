extends Control
## The mark and the name.

const Glass := preload("res://ui/glass.gd")

@export var radius := 62.0

func _init() -> void:
	custom_minimum_size = Vector2(760, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := Vector2(radius + 6, radius + 8)
	draw_circle(c, radius + 4, Color(0.02, 0.015, 0.01, 0.55), true, -1.0, true)
	Glass.mark(self, c, radius, Palette.ORANGE)
	var x := radius * 2 + 40
	var font := Glass.wide(Glass.RAJ_BOLD, 8)
	var fs := int(radius * 1.32)
	Glass.text(self, font, Vector2(x, c.y + radius * 0.30), "QUARTER-LIFE", fs, Color("#FFF1DE"))
	var w := Glass.measure(font, "QUARTER-LIFE", fs)
	draw_rect(Rect2(x + 2, c.y + radius * 0.50, w * 0.25, 4), Palette.ORANGE)
	draw_rect(Rect2(x + 2 + w * 0.25 + 6, c.y + radius * 0.50 + 1.5, w * 0.75 - 16, 1.5), Glass.DIM)
	Glass.text(self, Glass.wide(Glass.RAJ, 1), Vector2(x + 2, c.y + radius * 0.98), "It is like half a life, but a quarter.", maxi(int(radius * 0.40), 17), Glass.ORANGE)
