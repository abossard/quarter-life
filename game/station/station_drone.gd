class_name StationDrone
extends Node3D
## A subagent: a brass machine the size of an orange. It circles its agent, stops to look at things, and rests when it has
## nothing to do. It moves in the space of its parent (the workstation).

var id := ""
var state := "working"
var slot := 0
var anchor: Node3D                        ## who it circles; the station's seat when nobody is set
var points: Array[Vector3] = []           ## things on the desk that it inspects, in the parent's space
var flock := {}                           ## the others that serve the same agent, by id; they keep apart
var perch := Vector3(0, 1.45, -0.5)       ## where it sits when idle

var _model: Node3D
var _rotor: Node3D
var _key: Node3D
var _eye: ShaderMaterial
var _tag: Node3D
var _text: Array[Label3D] = []
var _light: OmniLight3D
var _rng := RandomNumberGenerator.new()
var _velocity := Vector3.ZERO
var _phase := 0.0
var _side := 1.0
var _plan := "orbit"
var _until := 0.0
var _clock := 0.0
var _goal := Vector3.ZERO
var _aim := Vector3.ZERO
var _facing := 0.0
var _spin := 1.0
var _blink := 2.0
var _leaving := false
var _waiting := false
static var _card: StandardMaterial3D

## index: a place that no other drone of this agent has.
func build(info: Dictionary, index: int) -> void:
	slot = index
	id = str(info.get("id", ""))
	_rng.seed = Palette.hash_of(id + str(info.get("name", "")))
	_phase = index * 2.4 + _rng.randf() * 0.8
	_side = 1.0 if index % 2 == 0 else -1.0
	_model = StationKit.make("drone")
	add_child(_model)
	_rotor = _model.get_node("Rotor")
	_key = _model.get_node("Key")
	_eye = ShaderMaterial.new()
	_eye.shader = preload("res://station/drone_eye.gdshader")
	(_model.get_node("Eye") as MeshInstance3D).set_surface_override_material(0, _eye)
	_light = OmniLight3D.new()
	_light.visible = Settings.quality >= 2
	_light.omni_range = 0.9
	_light.position = Vector3(0, 0.02, -0.13)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 6.0
	_light.distance_fade_length = 2.0
	add_child(_light)
	_make_tag()
	apply(info)

func apply(info: Dictionary) -> void:
	state = str(info.get("state", "working"))
	var colour := {"working": Color("#FFB040"), "errored": Color("#FF4030"), "done": Color("#59A8FF"), "needs_input": Color("#FFD040")}.get(state, Color("#8FA6A0")) as Color
	_eye.set_shader_parameter("colour", colour)
	_light.light_color = colour
	for l in _text:
		l.text = str(info.get("name", "")).strip_escapes().left(22)
		l.pixel_size = clampf(0.118 / maxf(l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 1.0), 0.00024, 0.0006)
	keep_clear(_waiting)

## It comes out of the top of the tube, like a thought.
func hatch(at: Vector3) -> void:
	position = at
	_velocity = Vector3(0, 1.2, 0)
	scale = Vector3.ONE * 0.05
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## While someone reads the pane it waits on its perch.
func keep_clear(on: bool) -> void:
	_waiting = on
	_plan = "rest" if on or state != "working" else "orbit"
	_until = 0.0

