extends "res://player/voice_recorder.gd"
## A microphone for films: what the visitor says was spoken beforehand by another voice of the same engine. One hears it, plainly
## and not from a place in the room, and the panel gets the same sound at the same time. The real recorder knows nothing of this.

const LEAD := 0.25          ## seconds of quiet after the key went down

var line: AudioStreamWAV    ## what is said the next time that the key goes down

var _samples := PackedVector2Array()
var _place := 0
var _since := 0.0
var _mouth := AudioStreamPlayer.new()

func _ready() -> void:
	super()
	_mouth.bus = &"Speech"
	add_child(_mouth)

func start() -> String:
	if line == null:
		return "I find no microphone."
	begin(line.mix_rate)
	_samples = _frames_of(line)
	_place = 0
	_since = -LEAD
	_mouth.stream = line
	return ""

func stop() -> void:
	recording = false
	level = 0.0

func _process(delta: float) -> void:
	if recording:
		var was := _since
		_since += delta
		if was < 0.0 and _since >= 0.0:
			_mouth.play()
		var to := int(maxf(_since, 0.0) * line.mix_rate)
		if to > _place:
			var piece := _samples.slice(_place, to)
			piece.resize(to - _place)     # quiet after the last word
			_place = to
			feed(piece)
	super(delta)

static func _frames_of(wav: AudioStreamWAV) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := wav.data.size() / 2
	out.resize(n)
	for i in n:
		var v := wav.data.decode_s16(i * 2) / 32768.0
		out[i] = Vector2(v, v)
	return out
