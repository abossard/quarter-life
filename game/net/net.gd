extends Node
## The line to TUIOS. Owner: director module. See docs/PROTOCOL.md.
##
## Two things can be at the other end: the bridge, over a WebSocket, or a fixture that plays a file and answers as a
## bridge would. Both take the same messages, so the rest of the game cannot tell them apart.
##
## Every request returns an id. It ends with Bus.request_done, except tts, which ends with Bus.speech_ready or
## Bus.speech_failed. Nothing waits for ever: a request without an answer fails after a while.

## What the person said to somebody, the moment it leaves. window may be "manager".
signal said(req_id: String, window: String, text: String)
## The person answered an open prompt. request_done with the same id tells if it was taken.
signal responded(req_id: String, window: String, action: String)

const Fixture := preload("res://net/fixture.gd")

const VERSION := 1
const INBOUND := 16 << 20        ## a long answer is more than a megabyte of speech
const OUTBOUND := 1 << 20
const MOST_WATCHED := 24
const FRAME_BUDGET := 6000       ## microseconds for incoming messages in one frame; the rest waits for the next
const RETRY: Array[float] = [0.4, 0.8, 1.5, 3.0, 5.0]
## The bridge closes a line with these for good: it ends, the game goes on in another tab, or the token counts no more.
## To call again would tell whoever listens on that port by then what the person says.
const FOR_GOOD: Array[int] = [1001, 4001, 4003]
const RETRY_NOTICE := 12.0       ## seconds without the bridge until the person hears about it once more
const EYES_LINGER := 8.0         ## seconds that "her" still means the one who was looked at last
const SPEECH_MAGIC := "QLA1"
const MIC_MAGIC := "QLM1"
## Seconds until a request without an answer fails.
const PATIENCE := {"say": 25.0, "tts": 40.0, "voice": 90.0, "respond": 20.0, "read_answer": 20.0, "interrupt": 12.0,
	"look_set": 15.0, "look_undo": 15.0, "name_set": 15.0, "manager_set": 25.0}
const HEARING := 40.0            ## the same for a recording that has ended

var mode := "none"   ## "bridge" | "fixture" | "none"
var online := false  ## the other end listens
var fixture_rooms: Array = []   ## ids of the sessions to take from a fixture, all when it is empty; set it before the start

var _fixture: Fixture
var _held := false
var _socket: WebSocketPeer
var _address := ""
var _token := ""
var _retry := 0
var _wait := 0.0
var _away := 0.0
var _told := false
var _keys_lost := false    ## the person knows that what they type at a terminal gets nowhere
var _count := 0
var _pending := {}         ## req_id -> {kind, window, left}
var _watched: Array = []
var _recording := ""
var _room := ""            ## where the person is, and who they looked at last
var _eyes := ""
var _eyes_left := 0.0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	Bus.room_entered.connect(func(id: String) -> void: _room = id)
	Bus.room_left.connect(func(id: String) -> void:
		if _room == id:
			_room = "")
	Bus.focus_changed.connect(func(target: Dictionary) -> void:
		if str(target.get("window", "")) != "":
			_eyes = target["window"]
			_eyes_left = EYES_LINGER)

