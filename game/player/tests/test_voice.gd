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
	var r := InAPage.new()
	add_child(r)
	r._open_bus()
	r._capture.clear_buffer()
	r.begin(AudioServer.get_mix_rate())
	var seen := {}
	for state: String in ["asking", "opening", "on"]:
		r.ear = state
		var end := Time.get_ticks_msec() + 300      # sound keeps to the real clock
		while Time.get_ticks_msec() < end:
			await get_tree().process_frame
		seen[state] = r.seconds > 0.0
	r.free()
	return "" if seen == {"asking": false, "opening": false, "on": true} else "sound came in: %s" % seen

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
