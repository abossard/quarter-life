class_name GuideDrone
extends Node3D
## The machine that shows the way: the drone of the desks, half as large again, with a lantern under it and the name of
## where it goes on a brass tag.

const TOP_SPEED := 6.5

var waits := false

var _model: Node3D
var _rotor: Node3D
var _eye: ShaderMaterial
var _lamp := OmniLight3D.new()
var _beam := SpotLight3D.new()
var _glass: StandardMaterial3D
var _goal := Vector3.ZERO
var _look := Vector3.ZERO
var _velocity := Vector3.ZERO
var _facing := 0.0
var _time := 0.0
var _hum: AudioStreamPlayer3D
var _leaving := false

func build(to: String) -> void:
	name = "GuideDrone"
	_model = StationKit.make("drone")
	_model.scale = Vector3.ONE * 1.7
	add_child(_model)
	_rotor = _model.get_node("Rotor")
	_eye = ShaderMaterial.new()
	_eye.shader = load("res://station/drone_eye.gdshader")
	_eye.set_shader_parameter("colour", Color("#FFB040"))
	(_model.get_node("Eye") as MeshInstance3D).set_surface_override_material(0, _eye)
	var k := MeshKit.new()
	var brass := StationKit.surface("brass")
	_glass = Mats.glow(Color("#FFB45A"), 5.0).duplicate()
	# The lantern: cap, glass, foot, four bars.
	k.lathe_at(brass, Vector3(0, -0.150, 0), PackedVector2Array([Vector2(0.034, 0.0), Vector2(0.030, 0.012), Vector2(0.010, 0.030), Vector2(0.0, 0.034)]), 14)
	k.cylinder(_glass, Vector3(0, -0.212, 0), 0.022, 0.060, 14, 0.004)
	k.cylinder(brass, Vector3(0, -0.224, 0), 0.032, 0.012, 14, 0.003)
	for i in 4:
		var d := Vector2.from_angle(TAU * i / 4.0) * 0.029
		k.cylinder(brass, Vector3(d.x, -0.214, d.y), 0.0025, 0.066, 6)
	k.cylinder(brass, Vector3(0, -0.118, 0), 0.0022, 0.040, 6)
	# The tag, on two short chains.
	k.box(brass, Vector3(0, -0.281, 0), Vector3(0.300, 0.070, 0.005), 0.003)
	k.box(Mats.plain(Color("#120C08"), 0.4), Vector3(0, -0.281, 0), Vector3(0.288, 0.058, 0.008), 0.001)
	for x: float in [-0.03, 0.03]:
		k.cylinder(brass, Vector3(x, -0.250, 0), 0.0016, 0.028, 5)
	add_child(k.instance("Lantern"))
	for side: float in [0.0, PI]:
		var l := KeepSigns.label(KeepSigns.clean(to, 22).to_upper(), "sign", 0.050, Color("#FFC46A") * 1.5, false, 0.270)
		l.transform = Transform3D(Basis(Vector3.UP, side), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, -0.281, 0.0052))
		add_child(l)
	_lamp.light_color = Color("#FFB45A")
	_lamp.light_energy = 2.2
	_lamp.omni_range = 5.0
	_lamp.position = Vector3(0, -0.19, 0)
	add_child(_lamp)
	_beam.light_color = Color("#FFD9A0")
	_beam.light_energy = 3.0
	_beam.spot_range = 7.0
	_beam.spot_angle = 26.0
	_beam.position = Vector3(0, -0.02, -0.10)
	_beam.rotation.x = -0.55
	add_child(_beam)

func appear() -> void:
	_goal = global_position
	_look = global_position
	scale = Vector3.ONE * 0.05
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play_at("drone_out", self)
	_hum = Sfx.play_loop("drone_hover", self, -4.0)

func fly_to(at: Vector3, towards: Vector3) -> void:
	_goal = at
	_look = towards

## Turns its lamp to the one who does not come.
func look_back(at: Vector3) -> void:
	_look = at

func leave(happy: bool) -> void:
	_leaving = true
	Sfx.play_at("drone_in", self)
	Sfx.stop(_hum, 0.5)
	var t := create_tween()
	if happy and not Settings.calm:
		t.tween_property(_model, "rotation:y", TAU, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "position", position + Vector3(0, 1.6, 0), 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "scale", Vector3.ONE * 0.02, 0.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	t.tween_callback(queue_free)

func _process(delta: float) -> void:
	_time += delta
	_rotor.rotation.y += delta * 38.0
	if not _leaving:
		var bob := Vector3(0, sin(_time * 2.1) * 0.05, 0) if not Settings.calm else Vector3.ZERO
		var want := ((_goal + bob - global_position) * 2.6).limit_length(TOP_SPEED)
		_velocity = _velocity.lerp(want, 1.0 - exp(-5.0 * delta))
		global_position += _velocity * delta
		var to := _look - global_position
		if Vector2(to.x, to.z).length() > 0.15:
			_facing = lerp_angle(_facing, atan2(-to.x, -to.z), 1.0 - exp(-4.0 * delta))
		var ahead := Basis(Vector3.UP, _facing).inverse() * _velocity
		basis = (Basis(Vector3.UP, _facing) * Basis(Vector3.RIGHT, clampf(ahead.z * 0.05, -0.3, 0.3)) * Basis(Vector3.BACK, clampf(-ahead.x * 0.05, -0.3, 0.3))).scaled(scale)
	# It swings its lantern when you stay behind.
	var on := 1.0
	if waits:
		on = 0.55 if Settings.calm else 0.6 + 0.4 * signf(sin(_time * 5.0))
	_glass.emission_energy_multiplier = Mats.energy(5.0 * on)
	_lamp.light_energy = 2.2 * on
