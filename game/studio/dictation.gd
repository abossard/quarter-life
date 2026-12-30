extends Node
## Hold the talk key and say it: a name or a motto for a room. Uses the person's recorder and the bridge's ears.

signal heard(text: String)
signal failed(why: String)

const Recorder := preload("res://player/voice_recorder.gd")
const Glass := preload("res://ui/glass.gd")
const Keys := preload("res://studio/keys.gd")
const PATIENCE := 20.0
const LONGEST := 12.0

## "" | "listening" | "thinking"
var state := ""
var recorder: Recorder
var _req := ""
var _wait := 0.0

func _ready() -> void:
	if recorder == null:
		recorder = Recorder.new()
		add_child(recorder)
	recorder.chunk.connect(_on_chunk)
	Bus.transcript_ready.connect(_on_words)
	Bus.request_done.connect(func(req: String, ok: bool, error: Dictionary, _d: Dictionary) -> void:
		if not ok and req == _req and state != "":
			_give_up(str(error.get("message", "Speech does not work now."))))

func _exit_tree() -> void:
	cancel()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == "listening":
		var why := recorder.trouble()
		_call_off(why if why != "" else "You left while you were speaking.")   # the key goes up in another window

static func is_possible() -> bool:
	return Store.hello.get("voice", {}).get("stt", false)

## hud: failures of the voice request are told here and not once more by the visor.
func start(hud: Hud = null) -> void:
	if state != "":
		return
	if not is_possible():
		failed.emit("No speech engine is running. Type it, please.")
		return
	var why := recorder.start()
	if why != "":
		failed.emit(why)
		return
	_req = Net.voice_begin("")
	if hud:
		hud.told_elsewhere[_req] = true
	_wait = 0.0
	state = "listening"
	Sfx.play("rec_start", -6.0)

func stop() -> void:
	if state != "listening":
		return
	var length := recorder.seconds
	var nothing := recorder.why_nothing(_wait) if length == 0.0 else ""
	recorder.stop()
	Sfx.play("rec_stop")
	if nothing != "":
		_call_off(nothing)
		return
	if length < 0.3 or not recorder.heard:
		_call_off("Hold %s for as long as you speak." % Keys.of_action("talk") if recorder.heard or length < 0.3 else "The microphone is silent. Is it muted?")
		return
	Net.voice_end(_req, "transcribe")
	_wait = 0.0
	state = "thinking"

func cancel() -> void:
	if state == "":
		return
	recorder.stop()
	Net.voice_end(_req, "cancel")
	state = ""

func _on_chunk(pcm: PackedByteArray) -> void:
	if state == "listening":
		Net.voice_chunk(pcm)

func _on_words(req: String, text: String, error: String) -> void:
	if req != _req or state != "thinking":
		return
	# Speech engines end a line like a sentence. A name is none.
	text = text.strip_edges().trim_suffix(".")
	if error != "" or text == "":
		_give_up("I could not make out the words.")
		return
	state = ""
	heard.emit(text)

func _call_off(why: String) -> void:
	Net.voice_end(_req, "cancel")
	_give_up(why)

func _give_up(why: String) -> void:
	state = ""
	recorder.stop()
	failed.emit(why)

func _process(delta: float) -> void:
	_wait += delta
	if state == "listening" and _wait > LONGEST:
		stop()
	elif state == "thinking" and _wait > PATIENCE:
		Net.voice_end(_req, "cancel")
		_give_up("The speech engine does not answer.")
