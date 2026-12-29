class_name PaSpeaker
extends Node3D
## A horn for the wall. Origin: on the wall; the horn looks to -Z and comes 0.36 m out of the wall.
## Play a notice with Sfx.speak_at(stream, speaker, "pa") and call set_live for as long as it speaks.

var live := false

var _model: Node3D
var _lamp: MeshInstance3D
var _light: OmniLight3D
var _clock := 0.0

func _init() -> void:
	_model = StationKit.make("horn")
	add_child(_model)
	_lamp = _model.get_node("Lamp")
	_light = OmniLight3D.new()
	_light.light_color = Color("#FF4A22")
	_light.omni_range = 1.6
	_light.light_energy = 1.4
	_light.position = Vector3(0, -0.055, -0.13)
	_light.visible = false
	add_child(_light)
	set_process(false)

## The red lamp lights and the horn trembles while someone speaks through it.
func set_live(on: bool) -> void:
	live = on
	_clock = 0.0
	_light.visible = on
	_lamp.set_surface_override_material(0, Mats.glow(Color("#FF3A20"), 7.0) if on else StationKit.surface("lamp_red"))
	if not on:
		_model.transform = Transform3D.IDENTITY
	set_process(on)

func _process(delta: float) -> void:
	_clock += delta
	var level := absf(sin(_clock * 6.1) * sin(_clock * 13.7 + 1.0))
	_model.rotation = Vector3(sin(_clock * 171.0) * 0.004, sin(_clock * 133.0) * 0.004, 0) * level
	_light.light_energy = 1.0 + 0.8 * level
