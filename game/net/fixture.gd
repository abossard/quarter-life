extends RefCounted
## The other end of the line when there is no bridge: plays a recorded evening from a file and answers every request the
## way the bridge would, so that the whole game can be played without a daemon. See "Fixtures" in docs/PROTOCOL.md.
##
## All time is game time, so a movie of a fixture comes out the same on every machine. What people answer here is made
## up; nothing in this file runs when TUIOS is at the other end.

const Babble := preload("res://net/babble.gd")

const LIMITS := {"mail": 260, "reply": 420, "status": 120, "announce": 180}
const SPEECH_LAG := 0.3
const LEADER := 1.0           ## the first second of the file belongs to the start of the game
const LIFE_AFTER := 14.0      ## seconds after the last entry of the file until things go on by themselves
const QUIET := 1.0            ## seconds without a key before a question on a screen takes one: you may be typing, or about to press
const THEME_WORDS := {"greenhouse": "glasshouse", "glasshouse": "glasshouse", "garden": "glasshouse", "plants": "glasshouse", "library": "archive", "archive": "archive", "books": "archive", "hall": "great_hall",
	"lab": "alchemy_lab", "alchemy": "alchemy_lab", "reactor": "reactor_crypt", "crypt": "reactor_crypt", "radio": "signals_room", "signals": "signals_room", "forge": "foundry", "foundry": "foundry",
	"observatory": "observatory", "stars": "observatory", "telescope": "observatory"}
const COLOUR_WORDS := {"red": "#FF5A4A", "orange": "#FF8A1E", "yellow": "#FFD34D", "green": "#6BE08A", "blue": "#4FA3FF", "violet": "#A06BFF", "purple": "#A06BFF", "pink": "#FF6FB5", "gold": "#FFC24A", "white": "#F2EAD8"}
const SMALL_TALK: Array[String] = [
	"The migration is through on staging. You can point your tests at it now.",
	"Your last commit breaks the build on arm. It is the missing import in lock.go.",
	"I renamed the field to created_at. Please use that one from now on.",
	"Can you spare me the fixture for the empty cart? I would rather not write a second one.",
	"The docs still describe the old flag. I changed the page, have a quick look when you can.",
	"I found the leak. It was the ticker that nobody stopped.",
	"Hold off with the merge, please. One more test is running.",
	"All green on my side. Over to you.",
]
const JOBS: Array[String] = ["reading the logs", "running the tests", "splitting the long function", "checking the edge cases", "writing it up", "bisecting"]
const RESULTS: Array[String] = ["tests pass", "the report is written", "three files changed, tests pass", "found it, and fixed it"]
## What people say to a sentence for which nobody recorded an answer. The first one says it most plainly.
const ON_TAPE: Array[String] = [
	"This evening is recorded, and so am I. With your own TUIOS, your words would go to an agent as a prompt.",
	"I would start on that at once, but I am on tape. In your own TUIOS, the agent at this desk gets it as a prompt.",
	"I wrote it down. When the tape begins again, I forget it. An agent in your own TUIOS would get to work on it.",
	"That is not on the tape, and I only know my own lines. Write it to an agent in your own TUIOS, and something happens.",
]
const OFFICE_ON_TAPE: Array[String] = [
	"This evening is recorded, and so am I. But ask me who needs you, or for a warmer room, and see what happens.",
	"That is not on my tape. I can still tell you who needs you, and paint the room that you stand in.",
]
## What comes of a command that was allowed, as its screen shows it. The last line is also what they report.
const CAME_OF_IT := {"deploy": ["uploading  ████████████  100%", "staging is up to date"], "push": ["4f2a91c..b7d03e5  main -> main", "main is pushed"]}
const LEFT_IT := "left it as it was"          ## what they report when it was denied
const STOPPED := "interrupted by you"         ## what stands on their card then; it is no answer

## What a `manager` message carries under "settings".
const PAGE: Array[String] = ["model", "effort", "personality", "language", "speaks_up", "instructions", "may_restyle"]

var held := false             ## see Net.hold_tape

