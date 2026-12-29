extends DeskPhone
## Stand-in for the real telephone: a box with a cradle and a handset turned the way DeskPhone.CRADLE has it.

const CRADLE_AT := Transform3D(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0.146, -0.02))
var _handset: Node3D

func _ready() -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.20, 0.09, 0.20)
	mi.mesh = b
	mi.position.y = 0.045
	mi.material_override = Mats.plain(Color("#23211F"), 0.35)
	add_child(mi)
	_handset = HandProps.make("handset")
	add_child(_handset)
	_handset.transform = CRADLE_AT

func lift() -> Node3D:
	remove_child(_handset)
	return _handset

func hang_up() -> void:
	if _handset.get_parent():
		_handset.get_parent().remove_child(_handset)
	add_child(_handset)
	_handset.transform = CRADLE_AT
