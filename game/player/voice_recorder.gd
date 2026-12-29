extends Node
## Records the microphone while a key is held and gives 16 kHz, 16-bit, mono pieces of it.

signal chunk(pcm16k: PackedByteArray)

const RATE := 16000
const TAPS := 24          ## taps of the low-pass on each side of an output sample, in input samples
const PHASES := 32
const HISTORY := 160      ## bars in the waveform
const BAR := 0.03         ## seconds in a bar

var recording := false
var seconds := 0.0        ## of sound that arrived
var level := 0.0          ## 0 to 1, falls slowly; for the meter
var bars := PackedFloat32Array()
var heard := false        ## something louder than digital silence came in

var _player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _in_rate := 48000.0
var _tail := PackedFloat32Array()
var _at := 0.0            ## place of the next output sample in _tail
var _kernel: Array[PackedFloat32Array] = []
var _bar_peak := 0.0
var _bar_time := 0.0

func _ready() -> void:
	bars.resize(HISTORY)

## Opens the microphone. Returns "" or why it cannot.
func start() -> String:
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		return "Sound input is switched off in this build."
	if AudioServer.get_input_device_list().is_empty():
		return "I find no microphone."
	_open_bus()
	if AudioServer.get_input_device_list().has(Settings.mic_device) and AudioServer.input_device != Settings.mic_device:
		AudioServer.input_device = Settings.mic_device
	_capture.clear_buffer()
	begin(AudioServer.get_mix_rate())
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.stream = AudioStreamMicrophone.new()
		_player.bus = &"Mic"
		add_child(_player)
	_player.play()
	return ""

func stop() -> void:
	if not recording:
		return
	_drain()
	recording = false
	level = 0.0
	if _player:
		_player.stop()

## Resets the counters. start() calls it; a test calls it and then feed().
func begin(input_rate: float) -> void:
	recording = true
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
		_drain()
		level = maxf(level - delta * 1.8, 0.0)

func _drain() -> void:
	if _capture == null:
		return
	var n := _capture.get_frames_available()
	if n > 0:
		feed(_capture.get_buffer(n))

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

func _open_bus() -> void:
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
