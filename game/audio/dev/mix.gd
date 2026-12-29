extends Node3D
## Plays little scenes of sound for the movie writer, so that a program can listen to what the game puts out:
##   tools/audio/listen_in.sh <scene> <out.wav>
## Writes the moments that matter next to the sound, as <log>.json: [[seconds, what]].

const SCENES: Array[String] = ["echo", "voices", "stops", "duck", "crowd", "mic", "score", "walk"]

const FPS := 30.0             ## of the movie writer, see listen_in.sh

var _log: Array = []
var _speaker := Node3D.new()
var _camera := Camera3D.new()

func _ready() -> void:
	add_child(_camera)
	add_child(_speaker)
	_camera.position = Vector3(0, 1.7, 0)
	_speaker.position = Vector3(0, 1.6, -2.5)
	_speaker.rotation.y = PI         # they face each other
	Settings.volume_master = 0.9
	Settings.volume_music = 0.35
	Settings.volume_ambience = 0.7
	Settings.volume_voice = 1.0
	Settings.changed.emit("volume_master")
	await _pause(1.0)
	var scene := _arg("mix")
	assert(SCENES.has(scene))
	await call("_scene_" + scene)
	var file := FileAccess.open(_arg("log"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_log))
	file.close()
	get_tree().quit()

func _arg(key: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return ""

func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _mark(what: String) -> void:
	_log.append([Engine.get_process_frames() / FPS, what])

func _voice(i: int) -> AudioStreamWAV:
	return AudioStreamWAV.load_from_file(_arg("voice%d" % i))

## One click in every place: the answer of the room.
func _scene_echo() -> void:
	Settings.volume_ambience = 0.0
	Settings.changed.emit("volume_ambience")
	for place: String in Sfx.places.PLACES:
		Sfx.set_room(place, Sfx.places.PLACES[place]["size"])
		await _pause(2.5)
		_mark(place)
		Sfx.play_at("clap", _speaker, 6.0)
		await _pause(3.5)

## The same line in every style, then through the announcer.
func _scene_voices() -> void:
	Settings.volume_ambience = 0.0
	Settings.changed.emit("volume_ambience")
	Sfx.set_room("great_hall", 20.0)
	await _pause(2.0)
	for i in 2:
		var line := _voice(i)
		for style in ["face", "phone_far", "pa"]:
			_speaker.position.z = -0.6 if style == "phone_far" else -2.5
			_mark("%s %d" % [style, i])
			Sfx.speak_at(line, _speaker, style)
			await _pause(line.get_length() + 2.0)
		_mark("announcer %d" % i)
		Sfx.announcement_started.connect(func(_s: float) -> void: _mark("words %d" % i), CONNECT_ONE_SHOT)
		await Sfx.announce(line, _arg("text%d" % i))
		await _pause(2.5)

## Steady tones that end in every way there is.
func _scene_stops() -> void:
	Sfx.set_room("archive", 20.0)
	Settings.volume_ambience = 0.0
	Settings.changed.emit("volume_ambience")
	await _pause(2.0)
	for way in ["stop 0.2", "stop 0.02", "node gone", "native stop"]:
		var node := Node3D.new()
		add_child(node)
		node.position = Vector3(1, 1.6, -2)
		var p := Sfx.play_loop("dial_tone", node, 12.0)
		await _pause(1.5)
		_mark(way)
		match way:
			"stop 0.2":
				Sfx.stop(p)
			"stop 0.02":
				Sfx.stop(p, 0.02)
			"node gone":
				node.queue_free()
			"native stop":
				p.stop()
		await _pause(1.0)
		if is_instance_valid(node):
			node.queue_free()

## How far music and air step back under a voice, and how fast.
func _scene_duck() -> void:
	Sfx.set_room("reactor_crypt", 20.0)
	Sfx.set_mood(0.6)
	await _pause(6.0)
	var line := _voice(0)
	Sfx.speak_at(line, _speaker, "face")
	for i in int((line.get_length() + 5.0) * 4.0):
		_mark("%.1f" % AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")))
		await _pause(0.25)

## Everything at once. The limiter has to hold.
func _scene_crowd() -> void:
	Sfx.set_room("foundry", 20.0)
	Sfx.set_mood(1.0)
	await _pause(6.0)
	_mark("crowd")
	for k in 12:
		for id: String in ["klaxon", "blast_close", "crowbar_hit_metal", "forge_hammer", "glass_break", "steam_burst", "attention", "room_fanfare"]:
			Sfx.play_at(id, _speaker, 6.0)
		Sfx.speak_at(_voice(k % 2), _speaker, "pa")
		await _pause(0.4)
	await _pause(3.0)

## A tone on the bus of the microphone: the recorder hears it, nobody else.
func _scene_mic() -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.stream_of("dial_tone", true)
	p.bus = &"Mic"
	add_child(p)
	var capture := AudioServer.get_bus_effect(AudioServer.get_bus_index(&"Mic"), 0) as AudioEffectCapture
	p.play()
	await _pause(0.5)
	_mark("tone")
	capture.clear_buffer()
	await _pause(0.5)
	var top := 0.0
	for v in capture.get_buffer(capture.get_frames_available()):
		top = maxf(top, absf(v.x))
	_mark("captured %.4f" % top)
	await _pause(1.0)

## The score through all its tensions, and over its end.
func _scene_score() -> void:
	Settings.volume_music = 1.0
	Settings.changed.emit("volume_music")
	for step in [0.0, 0.25, 0.5, 0.75, 1.0]:
		Sfx.set_mood(step)
		_mark("tension %.2f" % step)
		await _pause(36.0)
	await _pause(20.0)

## A minute in the keep: forecourt, gallery, a room, people, a call, the announcer.
func _scene_walk() -> void:
	var desk := Node3D.new()
	add_child(desk)
	_mark("title")
	Sfx.play("title_sting")
	Sfx.set_room("forecourt", 60.0)
	await _pause(7.0)
	Sfx.set_mood(0.1)
	await _steps("gravel", 8)
	_mark("gallery")
	Sfx.set_room("gallery", 28.0)
	await _steps("stone", 9)
	desk.position = Vector3(0, 1.5, -4)
	Sfx.play_at("door_open", desk)
	await _pause(1.0)
	_mark("alchemy_lab")
	Sfx.set_room("alchemy_lab", 20.0)
	Sfx.play_loop("glass_bubbles", desk, 0.0, Vector3(0, 0, -8))
	Sfx.play_loop("typing", desk, 0.0, Vector3(-2, -0.5, 1))
	Sfx.play_loop("machine_hum", desk, -14.0, Vector3(2, -0.8, 1))
	await _steps("large_grey_tiles", 6)
	var bell := Sfx.play_at("phone_ring", desk, 0.0, true)
	await _pause(3.2)
	Sfx.stop(bell)
	Sfx.play_at("phone_pickup", desk)
	await _pause(0.8)
	_mark("face")
	_speaker.position = Vector3(0.6, 1.6, -2.5)
	Sfx.speak_at(_voice(0), _speaker, "face")
	await _pause(_voice(0).get_length() + 0.4)
	_mark("handset")
	Sfx.speak_at(_voice(1), _speaker, "phone_far")
	await _pause(_voice(1).get_length() + 0.3)
	Sfx.play_at("phone_hangup", desk)
	Sfx.play_at("success", desk)
	await _pause(2.0)
	_mark("trouble")
	Sfx.set_mood(0.85)
	Sfx.play_at("alarm_error", desk)
	await _pause(8.0)
	_mark("announcer")
	await Sfx.announce(_voice(1), _arg("text1"))
	await _pause(3.0)

func _steps(surface: String, count: int) -> void:
	for i in count:
		Sfx.step(surface, 0.7)
		await _pause(0.52)
