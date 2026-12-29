extends Node
## The score: four stems that run in step. The tension decides which of them one hears. When nothing is wrong for a
## while, the music rests, so that somebody who works here all day can stand it.

const STEMS: Array[String] = ["music_pads", "music_pulse", "music_bells", "music_tense"]
## Loudness of each stem (0 to 1) at the tensions 0, 0.25, 0.5, 0.75 and 1.
const MIX := {
	"music_pads": [0.85, 0.9, 0.9, 0.8, 0.7],
	"music_pulse": [0.0, 0.25, 0.85, 1.0, 1.0],
	"music_bells": [0.9, 0.7, 0.3, 0.0, 0.0],
	"music_tense": [0.0, 0.0, 0.12, 0.7, 1.0],
}
const RISE := 2.5             ## seconds for a stem to come
const FALL := 7.0             ## and to go
const CALM := 0.2             ## under this the music may rest
const PLAYS := 160.0          ## seconds of music, one turn of the score
const RESTS := 150.0          ## seconds of silence after it

var tension := 0.0

var _player: AudioStreamPlayer
var _stream: AudioStreamSynchronized
var _levels := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _calm_for := 0.0
var _on := false

func set_tension(value: float) -> void:
	tension = clampf(value, 0.0, 1.0)
	start()

func start() -> void:
	if _on:
		return
	_on = true
	if _player == null:
		_stream = AudioStreamSynchronized.new()
		_stream.stream_count = STEMS.size()
		for i in STEMS.size():
			_stream.set_sync_stream(i, Sfx.stream_of(STEMS[i], true))
			_stream.set_sync_stream_volume(i, -60.0)
		_player = AudioStreamPlayer.new()
		_player.stream = _stream
		_player.bus = &"Music"
		add_child(_player)

func finish() -> void:
	_on = false

## Silence at once, without the fade.
func cut() -> void:
	_on = false
	_levels.fill(0.0)
	if _player:
		_player.stop()

func resting() -> bool:
	return fmod(_calm_for, PLAYS + RESTS) > PLAYS

static func level_at(stem: String, at: float) -> float:
	var row: Array = MIX[stem]
	var x := clampf(at, 0.0, 1.0) * (row.size() - 1)
	var i := mini(int(x), row.size() - 2)
	return lerpf(row[i], row[i + 1], x - i)

func _process(delta: float) -> void:
	if _player == null or not (_on or _player.playing):
		return
	_calm_for = _calm_for + delta if tension < CALM else 0.0
	var heard := false
	for i in STEMS.size():
		var goal := level_at(STEMS[i], tension) if _on and not resting() else 0.0
		_levels[i] = move_toward(_levels[i], goal, delta / (RISE if goal > _levels[i] else FALL))
		_stream.set_sync_stream_volume(i, linear_to_db(maxf(_levels[i], 0.001)))
		heard = heard or _levels[i] > 0.0
	if heard and not _player.playing:
		_player.play()             # after a rest it comes back at the first bar
	elif not heard and _player.playing:
		_player.stop()
