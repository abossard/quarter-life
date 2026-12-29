class_name DeskPhone
extends Node3D
## A heavy telephone with a coiled cord. Owner: station module.
## Origin: middle of its foot, on the desk. The dial faces +Z, to the person at the desk.

## Pose of the handset on the cradle. The handset's own origin is in the grip, +Y points to the
## earpiece, and both cups open to -Z. A hand that holds it to an ear keeps -Z towards the head.
const CRADLE := Transform3D(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0.146, -0.058))
const LINKS := 12
const SLACK := 0.46                 ## metres of cord before the coil has to stretch
const SOCKET := Vector3(-0.112, 0.03, -0.075)
const COLOURS: Array[String] = ["#15100E", "#D9CDB0", "#8E1B14", "#2F4A3A", "#C75A12", "#15100E", "#4A4E52"]

var number := "4017"                ## shown while nobody calls
var desk_edge := 0.3                ## how far the desk reaches in front of the phone; past that the cord hangs
var lifted := false
var ringing := false
var waiting := 0                    ## messages that nobody has read: the lamp says so, and the little window

var _body: Node3D
var _handset: Node3D
var _dial: Node3D
var _cord: ShaderMaterial
var _screen: Label3D
var _lamp: MeshInstance3D
var _lamp_light: OmniLight3D
var _bell: AudioStreamPlayer3D
var _tints := {}
var _model_id := "phone_rotary"
var _far := ""
var _far_colour := Palette.ORANGE
var _clock := 0.0
var _still := 0
var _points := PackedVector3Array()
var _before := PackedVector3Array()
var _orphan_frames := 0

static var _cord_mesh: ArrayMesh
static var _rest := PackedVector3Array()

func build(variant := 0) -> void:
	_model_id = "phone_buttons" if variant % 3 == 1 else "phone_rotary"
	var colour := Color(COLOURS[variant % COLOURS.size()])
	_tints = {"phone": StationKit.aged("phone", colour, colour.lightened(0.28))}
	_body = StationKit.make(_model_id, _tints)
	add_child(_body)
	_dial = _body.get_node_or_null("Dial")
	_handset = _body.get_node("Handset")
	_handset.reparent(self, false)
	_dress_handset()
	_screen = Label3D.new()
	_screen.font = preload("res://assets/fonts/VT323.ttf")
	_screen.font_size = 64
	_screen.pixel_size = 0.0005
	_screen.outline_size = 0
	_screen.shaded = false
	_screen.no_depth_test = false
	_screen.double_sided = false
	_screen.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-14)), Vector3(0, 0.1835, -0.0838))
	_body.add_child(_screen)
	_lamp = MeshInstance3D.new()
	var bead := SphereMesh.new()
	bead.radius = 0.0075
	bead.height = 0.012
	bead.radial_segments = 14
	bead.rings = 6
	_lamp.mesh = bead
	_lamp.position = Vector3(0.084, 0.0525, 0.0745)
	_lamp.material_override = StationKit.surface("lamp_red")
	_body.add_child(_lamp)
	_lamp_light = OmniLight3D.new()
	_lamp_light.position = Vector3(0.084, 0.12, 0.11)
	_lamp_light.light_color = Color("#FF4A22")
	_lamp_light.omni_range = 0.8
	_lamp_light.light_energy = 0.5
	_lamp_light.light_specular = 0.2
	_lamp_light.visible = false
	add_child(_lamp_light)
	_lay_cord(colour)
	_write()

func _ready() -> void:
	if _body == null:
		build()

func _notification(what: int) -> void:
	# A handset in someone's hand is not under this node any more.
	if what == NOTIFICATION_PREDELETE and lifted and is_instance_valid(_handset) and not is_ancestor_of(_handset):
		_handset.queue_free()

func ring(on: bool) -> void:
	if on == ringing:
		return
	ringing = on
	_clock = 0.0
	if on:
		_bell = Sfx.play_at("phone_ring", self, 0.0, true)
		set_process(true)
	else:
		_silence()
		_body.transform = Transform3D.IDENTITY
		if not lifted:
			_handset.transform = CRADLE
	_write()

## Takes the handset off its cradle and returns it without a parent: add it to a hand. The cord follows it anywhere.
## hang_up puts it back. See CRADLE for how the handset is turned.
func lift() -> Node3D:
	ring(false)
	if lifted and is_instance_valid(_handset):
		return _handset
	_renew_handset()
	lifted = true
	_orphan_frames = 0
	if _handset.get_parent():
		_handset.get_parent().remove_child(_handset)
	Sfx.play_at("phone_pickup", self)
	set_process(true)
	return _handset

