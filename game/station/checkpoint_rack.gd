class_name CheckpointRack
extends DeskThing
## Checkpoints of a pane: floppy disks in a file, one each, and the number on the card. Origin: underside, middle.

const MOST := 8

var count := 0

var _disks := MultiMeshInstance3D.new()
var _loose: Node3D
var _card: Label3D
var _drop: Tween

func _init() -> void:
	super()
	body.add_child(StationKit.make("disk_rack"))
	_loose = StationKit.make("disk")
	var disk := (_loose.get_child(0) as MeshInstance3D)
	disk.set_meta("moves", true)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = disk.mesh
	many.instance_count = MOST
	many.visible_instance_count = 0
	for i in MOST:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, _place(i)))
	_disks.multimesh = many
	body.add_child(_disks)
	body.add_child(_loose)
	_loose.visible = false
	for n: GeometryInstance3D in [_disks, disk]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visibility_range_end = 22.0
	_card = StationKit.label(StationKit.SIGN, 40, Color("#2A1A0C"), 0.0120)
	_card.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-6)), Vector3(0, 0.0117, 0.0649))
	body.add_child(_card)

## The back row fills first, so that a new disk never stands behind an old one.
static func _place(i: int) -> Vector3:
	var step := MOST - 1 - i
	return Vector3(0.0012 * (i % 3 - 1), 0.0125 + step * 0.0045, 0.0445 - step * 0.0135)

func set_count(n: int) -> void:
	n = maxi(n, 0)
	if n == count:
		return
	var grows := n > count
	count = n
	_land()
	_card.text = "SAVED %d" % n
	StationKit.fit(_card, 0.041, 0.0105)
	reveal(n > 0)
	if not grows or not moves():
		return
	var at := _place(mini(n, MOST) - 1)
	_disks.multimesh.visible_instance_count = mini(n, MOST) - 1
	_loose.visible = true
	_loose.position = at + Vector3(0.0, 0.20, 0.05)
	_drop = create_tween()
	_drop.tween_property(_loose, "position", at + Vector3(0, 0.10, 0.012), 0.22).set_trans(Tween.TRANS_SINE)
	_drop.tween_property(_loose, "position", at, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_drop.tween_callback(func() -> void:
		_land()
		_sound("button", -4.0))

func _land() -> void:
	if _drop:
		_drop.kill()
	_loose.visible = false
	_disks.multimesh.visible_instance_count = mini(count, MOST)
