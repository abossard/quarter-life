class_name Contact
extends RefCounted
## The dark on the floor under a thing, for the renderer of browsers. Few lamps throw a shadow there and nothing darkens a corner,
## and without this desks and people seem to float.

static var _looks := {}
static var _quad: PlaneMesh

## size: metres of the thing on the floor, x and z. round: a person or a chair; else a box, which
## stands that far behind the origin.
static func under(thing: Node3D, size: Vector2, round := true, dark := 0.6, back := 0.0) -> void:
	if not Moods.plain():
		return
	if _quad == null:
		_quad = PlaneMesh.new()
		_quad.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.name = "Contact"
	mi.mesh = _quad
	mi.material_override = _look(round, dark)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(size.x, 1, size.y)
	mi.position = Vector3(0, 0.012, -back)
	mi.set_meta("moves", true)      # a desk leaves it out when it becomes one mesh
	mi.visibility_range_end = 26.0
	thing.add_child(mi)

static func _look(round: bool, dark: float) -> StandardMaterial3D:
	var key := "%s|%.2f" % [round, dark]
	if not _looks.has(key):
		var fade := Gradient.new()
		fade.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0] if round else [0.0, 0.62, 1.0])
		fade.colors = PackedColorArray([Color(0, 0, 0, dark), Color(0, 0, 0, dark * 0.62) if round else Color(0, 0, 0, dark * 0.9), Color(0, 0, 0, 0)])
		var picture := GradientTexture2D.new()
		picture.gradient = fade
		picture.width = 64
		picture.height = 64
		picture.fill = GradientTexture2D.FILL_RADIAL if round else GradientTexture2D.FILL_SQUARE
		picture.fill_from = Vector2(0.5, 0.5)
		picture.fill_to = Vector2(1.0, 0.5)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = picture
		m.disable_fog = true
		m.render_priority = -20      # under everything else that one can see through
		_looks[key] = m
	return _looks[key]