func hang_up() -> void:
	ring(false)
	if not lifted:
		return
	lifted = false
	var from := CRADLE.translated_local(Vector3(0, 0, 0.12))
	if is_instance_valid(_handset) and _handset.is_inside_tree():
		from = global_transform.affine_inverse() * _handset.global_transform.orthonormalized()
	_renew_handset()
	if _handset.get_parent():
		_handset.get_parent().remove_child(_handset)
	add_child(_handset)
	_handset.transform = from
	set_far_end("")
	set_process(true)
	var t := create_tween()
	t.tween_property(_handset, "transform", CRADLE.translated_local(Vector3(0, 0, 0.05)), 0.24).set_trans(Tween.TRANS_SINE)
	t.tween_property(_handset, "transform", CRADLE, 0.09).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void: Sfx.play_at("phone_hangup", self))

## Who is on the line, in the little window. Empty: the phone's own number.
func set_far_end(who: String, colour := Palette.ORANGE) -> void:
	_far = who
	_far_colour = colour
	_clock = 0.0
	if who != "":
		set_process(true)
	_write()

## Lights the message lamp. In the window stands how many there are, while nobody is on the line.
func set_waiting(count: int) -> void:
	if count == waiting:
		return
	waiting = count
	if not ringing:
		_light_lamp()
	_write()

func _light_lamp() -> void:
	_lamp.material_override = Mats.glow(Color(1.0, 0.03, 0.008), 1.5) if waiting > 0 else StationKit.surface("lamp_red")

## Turns the dial (or runs over the keys) as someone does before a call. Await it if you like.
func dial_number() -> void:
	if _dial == null or not is_inside_tree():
		return
	var axis := (Basis(Vector3.RIGHT, deg_to_rad(25.8)) * Vector3.UP).normalized()
	var rest := _dial.basis
	var t := create_tween()
	for i in 3:
		var turn := deg_to_rad(110.0 + 60.0 * (i * 7 % 3))
		t.tween_method(func(a: float) -> void: _dial.basis = Basis(axis, -a) * rest, 0.0, turn, 0.22)
		t.tween_method(func(a: float) -> void: _dial.basis = Basis(axis, -a) * rest, turn, 0.0, 0.34)
	await t.finished

func _process(delta: float) -> void:
	_clock += delta
	if ringing:
		_shake()
	if ringing or _far != "":
		_write()
	if lifted and is_instance_valid(_handset) and _handset.get_parent() == null:
		# Nobody took it: it lies next to the phone, and the cord with it.
		_orphan_frames += 1
		if _orphan_frames > 2:
			add_child(_handset)
			_handset.transform = Transform3D(Basis(Vector3.UP, 0.5) * CRADLE.basis, Vector3(-0.05, 0.03, 0.17))
	_swing(delta)
	if not ringing and not lifted and _far == "" and _still > 30:
		set_process(false)

func _shake() -> void:
	const RING := 1.25
	const PAUSE := 0.95
	var t := fmod(_clock, RING + PAUSE)
	var on := t < RING
	var loud := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(RING - 0.12, RING, t)) if on else 0.0
	var hop := absf(sin(t * PI * 4.0 / RING)) * 0.011 * loud
	var turn := (sin(t * 21.0) * 0.022 + sin(t * 157.0) * 0.006) * loud
	if Settings.calm:
		loud = 0.0
	_body.transform = Transform3D(Basis.from_euler(Vector3(sin(t * 148.0) * 0.006 * loud, turn, sin(t * 131.0) * 0.014 * loud)), Vector3(sin(t * 171.0) * 0.0009 * loud, hop, 0))
	if not lifted:
		var rattle := Transform3D(Basis(Vector3.BACK, sin(t * 190.0 + 1.0) * 0.03 * loud), Vector3(0, absf(sin(t * 95.0)) * 0.005 * loud, 0))
		_handset.transform = _body.transform * rattle * CRADLE
	var lit := Settings.calm or (on and fmod(t, 0.25) < 0.16)
	_lamp.material_override = Mats.glow(Color(1.0, 0.045, 0.012), 3.4) if lit else StationKit.surface("lamp_red")
	_lamp_light.visible = lit
	_still = 0

func _silence() -> void:
	if _bell:
		Sfx.stop(_bell)
		_bell = null
	_light_lamp()
	_lamp_light.visible = false

func _write() -> void:
	const WIDE := 13
	var text := "EXT " + number
	var colour := Color("#5FE0A8") * 0.55
	var dark := fmod(_clock, 0.5) > 0.36 and not Settings.calm
	if _far != "":
		var who := _far.to_upper().left(48)
		if who.length() > WIDE:
			var loop := who + "   "
			var at := int(_clock * 4.0) % loop.length()
			who = (loop + loop).substr(at, WIDE)
		text = who
		colour = _far_colour * 1.7
		if ringing and dark:
			text = ""
	elif ringing:
		text = "" if dark else "INCOMING"
		colour = Palette.ORANGE * 1.7
	elif waiting > 0:
		text = "MESSAGES %d" % waiting if waiting > 1 else "MESSAGE 1"
		colour = Palette.ORANGE * 1.2
	colour.a = 1.0
	if _screen.text != text:
		_screen.text = text
	if _screen.modulate != colour:
		_screen.modulate = colour

# --- handset and cord ---

