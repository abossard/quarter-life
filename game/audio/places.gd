extends Node
## Where the ears are: how long the walls answer, what the air sounds like, and what happens now and then far off.

## echo: seconds until the room is silent, for a room of its usual size. dull: how much faster the top dies (0 to 1).
## wet: how much of the room one hears. now_and_then: id, seconds between two of them, dB, metres away.
const PLACES := {
	"great_hall": {"bed": "amb_great_hall", "size": 20.0, "echo": 2.2, "dull": 0.45, "wet": 0.24, "now_and_then": [
		["wind_gust", 38.0, -6.0, 14.0], ["bat", 90.0, -4.0, 9.0], ["owl", 120.0, -10.0, 25.0], ["rat_scurry", 70.0, -2.0, 8.0], ["bell_far", 170.0, -8.0, 30.0]]},
	"alchemy_lab": {"bed": "amb_alchemy_lab", "size": 20.0, "echo": 1.0, "dull": 0.35, "wet": 0.17, "now_and_then": [
		["drip", 11.0, -4.0, 7.0], ["glass_clink", 24.0, -6.0, 8.0], ["relay", 26.0, -4.0, 8.0], ["steam_burst", 75.0, -14.0, 12.0]]},
	"reactor_crypt": {"bed": "amb_reactor_crypt", "size": 20.0, "echo": 2.7, "dull": 0.3, "wet": 0.28, "now_and_then": [
		["drip_deep", 9.0, -4.0, 9.0], ["steam_burst", 42.0, -10.0, 10.0], ["relay_bank", 33.0, -6.0, 9.0], ["rat_squeak", 80.0, -4.0, 8.0], ["chain", 100.0, -12.0, 12.0], ["geiger", 60.0, -8.0, 7.0]]},
	"archive": {"bed": "amb_archive", "size": 20.0, "echo": 0.65, "dull": 0.8, "wet": 0.10, "now_and_then": [
		["paper", 21.0, -5.0, 6.0], ["chair_creak", 48.0, -8.0, 8.0], ["rat_scurry", 65.0, -4.0, 7.0], ["moth", 40.0, -3.0, 4.0], ["wind_gust", 80.0, -14.0, 14.0]]},
	"signals_room": {"bed": "amb_signals_room", "size": 20.0, "echo": 0.55, "dull": 0.6, "wet": 0.11, "now_and_then": [
		["relay_bank", 9.0, -8.0, 6.0], ["teletype_line", 34.0, -10.0, 8.0], ["phone_ring_far", 95.0, -10.0, 14.0], ["line_click", 17.0, -8.0, 5.0], ["tape_seek", 60.0, -10.0, 8.0]]},
	"foundry": {"bed": "amb_foundry", "size": 20.0, "echo": 1.8, "dull": 0.4, "wet": 0.24, "now_and_then": [
		["forge_hammer", 12.0, -10.0, 13.0], ["steam_burst", 34.0, -10.0, 10.0], ["chain", 40.0, -8.0, 9.0], ["quench", 75.0, -8.0, 11.0], ["grinder", 60.0, -14.0, 14.0]]},
	"observatory": {"bed": "amb_observatory", "size": 20.0, "echo": 2.5, "dull": 0.25, "wet": 0.25, "now_and_then": [
		["wind_gust", 27.0, -8.0, 14.0], ["owl", 85.0, -8.0, 22.0], ["relay", 45.0, -6.0, 7.0], ["telescope", 110.0, -14.0, 10.0]]},
	"glasshouse": {"bed": "amb_glasshouse", "size": 20.0, "echo": 0.9, "dull": 0.12, "wet": 0.16, "now_and_then": [
		["leaves", 13.0, -4.0, 6.0], ["drip", 7.0, -6.0, 5.0], ["mist", 31.0, -6.0, 7.0], ["moth", 26.0, -4.0, 4.0], ["owl", 130.0, -12.0, 24.0]]},
	"guard_room": {"bed": "amb_great_hall", "size": 20.0, "echo": 1.3, "dull": 0.5, "wet": 0.17, "now_and_then": [
		["chain", 45.0, -10.0, 8.0], ["wind_gust", 60.0, -10.0, 14.0], ["chair_creak", 50.0, -6.0, 7.0], ["rat_squeak", 90.0, -4.0, 8.0]]},
	"office": {"bed": "amb_office", "size": 12.0, "echo": 0.55, "dull": 0.7, "wet": 0.10, "now_and_then": [
		["paper", 26.0, -7.0, 4.0], ["chair_creak", 55.0, -8.0, 5.0], ["phone_ring_far", 120.0, -12.0, 14.0], ["tube_message", 90.0, -12.0, 7.0]]},
	"gallery": {"bed": "amb_gallery", "size": 28.0, "echo": 3.1, "dull": 0.4, "wet": 0.30, "now_and_then": [
		["drip_deep", 24.0, -8.0, 14.0], ["wind_gust", 47.0, -8.0, 18.0], ["door_close", 80.0, -14.0, 24.0], ["phone_ring_far", 70.0, -8.0, 22.0], ["bat", 85.0, -6.0, 10.0],
		["bell_far", 150.0, -8.0, 30.0], ["thunder", 190.0, -8.0, 40.0], ["rat_scurry", 75.0, -4.0, 8.0], ["chain", 110.0, -12.0, 20.0]]},
	"forecourt": {"bed": "amb_forecourt", "size": 60.0, "echo": 0.5, "dull": 0.8, "wet": 0.05, "now_and_then": [
		["owl", 42.0, -4.0, 28.0], ["wind_gust", 24.0, -4.0, 20.0], ["thunder", 80.0, -2.0, 50.0], ["bell_far", 110.0, -4.0, 40.0], ["leaves", 18.0, -4.0, 7.0], ["bat", 70.0, -6.0, 9.0]]},
}
const CROSSFADE := 2.5
## How much of the room each bus gets, against World.
const SHARE := {&"World": 1.0, &"Voice": 0.6, &"PA": 0.9}

