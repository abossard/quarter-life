extends Node
## Everything that one hears. Owner: audio module. Ids, their use and level: SOUNDS.md, written by tools/audio/render.py.
##
##   play        in the head: the screen, your own hands
##   play_at     in the world, at a node; follows it. With loop = true it goes on until stop()
##   speak_at    a voice at a node, in one of the STYLES
##   announce    the keep's announcer
##   set_room    where the ears are: echo, bed, what one hears from afar
##   set_mood    how tense the score is
##
## A sound belongs to its node: when the node goes, the sound fades. Players come from here, never from the caller.
## Loops and speech have a player of their own, freed when they are over: check a kept one with is_instance_valid().

## The announcer starts to talk (after the chime) and will do so for this long.
signal announcement_started(seconds: float)

const Placed := preload("res://audio/placed.gd")
const Places := preload("res://audio/places.gd")
const Score := preload("res://audio/score.gd")
const Cues := preload("res://audio/cues.gd")
const Chopper := preload("res://audio/chopper.gd")

const SOUNDS := "res://audio/sounds/%s.ogg"
const LEAD := 0.25            ## seconds in a loop's file before the loop begins, see tools/audio/ogg.py

## How far a sound carries: at `unit` metres it has the level of the list, at `reach` it is gone.
const CARRIES := {
	"near": {"unit": 2.2, "reach": 18.0}, "mid": {"unit": 4.0, "reach": 34.0},
	"far": {"unit": 7.0, "reach": 60.0}, "sky": {"unit": 30.0, "reach": 0.0},
}
const STYLES := {
	"face": {"bus": &"Voice", "unit": 3.2, "reach": 26.0, "db": 0.0, "cone": 90.0},
	"phone_far": {"bus": &"Phone", "unit": 2.0, "reach": 13.0, "db": 0.0, "cone": 0.0},
	"pa": {"bus": &"PA", "unit": 7.0, "reach": 48.0, "db": 0.0, "cone": 0.0},
}
## Words in the names of materials and surfaces, and the step that they give. The first match counts.
const FLOORS := {
	"grate": "grate", "gravel": "gravel", "grass": "gravel", "ground": "gravel", "water": "water", "puddle": "water",
	"carpet": "carpet", "fabric": "carpet", "leather": "carpet", "rug": "carpet", "wood": "wood", "plank": "wood",
	"metal": "metal", "steel": "metal", "tile": "tile", "marble": "tile", "glass": "tile", "concrete": "tile",
}
const HEADS := 14             ## players for sounds in the head
const BODIES := 40            ## players for short sounds in the world
const RAYS := 6               ## walls that the ears look for in one tick of the physics
const SKIN := 1.4             ## metres round a source in which a hit is its own body and no wall; more for what is big
const DUCK := {"Music": -9.0, "Ambience": -4.0}   ## dB under speech
const SILENT := -80.0

var places := Places.new()
var score := Score.new()
var cues := Cues.new()
var announcing := false

var _list := {}               ## id -> {files, loop, db, bus, far, pitch, vary, seconds, any}
var _streams := {}            ## file, or file + "*" for its looping form -> AudioStream
var _last := {}               ## id -> number of the variation that came last
var _heads: Array[AudioStreamPlayer] = []
var _next_head := 0
var _bodies: Array[Placed] = []
var _lasting: Array[Placed] = []
var _ray := 0
var _duck := 0.0
var _to_warm: Array[String] = []
var _dice := RandomNumberGenerator.new()
var _queue: Array[Dictionary] = []
var _last_step := 0
var _ear := Vector3.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dice.randomize()
	var file := load("res://audio/sounds.json") as JSON
	_list = file.data if file else {}
	for id: String in _list:
		if _list[id]["bus"] != "Music" and _list[id]["seconds"] < 12.0:
			_to_warm.append_array(_list[id]["files"])
	for i in HEADS:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_heads.append(p)
	for i in BODIES:
		var p := Placed.new()
		add_child(p)
		_bodies.append(p)
	for part: Node in [places, score, cues]:
		add_child(part)
	Settings.changed.connect(func(_key: String) -> void: _set_levels())
	AudioServer.bus_layout_changed.connect(_keep_mic_silent)
	_keep_mic_silent()
	_set_levels()

