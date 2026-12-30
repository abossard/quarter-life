extends Node
## Records the microphone while a key is held and gives 16 kHz, 16-bit, mono pieces of it.
##
## In a browser the page has to know when somebody listens, and it knows why nothing is heard: `Ear` in web/play.js.

signal chunk(pcm16k: PackedByteArray)

const RATE := 16000
const TAPS := 24          ## taps of the low-pass on each side of an output sample, in input samples
const PHASES := 32
const HISTORY := 160      ## bars in the waveform
const BAR := 0.03         ## seconds in a bar
const PATIENCE := 1.5     ## seconds until a silent microphone is reported
const OPENING := 8.0      ## the same for a browser that is still busy opening it: it begins anew with each key
const TAP := 1.0          ## a key that was down for longer was no tap, even if nothing was heard
const DUMB := 0.3         ## seconds of nothing at all, not even noise, after which the microphone is opened anew
const AGAIN := 3.0        ## seconds until one that did not open is tried once more, for whoever listens without a key
const SHUT := 0.2         ## seconds that it stays open after the last one who listened
const OLD := 512          ## frames that are still on their way from the time before it was opened

var recording := false
var seconds := 0.0        ## of sound that arrived
var level := 0.0          ## 0 to 1, falls slowly; for the meter
var bars := PackedFloat32Array()
var heard := false        ## something louder than digital silence came in

# There is one microphone in the engine, and one buffer behind it. So all recorders share them: without a key somebody may listen
# while a key records.
static var _listening: Array[Node] = []   ## all recorders that are on now
static var _capture: AudioEffectCapture
# Brings the sound from the microphone into the buffer. It never stops, also when the microphone is shut: for a player that stops, the
# engine shuts the microphone some pictures later, and then somebody else may have opened it.
static var _mic: AudioStreamPlayer
static var _switch: Callable = AudioServer.set_input_device_active     ## a test puts its own here
static var _is_open := false              ## the microphone, as far as the engine says
static var _failed := 0                   ## when it did not open, in milliseconds of the real clock
static var _old := 0                      ## frames to leave out
static var _sharing := false              ## a piece goes round

var _in_rate := 48000.0
var _tail := PackedFloat32Array()
var _at := 0.0            ## place of the next output sample in _tail
var _kernel: Array[PackedFloat32Array] = []
var _bar_peak := 0.0
var _bar_time := 0.0
var _begun := 0           ## in milliseconds of the real clock

func _ready() -> void:
	bars.resize(HISTORY)

func _exit_tree() -> void:
	stop()

## Opens the microphone. Returns "" or why it cannot.
func start() -> String:
	if Store.is_recorded():
		return "Nobody in a recording can hear you."     # so nobody is asked for a microphone either
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		return "Sound input is switched off in this build."
	if AudioServer.get_input_device_list().is_empty():
		return "I find no microphone."
	_open_bus()
	_share()        # what came until now belongs to the others
	if AudioServer.get_input_device_list().has(Settings.mic_device) and AudioServer.input_device != Settings.mic_device:
		_open(false)
		AudioServer.input_device = Settings.mic_device
	begin(AudioServer.get_mix_rate())
	_listening.erase(self)
	_listening.append(self)
	if not _ear_state() in ["", "on", "opening", "asking"]:
		_open(false)     # a browser that refused is asked once more with each key, and one whose microphone is gone for a new one
	_open(true)
	return ""

## What is the matter with the microphone, in words for the person. "" when nobody knows of anything.
func trouble() -> String:
	return why_not(_ear_state())

## The browser's question whether we may listen is on the screen.
func is_asked_about() -> bool:
	return _ear_state() == "asking"

## Nothing has arrived for so long that nobody should wait for it any more.
func is_too_late(after: float) -> bool:
	return after > (OPENING if _ear_state() == "opening" else PATIENCE) or trouble() != "" and not is_asked_about()

## Why nothing has arrived, `after` so many seconds with the key down. "" when that was only a tap. The clock of the game goes slow where
## pictures are rare, so the real one counts, too.
func why_nothing(after: float) -> String:
	var why := trouble()
	if why == "" and maxf(after, (Time.get_ticks_msec() - _begun) / 1000.0) > TAP:
		why = "The microphone gives no sound. Is it plugged in, and allowed for this app?" if _ear_state() != "opening" else "The microphone is not open yet. Give it a little longer."
	return why

static func why_not(ear: String) -> String:
	return {"asking": "Your browser asks if I may listen. Allow it, then speak again.",
		"refused": "Your browser does not let me listen. You can allow it beside the address.",
		"none": "I find no microphone.",
		"broken": "The microphone does not open. Does another program use it?"}.get(ear, "")

## The object of the page, null everywhere else.
static func _ear() -> Variant:
	return JavaScriptBridge.get_interface("Ear") if Settings.web else null

func _ear_state() -> String:
	var ear: Variant = _ear()
	return str(ear.state) if ear != null else ""

static func _open(on: bool) -> void:
	var ear: Variant = _ear()
	if ear != null:
		ear.listen(on)
	if on and _mic == null:
		_mic = AudioStreamPlayer.new()
		_mic.stream = AudioStreamMicrophone.new()
		_mic.bus = &"Mic"
		Sfx.add_child(_mic)     # not here, because somebody else may still listen when we are gone
	if on and not _mic.playing:
		_mic.play()
	var was := _is_open
	_is_open = _switch.call(on) == OK and on
	if on and not _is_open:
		_failed = Time.get_ticks_msec()
	if _is_open and not was:
		_capture.clear_buffer()     # one that is shut repeats its last moment for ever
		_old = OLD

