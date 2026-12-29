class_name PaperPile
extends DeskThing
## A pile that grows and shrinks from the top, one sheet for each thing that waits: prompts in the in-tray, letters by the telephone.
## However fast the number changes, the pile is right at once; only one sheet is ever in the air.

var count := 0
var poses: Array[Transform3D] = []      ## where each sheet lies, from below. More than these are not shown one by one

var _pile := MultiMeshInstance3D.new()
var _loose := MeshInstance3D.new()
var _flight: Tween

func lay_out(sheet: Mesh, places: Array[Transform3D]) -> void:
	poses = places
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = sheet
	many.instance_count = poses.size()
	many.visible_instance_count = 0
	for i in poses.size():
		many.set_instance_transform(i, poses[i])
	_pile.multimesh = many
	_loose.mesh = sheet
	_loose.visible = false
	for n: GeometryInstance3D in [_pile, _loose]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visibility_range_end = 22.0
		body.add_child(n)
	_pile.visible = false

func set_count(n: int) -> void:
	n = maxi(n, 0)
	if n == count:
		return
	var grows := n > count
	count = n
	_land()
	if not moves():
		return
	var at := poses[clampi(n - 1 if grows else n, 0, poses.size() - 1)]
	var up := Transform3D(Basis.from_euler(Vector3(-0.5, 0.7, 0.25)) * at.basis, at.origin + Vector3(0.05, 0.30, -0.05))
	var gone := Transform3D(Basis(Vector3.RIGHT, 0.9).scaled(Vector3.ONE * 0.25) * at.basis, at.origin + _to_reader())
	_loose.visible = true
	_flight = create_tween()
	if grows:
		_show_pile(n - 1)
		_loose.transform = up
		_flight.tween_property(_loose, "transform", at, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_loose.transform = at
		var lift := at.translated(Vector3(0, 0.12, 0.05))
		_flight.tween_property(_loose, "transform", lift, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_flight.tween_property(_loose, "transform", gone, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_flight.tween_callback(_land)
	_sound("paper")

## Where the sitter takes a sheet to, seen from the pile.
func _to_reader() -> Vector3:
	return Vector3(-position.x * 0.8, 0.30, 0.42)

func _land() -> void:
	if _flight:
		_flight.kill()
	_loose.visible = false
	_show_pile(count)

func _show_pile(n: int) -> void:
	_pile.multimesh.visible_instance_count = mini(n, poses.size())
	_pile.visible = n > 0
