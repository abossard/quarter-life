extends Control
## One group of marks on the visor. It covers the screen, draws itself and never takes the mouse.

const Glass := preload("res://ui/glass.gd")

var hud: Hud

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	use_parent_material = true

## Where a point of the world is on this canvas. y is -1 when it is behind the eye.
func project(point: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(point):
		return Vector2(-1, -1)
	return cam.unproject_position(point) * size / get_viewport_rect().size
