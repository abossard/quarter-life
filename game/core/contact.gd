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
	var mi := MeshInstance3D.new()
	mi.name = "Contact"
	mi.mesh = _sheet()
	mi.material_override = _look(round, dark)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(size.x, 1, size.y)
	mi.position = Vector3(0, 0.012, -back)
	mi.set_meta("moves", true)      # a desk leaves it out when it becomes one mesh
	mi.visibility_range_end = 26.0
	thing.add_child(mi)

## The same for much furniture at once, for one or two draw calls. things: [middle, size, basis or turn], as for collisions; what
## hangs on a wall or stands on something is left out, and so is a row of thin posts.
static func spread(parent: Node3D, things: Array, dark := 0.75, high := 0.013) -> void:
	if not Moods.plain():
		return
	var spots: Array[Transform3D] = []
	for t: Array in things:
		var size: Vector3 = t[1]
		if t[0].y - size.y * 0.5 < 0.15 and size.y > 0.2 and minf(size.x, size.z) * 8.0 > maxf(size.x, size.z):
			var b: Basis = t[2] if t[2] is Basis else Basis(Vector3.UP, t[2])
			spots.append(Transform3D(b.orthonormalized() * Basis.from_scale(Vector3(size.x * 1.22 + 0.22, 1, size.z * 1.22 + 0.22)), Vector3(t[0].x, high, t[0].z)))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _sheet()
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Contacts"
	mi.multimesh = many
	mi.material_override = _look(false, dark)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 40.0
	parent.add_child(mi)

static func _sheet() -> PlaneMesh:
	if _quad == null:
		_quad = PlaneMesh.new()
		_quad.size = Vector2.ONE
	return _quad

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
