class_name PortTubes
extends Node3D
## Ports on which the program in a pane listens: brass voice pipes behind the desk. Each has its number on a plate; the lid is up and a
## warm light is in the mouth for as long as somebody listens at the other end. Origin: the back edge of the desk, at the first pipe.

## A pipe came, went, or its lid moves.
signal stirred()

const MOST := 3
const PITCH := 0.118

var ports: Array[int] = []
var still := true

var _tubes: Array[Tube] = []

## Three pipes at most; the last plate then says how many more there are.
func set_ports(list: Array[int]) -> void:
	ports = list
	for i in MOST:
		if i >= _tubes.size() and i < list.size():
			var t := Tube.new()
			t.position.x = PITCH * i
			t.stirred.connect(stirred.emit)
			add_child(t)
			_tubes.append(t)
		if i < _tubes.size():
			_tubes[i].still = still
			var more := list.size() - MOST + 1
			_tubes[i].open_for("" if i >= list.size() else ("+%d MORE" % more if i == MOST - 1 and more > 1 else str(list[i])))

func open_count() -> int:
	return _tubes.filter(func(t: Tube) -> bool: return t.label != "").size()

class Tube extends DeskThing:
	var label := ""

	var _lid: Node3D
	var _glow := MeshInstance3D.new()
	var _light := ShaderMaterial.new()
	var _number: Label3D
	var _hinge: Tween
	var _open := 0.0

	func _init() -> void:
		super()
		var model := StationKit.make("speaking_tube")
		body.add_child(model)
		_lid = model.get_node("Lid")
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 0.15
		_glow.mesh = q
		_glow.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-14)), Vector3(0, 0.3545, 0.0145))
		_light.shader = preload("res://station/tube_glow.gdshader")
		_glow.material_override = _light
		_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow.visibility_range_end = 16.0
		body.add_child(_glow)
		_number = StationKit.label(StationKit.SIGN, 56, Color("#26201A"), 0.024)
		_number.position = Vector3(0, 0.2755, -0.0112)
		body.add_child(_number)
		_swing(0.0)

	## text goes on the plate; "" shuts the lid, and then the pipe sinks behind the desk.
	func open_for(text: String) -> void:
		if text == label:
			return
		var was := label
		label = text
		if text != "":
			_number.text = text
			StationKit.fit(_number, 0.078, 0.024)
		if (was == "") == (text == ""):
			return
		if _hinge:
			_hinge.kill()
		var on := text != ""
		if on:
			reveal(true)
		if not moves():
			_swing(1.0 if on else 0.0)
			reveal(on)
			return
		stirred.emit()
		_hinge = create_tween()
		if on:
			_hinge.tween_interval(0.35)
			_hinge.tween_callback(_sound.bind("button"))
			_hinge.tween_method(_swing, _open, 1.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			_hinge.tween_method(_swing, _open, 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_hinge.tween_callback(_sound.bind("crowbar_stow", -6.0))
			_hinge.tween_interval(1.2)
			_hinge.tween_callback(reveal.bind(false))

	func _swing(t: float) -> void:
		_open = t
		_lid.rotation.x = -deg_to_rad(118.0) * t
		_light.set_shader_parameter("energy", smoothstep(0.1, 0.9, t))
		_glow.visible = t > 0.05

	func _arrive(t: float) -> void:
		_here = t
		body.visible = t > AWAY
		body.position.y = -0.46 * (1.0 - t)
