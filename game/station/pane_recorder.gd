class_name PaneRecorder
extends DeskThing
## TUIOS records this pane: a tape machine whose reels turn, with a red lamp. It stops first and leaves then. Origin: underside, middle.

const LINGER := 2.5                 ## seconds that it stands there after the end

var recording := false

var _reels: Array[Node3D] = []
var _lamp: MeshInstance3D
var _speed := 0.0
var _clock := 0.0
var _whirr: AudioStreamPlayer3D
var _end: Tween

func _init() -> void:
	super()
	var model := StationKit.make("recorder")
	body.add_child(model)
	_lamp = model.get_node("Lamp")
	_reels = [model.get_node("ReelL"), model.get_node("ReelR")]
	for n: Node3D in _reels + ([_lamp] as Array[Node3D]):
		n.set_meta("moves", true)
	set_process(false)

func set_recording(on: bool) -> void:
	if on == recording:
		return
	recording = on
	if _end:
		_end.kill()
	_light(on)
	if on:
		reveal(true)
		_speed = 0.0 if moves() else 1.0
		if is_inside_tree():
			_whirr = Sfx.play_loop("tape_reels", self, -10.0, Vector3(0, 0.12, 0))
		set_process(true)
		return
	Sfx.stop(_whirr, 0.6)
	_whirr = null
	_sound("button")
	if moves():
		_end = create_tween()
		_end.tween_interval(LINGER)
		_end.tween_callback(reveal.bind(false))
	else:
		reveal(false)

func _light(on: bool) -> void:
	_lamp.set_surface_override_material(0, Mats.glow(Color(1.0, 0.02, 0.004), 1.4) if on else null)

func _process(delta: float) -> void:
	_speed = move_toward(_speed, 1.0 if recording else 0.0, delta * 0.9)
	_clock += delta
	_reels[0].rotate_object_local(Vector3.BACK, -delta * _speed * 2.3)
	_reels[1].rotate_object_local(Vector3.BACK, -delta * _speed * 3.0)
	if recording and not Settings.calm:
		_light(fmod(_clock, 1.6) < 1.1)
	if not recording and _speed <= 0.0:
		set_process(false)
