extends Node
## Gives a voice to what happens in the keep when no module plays a sound for it: people type and snore, the hearth of a
## hall burns, a finished job rings a bell. It listens to Bus and compares the rooms and desks with what they should
## sound like, so it does not matter in which order things are built, closed or rebuilt.

const LOOK := 0.5             ## seconds between two comparisons
const OUTSIDE := 20.5         ## metres from the middle of the keep: further out without a room is the forecourt
const TITLE_AFTER := 1.6
const SCORE_AFTER := 9.0
const TYPING: Array[String] = ["typing", "typing_slow", "typing_fast"]

## Loops in the pieces of each room: id, dB, place in room space.
const PIECES := {
	"great_hall": [["fire_crackle", 0.0, Vector3(0, 1.0, -18.5)], ["torch", 0.0, Vector3(-6, 2.4, -7)], ["torch", 0.0, Vector3(6, 2.4, -7)]],
	"alchemy_lab": [["glass_bubbles", 0.0, Vector3(0, 1.6, -17.5)], ["fluoro_hum", -4.0, Vector3(0, 4.0, -8)]],
	"reactor_crypt": [["core_hum", 0.0, Vector3(0, 2.0, -17)], ["steam_hiss", -6.0, Vector3(-5.5, 1.0, -9)]],
	"archive": [["clock_tick", 2.0, Vector3(4.5, 1.6, -16.5)]],
	"signals_room": [["radio_static", -4.0, Vector3(-2, 1.6, -18)], ["morse", -8.0, Vector3(3, 1.5, -17)]],
	"foundry": [["forge", 0.0, Vector3(0, 1.2, -18)], ["fan_big", -6.0, Vector3(5.5, 4.0, -10)]],
	"observatory": [["orrery", 0.0, Vector3(0, 2.4, -17)]],
	"glasshouse": [["water_trickle", -2.0, Vector3(-4.5, 0.8, -12)], ["fan_small", -4.0, Vector3(4.5, 3.5, -9)]],
	"guard_room": [["torch", 0.0, Vector3(-5.5, 2.4, -8)], ["fire_crackle", -4.0, Vector3(0, 1.0, -18.5)]],
}

var level: Level

var _wait := 0.0
var _pieces := {}             ## session id -> {room, theme, players}
var _desks := {}              ## window id -> {node, id, player}
var _looks := {}              ## session id -> the look that was heard last
var _building: AudioStreamPlayer
var _here := ""
var _focus := ""

func _ready() -> void:
	Bus.build_progress.connect(_on_build_progress)
	Bus.level_ready.connect(_on_level_ready)
	Bus.room_entered.connect(_on_room_entered)
	Bus.room_left.connect(func(_id: String) -> void: _here = "")
	Bus.agent_changed.connect(_on_agent_changed)
	Bus.look_changed.connect(_on_look_changed)
	Bus.focus_changed.connect(_on_focus_changed)
	Bus.toast.connect(_on_toast)
	Bus.terminal_opened.connect(func(_w: String) -> void: Sfx.play("crt_on", -8.0))
	Bus.terminal_closed.connect(func(_w: String) -> void: Sfx.play("crt_off", -8.0))
	Bus.build_mode_changed.connect(func(on: bool, _s: String) -> void: Sfx.play("ui_open" if on else "ui_close"))

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not is_instance_valid(level):
		return
	_wait = LOOK
	_match_rooms()
	_match_desks()
	_match_ears()

# --- the start ------------------------------------------------------------------------------------------------------------

func _on_build_progress(_stage: String, fraction: float, _detail: String) -> void:
	if _building or is_instance_valid(level) or fraction >= 1.0:
		return
	_building = AudioStreamPlayer.new()
	_building.stream = Sfx.stream_of("build_loop", true)
	_building.bus = &"UI"
	_building.volume_db = -40.0
	add_child(_building)
	_building.play()
	create_tween().tween_property(_building, "volume_db", Sfx.level_of("build_loop"), 2.5)

func _on_level_ready() -> void:
	var found := get_tree().root.find_children("*", "Level", true, false)
	var before := level
	level = found[-1] if not found.is_empty() else null
	for p in get_tree().get_nodes_in_group("player"):
		if p.has_signal("footstep") and not p.is_connected("footstep", _on_step):
			p.connect("footstep", _on_step)
		if p.has_signal("landed") and not p.is_connected("landed", _on_landed):
			p.connect("landed", _on_landed)
	if level and level != before and level.has_signal("room_opened"):
		level.connect("room_opened", func(_id: String) -> void: Sfx.play("room_fanfare", -6.0))
	for id: String in Store.looks:
		if not _looks.has(id):
			_looks[id] = Store.looks[id]
	if _building:
		var over := _building
		_building = null
		Sfx.play("build_done")
		var t := create_tween()
		t.tween_property(over, "volume_db", -60.0, 1.2)
		t.tween_callback(over.queue_free)
		get_tree().create_timer(TITLE_AFTER).timeout.connect(func() -> void: Sfx.play("title_sting"))
	get_tree().create_timer(SCORE_AFTER).timeout.connect(func() -> void: Sfx.score.start())

