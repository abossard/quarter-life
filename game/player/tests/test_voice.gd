extends Node
## The recorder's resampler: right length, right pitch, nothing folded back from above 8 kHz.

const Recorder := preload("res://player/voice_recorder.gd")

func _through(rate: float, pitch: float, piece: int) -> PackedFloat32Array:
	var r := Recorder.new()
	add_child(r)
	var out := PackedFloat32Array()
	r.chunk.connect(func(pcm: PackedByteArray) -> void:
		for i in pcm.size() / 2:
			out.append(pcm.decode_s16(i * 2) / 32767.0))
	r.begin(rate)
	var t := 0
	while t < int(rate):
		var buf := PackedVector2Array()
		for i in mini(piece, int(rate) - t):
			buf.append(Vector2.ONE * 0.5 * sin(TAU * pitch * (t + i) / rate))
		r.feed(buf)
		t += piece
	r.free()
	return out

func _rms(s: PackedFloat32Array) -> float:
	var sum := 0.0
	for i in range(200, s.size() - 200):
		sum += s[i] * s[i]
	return sqrt(sum / (s.size() - 400))

func test_keeps_a_voice_and_drops_what_is_too_high() -> String:
	for rate: float in [44100.0, 48000.0, 96000.0]:
		var s := _through(rate, 440.0, 512)
		if absi(s.size() - 16000) > 60: return "%d samples for one second at %d" % [s.size(), rate]
		if absf(_rms(s) - 0.3536) > 0.01: return "440 Hz comes out at %.3f from %d" % [_rms(s), rate]
		var turns := 0
		for i in range(1, s.size()):
			if s[i - 1] < 0.0 and s[i] >= 0.0: turns += 1
		if absi(turns - 440) > 3: return "440 Hz became %d Hz at %d" % [turns, rate]
		var high := _rms(_through(rate, 11000.0, 512))
		if high > 0.01: return "11 kHz folds back at %.3f from %d" % [high, rate]
	return ""

func test_pieces_do_not_matter() -> String:
	var a := _through(48000.0, 300.0, 4800)
	var b := _through(48000.0, 300.0, 333)
	for i in mini(a.size(), b.size()):
		if absf(a[i] - b[i]) > 0.001: return "differs at %d" % i
	return ""

class InAPage extends "res://player/voice_recorder.gd":
	var ear := "asking"
	func _ear_state() -> String: return ear

## The engine plays its own silence into the recorder while the browser still asks. Who counts that believes that somebody listens.
func test_nothing_is_heard_before_the_browser_opens_the_microphone() -> String:
	_pretend()
	var r := InAPage.new()
	add_child(r)
	r.start()
	var seen := {}
	for state: String in ["asking", "opening", "on"]:
		r.ear = state
		var end := Time.get_ticks_msec() + 300      # sound keeps to the real clock
		while Time.get_ticks_msec() < end:
			await get_tree().process_frame
		seen[state] = r.seconds > 0.0
	r.free()
	_real()
	return "" if seen == {"asking": false, "opening": false, "on": true} else "sound came in: %s" % seen

## A microphone that opens as the test says, because here is none. _turns tells what became of it, and _voice speaks into the buffer.
var _turns: Array[bool] = []
var _works := true
var _voice: AudioStreamPlayer
var _said := 0                ## frames that went into the buffer of _voice
var _room := 0                ## how many it takes

func _pretend() -> void:
	_turns = []
	_works = true
	Recorder._is_open = false
	Recorder._failed = 0
	Recorder._switch = func(on: bool) -> Error:
		if on != Recorder._is_open: _turns.append(on)
		return OK if _works or not on else FAILED
	_voice = AudioStreamPlayer.new()
	_voice.stream = AudioStreamGenerator.new()
	_voice.bus = &"Mic"
	add_child(_voice)
	Recorder._open_bus()
	_voice.play()
	_said = 0
	_room = (_voice.get_stream_playback() as AudioStreamGeneratorPlayback).get_frames_available()

