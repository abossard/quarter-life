extends Control
## One group of marks on the visor. It covers the screen, draws itself and never takes the mouse.
##
## Large text leaves less room on the same glass: at 200 % the canvas is 800 by 450. Marks ask tight() and say less then.

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")

var hud: Hud

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	use_parent_material = true

func tight() -> bool:
	return size.x < 1240.0 or size.y < 700.0

## Where a point of the world is on this canvas. y is -1 when it is behind the eye.
func project(point: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(point):
		return Vector2(-1, -1)
	return cam.unproject_position(point) * size / get_viewport_rect().size