var theme := ""
var size := 0.0

var _beds: Array[AudioStreamPlayer] = []
var _front := 0
var _rooms := {}              ## bus -> AudioEffectReverb
var _wait := {}               ## id -> seconds until it is heard again
var _echo := 1.0
var _dull := 0.5
var _wet := 0.0
var _dice := RandomNumberGenerator.new()

func _ready() -> void:
	_dice.randomize()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = &"Ambience"
		p.volume_db = -80.0
		add_child(p)
		_beds.append(p)
	for bus: StringName in SHARE:
		var i := AudioServer.get_bus_index(bus)
		for k in AudioServer.get_bus_effect_count(i) if i >= 0 else 0:
			if AudioServer.get_bus_effect(i, k) is AudioEffectReverb:
				_rooms[bus] = AudioServer.get_bus_effect(i, k)

static func known(id: String) -> String:
	return id if PLACES.has(id) else "gallery"

## Seconds until a sound has died away in a place of this size.
static func echo_of(id: String, metres: float) -> float:
	var place: Dictionary = PLACES[known(id)]
	return place["echo"] * sqrt(clampf(metres / place["size"], 0.25, 4.0))

## The feedback of the effect's combs that gives this echo; their delays are about 31 ms.
static func room_size_for(seconds: float) -> float:
	return clampf((pow(10.0, -3.0 * 0.031 / maxf(seconds, 0.05)) - 0.7) / 0.28, 0.0, 1.0)

func enter(id: String, metres: float) -> void:
	var to := known(id)
	size = metres
	if to == theme:
		return
	theme = to
	var place: Dictionary = PLACES[to]
	_front = 1 - _front
	var p := _beds[_front]
	p.stream = Sfx.stream_of(place["bed"], true)
	if p.stream:
		p.play(_dice.randf() * p.stream.get_length())
	_wait.clear()
	for row: Array in place["now_and_then"]:
		_wait[row[0]] = _dice.randf_range(0.25, 1.2) * float(row[1])

func _process(delta: float) -> void:
	if theme == "":
		return
	var place: Dictionary = PLACES[theme]
	_fade_beds(delta, place)
	_move_walls(delta, place)
	for row: Array in place["now_and_then"]:
		_wait[row[0]] = float(_wait[row[0]]) - delta
		if _wait[row[0]] <= 0.0:
			# Never on a beat: from half to twice the usual time.
			_wait[row[0]] = float(row[1]) * pow(2.0, _dice.randf_range(-1.0, 1.0))
			_from_afar(row)

func _fade_beds(delta: float, place: Dictionary) -> void:
	for i in 2:
		var p := _beds[i]
		if not p.playing:
			continue
		var level := db_to_linear(p.volume_db)
		var goal := db_to_linear(Sfx.level_of(place["bed"])) if i == _front else 0.0
		level = move_toward(level, goal, delta / CROSSFADE)
		p.volume_db = linear_to_db(maxf(level, 0.0001))
		if goal == 0.0 and level <= 0.0:
			p.stop()

## The echo glides to the new room, so that a tail that is still in the air does not break off.
func _move_walls(delta: float, place: Dictionary) -> void:
	var u := 1.0 - exp(-delta * 4.0)
	_echo = lerpf(_echo, echo_of(theme, size), u)
	_dull = lerpf(_dull, place["dull"], u)
	_wet = lerpf(_wet, place["wet"], u)
	for bus: StringName in _rooms:
		var r: AudioEffectReverb = _rooms[bus]
		r.room_size = room_size_for(_echo)
		r.damping = _dull
		r.wet = _wet * SHARE[bus]

func _from_afar(row: Array) -> void:
	var angle := _dice.randf() * TAU
	var at := Vector3(cos(angle), _dice.randf_range(-0.05, 0.35), sin(angle)) * float(row[3]) * _dice.randf_range(0.8, 1.25)
	Sfx.play_afar(row[0], at, float(row[2]))