## Not at once. Who lets go too early presses again, and a microphone that is shut before it was quite open stays open on Linux.
static func _shut_soon() -> void:
	(Engine.get_main_loop() as SceneTree).create_timer(SHUT).timeout.connect(func() -> void:
		if _listening.is_empty():
			_open(false))

func stop() -> void:
	if not recording:
		return
	_share()
	recording = false
	level = 0.0
	_listening.erase(self)
	if not heard and seconds > DUMB:
		_open(false)     # pulled out, or allowed only after it was opened. Whoever listens next, or still, gets a new one
	if _listening.is_empty():
		_shut_soon()

## Resets the counters. start() calls it; a test calls it and then feed().
func begin(input_rate: float) -> void:
	recording = true
	_begun = Time.get_ticks_msec()
	seconds = 0.0
	level = 0.0
	heard = false
	bars.fill(0.0)
	_bar_peak = 0.0
	_bar_time = 0.0
	if _kernel.is_empty() or _in_rate != input_rate:
		_in_rate = input_rate
		_make_kernel()
	_tail.resize(TAPS)
	_tail.fill(0.0)
	_at = TAPS

func _process(delta: float) -> void:
	if recording:
		if not _is_open and self in _listening and Time.get_ticks_msec() > _failed + AGAIN * 1000.0 and trouble() == "":
			_open(true)
		_share()
		level = maxf(level - delta * 1.8, 0.0)

## Everybody who listens gets all that came in, whoever comes first to fetch it. Somebody may start or stop because of what they hear.
## What came in meanwhile waits then, or the others would hear it before this piece.
static func _share() -> void:
	var n := _capture.get_frames_available() if _capture and not _sharing else 0
	if n == 0:
		return
	var frames := _capture.get_buffer(n)
	if not _is_open:
		return
	frames = frames.slice(mini(_old, n))
	_old = maxi(_old - n, 0)
	_sharing = true
	for r: Variant in _listening.duplicate():     # of no type, because who hears first may free the next one
		# While a browser still asks or opens, that is the silence of the engine, and no sound of a microphone. After one that is gone the
		# silence counts: by it hands-free knows that a sentence is over.
		if is_instance_valid(r) and r.recording and r._ear_state() in ["", "on", "gone"]:
			r.feed(frames)
	_sharing = false

## Takes stereo frames at the input rate and emits what is ready at 16 kHz.
func feed(frames: PackedVector2Array) -> void:
	var from := _tail.size()
	_tail.resize(from + frames.size())
	for i in frames.size():
		var s := (frames[i].x + frames[i].y) * 0.5
		_tail[from + i] = s
		_bar_peak = maxf(_bar_peak, absf(s))
	seconds += frames.size() / _in_rate
	_bar_time += frames.size() / _in_rate
	if _bar_peak > 0.00002:
		heard = true
	level = maxf(level, _loudness(_bar_peak))
	while _bar_time >= BAR:
		_bar_time -= BAR
		bars.remove_at(0)
		bars.append(_loudness(_bar_peak))
		if _bar_time < BAR:
			_bar_peak = 0.0
	var step := _in_rate / RATE
	var out := PackedByteArray()
	out.resize(int(maxf(_tail.size() - _at, 0.0) / step + 2.0) * 2)
	var n := 0
	while _at + TAPS < _tail.size():
		var base := int(_at)
		var taps := _kernel[int((_at - base) * PHASES)]
		var sum := 0.0
		for k in taps.size():
			sum += _tail[base - TAPS + 1 + k] * taps[k]
		out.encode_s16(n * 2, clampi(int(sum * 32767.0), -32768, 32767))
		n += 1
		_at += step
	out.resize(n * 2)
	var drop := maxi(int(_at) - TAPS, 0)
	_tail = _tail.slice(drop)
	_at -= drop
	if n > 0:
		chunk.emit(out)

static func _loudness(peak: float) -> float:
	return clampf((linear_to_db(maxf(peak, 0.00001)) + 52.0) / 46.0, 0.0, 1.0)

## A windowed-sinc low-pass just under 8 kHz, once for each fraction of an input sample.
func _make_kernel() -> void:
	_kernel.clear()
	var cut := minf(7200.0 / _in_rate, 0.45) * 2.0
	for p in PHASES:
		var taps := PackedFloat32Array()
		var sum := 0.0
		for k in TAPS * 2:
			var x := k - TAPS + 1 - (p + 0.5) / PHASES
			var w := 0.5 + 0.5 * cos(PI * x / TAPS) if absf(x) < TAPS else 0.0
			var v := cut * (1.0 if is_zero_approx(x) else sin(PI * cut * x) / (PI * cut * x)) * w
			taps.append(v)
			sum += v
		for k in taps.size():
			taps[k] /= sum
		_kernel.append(taps)

static func _open_bus() -> void:
	if _capture:
		return
	var bus := AudioServer.get_bus_index(&"Mic")
	if bus < 0:
		bus = AudioServer.bus_count
		AudioServer.add_bus(bus)
		AudioServer.set_bus_name(bus, &"Mic")
		AudioServer.set_bus_mute(bus, true)
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectCapture:
			_capture = AudioServer.get_bus_effect(bus, i)
			return
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 1.0
	AudioServer.add_bus_effect(bus, _capture)