# --- sounds ---------------------------------------------------------------------------------------------------------------

func has(id: String) -> bool:
	return _list.has(id)

func ids() -> Array:
	return _list.keys()

## Seconds of one turn or one shot.
func seconds_of(id: String) -> float:
	return _list[id]["seconds"] if _list.has(id) else 0.0

func level_of(id: String) -> float:
	return _list[id]["db"] if _list.has(id) else 0.0

## In the head, dry.
func play(id: String, volume_db := 0.0) -> void:
	_play_flat(id, volume_db)

func play_at(id: String, node: Node3D, volume_db := 0.0, loop := false) -> AudioStreamPlayer3D:
	return _place(id, node, volume_db, loop, Vector3.ZERO)

## A loop at a point in the space of the node. Rests while nobody is near, ends when the node goes. Stop it with stop().
func play_loop(id: String, node: Node3D, volume_db := 0.0, offset := Vector3.ZERO) -> AudioStreamPlayer3D:
	return _place(id, node, volume_db, true, offset)

func stop(player: AudioStreamPlayer3D, fade := 0.2) -> void:
	if not is_instance_valid(player):
		return
	if player is Placed:
		(player as Placed).let_go(fade)
	else:
		player.stop()

## A step of someone in the keep. surface: a floor of Player.footstep or the id of a material. strength: 0.3 to 1.5.
func footstep(surface: String, node: Node3D, strength := 1.0) -> void:
	_place("step_" + floor_of(surface), node, _strength_db(strength), false, Vector3.ZERO)

## A step of your own.
func step(surface: String, strength := 1.0) -> void:
	# Whoever wires the player twice hears it once.
	var now := int(Store.played * 1000.0)
	if now - _last_step < 60:
		return
	_last_step = now
	_play_flat("step_" + floor_of(surface), _strength_db(strength) - 3.0)
	if _dice.randf() < 0.4:
		_play_flat("cloth", _strength_db(strength) - 8.0)

static func floor_of(surface: String) -> String:
	for word: String in FLOORS:
		if word in surface:
			return FLOORS[word]
	return "stone"

static func _strength_db(strength: float) -> float:
	return clampf(linear_to_db(maxf(strength, 0.05)), -14.0, 4.0)

func _play_flat(id: String, volume_db: float, bus := "") -> AudioStreamPlayer:
	var stream := _pick(id, false)
	if stream == null:
		return null
	var p := _heads[_next_head]
	for i in HEADS:
		var other := _heads[(_next_head + i) % HEADS]
		if not other.playing:
			p = other
			break
	_next_head = (p.get_index() - _heads[0].get_index() + 1) % HEADS
	var s: Dictionary = _list[id]
	p.stream = stream
	p.bus = StringName(bus if bus != "" else s["bus"])
	p.volume_db = float(s["db"]) + volume_db + _dice.randf_range(-1.0, 1.0) * float(s["vary"])
	p.pitch_scale = 1.0 + _dice.randf_range(-1.0, 1.0) * float(s["pitch"])
	p.play()
	return p

func _place(id: String, node: Node3D, volume_db: float, loop: bool, offset: Vector3) -> Placed:
	if node == null:
		return null
	var stream := _pick(id, loop)
	if stream == null:
		return null
	var s: Dictionary = _list[id]
	var p := _own_player() if loop else _free_body()
	var carries: Dictionary = CARRIES.get(s["far"], CARRIES["near"])
	p.unit_size = carries["unit"]
	p.max_distance = carries["reach"]
	# A sound of the screen that is put into the world gets the world's echo.
	p.bus = StringName(s["bus"] if s["bus"] != "UI" else "World")
	p.pitch_scale = 1.0 + _dice.randf_range(-1.0, 1.0) * float(s["pitch"])
	p.offset = offset
	p.rests = loop
	var from := 0.0
	var rise := 0.0
	if loop:
		# Ten fans do not start on the same blade; a bell starts with its first stroke.
		from = LEAD + (_dice.randf() * float(s["seconds"]) if s["any"] else 0.0)
		rise = 0.25 if s["any"] else 0.0
	p.begin(node, stream, float(s["db"]) + volume_db + _dice.randf_range(-1.0, 1.0) * float(s["vary"]), rise, from)
	return p

