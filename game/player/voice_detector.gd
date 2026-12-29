extends Node
## Hands-free: finds out by loudness alone when somebody speaks into the microphone. Nothing leaves this node before that.
##
## It learns how loud the room is and follows it. Speech has to be clearly louder than that for a moment, and it ends with
## a pause. What was said just before it was sure comes along, so that the first word is whole.

signal began(first: PackedByteArray)      ## 16 kHz, 16-bit, mono
signal went_on(pcm: PackedByteArray)
signal ended()
signal called_off()                       ## it was muted in the middle

const Recorder := preload("res://player/voice_recorder.gd")

const FRAME := 320            ## samples: 20 ms
const LEARN := 0.7            ## seconds to learn the room
const OVER := 11.0            ## dB over the room that count as speech
const LEAST := -46.0          ## dB; anything softer is a whisper of the electronics
const SURE := 0.14            ## seconds of it, before it is speech
const PAUSE := 0.95           ## seconds of quiet that end it
const LONGEST := 30.0
const BEFORE := 0.45          ## seconds that are kept for the first word
const TAIL := 0.5             ## seconds that it stays deaf after a voice of the game

var recorder := Recorder.new()
var state := ""               ## "" off, "learning", "listening", "hearing", "waiting" (muted), "broken"
var why := ""                 ## it is broken
var floor_db := -60.0

var _muted := false
var _deaf := 0.0
var _learnt := 0.0
var _loud := 0.0
var _quiet := 0.0
var _length := 0.0
var _rest := PackedByteArray()
var _kept := PackedByteArray()

func _ready() -> void:
	add_child(recorder)
	recorder.chunk.connect(hear)

## Opens the microphone, or closes it.
func turn(on: bool) -> void:
	if on == (state != ""):
		return
	if on:
		why = recorder.start()
		state = "broken" if why != "" else "learning"
		_learnt = 0.0
		floor_db = -60.0
		_forget()
	else:
		if state == "hearing":
			called_off.emit()
		recorder.stop()
		state = ""

## Deaf for as long as this is true: a voice of the game is heard, a panel is open, or a key opened the microphone.
func mute(on: bool) -> void:
	_muted = on
	if on and state == "hearing":
		called_off.emit()
	if on and state in ["hearing", "listening"]:
		state = "waiting"
		_forget()

func _process(delta: float) -> void:
	if state != "waiting":
		return
	_deaf = TAIL if _muted else _deaf - delta
	if _deaf <= 0.0:
		state = "listening" if _learnt >= LEARN else "learning"
		_forget()

func hear(pcm: PackedByteArray) -> void:
	if state in ["", "broken", "waiting"]:
		return
	_rest.append_array(pcm)
	var at := 0
	while at + FRAME * 2 <= _rest.size() and not state in ["", "waiting"]:
		_frame(_rest.slice(at, at + FRAME * 2))
		at += FRAME * 2
	_rest = _rest.slice(at)

func _frame(pcm: PackedByteArray) -> void:
	const SECONDS := FRAME / 16000.0
	var db := loudness(pcm)
	if state == "learning":
		floor_db = db if _learnt == 0.0 else lerpf(floor_db, db, 0.12)
		_learnt += SECONDS
		if _learnt >= LEARN:
			state = "listening"
		return
	var speech := db > maxf(floor_db + OVER, LEAST)
	if state == "hearing":
		went_on.emit(pcm)
		_length += SECONDS
		_quiet = 0.0 if db > maxf(floor_db + OVER * 0.6, LEAST - 4.0) else _quiet + SECONDS
		if _quiet >= PAUSE or _length >= LONGEST:
			state = "listening"
			_forget()
			ended.emit()
		return
	_kept.append_array(pcm)
	var most := int(BEFORE * 32000.0)
	if _kept.size() > most:
		_kept = _kept.slice(_kept.size() - most)
	if speech:
		_loud += SECONDS
		if _loud >= SURE:
			state = "hearing"
			_length = 0.0
			_quiet = 0.0
			var first := _kept
			_kept = PackedByteArray()
			began.emit(first)
		return
	_loud = maxf(_loud - SECONDS * 0.5, 0.0)
	# The room gets quieter at once, and louder slowly: a fan yes, a sentence no.
	floor_db = lerpf(floor_db, db, 0.10 if db < floor_db else 0.012)

func _forget() -> void:
	_kept = PackedByteArray()
	_rest = PackedByteArray()
	_loud = 0.0
	_quiet = 0.0
	_deaf = TAIL

## dB below full scale.
static func loudness(pcm: PackedByteArray) -> float:
	var sum := 0.0
	var n := pcm.size() / 2
	for i in n:
		var s := pcm.decode_s16(i * 2) / 32768.0
		sum += s * s
	return linear_to_db(maxf(sqrt(sum / maxi(n, 1)), 0.00001))