var _net: Node
var _timeline: Array = []
var _audio := {}                     ## "voice|text" or "text" -> a file, or {file, visemes}
var _acts := {}                      ## name -> a timeline of its own, for cue()
var _film := false                   ## its scenes say what the visitor said, and what the screens show
var _talk: Array = []                ## what people say to each other when the file has ended: [[{from, to, text}, …], …]
var _talk_next := 0
var _stuck: Array = []               ## who may need a signature then; anybody when it is empty
var _said_back: Array = []           ## [{words, text}]: what anybody answers to a sentence with one of the words
var _excuses := {}                   ## how often each list of what is said from the tape was needed
var _replies := {}                   ## what the person says -> what comes of it, for a play with a script
var _dictation: Array[String] = []   ## what the next recordings say
var _missing := ""                   ## a file that lists the lines for which there was no recording
var _clock := 0.0
var _tape := 0.0                     ## the place in the file
var _next := 0
var _later: Array[Dictionary] = []   ## {at, what: Callable}
var _voices: Array[Dictionary] = []  ## {task, at, msg, box}
var _names := {}                     ## window -> what name_set changed
var _answers := {}                   ## window -> {question, text, spoken}
var _waiting := {}                   ## window -> [Callable]: what comes of your words once the question there is decided
var _before := {}                    ## session -> looks before the present one
var _typed := {}                     ## window -> the line at the prompt
var _last_key := -INF                ## when somebody typed at a terminal, or a question came
var _under_way := {}                 ## window -> what its screen shows when the work that you decided on is cut short
var _listener := {}                    ## whom the open recording is for: {window, here}
var _mail_id := 9000
var _life_at := INF
var _dice := RandomNumberGenerator.new()

func _init(net: Node) -> void:
	_net = net
	_dice.seed = 14

## rooms: ids of the sessions to keep of the file; all when it is empty.
func open(path: String, rooms: Array = []) -> bool:
	var f: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not f is Dictionary:
		return false
	_timeline = f.get("timeline", [])
	_audio = f.get("audio", {})
	_acts = f.get("acts", {})
	_film = f.has("acts")
	_replies = f.get("replies", {})
	_talk = f.get("talk", [])
	_stuck = f.get("stuck", [])
	_said_back = f.get("answers", [])
	var index := str(f.get("voices", ""))
	if index != "" and FileAccess.file_exists(index):
		_audio.merge(JSON.parse_string(FileAccess.get_file_as_string(index)), true)
	_missing = _net.user_arg("missing")
	_life_at = INF if f.get("still", false) else (float(_timeline[-1]["t"]) if not _timeline.is_empty() else 0.0) + LIFE_AFTER
	if not rooms.is_empty():
		for entry: Dictionary in _timeline:
			if entry.has("msg") and entry["msg"]["type"] == "world":
				entry["msg"]["sessions"] = entry["msg"]["sessions"].filter(func(s: Dictionary) -> bool: return s["id"] in rooms)
	return true

# --- a play with a script: films ------------------------------------------------------------------------------------------

## Plays an act of the file from now on, on top of what runs.
func cue(act: String) -> void:
	for entry: Dictionary in _acts.get(act, []):
		var late := entry.duplicate()
		late["t"] = _tape + float(entry["t"])
		var i := _timeline.size()
		while i > _next and float(_timeline[i - 1]["t"]) > late["t"]:
			i -= 1
		_timeline.insert(i, late)

## What the next recording of the person will turn out to say.
func dictate(text: String) -> void:
	_dictation.append(text)

## The recording of a line: {stream, visemes}, or an empty one when there is none.
func recording(voice: int, text: String) -> Dictionary:
	var found: Variant = _audio.get("%d|%s" % [voice, text], _audio.get(text))
	var file: String = found["file"] if found is Dictionary else (found if found is String else "")
	if file == "":
		return {}
	var stream: AudioStream = null
	if FileAccess.file_exists(file):                   # as it was spoken; perhaps a minute ago, and not imported yet
		stream = AudioStreamOggVorbis.load_from_file(file) if file.ends_with(".ogg") else AudioStreamWAV.load_from_file(file)
	elif ResourceLoader.exists(file):
		stream = load(file)                            # an exported game has only this
	if stream == null:
		return {}
	var marks: Array = found["visemes"] if found is Dictionary and found.has("visemes") else _fit(Babble.visemes(text), stream.get_length())
	return {"stream": stream, "visemes": marks}

