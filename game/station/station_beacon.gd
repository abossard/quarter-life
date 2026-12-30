class_name StationBeacon
extends Node3D
## The lamp on a pole that says how an agent is doing. States and colours: docs/DESIGN.md and Palette.
## Each state also has a shape over the lamp and its own way to move, so that it can be told without the colour.
## Settings.calm: nothing turns or flashes; a steady light and the shape. Origin: underside of its foot.

const TURN := 4.4                 ## radians a second of the amber one
## Steady brightness in calm mode, brightness of the shape.
const LOOK := {"working": [0.62, 0.75], "needs_input": [1.5, 1.7], "idle": [0.0, 0.10], "done": [0.8, 1.0], "errored": [1.6, 1.4], "limit_reached": [0.34, 0.75],
	"unknown": [0.22, 0.30], "off": [0.0, 0.0]}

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
	_reflector.set_meta("moves", true)
	var bloom := MeshInstance3D.new()
	bloom.mesh = QuadMesh.new()
	bloom.position.y = 0.112
	bloom.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flare.shader = preload("res://station/beacon_flare.gdshader")
	bloom.material_override = _flare
	add_child(bloom)
	set_state("idle")

func _ready() -> void:
	Settings.changed.connect(func(key: String) -> void: if key == "calm": _begin())

## One of Palette.STATES, or "off": dark, without a shape.
func set_state(new_state: String) -> void:
	if new_state == state:
		return
	state = new_state
	_begin()

func _begin() -> void:
	_clock = 0.0
	_colour = Palette.state_color(state)
	var calm := Settings.calm
	var look: Array = LOOK.get(state, LOOK["unknown"])
	_dome.set_shader_parameter("colour", Color("#8E8268") if state in ["idle", "off"] else _colour)
	_dome.set_shader_parameter("beam", 0.0)
	_flare.set_shader_parameter("colour", _colour)
	_flare.set_shader_parameter("shape", 0 if state == "off" else NamePlate.SHAPES.get(state, 7))
	_flare.set_shader_parameter("ink", look[1])
	_flare.set_shader_parameter("clock", 0.0)
	_flare.set_shader_parameter("hop", 0.0)
	_reflector.visible = state != "off"
	# Only the two that call for help throw light into the room.
	_match_lights(state == "errored" or (state == "needs_input" and calm), state == "needs_input" and not calm)
	_glow(look[0])
	set_process(not calm and state in ["working", "needs_input", "done", "errored", "limit_reached"])

func _match_lights(halo: bool, beam: bool) -> void:
	if not halo and _halo:
		_halo.queue_free()
		_halo = null
	if not beam and _beam:
		_beam.queue_free()
		_beam = null
	if halo:
		if _halo == null:
			_halo = OmniLight3D.new()
			_halo.position.y = 0.13
			_halo.omni_range = 2.6
			_halo.omni_attenuation = 1.4
			_halo.light_size = 0.1
			_halo.distance_fade_enabled = true
			_halo.distance_fade_begin = 16.0
			_halo.distance_fade_length = 5.0
			add_child(_halo)
		_halo.light_color = _colour
	if beam and _beam == null:
		_beam = SpotLight3D.new()
		_beam.light_color = Color("#FFA01A")
		# It wakes the far wall, but whoever stands next to the pole must keep their face.
		_beam.light_energy = 7.5
		_beam.spot_range = 9.0
		_beam.spot_angle = 25.0
		_beam.spot_attenuation = 0.35
		_beam.spot_angle_attenuation = 1.9
		_beam.light_volumetric_fog_energy = 3.5
		# Without shadows the beam would sweep through the wall into the next room.
		Shades.wish(_beam, 1)
		_beam.shadow_bias = 0.06
		_beam.distance_fade_enabled = true
		_beam.distance_fade_begin = 22.0
		_beam.distance_fade_shadow = 14.0
		_beam.distance_fade_length = 4.0
		_beam.position.y = 0.112
		add_child(_beam)

func _process(delta: float) -> void:
	_clock += delta
	match state:
		"working":
			_glow(0.62 + 0.05 * sin(_clock * 1.7))
			_flare.set_shader_parameter("clock", _clock)
		"needs_input":
			_angle = fmod(_angle + TURN * delta, TAU)
			_reflector.rotation.y = _angle + PI
			_dome.set_shader_parameter("angle", _angle)
			_dome.set_shader_parameter("beam", 3.2)
			_beam.rotation = Vector3(-0.13, _angle, 0)
			_glow(0.7)
			_flare.set_shader_parameter("hop", absf(sin(_clock * 3.4)))
			# It flashes when the beam sweeps over whoever looks.
			var cam := get_viewport().get_camera_3d()
			if cam:
				var to := to_local(cam.global_position)
				_flare.set_shader_parameter("energy", 0.8 + 3.0 * pow(maxf(cos(atan2(-to.x, -to.z) - _angle), 0.0), 14.0))
		"done":
			var swell := pow(0.5 + 0.5 * sin(_clock * 1.7), 2.0)
			_glow(0.15 + 1.5 * swell)
			_flare.set_shader_parameter("ink", 0.6 + 0.6 * swell)
		"errored":
			var on := smoothstep(0.02, 0.1, fmod(_clock, 0.55)) * (1.0 - smoothstep(0.24, 0.36, fmod(_clock, 0.55)))
			_glow(0.05 + 4.2 * on)
			_flare.set_shader_parameter("ink", 0.9 + 0.9 * on)
		"limit_reached": _glow(0.34 + 0.12 * sin(_clock * 0.9))

func _glow(energy: float) -> void:
	_dome.set_shader_parameter("energy", energy)
	_flare.set_shader_parameter("energy", energy)
	if _halo:
		_halo.light_energy = energy * 0.85
