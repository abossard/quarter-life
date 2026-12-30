extends Node3D
## Starts the game: loading screen, the line to TUIOS, the first world, the keep, its people, and in you go.
## Owner: director module.
##
## User arguments (after --):
##   --fixture=res://…json     play a recorded evening instead of the bridge
##   --quality=low|medium|high for this run only
##   --patience=SECONDS        in a browser: how long the keep may look into its rooms before it opens
##   --autoplay=tour           a camera walks through the keep and shows it, again and again; a movie ends with it
##   --shots=tour|rooms|desks  which pictures tools/shot.sh takes of this scene

const Tour := preload("res://boot/tour.gd")
const QUALITIES: Array[String] = ["low", "medium", "high"]
const FIRST_WORLD := 20.0      ## seconds until the keep opens without having heard from TUIOS
const REVEAL := 12.0           ## the same for the loading screen's exit

var level: Level
var player := Player.new()
var hud := Hud.new()
var director := Director.new()
var keeper := Keeper.new()
var studio := Studio.new()
var pace := Pace.new()
var tour: Tour
var playing := false
var greets := Net.user_arg("autoplay") == "" and Net.user_arg("shots") == ""   ## the title menu, and a welcome from the manager

func _ready() -> void:
	get_tree().auto_accept_quit = false
	LentLetters.lend()
	_fit_window()
	_apply_quality(Net.user_arg("quality"))
	# Nothing to see yet, and the first floor to stand on is still to be laid.
	get_viewport().disable_3d = true
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.name = "Player"
	add_child(player)
	hud.name = "Hud"
	add_child(hud)
	if _is_photo():
		hud.hide()   # nobody watches the drawing, and without a GPU it takes longer than the keep
	hud.set_loading(true)
	add_child(pace)
	await get_tree().process_frame
	await _meet_tuios()
	await _build()
	await _reveal()
	playing = true
	pace.awake = not _is_photo()
	if Net.user_arg("autoplay") != "":
		_start_tour()
	elif greets:
		hud.show_title_menu()
		await hud.play_pressed
		# On the first evening the manager says hello instead.
		if Settings.welcomed or not ManagerOffice.is_manned():
			director.announcer.welcome()
		keeper.welcome()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Leave.game(get_tree())

## Sizes are in real pixels, of which a good display has four where others have one: there the usual window would be tiny.
func _fit_window() -> void:
	var window := get_window()
	if not greets or OS.has_feature("web") or DisplayServer.get_name() == "headless" or window.mode != Window.MODE_WINDOWED:
		return
	var there := Vector2(DisplayServer.screen_get_usable_rect(window.current_screen).size) * 0.92
	var wanted := Vector2(window.size) * maxf(DisplayServer.screen_get_scale(window.current_screen), 1.0)
	window.size = Vector2i(wanted * minf(1.0, minf(there.x / wanted.x, there.y / wanted.y)))
	window.move_to_center()

func _apply_quality(value: String) -> void:
	var i := QUALITIES.find(value) if QUALITIES.has(value) else (int(value) if value.is_valid_int() else -1)
	if i >= 0 and i < QUALITIES.size():
		# Not put(): the choice for one run is not the person's own setting.
		pace.pinned = true
		Settings.quality = i
		Settings.changed.emit("quality")

func _meet_tuios() -> void:
	Bus.build_progress.emit("Winding the tape" if Net.user_arg("fixture") != "" else "Calling TUIOS", 0.0, "")
	Net.hold_tape(true)
	Net.start()
	var left := FIRST_WORLD
	while Net.mode != "none" and int(Store.world.get("rev", 0)) == 0 and left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
	if Net.mode == "none":
		Bus.notice.emit("warn", "Nobody is on the line. Start the keep with the command quarterlife.", -1.0)
	elif int(Store.world.get("rev", 0)) == 0:
		Bus.notice.emit("warn", "TUIOS does not answer yet. Rooms appear when it does.", -1.0)
	elif Store.sessions.is_empty():
		Bus.notice.emit("info", "No sessions yet. Open one in TUIOS, and a room opens here.", -1.0)

func _build() -> void:
	var people := Store.agents()
	Bus.build_progress.emit("Waking the staff", 0.0, "%d %s" % [people.size(), "person" if people.size() == 1 else "people"])
	await CharacterFactory.preload_for(people)
	level = Level.new()
	level.name = "Level"
	add_child(level)
	await level.build()
	player.place(level.spawn_transform())
	player.process_mode = Node.PROCESS_MODE_INHERIT
	director.level = level
	director.player = player
	add_child(director)
	await director.start(true)
	keeper.speech = greets
	keeper.setup(level, director, hud)
	add_child(keeper)
	studio.level = level
	studio.player = player
	studio.hud = hud
	add_child(studio)

## The first frames of a scene are slow, because shaders are made. They happen behind the loading screen.
func _reveal() -> void:
	get_viewport().disable_3d = false
	if not _is_photo() or Net.user_arg("warm") != "":
		var patience := Net.user_arg("patience")
		await level.warm_up(float(patience) if patience.is_valid_float() else Level.PATIENCE)
	Breath.budget = Breath.WALKING
	for i in 4:
		await get_tree().process_frame
	hud.set_loading(false)
	if OS.has_feature("web"):
		print("QUARTERLIFE OPEN")   # for web/play.js and tools/web/visit.js
	if hud.has_signal("entered") and not _is_photo():
		var state := {"in": false}
		hud.connect("entered", func() -> void: state["in"] = true, CONNECT_ONE_SHOT)
		var left := REVEAL
		while not state["in"] and left > 0.0:
			await get_tree().process_frame
			left -= get_process_delta_time()
	Net.hold_tape(false)

func _start_tour() -> void:
	tour = Tour.new()
	tour.level = level
	tour.player = player
	tour.director = director
	add_child(tour)
	while true:
		await tour.play()
		if OS.has_feature("movie"):
			Leave.game(get_tree())
			return

# --- pictures, for tools/shot.sh -------------------------------------------------------------------------------------------

func ready_for_shot() -> bool:
	return playing

## Pictures of the keep alone, without the screen.
func _is_photo() -> bool:
	return Net.user_arg("shots") != "" and Net.user_arg("hud") == ""

func shots() -> Array[Dictionary]:
	hud.visible = Net.user_arg("hud") != ""
	return Tour.stills(self, Net.user_arg("shots"))