func _dress_handset() -> void:
	_handset.name = "Handset"
	_handset.transform = CRADLE
	for part: Array in [["Ear", Vector3(0, 0.09, -0.022)], ["Mouth", Vector3(0, -0.09, -0.022)], ["Cord", Vector3(0, -0.134, -0.008)]]:
		var m := Marker3D.new()
		m.name = part[0]
		m.position = part[1]
		_handset.add_child(m)

## Whoever held the handset may have left the game with it.
func _renew_handset() -> void:
	if is_instance_valid(_handset) and not _handset.is_queued_for_deletion():
		return
	var spare := StationKit.make(_model_id, _tints)
	_handset = spare.get_node("Handset")
	spare.remove_child(_handset)
	spare.free()
	_dress_handset()

func _lay_cord(colour: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "CordMesh"
	mi.mesh = _cord_shape()
	mi.custom_aabb = AABB(Vector3(-2.5, -1.2, -2.5), Vector3(5, 4, 5))
	mi.visibility_range_end = 14.0
	_cord = ShaderMaterial.new()
	_cord.shader = preload("res://station/phone_cord.gdshader")
	_cord.set_shader_parameter("colour", colour.darkened(0.25))
	mi.material_override = _cord
	add_child(mi)
	if _rest.is_empty():
		_points.resize(LINKS)
		var to := CRADLE * Vector3(0, -0.134, -0.008)
		for i in LINKS:
			var t := i / float(LINKS - 1)
			_points[i] = SOCKET.lerp(to, t) + Vector3(-0.17, -0.05, 0.05) * sin(t * PI)
		_before = _points.duplicate()
		for i in 220:
			_step(1.0 / 60.0, SOCKET, to)
		_rest = _points.duplicate()
	_points = _rest.duplicate()
	_before = _rest.duplicate()
	_send_cord()

func _swing(delta: float) -> void:
	if not is_instance_valid(_handset) or not _handset.is_inside_tree():
		return
	var a := _body.transform * SOCKET
	var b := global_transform.affine_inverse() * (_handset.global_transform * Vector3(0, -0.134, -0.008))
	var was := _points.duplicate()
	for i in clampi(roundi(delta * 60.0), 1, 4):
		_step(1.0 / 60.0, a, b)
	var moved := 0.0
	for i in LINKS:
		moved = maxf(moved, was[i].distance_squared_to(_points[i]))
	if moved > 4e-8:
		_still = 0
		_send_cord()
	else:
		_still += 1

## Verlet rope between the socket and the mouthpiece. The desk and the phone are in its way.
func _step(dt: float, a: Vector3, b: Vector3) -> void:
	var link := maxf(SLACK, a.distance_to(b) * 1.03) / (LINKS - 1)
	for i in LINKS:
		var p := _points[i]
		_points[i] = p + (p - _before[i]) * 0.94 + Vector3(0, -9.8, 0) * dt * dt
		_before[i] = p
	for k in 10:
		_points[0] = a
		_points[LINKS - 1] = b
		for i in LINKS - 1:
			var d := _points[i + 1] - _points[i]
			var far := d.length()
			if far > 1e-5:
				var fix := d * (0.5 * (far - link) / far)
				_points[i] += fix
				_points[i + 1] -= fix
	_points[0] = a
	_points[LINKS - 1] = b
	for i in range(1, LINKS - 1):
		var p := _points[i]
		if p.z < desk_edge and p.y < 0.009:
			p.y = 0.009
			_before[i] = _before[i].lerp(p, 0.35)
		if absf(p.x) < 0.122 and absf(p.z) < 0.122 and p.y < 0.085:
			p.x = -0.122 if p.x < 0.03 else 0.122
		_points[i] = p

func _send_cord() -> void:
	var sides := PackedVector3Array()
	sides.resize(LINKS)
	var n := Vector3.UP
	for i in LINKS:
		var t := (_points[mini(i + 1, LINKS - 1)] - _points[maxi(i - 1, 0)]).normalized()
		n -= t * n.dot(t)
		n = n.normalized() if n.length_squared() > 1e-6 else t.cross(Vector3(0.3, 0.1, 0.9)).normalized()
		sides[i] = n
	var length := 0.0
	for i in LINKS - 1:
		length += _points[i].distance_to(_points[i + 1])
	_cord.set_shader_parameter("p", _points)
	_cord.set_shader_parameter("side", sides)
	_cord.set_shader_parameter("radius", 0.0066 * clampf(1.15 - 0.28 * length / SLACK, 0.35, 1.0))

static func _cord_shape() -> ArrayMesh:
	if _cord_mesh:
		return _cord_mesh
	const RINGS := 38 * 9
	const SIDES := 5
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for i in RINGS + 1:
		for k in SIDES:
			pos.append(Vector3.ZERO)
			uv.append(Vector2(i / float(RINGS), k / float(SIDES)))
			if i < RINGS:
				var a := i * SIDES + k
				var b := i * SIDES + (k + 1) % SIDES
				index.append_array([a, a + SIDES, b, b, a + SIDES, b + SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_TEX_UV] = uv
	_cord_mesh = ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = index
	_cord_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _cord_mesh