func leave() -> void:
	_leaving = true
	_plan = "away"
	var t := create_tween()
	t.tween_interval(0.7)
	t.tween_property(self, "scale", Vector3.ONE * 0.01, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	t.tween_callback(queue_free)

func _make_tag() -> void:
	# A luggage tag on a wire, written on both sides. It turns to whoever looks.
	_tag = Node3D.new()
	_tag.position = Vector3(0, -0.066, 0)
	_model.add_child(_tag)
	var card := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.132, 0.034, 0.0014)
	card.mesh = box
	card.position.y = -0.028
	if _card == null:
		_card = Mats.plain(Color("#C9B283"), 0.9).duplicate()
		_card.emission_enabled = true          # lit from within, or nobody could read it in the dark
		_card.emission = Color("#D8A95C")
		_card.emission_energy_multiplier = Mats.energy(0.4)
	card.material_override = _card
	_tag.add_child(card)
	var eyelet := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0028
	ring.outer_radius = 0.0048
	ring.rings = 12
	ring.ring_segments = 6
	eyelet.mesh = ring
	eyelet.rotation.x = PI / 2
	eyelet.position = Vector3(0, -0.0165, 0)
	eyelet.material_override = StationKit.surface("brass")
	_tag.add_child(eyelet)
	for s: float in [1.0, -1.0]:
		var l := Label3D.new()
		l.font = preload("res://assets/fonts/VT323.ttf")
		l.font_size = 64
		l.outline_size = 0
		l.modulate = Color("#2A1D12")
		l.shaded = true
		l.double_sided = false
		l.position = Vector3(0, -0.0305, 0.0012 * s)
		l.rotation.y = 0.0 if s > 0.0 else PI
		l.visibility_range_end = 7.0
		_tag.add_child(l)
		_text.append(l)

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_clock += delta
	if _clock > _until:
		_choose()
	var home := Vector3(0, 0, 0.44)
	if anchor and is_instance_valid(anchor) and anchor.is_inside_tree():
		home = (get_parent() as Node3D).to_local(anchor.global_position)
	match _plan:
		"orbit":
			_phase += delta * 0.85 * _side
			var r := 0.62 + 0.10 * sin(_clock * 0.6 + _phase)
			_goal = home + Vector3(cos(_phase) * r, 1.62 + 0.13 * sin(_clock * 0.9 + _phase * 2.0), sin(_phase) * r * 0.85)
			var ahead := Vector3(-sin(_phase), 0, cos(_phase) * 0.85) * _side
			_turn_to(atan2(-ahead.x, -ahead.z), delta)
		"look", "away":
			var to := (_aim - position)
			_turn_to(atan2(-to.x, -to.z), delta * 1.8)
			if _plan == "away":
				_goal = position + Vector3(0, 0.7, 0)
		"rest":
			_goal = perch
			_turn_to(PI + 0.4 * sin(_phase), delta)
	# A light body on a soft spring, with a little shiver from the rotor.
	var pull := (_goal - position) * 9.0 - _velocity * 4.2
	# On the perch they sit side by side; in the air they keep their distance.
	for other: StationDrone in flock.values() if _plan != "rest" else []:
		var gap := position - other.position
		if other != self and gap.length() < 0.36:
			pull += (gap.normalized() if gap.length() > 0.01 else Vector3(_side, 0, 0)) * (0.36 - gap.length()) * 34.0
	_velocity = (_velocity + pull * delta).limit_length(1.9)
	position += _velocity * delta
	var resting := _plan == "rest" and position.distance_to(perch) < 0.03
	_spin = move_toward(_spin, 0.0 if resting else 1.0, delta * 1.4)
	var hum := Vector3(sin(_clock * 41.0), sin(_clock * 37.0), sin(_clock * 43.0)) * 0.0011 * _spin
	_model.position = hum + Vector3(0, 0.012 * sin(_clock * 2.3 + _phase) * _spin, 0)
	var local := Basis(Vector3.UP, -_facing) * _velocity
	_model.rotation = Vector3(clampf(local.z * 0.35, -0.5, 0.5), 0, clampf(-local.x * 0.45, -0.6, 0.6))
	rotation.y = _facing
	_rotor.rotate_y(delta * _spin * 47.0)
	_key.rotate_z(delta * (0.4 + 1.9 * _spin))
	_blink -= delta
	if _blink < 0.0:
		_blink = _rng.randf_range(1.6, 5.0)
	var lid := 1.0 if _spin > 0.1 else 0.28
	_eye.set_shader_parameter("lid", minf(lid, absf(_blink - 0.09) * 11.0) if _blink < 0.18 else lid)
	_eye.set_shader_parameter("look", Vector2(sin(_clock * 1.3 + _phase), 0.6 * sin(_clock * 0.9)) * 0.8)
	_light.light_energy = 0.3 * maxf(_spin, 0.2)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var to_cam := _model.global_basis.inverse() * (cam.global_position - global_position)
		_tag.rotation.y = lerp_angle(_tag.rotation.y, atan2(to_cam.x, to_cam.z), minf(1.0, delta * 5.0))
	# Folded in front of its feet while it sits.
	var folded := 1.0 - _spin
	_tag.position = Vector3(0, lerpf(-0.066, -0.029, folded), 0) + Basis(Vector3.UP, _tag.rotation.y) * Vector3(0, 0, 0.058 * folded)
	_tag.scale = Vector3.ONE * lerpf(1.0, 0.86, folded)
	_tag.rotation.x = -_model.rotation.x * 0.8 + 0.06 * sin(_clock * 3.1)

func _choose() -> void:
	if _leaving or _waiting or state != "working":
		_until = _clock + 5.0
		return
	if _plan == "orbit" and not points.is_empty():
		_plan = "look"
		var p := points[_rng.randi() % points.size()]
		var back := Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf_range(0.10, 0.24), _rng.randf_range(0.30, 0.42))
		_goal = p + back
		_aim = p
		_until = _clock + _rng.randf_range(1.8, 3.6)
	else:
		_plan = "orbit"
		_until = _clock + _rng.randf_range(3.5, 8.0)

func _turn_to(yaw: float, delta: float) -> void:
	_facing = lerp_angle(_facing, yaw, minf(1.0, delta * 4.5))
