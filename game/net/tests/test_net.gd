extends Node
## The line to TUIOS: a real WebSocket to a small server in here, and the fixture that answers like a bridge.

const Babble := preload("res://net/babble.gd")
const NetScript := preload("res://net/net.gd")
const KEEP := "res://dev/fixtures/keep.json"

var _heard: Array = []       ## [signal, arguments…]
var _hooks: Array = []

func _listen(names: Array) -> void:
	_heard.clear()
	for n: String in names:
		var hook := func(a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> void: _heard.append([n, a, b, c, d])
		Bus.connect(n, hook)
		_hooks.append([n, hook])

func _deaf() -> void:
	for h: Array in _hooks:
		Bus.disconnect(h[0], h[1])
	_hooks.clear()

## The next test knows nothing of a recording.
func _end_of_tape() -> void:
	Net.set_process(true)
	Net.mode = "none"
	Store.hello = {}

func _got(what: String) -> Array:
	return _heard.filter(func(h: Array) -> bool: return h[0] == what)

# --- the bridge -----------------------------------------------------------------------------------------------------------

## A server for one client at a time.
class Bridge extends RefCounted:
	var tcp := TCPServer.new()
	var peer: WebSocketPeer
	var texts: Array = []
	var sounds: Array[PackedByteArray] = []
	func _init(port: int) -> void:
		tcp.listen(port, "127.0.0.1")
	func poll() -> void:
		if tcp.is_connection_available():
			peer = WebSocketPeer.new()
			peer.outbound_buffer_size = 4 << 20
			peer.accept_stream(tcp.take_connection())
		if peer:
			peer.poll()
			while peer.get_available_packet_count() > 0:
				var p := peer.get_packet()
				if peer.was_string_packet():
					texts.append(JSON.parse_string(p.get_string_from_utf8()))
				else:
					sounds.append(p)
	func ready() -> bool:
		return peer != null and peer.get_ready_state() == WebSocketPeer.STATE_OPEN
	func send(msg: Dictionary) -> void:
		peer.send_text(JSON.stringify(msg))
	func last(kind: String) -> Dictionary:
		for i in range(texts.size() - 1, -1, -1):
			if texts[i]["type"] == kind:
				return texts[i]
		return {}

## Runs both ends until check is true, at most about five seconds.
func _until(net: Node, bridge: Bridge, check: Callable) -> bool:
	for i in 500:
		bridge.poll()
		net._process(0.01)
		if check.call():
			return true
		OS.delay_msec(4)
	return false

func _frame(head: Dictionary, samples: int) -> PackedByteArray:
	var json := JSON.stringify(head).to_utf8_buffer()
	var out := "QLA1".to_ascii_buffer()
	out.resize(8)
	out.encode_u32(4, json.size())
	out.append_array(json)
	var pcm := PackedByteArray()
	pcm.resize(samples * 2)
	out.append_array(pcm)
	return out

func test_bridge_line() -> String:
	var bridge := Bridge.new(47391)
	var net: Node = NetScript.new()
	add_child(net)
	net.set_process(false)
	_listen(["connected", "disconnected", "speech_ready", "speech_failed", "request_done", "notice", "prompt_status"])
	var wrong: String = await _drive_bridge(bridge, net)
	_deaf()
	net.stop()
	net.queue_free()
	return wrong

func _drive_bridge(bridge: Bridge, net: Node) -> String:
	net.connect_to_bridge("ws://127.0.0.1:47391/ws", "a token")
	if not _until(net, bridge, bridge.ready):
		return "no connection"
	if not "token=a%20token" in bridge.peer.get_requested_url():
		return "the token is not in " + bridge.peer.get_requested_url()
	bridge.send({"type": "hello", "v": 1, "tuios": {"connected": true}, "voice": {"tts": false}, "token": "the next"})
	if not _until(net, bridge, func() -> bool: return not bridge.last("hello").is_empty()):
		return "no hello from the game"
	bridge.send({"type": "from the future", "x": null})
	bridge.send({"type": "notice", "level": "info", "text": "The voices are ready.", "voice": {"tts": true, "stt": true}})
	if not _until(net, bridge, func() -> bool: return _got("notice").size() == 1):
		return "no notice"
	if not net.has_voices():
		return "a notice did not turn the voices on"

	# A long line of speech, larger than the socket's usual buffer.
	var id: String = net.tts("w", "Hello", "mail")
	_until(net, bridge, func() -> bool: return not bridge.last("tts").is_empty())
	if bridge.last("tts").get("voice") != -1.0 or bridge.last("tts").get("req_id") != id:
		return "tts: %s" % bridge.last("tts")
	bridge.peer.send(_frame({"req_id": id, "window": "w", "purpose": "mail", "text": "Hello", "spoken": "Hello.", "rate": 22050, "duration_ms": 30000, "visemes": [[0, 12, 0.5]]}, 22050 * 30))
	bridge.send({"type": "result", "req_id": id, "ok": true, "error": null, "data": {}})
	if not _until(net, bridge, func() -> bool: return _got("speech_ready").size() == 1):
		return "no speech"
	var speech: Dictionary = _got("speech_ready")[0][1]
	if absf(speech["duration"] - 30.0) > 0.01 or speech["visemes"].size() != 1 or speech["spoken"] != "Hello.":
		return "speech: %s s, %s" % [speech["duration"], speech["visemes"]]
	var silent: String = net.tts("w", "…", "mail")
	bridge.send({"type": "result", "req_id": silent, "ok": false, "error": {"code": "empty", "message": "nothing"}, "data": {}})
	if not _until(net, bridge, func() -> bool: return _got("speech_failed").size() == 1):
		return "a voice that fails was not reported"
	if _got("request_done").size() != 0:
		return "voices are not requests for the HUD: %s" % [_got("request_done")]
	for junk: PackedByteArray in [PackedByteArray([1, 2, 3]), "QLA1".to_ascii_buffer() + PackedByteArray([255, 255, 255, 127]), "QLA1".to_ascii_buffer() + PackedByteArray([2, 0, 0, 0, 91, 93])]:
		net.receive_audio(junk)

	# The microphone.
	var rec: String = net.voice_begin("w")
	net.voice_chunk(PackedByteArray([1, 0, 2, 0]))
	net.voice_end(rec, "transcribe")
	net.voice_chunk(PackedByteArray([3, 0]))
	_until(net, bridge, func() -> bool: return not bridge.last("voice_end").is_empty())
	if bridge.sounds.size() != 1 or bridge.sounds[0] != "QLM1".to_ascii_buffer() + PackedByteArray([1, 0, 2, 0]) or bridge.last("voice_begin")["rate"] != 16000.0:
		return "microphone: %s" % [bridge.sounds]
	var late: String = net.voice_begin("manager")
	net.voice_begin("w")
	net.voice_end(late, "cancel")
	net.voice_chunk(PackedByteArray([5, 0]))
	if not _until(net, bridge, func() -> bool: return bridge.sounds.size() == 2):
		return "the end of an older recording takes the sound of the one that goes on"

	# The manager hears where the person is.
	Bus.room_entered.emit("s-1")
	net.say("manager", "Warmer, please")
	_until(net, bridge, func() -> bool: return not bridge.last("say").is_empty())
	Bus.room_left.emit("s-1")
	if bridge.last("say").get("here", {}).get("session") != "s-1":
		return "the manager does not know the place: %s" % bridge.last("say")

	# The line breaks. Requests fail, and it comes back with what was watched.
	net.watch(["a", "b", "a", ""])
	var lost: String = net.interrupt("a")
	bridge.poll()
	bridge.peer.close(1011, "something broke")
	if not _until(net, bridge, func() -> bool: return _got("disconnected").size() == 1):
		return "nobody noticed that the line broke"
	if not _got("request_done").any(func(h: Array) -> bool: return h[1] == lost and not h[2] and h[3]["code"] == "offline"):
		return "a request hangs: %s" % [_got("request_done")]
	bridge.texts.clear()
	bridge.peer = null
	if not _until(net, bridge, bridge.ready):
		return "no second call"
	bridge.send({"type": "hello", "v": 1})
	if not _until(net, bridge, func() -> bool: return not bridge.last("watch").is_empty()):
		return "the second call has nothing to say"
	if bridge.last("watch")["windows"] != ["a", "b"]:
		return "watches %s" % [bridge.last("watch")["windows"]]
	if not "token=the%20next" in bridge.peer.get_requested_url():
		return "the first token opened the line, and the second call came with " + bridge.peer.get_requested_url()
	if Store.hello.has("token") or _got("connected").any(func(h: Array) -> bool: return (h[1] as Dictionary).has("token")):
		return "the whole game gets to see the token"
	return ""

## Its hello ends the token that opened the line. Without the bridge's own hello the game knows no other, so it keeps quiet
## and calls again with the one that it has.
func test_a_line_that_breaks_before_the_hello() -> String:
	var bridge := Bridge.new(47392)
	var net: Node = NetScript.new()
	add_child(net)
	net.set_process(false)
	net.watch(["a"])
	net.connect_to_bridge("ws://127.0.0.1:47392/ws", "first")
	var wrong := ""
	if not _until(net, bridge, bridge.ready):
		wrong = "no connection"
	for i in 20:
		bridge.poll()
		net._process(0.01)
		OS.delay_msec(2)
	net.term("a", "early")
	bridge.poll()
	if not bridge.texts.is_empty():
		wrong = "it says too much: %s" % [bridge.texts]
	bridge.peer.close(1011, "something broke")
	bridge.peer = null
	if not _until(net, bridge, bridge.ready):
		wrong = "no second call"
	elif not "token=first" in bridge.peer.get_requested_url():
		wrong = "it calls with " + bridge.peer.get_requested_url()
	net.stop()
	net.queue_free()
	return wrong

## Whoever was told to go does not call again: another program may listen there by then.
func test_told_to_go() -> String:
	var port := 21950 + randi() % 5000
	var wrong := ""
	for code: int in [1001, 4001, 4003]:
		var bridge := Bridge.new(port + code % 50)
		var net: Node = NetScript.new()
		add_child(net)
		_listen(["connected", "disconnected"])
		net.connect_to_bridge("ws://127.0.0.1:%d/ws" % (port + code % 50), "t")
		if not _until(net, bridge, func() -> bool: return bridge.ready()):
			wrong = "no connection"
		bridge.peer.close(code, "Off you go.")
		if not _until(net, bridge, func() -> bool: return _got("disconnected").size() == 1 and net.mode == "none"):
			wrong = "%d: the game goes on, %s" % [code, net.mode]
		elif _got("disconnected")[0][1] != "Off you go.":
			wrong = "%d: the person hears %s" % [code, _got("disconnected")[0][1]]
		for i in 60:
			net._process(0.1)
			OS.delay_msec(2)
		if bridge.tcp.is_connection_available():
			wrong = "%d: the game calls again" % code
		_deaf()
		net.free()
		bridge.tcp.stop()
	return wrong

## The bridge hands the token over on stdin, so this starts a game with a pipe there.
func test_the_token_comes_on_stdin() -> String:
	OS.set_environment("QUARTERLIFE_TOKEN", "from the environment")
	var wrong := ""
	for c: Array in [["--token-on-stdin", "a secret"], ["", "from the environment"]]:
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://net/tests/token.gd", "--", c[0]])
		var p := OS.execute_with_pipe(OS.get_executable_path(), args)
		(p["stdio"] as FileAccess).store_line("a secret")
		(p["stdio"] as FileAccess).flush()
		var said := (p["stderr"] as FileAccess).get_line()
		while said != "" and not said.begins_with("token"):
			said = (p["stderr"] as FileAccess).get_line()
		if said != "token '%s', then ''" % c[1]:
			wrong = "with '%s' the game has %s" % [c[0], said]
	OS.unset_environment("QUARTERLIFE_TOKEN")
	return wrong

func test_nobody_there() -> String:
	var net: Node = NetScript.new()
	add_child(net)
	net.set_process(false)
	_listen(["request_done", "speech_failed", "disconnected"])
	var a: String = net.say("w", "Hello")
	var b: String = net.tts("w", "Hello", "mail")
	var early := _heard.size()
	await get_tree().process_frame
	var done := _got("request_done")
	var failed := _got("speech_failed")
	_deaf()
	net.queue_free()
	if early > 0 or done.size() != 1 or done[0][1] != a or done[0][3]["code"] != "offline" or failed.size() != 1 or failed[0][1] != b:
		return "%s %s" % [done, failed]
	return ""

## Keys have no answer, so somebody has to say that they are lost: once, not for every key.
func test_lost_keys_are_told_once() -> String:
	var net: Node = NetScript.new()
	add_child(net)
	net.set_process(false)
	_listen(["notice"])
	for c in "make":
		net.term("w", c)
	var first := _got("notice").size()
	net.mode = "fixture"      # a line that is open again, and breaks again
	net._fixture = preload("res://net/fixture.gd").new(net)
	net._greet()
	net.term("w", "a")
	net.online = false
	net.term("w", "b")
	net.term("w", "c")
	var told := _got("notice")
	_deaf()
	net.queue_free()
	return "" if first == 1 and told.size() == 2 and told[0][1] == "warn" else "%d, then %s" % [first, told]

func test_patience_ends() -> String:
	var net: Node = NetScript.new()
	_listen(["request_done"])
	net.online = true
	net.mode = "bridge"
	net._socket = null
	net._pending["g1"] = {"kind": "say", "window": "w", "left": 1.0}
	net._age_requests(0.6)
	var soon := _heard.size()
	net._age_requests(0.6)
	var wrong := "" if soon == 0 and _heard.size() == 1 and _heard[0][3]["code"] == "timeout" else "%d %s" % [soon, _heard]
	_deaf()
	net.free()
	return wrong

# --- the fixture ------------------------------------------------------------------------------------------------------------

func _run(seconds: float) -> void:
	for i in int(seconds * 10.0):
		Net._process(0.1)

func test_fixture_talk() -> String:
	Net.start_fixture(KEEP)
	Net.set_process(false)
	_listen(["prompt_status", "answer_ready", "transcript_ready", "request_done", "speech_ready"])
	var wrong := _drive_fixture()
	_deaf()
	_end_of_tape()
	return wrong

func _drive_fixture() -> String:
	_run(1.0)
	var id: String = Net.say("w-writer", "Please run the tests")
	_run(9.0)
	var steps := _got("prompt_status").map(func(h: Array) -> String: return h[3])
	if steps != ["queued", "taken", "working", "answered"]:
		return "steps %s" % [steps]
	var answers := _got("answer_ready")
	if answers.size() != 1 or answers[0][2]["req_id"] != id or not "TestDrawbridge" in answers[0][2]["spoken"] or "*" in answers[0][2]["spoken"]:
		return "answers %s" % [answers]
	if Store.agent("w-writer")["state"] != "done" or not Store.agent("w-writer")["finished_unread"]:
		return "the writer is " + Store.agent("w-writer")["state"]
	Net.voice_end(Net.voice_begin("w-writer"), "transcribe")
	Net.tts("w-writer", "The *tests* pass.", "reply")
	_run(1.5)
	if _got("transcript_ready").size() != 1 or _got("transcript_ready")[0][2] != "":
		return "it hears words that nobody said: %s" % [_got("transcript_ready")]
	var speech := _got("speech_ready")
	if speech.size() != 1 or speech[0][1]["spoken"] != "The tests pass." or absf(speech[0][1]["duration"] - 1.1) > 0.7:
		return "speech %s" % [speech]
	return ""

## The evening of the demo in a browser: it hears nobody, and says so when it has no answer.
func test_the_recorded_evening_is_honest() -> String:
	Net.start_fixture("res://dev/fixtures/evening.json")
	Net.set_process(false)
	_listen(["answer_ready", "manager_said"])
	_run(0.5)
	var wrong := "" if Store.is_recorded() and not Store.hello["voice"]["stt"] else "it does not say that it is a recording: %s" % Store.hello
	for i in 3:
		Net.say("w-planner", "What is this place, and are you real?")
		_run(9.0)
	Net.say("w-planner", "Thank you")
	Net.say("manager", "Are you real?")
	_run(9.0)
	var texts := _got("answer_ready").map(func(h: Array) -> String: return h[2]["text"])
	if texts.size() != 4 or not texts.slice(0, 3).all(func(t: String) -> bool: return "TUIOS" in t) or texts[0] == texts[1] or texts[1] == texts[2]:
		wrong = "answers %s" % [texts]
	elif not "welcome" in texts[3] or not "recorded" in _got("manager_said")[0][1]["text"]:
		wrong = "%s, %s" % [texts[3], _got("manager_said")]
	_deaf()
	_end_of_tape()
	return wrong

## The manager of the recording paints a room when somebody wants it, and not because of half a word.
func test_only_a_wish_paints_a_room() -> String:
	Net.start_fixture("res://dev/fixtures/evening.json")
	Net.set_process(false)
	_run(0.5)
	var room: String = Store.sessions.keys()[0]
	var was := Net._room
	Net._room = room
	var before := Store.look(room).duplicate(true)
	var wrong := ""
	for words: String in ["What shall I do first?", "Forget it.", "Is a tour available?", "Where is the library?", "Who works in the greenhouse?", "I am tired of this.", "How is the foundry doing?"]:
		Net.say("manager", words)
		_run(2.0)
		if Store.look(room) != before: wrong = "'%s' painted the room: %s" % [words, Store.look(room)]
	for wish: Array in [["Could this be a GREENHOUSE, please?", "theme", "glasshouse"], ["What about a library?", "theme", "archive"], ["Paint it red!", "accent", "#FF5A4A"]]:
		Net.say("manager", wish[0])
		_run(2.0)
		if Store.look(room).get(wish[1]) != wish[2]: wrong = "'%s' gives %s" % [wish[0], Store.look(room)]
	Net._room = was
	_end_of_tape()
	return wrong

func _screen(window: String) -> String:
	return "\n".join(PackedStringArray(Array(str(Store.screens[window]["content"]).split("\n")).map(func(l: String) -> String: return Net.Fixture._bare(l))))

func test_a_question_leaves_the_screen_when_it_is_answered() -> String:
	var wrong := ""
	for how: Array in [["approve", "staging is up to date"], ["deny", "I left it as it was"], ["1", "staging is up to date"]]:
		Net.start_fixture("res://dev/fixtures/evening.json")
		Net.set_process(false)
		_run(36.0)
		if not "Do you want to proceed?" in _screen("w-ship"): wrong = "no question"
		if how[0] == "1": Net.term("w-ship", "1")
		else: Net.respond("w-ship", how[0], "", [], Store.prompts["w-ship"])
		_run(1.0)
		var at_once := _screen("w-ship")
		_run(10.0)
		var after := _screen("w-ship")
		if "Do you want" in at_once or not "Bash(make deploy ENV=staging)" in at_once or not "esc to interrupt" in at_once: wrong = "%s, at once: %s" % [how, at_once]
		if not how[1] in after or "esc to interrupt" in after or after.count("make deploy") != 1 or not "all green" in after: wrong = "%s, afterwards: %s" % [how, after]
		# Later somebody else needs a signature, and the screen shows that, too.
		Net.tape()._get_stuck("w-ship")
		if not "git push origin main" in _screen("w-ship") or not "Do you want to proceed?" in _screen("w-ship"): wrong = "the next question is not there: %s" % _screen("w-ship")
	Store.prompts.clear()
	_end_of_tape()
	return wrong

## What one is typing when a question comes is no answer to it, and it is not lost. Nor does anybody work for ever.
func test_a_screen_keeps_up_with_what_you_do() -> String:
	Net.start_fixture("res://dev/fixtures/evening.json")
	Net.set_process(false)
	_run(33.5)
	var wrong := ""
	for c in "run ": Net.term("w-ship", c)
	_run(1.0)
	for c in "1 more": Net.term("w-ship", c)
	if not Store.prompts.has("w-ship") or not "Do you want to proceed?" in _screen("w-ship"): wrong = "a number in a sentence is taken for a yes"
	_run(1.5)
	Net.term("w-ship", "1")
	_run(1.0)
	if Store.prompts.has("w-ship") or not "❯ run " in _screen("w-ship"): wrong = "where are the words: %s" % _screen("w-ship")
	Net.interrupt("w-ship")
	_run(1.0)
	_listen(["answer_ready"])
	Net.read_answer("w-ship")
	_run(1.0)
	if not _got("answer_ready").is_empty(): wrong = "who was stopped has finished nothing, and says %s" % [_got("answer_ready")]
	_deaf()
	if not "Interrupted by you" in _screen("w-ship") or "esc to interrupt" in _screen("w-ship"): wrong = "interrupted: %s" % _screen("w-ship")
	_run(10.0)
	if "staging is up to date" in _screen("w-ship"): wrong = "it was interrupted, and is done all the same"
	# Somebody answers you before the work is done.
	Net.tape()._get_stuck("w-ship")
	_run(2.0)
	Net.respond("w-ship", "approve", "", [], Store.prompts["w-ship"])
	_run(1.0)
	Net.tape()._change("w-ship", {"state": "done"})
	_run(10.0)
	if not "main is pushed" in _screen("w-ship") or "esc to interrupt" in _screen("w-ship"): wrong = "it works for ever: %s" % _screen("w-ship")
	# Some screens do not show the question. There a number is a number.
	Net.tape()._get_stuck("w-moon")
	_run(2.0)
	Net.term("w-moon", "1")
	_run(1.0)
	if not Store.prompts.has("w-moon"): wrong = "a yes to a question that the screen does not show"
	Store.prompts.clear()
	_end_of_tape()
	return wrong

## Your words and somebody's question can meet. Then the question stays, and the answer comes after it is decided.
func test_words_wait_for_a_question_that_comes_after_them() -> String:
	var wrong := ""
	for when: float in [33.0, 29.0]:      # before they start on your words, and before they answer
		Net.start_fixture("res://dev/fixtures/evening.json")
		Net.set_process(false)
		_listen(["answer_ready"])
		_run(when)
		Net.say("w-ship", "Are you real?")
		_run(46.0 - when)
		if not Store.prompts.has("w-ship") or Store.agent("w-ship")["state"] != "needs_input" or _got("answer_ready").size() > 0:
			wrong = "said at %s: %s with a question open, %d answers" % [when, Store.agent("w-ship")["state"], _got("answer_ready").size()]
		Net.respond("w-ship", "approve", "", [], Store.prompts.get("w-ship", {}))
		_run(19.0)
		if wrong == "" and _got("answer_ready").size() != 1:
			wrong = "said at %s: %d answers in the end" % [when, _got("answer_ready").size()]
		_deaf()
	Store.prompts.clear()
	_end_of_tape()
	return wrong

func test_fixture_prompt() -> String:
	Net.start_fixture(KEEP)
	Net.set_process(false)
	_listen(["request_done", "prompt_status"])
	_run(31.0)
	var wrong := ""
	Net.say("w-deploy", "And tell me how it went")
	_run(2.0)
	if Store.prompts.has("w-deploy") == false or _got("prompt_status").size() != 1:
		wrong = "deploy should wait: %s" % [_heard]
	var id: String = Net.respond("w-deploy", "approve", "", [], Store.prompts.get("w-deploy", {}))
	_run(0.5)
	if Store.prompts.has("w-deploy") or Store.agent("w-deploy")["state"] != "working":
		wrong = "approval did not work"
	elif not _got("request_done").any(func(h: Array) -> bool: return h[1] == id and h[2]):
		wrong = "no result for the approval"
	_run(18.0)
	if wrong == "" and _got("prompt_status")[-1][3] != "answered":
		wrong = "what was said to a blocked agent got lost: %s" % [_got("prompt_status")]
	Net.look_set("s-docs", {"theme": "archive", "warmth": 0.5})
	Net.look_set("s-docs", {"warmth": null})
	_run(0.3)
	if Store.look("s-docs") != {"theme": "archive"}:
		wrong = "look %s" % Store.look("s-docs")
	Net.look_undo("s-docs")
	Net.name_set("w-shell", "x", "", "", false)
	Net.name_set("w-gemini", "Zed", "", "they/them", true)
	_run(80.0)
	if wrong == "" and (Store.look("s-docs").get("warmth") != 0.5 or Store.name_of("w-gemini") != "Zed"):
		wrong = "undo %s, name %s" % [Store.look("s-docs"), Store.name_of("w-gemini")]
	_deaf()
	_end_of_tape()
	return wrong

## What a film asks of the tape: only some rooms, acts on cue, answers by the script, and words put into the visitor's mouth.
func test_fixture_with_a_script() -> String:
	Net.fixture_rooms = ["s-infra", "s-times"]
	Net.start_fixture("res://dev/fixtures/show.json")
	Net.fixture_rooms = []
	Net.set_process(false)
	_run(0.5)
	var wrong := "" if Store.sessions.size() == 2 else "rooms %s" % [Store.sessions.keys()]
	if Store.is_recorded() or not Store.hello["voice"]["stt"]:
		wrong = "nobody hears the visitor of a film"
	_listen(["mail_received", "transcript_ready", "answer_ready"])
	Net.tape().cue("approve")
	Net.tape().cue("hall")
	_run(0.3)
	if Store.agent("w-ship")["state"] != "needs_input" or not Store.prompts.has("w-ship") or _got("mail_received").size() != 1:
		wrong = "the acts did not play: %s %s" % [Store.agent("w-ship")["state"], _heard]
	Net.tape().dictate("Zuri, are the ferry times right?")
	Net.voice_end(Net.voice_begin("w-planner"), "transcribe")
	_run(1.2)
	if _got("transcript_ready").is_empty() or _got("transcript_ready")[0][2] != "Zuri, are the ferry times right?":
		wrong = "heard something else: %s" % [_heard]
	Net.say("w-planner", "Zuri, are the ferry times right?")
	_run(6.5)
	if _got("answer_ready").is_empty() or not str(_got("answer_ready")[0][2]["text"]).begins_with("They are now."):
		wrong = "another answer: %s" % [_heard]
	_run(60.0)
	if _got("mail_received").size() != 1:
		wrong = "the tape went on by itself"
	_deaf()
	_end_of_tape()
	return wrong

func test_fixture_terminal() -> String:
	Net.start_fixture(KEEP)
	Net.set_process(false)
	Net.term("w-shell", "echo hallo")
	Net.term("w-shell", "x\u007f\r")
	Net.term("w-shell", "\u001b[A")
	_run(0.3)
	var lines := str(Store.screens["w-shell"]["content"]).split("\n")
	_end_of_tape()
	if lines.size() != 3 or not lines[0].ends_with("echo hallo") or lines[1] != "hallo" or Store.screens["w-shell"]["cursor"] != [15, 2]:
		return "%s %s" % [lines, Store.screens["w-shell"]["cursor"]]
	return ""

func test_babble() -> String:
	var marks := Babble.visemes("Can you look at the backoff in client.go, before I merge it? 42!")
	for i in range(1, marks.size()):
		if marks[i][0] < marks[i - 1][0] or marks[i][1] < 0 or marks[i][1] > 14:
			return "bad mark %s" % [marks[i]]
	var pcm := Babble.samples("Can you look", Babble.visemes("Can you look"), 200.0, 1.1)
	var peak := 0
	var sum := 0.0
	for i in range(0, pcm.size(), 2):
		peak = maxi(peak, absi(pcm.decode_s16(i)))
		sum += pow(pcm.decode_s16(i) / 32768.0, 2)
	var loud := sqrt(sum / (pcm.size() / 2.0))
	if peak > 32100 or loud < 0.03 or loud > 0.4:
		return "peak %d, loudness %.3f" % [peak, loud]
	if Babble.visemes("...").size() < 2 or Babble.duration([]) != 0.0:
		return "nothing to say should be silence"
	return ""