## Somewhere far off: `at` is where, seen from the ears. At that place it has the level of the list plus volume_db.
func play_afar(id: String, at: Vector3, volume_db := 0.0) -> void:
	var stream := _pick(id, false)
	if stream == null:
		return
	var s: Dictionary = _list[id]
	var p := _free_body()
	p.unit_size = maxf(at.length(), 1.0)
	p.max_distance = 0.0
	p.bus = &"Far"
	p.pitch_scale = 1.0 + _dice.randf_range(-1.0, 1.0) * float(s["pitch"])
	p.offset = _ear + at
	p.begin(null, stream, float(s["db"]) + volume_db)

func _own_player() -> Placed:
	var p := Placed.new()
	p.lasting = true
	add_child(p)
	_lasting.append(p)
	return p

func _free_body() -> Placed:
	var oldest := _bodies[0]
	for p in _bodies:
		if not p.busy:
			return p
		if p.started < oldest.started:
			oldest = p
	oldest.stop()
	return oldest

## One of the variations, never the one that came last.
func _pick(id: String, loop: bool) -> AudioStream:
	if not _list.has(id):
		push_warning("There is no sound called \"%s\"." % id)
		return null
	var files: Array = _list[id]["files"]
	var i := 0
	if files.size() > 1:
		i = _dice.randi() % (files.size() - 1)
		if i >= int(_last.get(id, files.size())):
			i += 1
		_last[id] = i
	return stream_of(files[i], loop)

## The stream of a file in sounds/, by name.
func stream_of(file: String, loop: bool) -> AudioStream:
	var key := file + "*" if loop else file
	if _streams.has(key):
		return _streams[key]
	var path := SOUNDS % file
	var s := load(path) as AudioStreamOggVorbis if ResourceLoader.exists(path) else null
	if s and loop:
		s = s.duplicate() as AudioStreamOggVorbis
		s.loop = true
		s.loop_offset = LEAD if _loops(file) else 0.0
	_streams[key] = s
	return s

func _loops(file: String) -> bool:
	for id: String in [file, file.left(file.rfind("_"))]:
		if _list.has(id) and (_list[id]["files"] as Array).has(file):
			return _list[id]["loop"]
	return false

# --- voices ---------------------------------------------------------------------------------------------------------------

## style: "face" (in the room), "phone_far" (thin, from a handset), "pa" (speaker horn), "announcer" (the whole keep).
func speak_at(stream: AudioStream, node: Node3D, style := "face") -> AudioStreamPlayer3D:
	if stream == null or node == null:
		return null
	if style == "announcer":
		announce(stream)
		return null
	var s: Dictionary = STYLES.get(style, STYLES["face"])
	var p := _own_player()
	p.bus = s["bus"]
	p.unit_size = s["unit"]
	p.max_distance = s["reach"]
	p.emission_angle_enabled = s["cone"] > 0.0
	p.emission_angle_degrees = s["cone"]
	p.emission_angle_filter_attenuation_db = -7.0
	p.begin(node, stream, s["db"])
	if style == "phone_far":
		var line := play_loop("phone_hum", node, -10.0)
		p.tree_exiting.connect(func() -> void: stop(line, 0.05))
	return p