func _on_step(surface: String, strength: float) -> void:
	Sfx.step(surface, strength)

func _on_landed(speed: float) -> void:
	Sfx.play("land", clampf(linear_to_db(speed / 7.0), -14.0, 3.0))

# --- rooms ----------------------------------------------------------------------------------------------------------------

func _match_rooms() -> void:
	var seen := {}
	for r: Room in level.rooms():
		var id: String = r.session.get("id", "")
		seen[id] = true
		var old: Dictionary = _pieces.get(id, {})
		if not old.is_empty() and is_same(old["room"], r) and old["theme"] == r.theme:
			continue
		_silence(id)
		var players: Array = []
		for row: Array in PIECES.get(r.theme, []):
			players.append(Sfx.play_loop(row[0], r, row[1], row[2]))
		_pieces[id] = {"room": r, "theme": r.theme, "players": players}
	for id: String in _pieces.keys():
		if not seen.has(id):
			_silence(id)

func _silence(id: String) -> void:
	for p: Variant in _pieces.get(id, {}).get("players", []):
		if is_instance_valid(p):
			Sfx.stop(p, 0.8)
	_pieces.erase(id)

func _on_room_entered(id: String) -> void:
	_here = id
	_match_ears()

func _match_ears() -> void:
	if not is_instance_valid(level):
		return
	var room := level.room(_here) if _here != "" else null
	if room:
		Sfx.set_room(room.theme, room.size.z)
		return
	var at := Sfx.ear()
	var out := maxf(absf(at.x), absf(at.z)) > OUTSIDE
	Sfx.set_room("forecourt" if out else "gallery", 60.0 if out else 28.0)

func _on_look_changed(id: String, look: Dictionary, _by: String) -> void:
	var old: Dictionary = _looks.get(id, {})
	_looks[id] = look
	var room := level.room(id) if is_instance_valid(level) else null
	if room == null:
		return
	var props: int = (look.get("props", []) as Array).size() - (old.get("props", []) as Array).size()
	if look.get("theme", "") != old.get("theme", ""):
		Sfx.play_at("room_change", room)
	elif props != 0:
		Sfx.play_at("prop_place" if props > 0 else "prop_remove", room)
	else:
		Sfx.play_at("relay", room)

# --- desks ----------------------------------------------------------------------------------------------------------------

## What one hears from somebody at the desk for as long as nothing changes.
static func desk_loop(window: String, agent: Dictionary) -> String:
	if agent.is_empty():
		return ""
	if agent.get("state", "") == "working":
		return TYPING[Palette.hash_of(window) % TYPING.size()]
	if People.is_asleep(agent):
		return "snore" if Palette.hash_of(window) % 3 == 0 else "breath_sleep"
	return ""

func _match_desks() -> void:
	var seen := {}
	for w in Store.agents():
		var id: String = w["id"]
		var desk: Node3D = level.station(id)
		if desk == null:
			continue
		seen[id] = true
		var want := desk_loop(id, w["agent"])
		var old: Dictionary = _desks.get(id, {})
		if not old.is_empty() and is_same(old["node"], desk) and old["id"] == want:
			continue
		_hush(id)
		_desks[id] = {"node": desk, "id": want, "player": Sfx.play_loop(want, desk, 0.0, Vector3(0, 0.9, -0.2)) if want != "" else null}
	for id: String in _desks.keys():
		if not seen.has(id):
			_hush(id)

func _hush(id: String) -> void:
	var p: Variant = _desks.get(id, {}).get("player")
	if is_instance_valid(p):
		Sfx.stop(p, 0.4)
	_desks.erase(id)

func _on_agent_changed(window: String, agent: Dictionary, previous: String) -> void:
	_wait = 0.0
	var state: String = agent.get("state", "")
	var desk: Node3D = level.station(window) if is_instance_valid(level) and Store.windows.has(window) else null
	if desk == null or state == previous:
		return
	match state:
		"done":
			if previous == "working":
				Sfx.play_at("success", desk)
		"needs_input":
			Sfx.play_at("attention", desk)
		"errored":
			Sfx.play_at("alarm_error", desk)
		"limit_reached":
			Sfx.play_at("machine_stop", desk)

func _on_toast(_text: String, urgency: String) -> void:
	var bad := urgency == "error"
	Sfx.play("ui_deny" if bad else "ui_toast")

func _on_focus_changed(target: Dictionary) -> void:
	var now := "%s/%s/%s" % [target.get("kind", ""), target.get("window", ""), target.get("title", "")]
	if now == _focus:
		return
	_focus = now
	if target.get("kind", "") != "":
		Sfx.play("ui_focus")