## Value of a user argument (--name=value), "1" for a bare --name, "" when it is not there.
static func user_arg(arg: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + arg:
			return "1"
		if a.begins_with("--" + arg + "="):
			return a.trim_prefix("--" + arg + "=")
	return ""

# --- the line -----------------------------------------------------------------------------------------------------------

## Opens the line that this start of the game was given: --fixture=res://…, or the bridge whose address is in the environment.
## A line that is open already, from a test or a dev scene, stays.
func start() -> void:
	if mode != "none":
		return
	var path := user_arg("fixture")
	if path != "":
		start_fixture(path)
	elif user_arg("bridge") != "":
		# The page in the browser gets both from the bridge that serves it. There is no environment there.
		connect_to_bridge(user_arg("bridge"), user_arg("token"))
	elif OS.get_environment("QUARTERLIFE_URL") != "":
		connect_to_bridge(OS.get_environment("QUARTERLIFE_URL"), first_token())

## The token that lets this game in. The bridge hands it over on stdin, because every program of the same user can read
## an environment. Somebody who starts the game by hand may still put it there, as for a start from the editor.
static func first_token() -> String:
	var token := OS.get_environment("QUARTERLIFE_TOKEN")
	# Nothing that the game starts later needs to inherit it.
	OS.unset_environment("QUARTERLIFE_TOKEN")
	if user_arg("token-on-stdin") == "":
		return token
	# Reading waits for a line or the end, and at a terminal that may be for ever.
	if OS.get_stdin_type() == OS.STD_HANDLE_CONSOLE:
		push_error("--token-on-stdin needs the token file: … < FILE")
		return ""
	return OS.read_string_from_stdin().strip_edges()

## The token stays out of every message and log.
func connect_to_bridge(address: String, token: String) -> void:
	mode = "bridge"
	_address = address
	_token = token
	_retry = 0
	_open()

func start_fixture(path: String) -> void:
	_drop_all("closed", "")
	mode = "fixture"
	online = true
	_fixture = Fixture.new(self)
	if not _fixture.open(path, fixture_rooms):
		push_error("not a fixture: " + path)
		mode = "none"
		online = false
		return
	_fixture.held = _held
	_fixture.advance(0.0)

## A fixture's file stands still after its first second while the keep is built, so that nobody misses the beginning.
func hold_tape(on: bool) -> void:
	_held = on
	if _fixture:
		_fixture.held = on

## The fixture that plays, or null. For films, which tell it what to play next.
func tape() -> Fixture:
	return _fixture

## Leaves the line. Requests that are on their way fail.
func stop() -> void:
	mode = "none"
	online = false
	_fixture = null
	if _socket:
		_socket.close(1000, "the game is closing")
		_socket = null
	_drop_all("offline", "The line to TUIOS is closed.")

func has_voices() -> bool:
	return online and bool(_part("voice").get("tts", false))

func _part(key: String) -> Dictionary:
	var v: Variant = Store.hello.get(key)
	return v if v is Dictionary else {}

func _process(delta: float) -> void:
	_eyes_left -= delta
	if mode == "fixture":
		if is_inside_tree() and get_tree().paused:
			return
		_fixture.advance(delta)
	elif mode == "bridge":
		_run_socket(delta)
	_age_requests(delta)

func _open() -> void:
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = INBOUND
	_socket.outbound_buffer_size = OUTBOUND
	_socket.max_queued_packets = 8192
	var url := _address if _token == "" else _address + ("&" if "?" in _address else "?") + "token=" + _token.uri_encode()
	if _socket.connect_to_url(url) != OK:
		_socket = null
		_wait = RETRY[mini(_retry, RETRY.size() - 1)]

func _run_socket(delta: float) -> void:
	if _socket == null:
		_wait -= delta
		_away += delta
		if _away > RETRY_NOTICE and not _told:
			_told = true
			Bus.notice.emit("warn", "Still no line to TUIOS. I keep trying; the keep stays as it was.", -1.0)
		if _wait <= 0.0:
			_retry += 1
			_open()
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			var until := Time.get_ticks_usec() + FRAME_BUDGET
			while _socket and _socket.get_available_packet_count() > 0:
				var packet := _socket.get_packet()
				if _socket.was_string_packet():
					var msg: Variant = JSON.parse_string(packet.get_string_from_utf8())
					if msg is Dictionary:
						receive(msg)
				else:
					receive_audio(packet)
				if Time.get_ticks_usec() > until:
					break
		WebSocketPeer.STATE_CONNECTING:
			_away += delta
		WebSocketPeer.STATE_CLOSED:
			_lost()

## The answer to the bridge's hello, and never before it: it ends the token that opened this line, and only that hello
## tells which one opens the next.
func _greet() -> void:
	online = true
	_retry = 0
	_away = 0.0
	_told = false
	_keys_lost = false
	_post({"type": "hello", "v": VERSION, "client": "quarterlife-game"})
	if not _watched.is_empty():
		_post({"type": "watch", "windows": _watched})

func _lost() -> void:
	var reason := _socket.get_close_reason()
	var over := _socket.get_close_code() in FOR_GOOD
	_socket = null
	_wait = RETRY[mini(_retry, RETRY.size() - 1)]
	if online or over:
		_recording = ""
		_drop_all("offline", "The line to TUIOS is closed." if over else "The line to TUIOS went dead. I am calling again.")
		Bus.disconnected.emit(reason if reason != "" else "Calling again")
	online = false
	if over:
		mode = "none"

# --- what comes in --------------------------------------------------------------------------------------------------------

func receive(msg: Dictionary) -> void:
	var window := _text(msg, "window") if not msg.get("window") is Dictionary else ""
	match msg.get("type", ""):
		"hello":
			# A token opens one connection. This one is for when the line breaks.
			if _text(msg, "token") != "":
				_token = _text(msg, "token")
			msg.erase("token")
			if mode == "bridge":
				_greet()
			Store.hello = msg
			if msg.has("now"):
				Store.clock_offset = float(msg["now"]) - Time.get_unix_time_from_system() * 1000.0
			Bus.connected.emit(msg)
		"world":
			Store.apply_world(msg)
		"window":
			if msg.get("window") is Dictionary:
				Store.apply_window(msg["window"])
		"agent":
			Store.apply_agent(window, msg.get("agent"))
		"screen":
			Store.screens[window] = msg
			Bus.screen_updated.emit(window, msg)
		"mail":
			Bus.mail_received.emit(msg)
		"command":
			Bus.command_finished.emit(window, int(msg.get("exit", 0)), _text(msg, "line"))
		"prompt":
			if msg.get("open", true):
				Store.prompts[window] = msg
			else:
				Store.prompts.erase(window)
			Bus.prompt_changed.emit(window, msg)
		"prompt_status":
			Bus.prompt_status.emit(_text(msg, "req_id"), window, _text(msg, "status"), _text(msg, "detail"))
		"answer":
			Bus.answer_ready.emit(window, msg)
		"transcript":
			Bus.transcript_ready.emit(_text(msg, "req_id"), _text(msg, "text"), _text(msg, "error"))
		"result":
			_on_result(msg)
		"notice":
			_on_notice(msg)
		"manager":
			Store.manager = msg
			Bus.manager_changed.emit(msg)
		"manager_says":
			Bus.manager_said.emit(msg)
		"look":
			var look: Variant = msg.get("look")
			Store.apply_look(_text(msg, "session"), look if look is Dictionary else {}, str(msg.get("by", "default")))
		"guide_to":
			Bus.guide_requested.emit(_text(msg, "session"), window)

## A field that should be text. Null and what is missing count as empty.
static func _text(msg: Dictionary, key: String) -> String:
	var v: Variant = msg.get(key)
	return "" if v == null else str(v)

func _on_notice(msg: Dictionary) -> void:
	# The bridge repeats the parts of its hello that changed: voices load long after the start.
	for part: String in ["voice", "tuios"]:
		if msg.get(part) is Dictionary:
			Store.hello[part] = msg[part]
	var progress: Variant = msg.get("progress")
	Bus.notice.emit(str(msg.get("level", "info")), _text(msg, "text"), -1.0 if progress == null else float(progress))

func _on_result(msg: Dictionary) -> void:
	var id := _text(msg, "req_id")
	var error: Dictionary = msg["error"] if msg.get("error") is Dictionary else {}
	var data: Dictionary = msg["data"] if msg.get("data") is Dictionary else {}
	_finish(id, bool(msg.get("ok", false)), error, data)

## A QLA1 frame: a head of JSON, then samples.
func receive_audio(packet: PackedByteArray) -> void:
	if packet.size() < 8 or packet.slice(0, 4).get_string_from_ascii() != SPEECH_MAGIC:
		return
	var n := packet.decode_u32(4)
	if n > packet.size() - 8:
		return
	var head: Variant = JSON.parse_string(packet.slice(8, 8 + n).get_string_from_utf8())
	if not head is Dictionary:
		return
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = clampi(int((head as Dictionary).get("rate", 22050)), 4000, 192000)
	stream.data = packet.slice(8 + n, packet.size() - (packet.size() - 8 - n) % 2)
	receive_speech(head, stream)

func receive_speech(head: Dictionary, stream: AudioStream) -> void:
	var id := _text(head, "req_id")
	_pending.erase(id)
	var visemes: Variant = head.get("visemes")
	Bus.speech_ready.emit({"req_id": id, "window": _text(head, "window"), "purpose": _text(head, "purpose"), "text": _text(head, "text"),
		"spoken": _text(head, "spoken"), "duration": stream.get_length(), "visemes": visemes if visemes is Array else [], "stream": stream})

# --- requests ---------------------------------------------------------------------------------------------------------------

func next_id() -> String:
	_count += 1
	return "g%d" % _count

func _ask(kind: String, msg: Dictionary, id := "") -> String:
	if id == "":
		id = next_id()
	msg["type"] = kind
	msg["req_id"] = id
	_pending[id] = {"kind": kind, "window": str(msg.get("window", "")), "left": PATIENCE.get(kind, 20.0)}
	if not _post(msg):
		# Later, so that the caller has the id before it fails.
		_finish.call_deferred(id, false, {"code": "offline", "message": "There is no line to TUIOS."}, {})
	return id

func _post(msg: Dictionary) -> bool:
	if not online:
		return false
	if mode == "fixture":
		_fixture.request(msg)
		return true
	return _socket != null and _socket.send_text(JSON.stringify(msg)) == OK

func _finish(id: String, ok: bool, error: Dictionary, data: Dictionary) -> void:
	var p: Dictionary = _pending.get(id, {})
	_pending.erase(id)
	if p.get("kind", "") == "tts":
		if not ok:
			Bus.speech_failed.emit(id)
	elif not p.is_empty():
		Bus.request_done.emit(id, ok, error, data)

func _age_requests(delta: float) -> void:
	for id: String in _pending.keys():
		if not _pending.has(id):
			continue
		_pending[id]["left"] -= delta
		if _pending[id]["left"] <= 0.0:
			_finish(id, false, {"code": "timeout", "message": "TUIOS did not answer in time."}, {})

func _drop_all(code: String, message: String) -> void:
	for id: String in _pending.keys():
		_finish(id, false, {"code": code, "message": message}, {})

## "This room" and "her" mean something to the manager only with this.
func _with_place(msg: Dictionary) -> Dictionary:
	if msg.get("window") == "manager":
		msg["here"] = {"session": _room, "window": _eyes if _eyes_left > 0.0 and Store.windows.has(_eyes) else ""}
	return msg

## Replaces the panes whose contents are sent. The first ones are the freshest.
func watch(windows: Array) -> void:
	var list: Array = []
	for w: Variant in windows:
		if w is String and w != "" and not list.has(w) and list.size() < MOST_WATCHED:
			list.append(w)
	if list != _watched:
		_watched = list
		_post({"type": "watch", "windows": list})

func say(window: String, text: String) -> String:
	var id := _ask("say", _with_place({"window": window, "text": text}))
	said.emit(id, window, text)
	return id

func voice_begin(window: String) -> String:
	_recording = next_id()
	_pending[_recording] = {"kind": "voice", "window": window, "left": PATIENCE["voice"]}
	if not _post(_with_place({"type": "voice_begin", "req_id": _recording, "window": window, "rate": 16000})):
		_finish.call_deferred(_recording, false, {"code": "offline", "message": "There is no line to TUIOS."}, {})
	return _recording

func voice_chunk(pcm16k: PackedByteArray) -> void:
	if _recording == "" or not online:
		return
	if _socket:
		_socket.send(MIC_MAGIC.to_ascii_buffer() + pcm16k, WebSocketPeer.WRITE_MODE_BINARY)

func voice_end(req_id: String, action: String) -> void:
	if req_id == _recording:     # a newer one goes on
		_recording = ""
	if _pending.has(req_id):
		_pending[req_id]["left"] = HEARING
		if action == "say":
			said.emit(req_id, str(_pending[req_id].get("window", "")), "")
	_post({"type": "voice_end", "req_id": req_id, "action": action})

func tts(window: String, text: String, purpose: String, voice := -1) -> String:
	return _ask("tts", _with_place({"window": window, "voice": voice, "text": text, "purpose": purpose}))

func peek(window: String) -> void:
	_post({"type": "peek", "window": window})

## prompt is the one that the person has before their eyes. The Store may have the next one already, and the bridge refuses
## an answer that is not for the one that is open.
func respond(window: String, action: String, value: String, risk_ack: Array, prompt: Dictionary) -> String:
	var id := _ask("respond", {"window": window, "action": action, "value": value, "prompt_id": _text(prompt, "prompt_id"),
		"request_id": _text(prompt, "request_id"), "risk_ack": risk_ack})
	responded.emit(id, window, action)
	return id

func read_answer(window: String) -> String:
	return _ask("read_answer", {"window": window})

func term(window: String, data: String) -> void:
	if not _post({"type": "term", "window": window, "data": data}) and not _keys_lost:
		_keys_lost = true
		Bus.notice.emit("warn", "There is no line to TUIOS now. What you type at a terminal is lost.", -1.0)

func interrupt(window: String) -> String:
	return _ask("interrupt", {"window": window})

func look_set(session: String, look: Dictionary, preview := false) -> String:
	return _ask("look_set", {"session": session, "look": look, "preview": preview})

func look_undo(session: String) -> String:
	return _ask("look_undo", {"session": session})

func name_set(window: String, display_name: String, title: String, pronouns: String, locked: bool) -> String:
	return _ask("name_set", {"window": window, "display_name": display_name, "title": title, "pronouns": pronouns, "locked": locked})

func manager_set(manager: Dictionary) -> String:
	return _ask("manager_set", {"manager": manager})
