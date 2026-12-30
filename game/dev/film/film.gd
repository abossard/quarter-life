extends Node
## The studio. It starts the game with the tape of the films, sets everything up for one scene, and shoots it:
##
##   godot --path game --write-movie out.avi --fixed-fps 24 res://dev/film/film.tscn -- --scene=call
##
## tools/film.sh does that for all scenes and makes films of it. A movie holds every frame since the program started, so the
## studio prints which of them belong to the film. Until then nothing is drawn, because drawing is what takes the time.
##
## User arguments: --scene=NAME, --size=1280x720, --quality=, --scale=0.67 (of the 3D picture, FSR), --warm=N frames before the first,
## --missing=FILE (lines without a recording), --only=SECONDS to stop early, --skip=N to go on after N frames, and --critic=1 (see critic.gd).

const FilmCamera := preload("res://dev/film/film_camera.gd")
const FilmRecorder := preload("res://dev/film/film_recorder.gd")
const FilmScene := preload("res://dev/film/film_scene.gd")
const TAPE := "res://dev/fixtures/show.json"
const NOW := 1798550000000.0      ## the clock of the tape, see tools/film/make_show.py
const VISITOR := 726              ## the voice of the person who plays
const WARM := 14                  ## frames for reflections, shadows and mist to settle
const LONGEST := 90.0

var main: Node3D
var cam := FilmCamera.new()
var recorder := FilmRecorder.new()
var scene: FilmScene
var clock := 0.0                  ## seconds since the keep opened
var hours := 0.0                  ## that have passed on the clock of the sessions, on top of that
var hours_per_second := 0.0       ## a time lapse

var _curtain := ColorRect.new()
var _limit := LONGEST
var _skip := int(Net.user_arg("skip"))      ## frames of the film that an earlier run has drawn

func _ready() -> void:
	process_priority = -1000
	var file := "res://dev/film/scenes/%s.gd" % Net.user_arg("scene").validate_filename()
	if not ResourceLoader.exists(file):
		printerr("FILM no scene ", file)
		get_tree().quit(1)
		return
	scene = (load(file) as GDScript).new()
	scene.film = self
	if Net.user_arg("only") != "":
		_limit = float(Net.user_arg("only"))
	var size := Net.user_arg("size").split_floats("x")
	if size.size() == 2:
		get_window().size = Vector2i(int(size[0]), int(size[1]))   # a movie would take the size of the project
	_set_up_game()
	add_child(cam)
	add_child(scene)
	add_child(main)
	_hang_curtain()
	_shoot()

## The settings of a film are for this run: nothing is saved.
func _set_up_game() -> void:
	Settings.auto_quality = false   # a film takes the time that it needs
	Settings.subtitles = true
	Settings.announcer = false
	Settings.voices = true
	Settings.auto_send_voice = true
	Settings.calm = false
	Settings.head_bob = true
	Settings.text_scale = 1.0
	Settings.volume_master = 0.9
	Settings.volume_voice = 1.0
	Settings.volume_music = 0.25
	Settings.volume_ambience = 0.45
	Settings.fov = 74.0
	Settings.welcomed = true        # the manager has said hello, and need not ask whom to hire
	Settings.consent_asked = true
	Settings.aging = true
	Settings.sleep_after = 180.0
	Settings.hands_free = false
	Settings.hold_keys = true
	Settings.press_once = []
	Net.fixture_rooms = scene.rooms()
	main = (load("res://boot/main.tscn") as PackedScene).instantiate()
	main.greets = false
	# Before the HUD wakes up, so that all of it knows only this microphone.
	main.hud.talk.recorder.free()
	main.hud.talk.recorder = recorder

func _hang_curtain() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_curtain.color = Color.BLACK
	_curtain.modulate.a = 0.0
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)

func _process(delta: float) -> void:
	if main and main.playing:
		clock += delta
	elif OS.has_feature("movie"):
		OS.delay_msec(12)       # what loads in the background does not need a thousand empty frames
	hours += hours_per_second * delta
	Store.film_ms = NOW + clock * 1000.0 + hours * 3600000.0

func _shoot() -> void:
	var wide := get_viewport()
	# The game shows itself before its time, and that would be hundreds of pictures for nobody. Not by switching the rendering off
	# as a whole: then what is loaded never reaches the graphics memory, and all waits for ever.
	while not main.playing:
		wide.disable_3d = true
		await get_tree().process_frame
	wide.disable_3d = true
	if Net.user_arg("scale") != "":
		wide.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		wide.scaling_3d_scale = clampf(float(Net.user_arg("scale")), 0.25, 1.0)
	cam.body = main.player
	seed(Palette.hash_of(scene.name))
	main.director.dice.seed = Palette.hash_of(scene.name)
	# Who speaks when, so that one can measure whether it can be heard.
	Bus.subtitle.connect(func(who: String, line: String, seconds: float, _colour: Color) -> void:
		print("FILM says %d %.2f %s: %s" % [Engine.get_process_frames(), seconds, who, line]))
	await scene.set_stage()
	_note_memory("stage is set")
	wide.disable_3d = false
	await get_tree().process_frame
	_note_memory("first frame")
	var warm := int(Net.user_arg("warm")) if Net.user_arg("warm") != "" else WARM
	for i in warm:
		await get_tree().process_frame
	var from := Engine.get_process_frames()
	_note_memory("warm")
	print("FILM start ", from)
	if Net.user_arg("critic") != "":
		var critic := preload("res://dev/film/critic.gd").new()
		critic.film = self
		add_child(critic)
	if _skip > 0:
		_hurry(from + _skip)
	var began := Time.get_ticks_msec()
	var state := {"over": false}
	_act(state)
	var left := _limit
	while not state["over"] and left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
	var to := Engine.get_process_frames()
	print("FILM end ", to, " frames ", to - from, " ms each ", (Time.get_ticks_msec() - began) / maxi(to - from, 1))
	Leave.game(get_tree())

## Without a GPU all of it lies in the memory of the machine, and that is what limits how many can film at once.
func _note_memory(when: String) -> void:
	var rss := 0.0
	var status := FileAccess.open("/proc/self/status", FileAccess.READ)
	if status:
		rss = float(status.get_buffer(4096).get_string_from_ascii().get_slice("VmRSS:", 1).strip_edges().get_slice(" ", 0)) / 1024.0
	var made := 0.0
	for m: int in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		made += Performance.get_monitor(m)
	print("FILM memory, %s: %d MB, of that textures %d, buffers %d, own %d; %d pipelines, %d objects drawn" % [when, rss, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, made, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])

func _act(state: Dictionary) -> void:
	await scene.play()
	state["over"] = true

## Goes quickly through what an earlier run has drawn already, with tiny pictures, so that everything stands where it stood then.
func _hurry(until_frame: int) -> void:
	var wide := get_viewport()
	var mode := wide.scaling_3d_mode
	var share := wide.scaling_3d_scale
	wide.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	wide.scaling_3d_scale = 0.1
	while Engine.get_process_frames() < until_frame - 2:
		await get_tree().process_frame
	wide.scaling_3d_mode = mode
	wide.scaling_3d_scale = share

## A fade from or to black. Await it.
func curtain(to: float, seconds: float) -> void:
	if seconds <= 0.0:
		_curtain.modulate.a = to
		return
	await create_tween().tween_property(_curtain, "modulate:a", to, seconds).finished
