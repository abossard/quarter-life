class_name HoldRope
extends DeskThing
## Somebody asked the others to keep their hands off this pane: a velvet rope, as before a painting, with a sign that says who and why.
## Origin: on the desk, in the middle, just behind the keyboard.

var by := ""
var reason := ""

var _posts: Node3D
var _sign := Node3D.new()
var _board: Node3D
var _name: Label3D
var _text: Label3D
var _sway: Tween

func _init() -> void:
	super()
	_posts = StationKit.make("hold_rope")
	body.add_child(_posts)
	_sign.position = Vector3(0, 0.1015, 0.0)
	_sign.scale = Vector3.ONE * 0.93
	body.add_child(_sign)
	var model := StationKit.make("hold_sign")
	_board = model.get_child(0)
	_sign.add_child(model)
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.196, 0.082)
	face.mesh = q
	face.position = Vector3(0, -0.058, 0.0034)
	face.material_override = StationKit.paper("hands_off", 0.45, 0.25)
	_sign.add_child(face)
	_name = StationKit.label(StationKit.SIGN, 48, Color("#9C1A10"), 0.0180)
	_text = StationKit.label(StationKit.SIGN, 48, Color("#30201A"), 0.0120)
	_text.line_spacing = -10.0
	for l: Label3D in [_name, _text]:
		l.position.z = 0.0038
		_sign.add_child(l)

## who may be empty when nobody knows; on = false takes the rope away.
func set_hold(on: bool, who := "", why := "") -> void:
	if on and (who != by or why != reason or not shown):
		by = who
		reason = why
		_name.text = StationKit.clean(who, 22) if who != "" else "on hold"
		StationKit.fit(_name, 0.108, 0.0190)
		var words := StationKit.clean(why, 44)
		_text.text = words if words.length() <= 22 else _in_two(words)
		StationKit.fit(_text, 0.110, 0.0250 if words.length() > 22 else 0.0140)
		_name.position = Vector3(0.0335, -0.0600 if why != "" else -0.0725, 0.0038)
		_text.position = Vector3(0.0335, -0.0810, 0.0038)
		_swing()
	reveal(on)
	if on and _here < 0.5:
		_sound("chain", -8.0)

static func _in_two(words: String) -> String:
	var at := words.rfind(" ", words.length() / 2 + 3)
	return words if at < 4 else words.left(at) + "\n" + words.substr(at + 1)

func _swing() -> void:
	if _sway:
		_sway.kill()
	_sign.rotation = Vector3.ZERO
	if not moves():
		return
	_board.set_meta("moves", true)
	stirred.emit()
	_sway = create_tween()
	_sway.tween_method(func(t: float) -> void: _sign.rotation.x = 0.5 * exp(-t * 2.4) * cos(t * 9.0), 0.0, 2.6, 2.6)
	_sway.tween_callback(_hang_still)

func _hang_still() -> void:
	_sign.rotation = Vector3.ZERO
	_board.remove_meta("moves")
	stirred.emit()

## The posts come up out of the desk, then the rope takes its weight.
func _arrive(t: float) -> void:
	_here = t
	body.visible = t > AWAY
	body.scale = Vector3(lerpf(0.75, 1.0, clampf(t, 0.0, 1.0)), maxf(t, AWAY), 1.0)
