class_name ProcessMachine
extends Node3D
## The machine that stands on the desk and runs while a program holds the pane: reels, fan, lamps, gauge.
## Origin: middle of its foot. Front to +Z.

var running := false

var _speed := 0.0
var _phase := 0.0
var _seed := 0.0
var _reel_l: Node3D
var _reel_r: Node3D
var _fan: Node3D
var _needle: Node3D
var _shaft: Node3D
var _lamps: ShaderMaterial
var _light: OmniLight3D
var _tape: Label3D
var _hum: AudioStreamPlayer3D

func build(seed: int, colour := Color.TRANSPARENT) -> void:
	_seed = seed % 97 / 9.7
	var paint := ["#4F6357", "#6E3B2A", "#3F5064", "#7B7461"]
	var c := Color(paint[seed % paint.size()]) if colour.a == 0.0 else colour
	var model := StationKit.make("machine", {"machine": StationKit.aged("machine", c, c.lightened(0.45))})
	add_child(model)
	_reel_l = model.get_node("ReelL")
	_reel_r = model.get_node("ReelR")
	_fan = model.get_node("Fan")
	_needle = model.get_node("Needle")
	_shaft = model.get_node("Shaft")
	_lamps = ShaderMaterial.new()
	_lamps.shader = preload("res://station/machine_lamps.gdshader")
	_lamps.set_shader_parameter("seed", _seed)
	var panel := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.135, 0.12)
	panel.mesh = quad
	panel.position = Vector3(0.013, 0.158, 0.1225)
	panel.material_override = _lamps
	add_child(panel)
	# The name of the program, on embossed tape.
	var strip := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.135, 0.017, 0.0012)
	strip.mesh = bar
	strip.position = Vector3(0.013, 0.076, 0.1222)
	strip.material_override = Mats.plain(Color("#7E120C"), 0.35)
	add_child(strip)
	_tape = Label3D.new()
	_tape.font = preload("res://assets/fonts/Rajdhani-Bold.ttf")
	_tape.font_size = 48
	_tape.pixel_size = 0.00032
	_tape.outline_size = 0
	_tape.modulate = Color("#F4EEE2")
	_tape.shaded = true
	_tape.double_sided = false
	_tape.position = Vector3(0.013, 0.076, 0.1232)
	add_child(_tape)
	_light = OmniLight3D.new()
	_light.light_color = Color("#FF9A40")
	_light.omni_range = 0.9
	_light.light_specular = 0.15
	_light.position = Vector3(0.0, 0.17, 0.28)
	_light.visible = false
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 9.0
	_light.distance_fade_length = 2.0
	add_child(_light)
	_needle.rotation.z = deg_to_rad(210)

func set_program(program: String) -> void:
	_tape.text = program.to_upper().left(16)

func run(on: bool) -> void:
	if on == running:
		return
	running = on
	set_process(true)
	if on:
		_hum = Sfx.play_at("machine_hum", self, -14.0, true)
	elif _hum:
		Sfx.stop(_hum, 1.2)
		_hum = null

func _process(delta: float) -> void:
	_speed = move_toward(_speed, 1.0 if running else 0.0, delta * (0.8 if running else 0.45))
	_phase += delta * _speed
	# The tape goes in jerks, forward and sometimes back, as if it looked for something.
	var jerk := 0.55 + 0.45 * signf(sin(_phase * 1.9 + _seed)) * signf(sin(_phase * 0.7 + _seed * 2.0) + 0.55)
	_reel_l.rotate_object_local(Vector3.BACK, -delta * _speed * jerk * 5.2)
	_reel_r.rotate_object_local(Vector3.BACK, -delta * _speed * jerk * 6.6)
	_fan.rotate_object_local(Vector3.BACK, delta * _speed * 23.0)
	_shaft.rotate_y(delta * _speed * 3.0)
	var load := _speed * (0.52 + 0.2 * sin(_phase * 2.1 + _seed) + 0.09 * sin(_phase * 11.0))
	_needle.rotation.z = lerp_angle(_needle.rotation.z, deg_to_rad(210.0 - 240.0 * load), minf(1.0, delta * 7.0))
	_lamps.set_shader_parameter("phase", _phase)
	_lamps.set_shader_parameter("run", _speed)
	_light.visible = _speed > 0.05 and Settings.quality >= 1
	_light.light_energy = 0.55 * _speed
	if not running and _speed <= 0.0:
		set_process(false)