func _real() -> void:
	_voice.free()
	Recorder._switch = AudioServer.set_input_device_active
	Recorder._is_open = false

## Sound keeps to the real clock, and where a machine has much to do it even comes later. So this goes on until so much of it has gone through.
func _speak(seconds: float, loud := 0.4) -> void:
	var into := _voice.get_stream_playback() as AudioStreamGeneratorPlayback
	var rate := (_voice.stream as AudioStreamGenerator).mix_rate
	var heard := _said - (_room - into.get_frames_available()) + int(seconds * rate)
	var begun := Time.get_ticks_msec()
	while Time.get_ticks_msec() < begun + seconds * 1000.0 or _said - (_room - into.get_frames_available()) < heard and Time.get_ticks_msec() < begun + 20000:
		for i in into.get_frames_available():
			into.push_frame(Vector2.ONE * sin(i * 0.1) * loud)
			_said += 1
		await get_tree().process_frame

## Lets the clock of the game go on, by which the microphone is shut.
func _later(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _two() -> Array[Recorder]:
	var out: Array[Recorder] = [Recorder.new(), Recorder.new()]
	for r in out: add_child(r)
	return out

## Hands-free listens all the time, and a key records in between. Both hear every word, and who stops takes nothing from the other.
func test_two_who_listen_at_once() -> String:
	_pretend()
	var two := _two()
	var always := two[0]
	var key := two[1]
	always.start()
	await _speak(0.3)
	key.start()
	var before := always.seconds
	await _speak(0.5)
	key.stop()
	var both := always.seconds - before
	var out := ""
	if not key.heard or not always.heard or key.seconds < 0.2 or absf(both - key.seconds) > 0.01: out = "one heard %.2f s, the other %.2f s" % [key.seconds, both]
	await _later(Recorder.SHUT + 0.1)
	if Recorder._listening != [always] or not Recorder._is_open: out = "the key took the microphone along"
	var was := always.seconds
	key.free()
	await _speak(0.3)
	if always.seconds < was + 0.1: out = "nobody hears after the key"
	always.free()
	await _later(Recorder.SHUT + 0.1)
	if _turns != [true, false]: out = "the microphone was opened and shut like this: %s" % [_turns]
	_real()
	return out

## Who lets go too early presses again. A microphone that is shut and opened for that is deaf meanwhile.
func test_a_key_that_comes_back_at_once_finds_the_microphone_open() -> String:
	_pretend()
	var two := _two()
	two[0].start()
	await _speak(0.2)
	two[0].stop()
	await get_tree().process_frame
	two[1].start()
	await _later(Recorder.SHUT + 0.1)
	var turns := _turns.duplicate()
	for r in two: r.free()
	await _later(Recorder.SHUT + 0.1)
	_real()
	return "" if turns == [true] and _turns == [true, false] else "it was opened and shut like this: %s, then %s" % [turns, _turns]

## The engine has a moment of the old sound on its way when the microphone opens. It is not for the new one, who would believe that a
## microphone works which gives nothing.
func test_a_new_one_gets_nothing_of_the_time_before() -> String:
	_pretend()
	var r := Recorder.new()
	add_child(r)
	await _speak(0.2)
	r.start()
	var from := Recorder._capture.get_pushed_frames()
	await _speak(0.3)
	r.stop()
	var got := roundi(r.seconds * AudioServer.get_mix_rate())
	var came := Recorder._capture.get_pushed_frames() - from
	r.free()
	await _later(Recorder.SHUT + 0.1)
	_real()
	return "" if got > 0 and came - got >= Recorder.OLD else "of %d frames it got %d" % [came, got]

## One failure, for example because another program has the microphone, is not the end of hands-free. And one that is shut gives no sound,
## while the engine repeats its last moment for ever.
func test_a_microphone_that_did_not_open_is_tried_again() -> String:
	_pretend()
	_works = false
	var r := Recorder.new()
	add_child(r)
	r.start()
	await _speak(0.3)
	var out := "" if r.seconds == 0.0 else "%.2f s of sound from a microphone that is shut" % r.seconds
	var tries := _turns.size()
	_works = true
	await _speak(0.2)
	if _turns.size() != tries: out = "it is asked with each picture"
	Recorder._failed -= int(Recorder.AGAIN * 1000.0)
	await _speak(0.3)
	if not r.heard: out = "nobody tries again"
	r.free()
	await _later(Recorder.SHUT + 0.1)
	if _turns.back(): out = "it stays open"
	_real()
	return out

## Somebody pulled the microphone out while hands-free was on. The key hears nothing, and the next one gets a new one.
func test_a_dumb_microphone_is_opened_anew() -> String:
	_pretend()
	var two := _two()
	two[0].start()
	await _speak(0.2)
	two[1].start()
	await _speak(0.2)
	two[1].stop()
	var out := "" if _turns == [true] else "a good one is opened anew: %s" % [_turns]
	await _speak(1.2, 0.0)       # what was said is still on its way
	two[1].start()
	await _speak(0.6, 0.0)
	two[1].stop()
	for i in 2: await get_tree().process_frame
	if two[1].heard or _turns != [true, false, true]: out = "it was opened and shut like this: %s" % [_turns]
	for r in two: r.free()
	await _later(Recorder.SHUT + 0.1)
	_real()
	return out

## The page says that the microphone was pulled out. Who was in the middle of a sentence hears the silence, by which hands-free knows that
## it is over, and the next key gets a new one at once.
func test_a_microphone_that_is_gone_ends_the_sentence() -> String:
	_pretend()
	var always := InAPage.new()
	var key := InAPage.new()
	for r: InAPage in [always, key]:
		r.ear = "on"
		add_child(r)
	always.start()
	await _speak(0.2)
	for r: InAPage in [always, key]: r.ear = "gone"
	var before := always.seconds
	await _speak(0.3, 0.0)
	var out := "" if always.seconds > before + 0.1 and always.trouble() == "" else "no silence comes in, so nothing ever ends"
	key.start()
	if _turns != [true, false, true]: out = "the next key gets the old one: %s" % [_turns]
	for r: InAPage in [always, key]: r.free()
	await _later(Recorder.SHUT + 0.1)
	_real()
	return out

## Somebody may free or stop a recorder because of what another one has heard. The rest still hears everything, and in its order.
func test_who_goes_in_the_middle_of_a_piece_disturbs_nobody() -> String:
	_pretend()
	var list := _two()
	list.append_array(_two())
	var heard: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	for r in list: r.start()
	list[3].chunk.connect(func(pcm: PackedByteArray) -> void: heard[1].append_array(pcm))
	list[0].chunk.connect(func(pcm: PackedByteArray) -> void:
		heard[0].append_array(pcm)
		if heard[0].size() > 3200 and is_instance_valid(list[1]):
			OS.delay_msec(60)       # so that more has come in already
			list[1].free()
			list[2].stop())
	await _speak(0.5)
	list[0].stop()
	list[3].stop()
	var out := "" if heard[0].size() > 6400 and heard[0] == heard[1] else "the first hears %d bytes, the last %d%s" % [heard[0].size(), heard[1].size(), " in another order" if heard[0].size() == heard[1].size() else ""]
	for r: Variant in list:
		if is_instance_valid(r): r.free()
	await _later(Recorder.SHUT + 0.1)
	_real()
	return out

func test_meter() -> String:
	var r := Recorder.new()
	add_child(r)
	r.begin(48000.0)
	var quiet := PackedVector2Array()
	quiet.resize(4800)
	r.feed(quiet)
	if r.heard or r.level > 0.0: return "silence counts as sound"
	quiet.fill(Vector2.ONE * 0.5)
	r.feed(quiet)
	var out := "" if r.heard and r.level > 0.7 and absf(r.seconds - 0.2) < 0.001 else "level %.2f, %.2f s" % [r.level, r.seconds]
	r.free()
	return out
