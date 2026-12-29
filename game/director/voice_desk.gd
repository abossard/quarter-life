extends Node
## Orders voices from the bridge ahead of time. When there is no voice, or it does not come, the line is silent, with
## the same length and mouth shapes: people still speak and subtitles still run.

const Babble := preload("res://net/babble.gd")
const LONGEST := {"mail": 260, "reply": 420, "status": 120, "announce": 180}

class Line extends RefCounted:
	var req := ""
	var text := ""
	var spoken := ""
	var done := false
	var stream: AudioStream      ## null: silent
	var visemes: Array = []
	var seconds := 0.0

var _open := {}   ## req_id -> Line

func _ready() -> void:
	Bus.speech_ready.connect(_on_speech)
	Bus.speech_failed.connect(_on_failed)

## window whose voice it is, "manager", or "" with a speaker number (-2 is the announcer). heard = false costs nothing:
## the line comes back silent at once.
func order(window: String, text: String, purpose: String, voice := -1, heard := true) -> Line:
	var line := Line.new()
	line.text = text
	line.spoken = Babble.plain(text, LONGEST.get(purpose, 260))
	if heard and Settings.voices and Net.has_voices() and line.spoken != "":
		line.req = Net.tts(window, text, purpose, voice)
		_open[line.req] = line
	else:
		_silence(line)
	return line

## Waits for a line. After `limit` seconds it goes on in silence. Await it.
func ready_for(line: Line, limit := 6.0) -> void:
	while not line.done and limit > 0.0 and is_inside_tree():
		await get_tree().process_frame
		limit -= get_process_delta_time()
	drop(line)

## Nobody waits for it any more.
func drop(line: Line) -> void:
	if line and not line.done:
		_open.erase(line.req)
		_silence(line)

func _silence(line: Line) -> void:
	line.visemes = Babble.visemes(line.spoken)
	line.seconds = Babble.duration(line.visemes)
	line.done = true

func _on_speech(speech: Dictionary) -> void:
	var line: Line = _open.get(speech["req_id"])
	if line == null:
		return
	_open.erase(line.req)
	line.stream = speech["stream"]
	line.visemes = speech["visemes"]
	line.seconds = float(speech["duration"])
	if str(speech.get("spoken", "")) != "":
		line.spoken = speech["spoken"]
	line.done = true

func _on_failed(req: String) -> void:
	drop(_open.get(req))
