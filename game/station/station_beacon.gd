class_name StationBeacon
extends Node3D
## The lamp on a pole that says how an agent is doing. States and colours: docs/DESIGN.md and Palette.
## Origin: underside of its foot.

const TURN := 4.4                 ## radians a second of the amber one

var state := ""

var _dome: ShaderMaterial
var _flare := ShaderMaterial.new()
var _reflector: Node3D
var _halo: OmniLight3D
var _beam: SpotLight3D
var _angle := 0.0
var _clock := 0.0
var _colour := Color.BLACK

func _init() -> void:
	var model := StationKit.make("beacon")
	add_child(model)
	_dome = ShaderMaterial.new()
	_dome.shader = preload("res://station/beacon_dome.gdshader")
	(model.get_node("Dome") as MeshInstance3D).set_surface_override_material(0, _dome)
	for part: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_reflector = model.get_node("Reflector")
	var bloom := MeshInstance3D.new()
	bloom.mesh = QuadMesh.new()
	bloom.position.y = 0.112
	bloom.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flare.shader = preload("res://station/beacon_flare.gdshader")
	bloom.material_override = _flare
	add_child(bloom)
	_halo = OmniLight3D.new()
	_halo.position.y = 0.13
	_halo.omni_range = 2.6
	_halo.omni_attenuation = 1.4
	_halo.light_size = 0.1
	_halo.distance_fade_enabled = true
	_halo.distance_fade_begin = 16.0
	_halo.distance_fade_length = 5.0
	add_child(_halo)
	set_state("idle")

func set_state(new_state: String) -> void:
	if new_state == state:
		return
	state = new_state
	_clock = 0.0
	_colour = Palette.state_color(state)
	_dome.set_shader_parameter("colour", _colour if state != "idle" else Color("#8E8268"))
	_dome.set_shader_parameter("beam", 0.0)
	_halo.light_color = _colour
	_flare.set_shader_parameter("colour", _colour)
	if _beam:
		_beam.queue_free()
		_beam = null
	if state == "needs_input":
		_beam = SpotLight3D.new()
		_beam.light_color = Color("#FFA01A")
		_beam.light_energy = 17.0
		_beam.spot_range = 9.0
		_beam.spot_angle = 25.0
		_beam.spot_attenuation = 0.8
		_beam.spot_angle_attenuation = 1.9
		_beam.light_volumetric_fog_energy = 3.5
		# Without shadows the beam would sweep through the wall into the next room.
		_beam.shadow_enabled = Settings.quality >= 1
		_beam.shadow_bias = 0.06
		_beam.distance_fade_enabled = true
		_beam.distance_fade_begin = 22.0
		_beam.distance_fade_shadow = 14.0
		_beam.distance_fade_length = 4.0
		_beam.position.y = 0.112
		add_child(_beam)
	_glow(0.0)
	set_process(state != "idle" and state != "unknown")
	if state == "unknown":
		_glow(0.22)

func _process(delta: float) -> void:
	_clock += delta
	match state:
		"working": _glow(0.62 + 0.05 * sin(_clock * 1.7), 0.30)
		"needs_input":
			_angle = fmod(_angle + TURN * delta, TAU)
			_reflector.rotation.y = _angle + PI
			_dome.set_shader_parameter("angle", _angle)
			_dome.set_shader_parameter("beam", 3.2)
			_beam.rotation = Vector3(-0.13, _angle, 0)
			_glow(0.7)
			# It flashes when the beam sweeps over whoever looks.
			var cam := get_viewport().get_camera_3d()
			if cam:
				var to := to_local(cam.global_position)
				_flare.set_shader_parameter("energy", 0.8 + 3.0 * pow(maxf(cos(atan2(-to.x, -to.z) - _angle), 0.0), 14.0))
		"done": _glow(0.15 + 1.5 * pow(0.5 + 0.5 * sin(_clock * 1.7), 2.0))
		"errored":
			var on := smoothstep(0.02, 0.1, fmod(_clock, 0.55)) * (1.0 - smoothstep(0.24, 0.36, fmod(_clock, 0.55)))
			_glow(0.05 + 4.2 * on)
		"limit_reached": _glow(0.34 + 0.12 * sin(_clock * 0.9))

func _glow(energy: float, throw := 0.85) -> void:
	_dome.set_shader_parameter("energy", energy)
	_flare.set_shader_parameter("energy", energy)
	_halo.light_energy = energy * throw
	_halo.visible = energy > 0.02 and (Settings.quality >= 1 or state in ["needs_input", "errored"])