## The keep's announcer: a chime, then the words one by one, evenly, through every loudspeaker. Announcements queue up.
## Pass the text as well when you have it: then the words are cut where they are, not where it is quiet.
## Can be awaited; it returns when she has finished.
func announce(stream: AudioStream, text := "") -> void:
	if stream == null:
		return
	var turn := {"stream": stream, "text": text}
	_queue.append(turn)
	while not is_same(_queue[0], turn):
		await get_tree().process_frame
	announcing = true
	var cut := {}
	var task := WorkerThreadPool.add_task(func() -> void: cut["words"] = Chopper.chop(stream, text), false, "Announcer")
	_play_flat("announcer_chime", 0.0, "Announcer")
	await get_tree().create_timer(1.25).timeout
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var words: AudioStream = cut.get("words", stream)
	var voice := AudioStreamPlayer.new()
	voice.stream = words
	voice.bus = &"Announcer"
	add_child(voice)
	voice.play()
	announcement_started.emit(words.get_length())
	await get_tree().create_timer(words.get_length() + 0.6).timeout
	voice.queue_free()
	_queue.pop_front()
	announcing = not _queue.is_empty()

# --- where and how --------------------------------------------------------------------------------------------------------

## theme: one of Palette.THEMES, "gallery", "forecourt", "office"; size: metres along the longest side.
func set_room(theme: String, size: float) -> void:
	places.enter(theme, size)

## 0 all is well … 1 everything burns.
func set_mood(tension: float) -> void:
	score.set_tension(tension)

func ear() -> Vector3:
	return _ear

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		_ear = camera.global_position
	for p in _bodies:
		if p.busy and not p.follow(delta, _ear):
			p.busy = false
			p.stop()
	for i in range(_lasting.size() - 1, -1, -1):
		if not _lasting[i].follow(delta, _ear):
			_lasting[i].queue_free()
			_lasting.remove_at(i)
	_make_way_for_speech(delta)
	# Streams come in a few at a time, so that the first crowbar swing does not wait for the disk.
	for i in mini(2, _to_warm.size()):
		stream_of(_to_warm.pop_back(), false)

## Looks for walls between the ears and the sources, a few in every tick.
func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var count := _bodies.size() + _lasting.size()
	if camera == null:
		return
	var space := camera.get_world_3d().direct_space_state
	var rays := 0
	for i in count:
		_ray = (_ray + 1) % count
		var p := _bodies[_ray] if _ray < _bodies.size() else _lasting[_ray - _bodies.size()]
		if not p.playing or p.max_distance <= 0.0:
			continue
		var at := p.global_position
		if at.distance_to(_ear) < SKIN:
			p.behind_wall = false
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(_ear, at, 1))
		p.behind_wall = not hit.is_empty() and at.distance_to(hit["position"]) > maxf(SKIN, p.unit_size * 0.8)
		rays += 1
		if rays >= RAYS:
			break

# --- levels ---------------------------------------------------------------------------------------------------------------

func _set_levels() -> void:
	_set_bus("Master", Settings.volume_master, 0.0)
	_set_bus("Speech", Settings.volume_voice, 0.0)
	_set_bus("Music", Settings.volume_music, DUCK["Music"] * _duck)
	_set_bus("Ambience", Settings.volume_ambience, DUCK["Ambience"] * _duck)

func _set_bus(bus: String, volume: float, more_db: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_mute(i, volume <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(volume) + more_db if volume > 0.001 else SILENT)

## Music and air step back while somebody talks, and take their time to return.
func _make_way_for_speech(delta: float) -> void:
	var bus := AudioServer.get_bus_index(&"Speech")
	var loud := maxf(AudioServer.get_bus_peak_volume_left_db(bus, 0), AudioServer.get_bus_peak_volume_right_db(bus, 0))
	var goal := clampf(inverse_lerp(-46.0, -26.0, loud), 0.0, 1.0)
	var before := _duck
	_duck = lerpf(_duck, goal, 1.0 - exp(-delta * (9.0 if goal > _duck else 0.9)))
	if absf(before - _duck) > 0.0005:
		_set_levels()

## The microphone goes to the recorder and never to the loudspeakers, whatever a layout says.
func _keep_mic_silent() -> void:
	var i := AudioServer.get_bus_index(&"Mic")
	if i >= 0 and not AudioServer.is_bus_mute(i):
		AudioServer.set_bus_mute(i, true)