## A line that a film still needs: tools/film/voices speaks what is in this file.
func note_missing(voice: int, text: String) -> void:
	if _missing == "":
		return
	print("no recording of ", voice, ": ", text)
	var f := FileAccess.open(_missing, FileAccess.READ_WRITE if FileAccess.file_exists(_missing) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(JSON.stringify({"voice": voice, "text": text}))

func advance(delta: float) -> void:
	_clock += delta
	_tape = maxf(_tape, minf(_tape + delta, LEADER)) if held else _tape + delta
	while _next < _timeline.size() and float(_timeline[_next]["t"]) <= _tape:
		_next += 1
		var entry: Dictionary = _timeline[_next - 1]
		if entry.has("change"):
			_change(entry["window"], entry["change"])
		else:
			_send(entry["msg"])
	while not _later.is_empty() and float(_later[0]["at"]) <= _clock:
		var due: Dictionary = _later.pop_front()
		(due["what"] as Callable).call()
	_hand_out_voices()
	if _tape >= _life_at:
		_life_at = _tape + _dice.randf_range(9.0, 17.0)
		_live()

func _in(seconds: float, what: Callable) -> void:
	var at := _clock + seconds
	var i := _later.size()
	while i > 0 and float(_later[i - 1]["at"]) > at:
		i -= 1
	_later.insert(i, {"at": at, "what": what})

func _send(msg: Dictionary) -> void:
	# Someone who was given another name keeps it, whatever the file says later.
	if msg.get("agent") is Dictionary and _names.has(msg.get("window")):
		msg = msg.duplicate(true)
		(msg["agent"] as Dictionary).merge(_names[msg["window"]], true)
	if msg["type"] == "hello" and not _film:
		msg = msg.merged({"recorded": true, "voice": msg.get("voice", {}).merged({"stt": false}, true)}, true)
	elif msg["type"] == "prompt" and msg.get("open", true):
		_last_key = _clock
	_net.receive(msg)

func _result(msg: Dictionary, code := "", message := "", data := {}) -> void:
	var error: Variant = null if code == "" else {"code": code, "message": message}
	_send({"type": "result", "req_id": msg.get("req_id", ""), "ok": code == "", "error": error, "data": data})

func _change(window: String, changes: Dictionary) -> void:
	var a := Store.agent(window).duplicate(true)
	if a.is_empty():
		return
	a["state_since"] = Store.now_ms()
	a["finished_unread"] = false
	a.merge(changes, true)
	a["needs_you"] = a["state"] in ["needs_input", "errored"]
	_send({"type": "agent", "window": window, "session": Store.window(window).get("session", ""), "agent": a})

# --- requests ------------------------------------------------------------------------------------------------------------

func request(msg: Dictionary) -> void:
	var window: String = msg.get("window", "")
	match msg["type"]:
		"say":
			_in(0.05, _hear_words.bind(msg))
		"voice_begin":
			_listener = {"window": window, "here": msg.get("here", {})}
		"voice_end":
			_end_recording(msg)
		"tts":
			_speak(msg)
		"peek":
			_send.call_deferred(Store.prompts.get(window, {"type": "prompt", "window": window, "open": false}))
		"respond":
			_in(0.25, _decide.bind(msg))
		"read_answer":
			_in(0.1, _repeat_answer.bind(msg))
		"interrupt":
			_in(0.2, _stop_work.bind(msg))
		"term":
			_type(window, msg.get("data", ""))
		"look_set":
			_in(0.05, _set_look.bind(msg))
		"look_undo":
			_in(0.05, _undo_look.bind(msg))
		"name_set":
			_in(0.1, _set_name.bind(msg))
		"manager_set":
			_in(0.1, _set_manager.bind(msg))

func _end_recording(msg: Dictionary) -> void:
	if msg["action"] == "cancel":
		_in(0.02, _result.bind(msg))
		return
	# There is no ear here. What nobody dictated was not understood.
	var said: String = "" if _dictation.is_empty() else _dictation.pop_front()
	_in(0.9, func() -> void:
		_send({"type": "transcript", "req_id": msg["req_id"], "text": said, "error": ""})
		if msg["action"] == "say" and said != "":
			_hear_words(msg.merged({"text": said}).merged(_listener, true))
		else:
			_result(msg))

func _hear_words(msg: Dictionary) -> void:
	var window: String = msg["window"]
	if window == "manager":
		_ask_manager(msg)
		return
	var a := Store.agent(window)
	if a.is_empty():
		_result(msg, "no_agent", "Nobody works at that station.")
		return
	_result(msg, "", "", {"id": msg["req_id"], "position": 1})
	var state: String = a.get("state", "")
	if state == "needs_input":
		_status(msg, "queued", "It is typed as soon as the agent is at rest.")
		_blocked(window, _take.bind(msg))
	elif state == "limit_reached":
		_status(msg, "queued", "It is typed as soon as the agent is at rest.")
		_in(4.0, _status.bind(msg, "stalled", "The agent is over its limit."))
	else:
		_status(msg, "queued", "It is typed as soon as the agent is at rest." if state == "working" else "")
		_in(2.6 if state == "working" else 0.5, _take.bind(msg))

func _status(msg: Dictionary, status: String, detail := "") -> void:
	_send({"type": "prompt_status", "req_id": msg["req_id"], "window": msg["window"], "status": status, "detail": detail})

## Who waits for your signature neither starts on something else nor finishes it. True when that has to wait as well.
func _blocked(window: String, what: Callable) -> bool:
	if Store.agent(window).get("state", "") != "needs_input":
		return false
	_waiting.get_or_add(window, []).append(what)
	return true

func _take(msg: Dictionary) -> void:
	var window: String = msg["window"]
	if Store.agent(window).is_empty():
		_status(msg, "failed", "The agent is gone.")
		return
	if _blocked(window, _take.bind(msg)):      # the question came between your words and this moment
		return
	var question: String = msg["text"]
	var report := str(Store.agent(window).get("message", ""))
	var script: Dictionary = _replies.get(question, {})
	_status(msg, "taken")
	_change(window, {"state": "working", "message": script.get("message", question.left(60)), "now": script.get("now", "Read")})
	_in(0.6, _status.bind(msg, "working"))
	for s: Dictionary in script.get("screens", []):
		_in(float(s["t"]), _send.bind(s["msg"]))
	_in(float(script.get("after", _dice.randf_range(4.0, 7.0))), func() -> void: _answer(msg, str(script.get("text", _reply(window, question, report)))))

func _answer(msg: Dictionary, text: String) -> void:
	var window: String = msg["window"]
	if Store.agent(window).is_empty():
		_status(msg, "failed", "The agent is gone.")
		return
	if _blocked(window, _answer.bind(msg, text)):
		return
	_answers[window] = {"question": msg["text"], "text": text, "spoken": Babble.plain(text, LIMITS["reply"])}
	_change(window, {"state": "done", "message": text.get_slice(".", 0).left(60), "now": "", "finished_unread": true})
	_status(msg, "answered")
	_send_answer(window, msg["req_id"])
	_in(25.0, func() -> void:
		if Store.agent(window).get("state", "") == "done":
			_change(window, {"state": "idle"}))

func _send_answer(window: String, req_id: String) -> void:
	var a := {"type": "answer", "req_id": req_id, "window": window, "at": Store.now_ms()}
	a.merge(_answers[window])
	_send(a)

func _reply(window: String, question: String, report: String) -> String:
	var a := Store.agent(window)
	var q := question.to_lower()
	for one: Dictionary in _said_back:
		if _has(q, one["words"]):
			return one["text"]
	if _has(q, ["hello", "hi", "good evening", "good morning", "who are you"]):
		return "Good evening. I am %s, %s. Nothing is on fire that I know of." % [Store.name_of(window), str(a.get("title", "at your service"))]
	if _has(q, ["how is", "how are", "status", "progress", "what are you", "going"]):
		var share := int(a.get("context_percent", -1))
		var used := " I have used %d percent of my context." % share if share >= 0 else ""
		return "It goes well. I was at this: %s.%s I will tell you when it is done." % [report if report != "" else "tidying up", used]
	if _has(q, ["test", "tests", "testing", "tested"]):
		return "The tests are through. **214 pass, one fails:** `TestDrawbridge` in `gate_test.go`. It wants the bridge raised and finds it lowered. I think the test is right."
	if _has(q, ["thank", "thanks", "well done", "good job"]):
		return "You are welcome. It was four lines, and three of them were comments."
	if _has(q, ["why"]):
		return "Because the old code retried at once, and every client did so at the same moment. Now each one waits a different while."
	return _excuse(ON_TAPE)

## Another one each time.
func _excuse(from: Array[String]) -> String:
	_excuses[from] = _excuses.get(from, -1) + 1
	return from[_excuses[from] % from.size()]

## Whole words only: nobody asks for a great hall with "What shall I do first?", or for a laboratory with "Is a tour available?".
static func _has(text: String, words: Array) -> bool:
	var plain := " "
	for c in text.to_lower().replace("’", "'"):
		plain += c if c == "'" or c.is_valid_int() or c.to_upper() != c else " "
	plain = " ".join(plain.split(" ", false))
	return words.any(func(w: String) -> bool: return (" " + w + " ") in " " + plain + " ")

func _repeat_answer(msg: Dictionary) -> void:
	var window: String = msg["window"]
	if not _answers.has(window):
		var message := str(Store.agent(window).get("message", ""))
		if message in ["", STOPPED] or not Store.agent(window).get("state", "") in ["done", "idle"]:
			_result(msg, "no_answer", "There is no finished answer yet.")
			return
		_answers[window] = {"question": "", "text": message, "spoken": Babble.plain(message, LIMITS["reply"])}
	_result(msg)
	_send_answer(window, msg["req_id"])

func _decide(msg: Dictionary) -> void:
	var window: String = msg["window"]
	var open: Dictionary = Store.prompts.get(window, {})
	if open.is_empty() or ["prompt_id", "request_id"].any(func(id: String) -> bool: return str(open.get(id, "")) != str(msg.get(id, ""))):
		_result(msg, "prompt_changed", "That question is no longer open.")
		return
	_result(msg)
	_send({"type": "prompt", "window": window, "open": false})
	var yes := str(msg["action"]).begins_with("approve")
	var wanted := str(((open.get("lines", []) as Array) + [open.get("summary", "")]).front())
	var came := _came_of(wanted) if yes else [LEFT_IT]
	_change(window, {"state": "working", "blocked_by": "", "message": str(open.get("summary", "")) if yes else "looking for another way"})
	_rewrite(window, (_call_lines(wanted) + _input_box("Working")) if yes else (_call_lines(wanted, ["You said no, so nothing was run"]) + _input_box("Thinking again")))
	_under_way[window] = _call_lines(wanted, ["Interrupted by you"] if yes else ["You said no, so nothing was run"])
	_in(9.0, func() -> void:
		if Store.agent(window).get("state", "") == "working":
			_change(window, {"state": "done", "message": came[-1], "finished_unread": true})
		if _under_way.erase(window):     # also when they have answered you in the meantime
			_rewrite(window, (_call_lines(wanted, came) if yes else [_ink("78;186;101", "⏺ ") + "All right, I left it as it was."]) + _input_box())
		var held: Array = _waiting.get(window, [])
		_waiting.erase(window)
		for what: Callable in held:
			what.call())

static func _came_of(command: String) -> Array:
	for word: String in CAME_OF_IT:
		if word in command:
			return CAME_OF_IT[word]
	return ["done, no errors"]

func _stop_work(msg: Dictionary) -> void:
	if Store.agent(msg["window"]).get("state", "") != "working":
		_result(msg, "not_working", "They are not working on anything.")
		return
	_result(msg)
	_change(msg["window"], {"state": "idle", "message": STOPPED, "now": ""})
	if _under_way.has(msg["window"]):
		_rewrite(msg["window"], _under_way[msg["window"]] + _input_box())
		_under_way.erase(msg["window"])

# --- the manager ------------------------------------------------------------------------------------------------------------

func _ask_manager(msg: Dictionary) -> void:
	_result(msg)
	var here: Dictionary = msg.get("here", {})
	var room: String = here.get("session", "")
	var q := str(msg["text"]).to_lower()
	var say := ""
	var look := {}
	# Who asks where the library is wants the way there, and no paint.
	var asks := _has(q.get_slice(" ", 0), ["where", "what", "who", "why", "when", "which", "how", "is", "are", "do", "does"]) and not _has(q, ["about"])
	for word: String in ([] if asks else THEME_WORDS.keys()):
		if _has(q, [word]):
			look["theme"] = THEME_WORDS[word]
	for word: String in ([] if asks else COLOUR_WORDS.keys()):
		if _has(q, [word]):
			look["accent"] = COLOUR_WORDS[word]
	var now := Store.look(room)
	if _has(q, ["warmer", "colder", "cooler"]):
		look["warmth"] = clampf(float(now.get("warmth", 0.0)) + (0.4 if "warmer" in q else -0.4), -1.0, 1.0)
	if _has(q, ["brighter", "darker"]):
		look["brightness"] = clampf(float(now.get("brightness", 1.0)) + (0.3 if "brighter" in q else -0.3), 0.4, 1.6)
	if _has(q, ["needs me", "need me", "waiting", "who needs"]):
		var names := Store.agents().filter(func(w: Dictionary) -> bool: return w["agent"].get("needs_you", false)).map(func(w: Dictionary) -> String: return Store.name_of(w["id"]))
		say = "Nobody needs you. Enjoy it while it lasts." if names.is_empty() else "%s. The rest can wait." % " and ".join(PackedStringArray(names))
	elif _has(q, ["undo"]) and room != "":
		_undo_look({"session": room})
		say = "It is as it was before."
	elif not look.is_empty():
		if room == "":
			say = "Gladly, but which room? Stand in it and ask me again."
		else:
			_set_look({"session": room, "look": look}, "manager")
			say = "Done. Mind the paint." if look.has("theme") else "Better?"
	say = str(_replies.get(msg["text"], {}).get("text", say))
	if say == "":
		say = _excuse(OFFICE_ON_TAPE)
	_in(1.2, func() -> void:
		_send({"type": "manager_says", "id": "m%d" % int(_clock * 1000), "text": say, "spoken": say, "reply_to": msg["req_id"], "urgency": "normal", "at": Store.now_ms()}))

func _set_look(msg: Dictionary, by := "person") -> void:
	var id: String = msg["session"]
	if not Store.sessions.has(id):
		_result(msg, "session_not_found", "There is no such room.")
		return
	_result(msg)
	if msg.get("preview", false):
		return
	var look := Store.look(id).duplicate(true)
	_before.get_or_add(id, []).append(look.duplicate(true))
	if (_before[id] as Array).size() > 20:
		(_before[id] as Array).pop_front()
	for key: String in msg["look"]:
		if msg["look"][key] == null:
			look.erase(key)
		else:
			look[key] = msg["look"][key]
	_send({"type": "look", "session": id, "look": look, "by": by, "rev": int(_clock * 1000)})

func _undo_look(msg: Dictionary) -> void:
	var list: Array = _before.get(msg["session"], [])
	if list.is_empty():
		_result(msg, "nothing_to_undo", "Nothing was changed here.")
		return
	_result(msg)
	_send({"type": "look", "session": msg["session"], "look": list.pop_back(), "by": "person", "rev": int(_clock * 1000)})

func _set_name(msg: Dictionary) -> void:
	_result(msg)
	_names[msg["window"]] = {"display_name": msg["display_name"], "title": msg["title"], "pronouns": msg["pronouns"]}
	var a := Store.agent(msg["window"]).duplicate(true)
	if not a.is_empty():
		_send({"type": "agent", "window": msg["window"], "session": Store.window(msg["window"]).get("session", ""), "agent": a})

func _set_manager(msg: Dictionary) -> void:
	_result(msg)
	var now := Store.manager.duplicate(true)
	for key: String in msg["manager"]:
		if key in PAGE:
			(now.get_or_add("settings", {}) as Dictionary)[key] = msg["manager"][key]
		else:
			now[key] = msg["manager"][key]
	_send(now.merged({"type": "manager", "window": "manager"}, true))

# --- voices -------------------------------------------------------------------------------------------------------------------

func _speak(msg: Dictionary) -> void:
	var text := Babble.plain(msg["text"], LIMITS.get(msg["purpose"], 260))
	if text == "":
		_in(0.02, _result.bind(msg, "empty", "There is nothing in it to read out."))
		return
	var box := {"spoken": text, "visemes": [], "stream": null}
	var voice := _voice_of(msg)
	var found := recording(voice, text)
	if found.is_empty():
		found = recording(voice, msg["text"])
	var task := -1
	if not found.is_empty():
		box.merge(found, true)
	else:
		note_missing(voice, text)
		task = WorkerThreadPool.add_task(_make_voice.bind(box, _throat_of(msg)))
	_voices.append({"task": task, "at": _clock + SPEECH_LAG, "msg": msg, "box": box})

## The speaker that the bridge would take.
func _voice_of(msg: Dictionary) -> int:
	var a := Store.manager if msg["window"] == "manager" else Store.agent(msg["window"])
	return int(a.get("voice", 0)) if int(msg["voice"]) == -1 else int(msg["voice"])

func _throat_of(msg: Dictionary) -> Array:
	var a := Store.manager if msg["window"] == "manager" else Store.agent(msg["window"])
	return Babble.throat(_voice_of(msg), str(a.get("pronouns", "")) if int(msg["voice"]) == -1 else "")

static func _make_voice(box: Dictionary, throat: Array) -> void:
	var marks := Babble.visemes(box["spoken"])
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = Babble.RATE
	stream.data = Babble.samples(box["spoken"], marks, throat[0], throat[1], 0.7 if throat[0] == 186.0 else 0.0)
	box["visemes"] = marks
	box["stream"] = stream

func _hand_out_voices() -> void:
	while not _voices.is_empty() and float(_voices[0]["at"]) <= _clock:
		var v: Dictionary = _voices.pop_front()
		if v["task"] >= 0:
			# Waiting keeps the order and the times of a movie the same on a slow machine.
			WorkerThreadPool.wait_for_task_completion(v["task"])
		var msg: Dictionary = v["msg"]
		_net.receive_speech({"req_id": msg["req_id"], "window": msg["window"], "purpose": msg["purpose"], "text": msg["text"], "spoken": v["box"]["spoken"], "visemes": v["box"]["visemes"]}, v["box"]["stream"])

static func _fit(marks: Array, seconds: float) -> Array:
	var stretch := seconds / maxf(Babble.duration(marks), 0.01)
	return marks.map(func(m: Array) -> Array: return [int(m[0] * stretch), m[1], m[2]])

# --- terminals ----------------------------------------------------------------------------------------------------------------

const PROMPT := "\u001b[1;38;2;138;226;52mme@keep\u001b[0m:\u001b[1;38;2;114;159;207m~/src\u001b[0m$ "

func _type(window: String, data: String) -> void:
	var w := Store.window(window)
	if w.is_empty() or data.begins_with("\u001b"):
		return   # arrows and the like
	var rested := _clock - _last_key >= QUIET
	_last_key = _clock
	if Store.prompts.has(window) and "Do you want to" in str(Store.screens.get(window, {}).get("content", "")):
		if rested:
			_press_number(window, data)     # else it belongs to what one was typing when the question came
		return
	var screen: Dictionary = Store.screens.get(window, {"type": "screen", "window": window, "rev": 0, "cols": 100, "rows": 30, "content": PROMPT}).duplicate()
	var lines := str(screen["content"]).split("\n")
	var row := lines.size() - 1
	if w.get("kind") == "agent":
		for i in lines.size():
			if "❯" in lines[i] or "› " in lines[i]:
				row = i
	var line: String = _typed.get(window, "")
	for ch in data:
		if ch == "\r" or ch == "\n":
			_enter_line(window, line, lines, w.get("kind") == "agent")
			if w.get("kind") == "agent":
				lines[row] = lines[row].left(lines[row].length() - line.length())
			else:
				row = lines.size() - 1
			line = ""
		elif ch == "\u007f" or ch == "\b":
			if line != "":
				line = line.left(-1)
				lines[row] = lines[row].left(-1)
		elif ch == "\u0003":
			lines.append(PROMPT)
			row = lines.size() - 1
			line = ""
		elif ch.unicode_at(0) >= 32:
			line += ch
			lines[row] += ch
	_typed[window] = line
	screen["rev"] = int(screen["rev"]) + 1
	screen["content"] = "\n".join(lines.slice(maxi(lines.size() - int(screen["rows"]), 0)))
	screen["cursor"] = [_bare(lines[row]).length(), mini(row, int(screen["rows"]) - 1)]
	_send(screen)

func _enter_line(window: String, line: String, lines: PackedStringArray, to_agent: bool) -> void:
	if to_agent:
		if line.strip_edges() != "":
			_in(0.1, _hear_words.bind({"type": "say", "req_id": "", "window": window, "text": line}))
		return
	var words := line.strip_edges().split(" ", false)
	match words[0] if not words.is_empty() else "":
		"": pass
		"echo": lines.append(" ".join(words.slice(1)))
		"pwd": lines.append(str(Store.window(window).get("cwd", "/home/me")))
		"whoami": lines.append("me")
		"ls": lines.append("README.md  cmd  gate.go  gate_test.go  internal")
		"clear": lines.clear()
		_: lines.append("bash: %s: command not found" % words[0])
	lines.append(PROMPT)

static func _bare(line: String) -> String:
	var out := ""
	var skip := false
	for ch in line:
		if ch == "\u001b":
			skip = true
		elif not skip:
			out += ch
		elif ch == "m":
			skip = false
	return out

## A question on the screen takes the number of one of its options, and nothing else.
func _press_number(window: String, data: String) -> void:
	var open: Dictionary = Store.prompts[window]
	for o: Dictionary in open.get("options", []):
		if data == str(int(o["n"])):
			_decide({"req_id": "", "window": window, "action": "approve" if str(o["label"]).begins_with("Yes") else "deny", "prompt_id": open.get("prompt_id", ""), "request_id": open.get("request_id", "")})
			return

# --- a question on the screen, and what came of it --------------------------------------------------------------------------------

const GREY := "136;136;136"
const VIOLET := "177;185;249"

static func _ink(rgb: String, text: String, bold := false) -> String:
	return "\u001b[%s38;2;%sm%s\u001b[0m" % ["1;" if bold else "", rgb, text]

## A call of a tool, as Claude Code shows it, and what came back.
static func _call_lines(call: String, came: Array = []) -> Array:
	var out := [_ink("78;186;101", "⏺ ") + _ink("255;255;255", call.get_slice("(", 0), true) + call.substr(call.get_slice("(", 0).length())]
	for i in came.size():
		out.append(_ink(GREY, ("  ⎿  " if i == 0 else "     ") + str(came[i])))
	return out

static func _input_box(busy := "") -> Array:
	var rule := _ink("102;102;102", "─".repeat(98))
	return ([""] if busy == "" else ["", _ink("215;119;87", "✳ %s… " % busy) + _ink(GREY, "(esc to interrupt)"), ""]) + [rule, "❯ ", rule, _ink("255;176;30", "  ⏵⏵ accept edits on") + _ink(GREY, " · ? for shortcuts")]

static func _question_lines(command: String) -> Array:
	return ["", _ink(VIOLET, "─".repeat(98)), _ink(VIOLET, " Bash command", true), "", "   " + _ink("255;255;255", command), "", " Do you want to proceed?", _ink(VIOLET, " ❯ 1. Yes"), "   2. No, and tell the agent what to do differently"]

## Puts lines under the work that a screen shows, in place of a question, a wait or the box for typing. Only the screen of
## Claude Code is known here. In a film the scenes change the screens.
func _rewrite(window: String, below: Array) -> void:
	if _film or Store.agent(window).get("harness", "") != "claude-code" or not Store.screens.has(window):
		return
	var screen: Dictionary = Store.screens[window].duplicate()
	var lines: Array = _work_on(str(screen["content"]).split("\n")) + below
	lines = lines.slice(maxi(lines.size() - int(screen["rows"]), 0))
	screen["rev"] = int(screen["rev"]) + 1
	var row := lines.find("❯ ")
	if row >= 0:
		lines[row] += str(_typed.get(window, ""))     # what one was typing is still there
	screen["cursor"] = [_bare(lines[row]).length(), row] if row >= 0 else null
	screen["content"] = "\n".join(PackedStringArray(lines))
	_send(screen)

## What stays: all above the first rule, the wait or the question. A call that has not come back belongs to the question.
static func _work_on(lines: PackedStringArray) -> Array:
	var out: Array = []
	for line in lines:
		var bare := _bare(line).strip_edges()
		if bare.begins_with("──") or bare.begins_with("✳") or bare.begins_with("Do you want to"):
			break
		out.append(line)
	while not out.is_empty() and (_bare(out[-1]).strip_edges() == "" or _bare(out[-1]).begins_with("⏺ Bash(")):
		out.pop_back()
	return out

# --- when the file has ended -----------------------------------------------------------------------------------------------------

## One small event: somebody writes to somebody, starts something, finishes it, or gets stuck.
func _live() -> void:
	var people := Store.agents()
	if people.is_empty():
		return
	if not _talk.is_empty() and _dice.randf() < 0.6:
		_talk_on()
		return
	var one: Dictionary = people[_dice.randi() % people.size()]
	var id: String = one["id"]
	match str(one["agent"].get("state", "")):
		"working":
			if _dice.randf() < 0.5 and people.size() > 1 and _talk.is_empty():
				var other: Dictionary = people[_dice.randi() % people.size()]
				if other["id"] != id:
					_write(one, other, SMALL_TALK[_dice.randi() % SMALL_TALK.size()])
			elif _dice.randf() < 0.3 and Store.prompts.is_empty():
				_get_stuck(id if _stuck.is_empty() else _stuck[_dice.randi() % _stuck.size()])
			else:
				_change(id, {"state": "done", "message": RESULTS[_dice.randi() % RESULTS.size()], "finished_unread": true, "now": ""})
		"needs_input": pass
		"done": _change(id, {"state": "idle"})
		_: _change(id, {"state": "working", "message": JOBS[_dice.randi() % JOBS.size()]})

## The next talk of the file, all in one call: the answers come while the phone still rings.
func _talk_on() -> void:
	var lines: Array = _talk[_talk_next % _talk.size()]
	_talk_next += 1
	var first := _mail_id + 1
	for i in lines.size():
		var from := Store.window(lines[i]["from"])
		var to := Store.window(lines[i]["to"])
		if from.get("agent") is Dictionary and to.get("agent") is Dictionary:
			_in(1.6 * i, _write.bind(from, to, lines[i]["text"], first if i > 0 else 0))

func _write(from: Dictionary, to: Dictionary, text: String, reply_to := 0) -> void:
	_mail_id += 1
	_send({"type": "mail", "id": _mail_id, "session": from["session"], "thread": reply_to if reply_to > 0 else _mail_id, "reply_to": reply_to,
		"kind": "reply" if reply_to > 0 else "message", "subject": "", "text": text, "at": Store.now_ms(),
		"from": {"kind": "agent", "window": from["id"], "name": from["agent"]["name"]}, "to": {"kind": "agent", "window": to["id"], "name": to["agent"]["name"]}})

func _get_stuck(id: String) -> void:
	var call := "Bash: git push origin main"
	_change(id, {"state": "needs_input", "message": "approve " + call, "blocked_by": "approval"})
	_under_way.erase(id)
	_rewrite(id, _question_lines("git push origin main"))
	_send({"type": "prompt", "window": id, "open": true, "kind": "approval", "summary": call, "lines": ["Bash(git push origin main)", "", "Do you want to proceed?", "❯ 1. Yes", "  2. No, and tell the agent what to do differently"],
		"options": [{"n": 1, "label": "Yes"}, {"n": 2, "label": "No"}], "actions": ["approve", "deny"], "prompt_id": "life%d" % int(_clock), "request_id": "", "risk": [], "can_answer": true, "why_not": ""})
