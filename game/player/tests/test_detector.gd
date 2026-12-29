extends Node
## Hands-free: when it hears a person, and when it hears only a room.

const Detector := preload("res://player/voice_detector.gd")

class SilentRecorder extends "res://player/voice_recorder.gd":
	func start() -> String: return ""
	func stop() -> void: pass

var _ear: Detector
var _began := 0
var _ended := 0
var _off := 0
var _bytes := 0

func _make() -> void:
	_began = 0
	_ended = 0
	_off = 0
	_bytes = 0
	_ear = Detector.new()
	_ear.recorder.free()
	_ear.recorder = SilentRecorder.new()
	add_child(_ear)
	_ear.began.connect(func(first: PackedByteArray) -> void:
		_began += 1
		_bytes = first.size())
	_ear.went_on.connect(func(pcm: PackedByteArray) -> void: _bytes += pcm.size())
	_ear.ended.connect(func() -> void: _ended += 1)
	_ear.called_off.connect(func() -> void: _off += 1)

## Sound of one loudness, in the pieces in which a microphone gives it.
func _hear(seconds: float, db: float) -> void:
	var loud := db_to_linear(db) * 1.414
	var left := int(seconds * 16000.0)
	while left > 0:
		var n := mini(left, 533)
		var pcm := PackedByteArray()
		pcm.resize(n * 2)
		for i in n:
			pcm.encode_s16(i * 2, int(sin(i * 0.2) * loud * 32767.0))
		_ear.hear(pcm)
		left -= n

func _wait(seconds: float) -> void:
	for i in int(seconds / 0.05):
		_ear._process(0.05)

func test_a_sentence_is_heard_whole_and_ends_with_a_pause() -> String:
	_make()
	_ear.turn(true)
	_hear(1.0, -58.0)
	var ready := _ear.state
	_hear(1.4, -24.0)
	var hearing := _ear.state
	_hear(0.5, -58.0)      # a breath between two words
	_hear(0.6, -26.0)
	var once := _ended
	_hear(1.2, -58.0)
	var length := _bytes / 32000.0
	_ear.free()
	if ready != "listening": return "it does not get ready: %s" % ready
	if hearing != "hearing" or _began != 1: return "a voice is not noticed: %s, %d" % [hearing, _began]
	if once != 0: return "a breath ends the sentence"
	if _ended != 1: return "it ended %d times" % _ended
	return "" if length > 2.5 and length < 4.2 else "%.1f s arrived of a sentence of 2.5" % length

func test_a_loud_room_and_a_short_knock_are_no_voice() -> String:
	_make()
	_ear.turn(true)
	_hear(1.0, -34.0)       # a fan stands beside it
	_hear(4.0, -30.0)
	var fan := _began
	_hear(0.06, -8.0)
	_hear(1.0, -34.0)
	var knock := _began
	_hear(0.6, -14.0)
	var voice := _began
	_ear.free()
	if fan != 0: return "a fan calls the manager"
	if knock != 0: return "a knock on the desk calls the manager"
	return "" if voice == 1 else "nobody is heard over the fan"

func test_it_is_deaf_while_the_game_speaks() -> String:
	_make()
	_ear.turn(true)
	_hear(1.0, -58.0)
	_ear.mute(true)
	_wait(2.0)
	_hear(2.0, -20.0)
	var during := _began
	_ear.mute(false)
	_wait(0.2)
	_hear(0.5, -20.0)       # the echo in the room
	var after := _began
	_wait(0.6)
	_hear(0.5, -20.0)
	var then := _began
	_ear.mute(true)
	var off := _off
	_ear.free()
	if during != 0: return "it hears the voices of the game"
	if after != 0: return "it hears their echo"
	if then != 1: return "it stays deaf"
	return "" if off == 1 else "a voice that begins in the middle does not call it off"

func test_off_is_off() -> String:
	_make()
	_hear(2.0, -10.0)
	var before := _began
	_ear.turn(true)
	_hear(1.0, -58.0)
	_hear(0.5, -20.0)
	_ear.turn(false)
	var off := _off
	_hear(2.0, -10.0)
	var state := _ear.state
	_ear.free()
	return "" if before == 0 and _began == 1 and off == 1 and state == "" else "before %d, began %d, called off %d, %s" % [before, _began, off, state]
