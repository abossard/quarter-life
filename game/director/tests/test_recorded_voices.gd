extends RefCounted
## In the recorded evening nobody babbles: every sentence that stands in the game has a recording by everybody who can say it.
## tools/film/make_show.py lists what is spoken. This asks the game, so that a new sentence does not come without a voice.
## A name that the visitor gave, to a person or a room, is not on the tape, and neither is another voice for the manager.

const EVENING := "res://dev/fixtures/evening.json"
const Fixture := preload("res://net/fixture.gd")
const Conversation := preload("res://director/conversation.gd")
const Scene := preload("res://director/call_scene.gd")
const Announcer := preload("res://director/announcer.gd")
const ManagerPage := preload("res://ui/panels/page_manager.gd")

var _tape: Fixture
var _missing: Array[String] = []

func _needs(voice: int, texts: Array) -> void:
	for text: String in texts:
		var line := "%d: %s" % [voice, text]
		if not line in _missing and _tape.recording(voice, text).is_empty():
			_missing.append(line)

func _result() -> String:
	return "" if _missing.is_empty() else "%d without a recording: %s" % [_missing.size(), "; ".join(PackedStringArray(_missing.slice(0, 12)))]

func test_every_sentence_of_the_game_is_on_the_tape() -> String:
	_missing.clear()
	_tape = Fixture.new(Net)
	_tape.open(EVENING)
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EVENING))
	# Who calls and who is called: a letter whose answer comes too late is a call of its own, so both of them pick up.
	var on_phone := {}
	for talk: Array in file["talk"]:
		for line: Dictionary in talk:
			on_phone[line["from"]] = true
			on_phone[line["to"]] = true
	# How it goes with them, apart from working and having nothing to do.
	var trouble := {}
	for id: String in file["stuck"]:
		trouble[id] = "needs_input"
	for entry: Dictionary in file["timeline"]:
		var state := str((entry.get("change", {}) as Dictionary).get("state", ""))
		if state in ["needs_input", "errored"]:
			trouble[entry["window"]] = state
	for entry: Dictionary in file["timeline"]:
		match str((entry.get("msg", {}) as Dictionary).get("type", "")):
			"world":
				for s: Dictionary in entry["msg"]["sessions"]:
					for w: Dictionary in s["windows"]:
						if w["agent"] is Dictionary:
							_person(w, str(trouble.get(w["id"], "")), on_phone.has(w["id"]), str(s["label"]))
			"manager":
				_needs(int(entry["msg"]["voice"]), Fixture.OFFICE_ON_TAPE + [Keeper.SPEAKS["hello_on_tape"], ManagerPage.SAMPLE])
	_needs(-2, Announcer.WELCOME)
	return _result()

func _person(window: Dictionary, trouble: String, on_phone: bool, room: String) -> void:
	var a: Dictionary = window["agent"]
	var voice := int(a["voice"])
	_needs(voice, Conversation.ACKS["working"] + Conversation.ACKS[""] + Fixture.ON_TAPE + Fixture.RESULTS)
	if on_phone:
		_needs(voice, Scene.NOTED)
	if trouble == "":
		return
	_needs(voice, Conversation.ACKS[trouble])
	if on_phone:
		_needs(voice, Scene.NOTED_BY[trouble])
	_needs(-2, Announcer.LINES[trouble].map(func(line: String) -> String: return line % [a["display_name"], room]))
	if trouble == "needs_input":
		_needs(voice, Conversation.THANKS["approve"] + Conversation.THANKS["deny"] + [Fixture.CAME_OF_IT["push"][-1], Fixture.LEFT_IT])

## Plays the evening without a keep, and asks for the sentences that are made of names on the spot: who waits together is
## decided by the tape, so they are few.
func test_the_names_of_who_needs_you_are_on_the_tape() -> String:
	_missing.clear()
	Net.start_fixture(EVENING)
	Net.set_process(false)
	_tape = Net.tape()
	var said: Array[String] = []
	var hear := func(line: Dictionary) -> void: said.append(str(line["text"]))
	var read := func(window: String, answer: Dictionary) -> void: _needs(int(Store.agent(window)["voice"]), [str(answer["text"])])
	Bus.manager_said.connect(hear)
	Bus.answer_ready.connect(read)
	var voice := int(Store.manager.get("voice", 0))
	for t in 260:
		# The visitor signs after both have waited for a while. Until then somebody else may still look at the title.
		if t == 100 and Store.prompts.has("w-ship"):
			Net.respond("w-ship", "approve", "", [], Store.prompts["w-ship"])
		if t % 10 == 0:
			Net.read_answer("w-ship")
		if t % 5 == 0:
			Net.say("manager", "Who needs me?")
		if t < 100:
			_welcome_back()
		for i in 10:
			Net._process(0.1)
	Bus.manager_said.disconnect(hear)
	Bus.answer_ready.disconnect(read)
	Net.set_process(true)
	Net.mode = "none"
	Store.hello = {}
	_needs(voice, said)
	if not said.any(func(text: String) -> bool: return " and " in text) or not "Mateo Pingwell. The rest can wait." in said:
		return "the evening has changed, nobody waits together: %s" % [said]
	return _result()

func _welcome_back() -> void:
	var waiting := Store.agents().filter(func(w: Dictionary) -> bool: return w["agent"]["state"] in ["needs_input", "errored"])
	if waiting.size() == 1:
		_needs(-2, [Announcer.WELCOME_NEEDED[0] % [Store.name_of(waiting[0]["id"]), Store.session(waiting[0]["session"])["label"]]])
	elif waiting.size() > 1:
		_needs(-2, [Announcer.WELCOME_NEEDED[1] % Announcer.count(waiting.size())])
