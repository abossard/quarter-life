extends "res://ui/tests/rig.gd"
## Calling the manager from anywhere, by key, by typing and hands-free.

const Recorder := preload("res://player/voice_recorder.gd")

func _look_at_nobody() -> void:
	Bus.focus_changed.emit({"kind": "", "window": "", "node": null, "title": "", "actions": []})

func test_a_key_opens_the_line_and_letting_go_sends_at_once() -> String:
	set_up()
	var out := await _call(KEY_G)
	tear_down()
	return out

func test_v_does_the_same_when_you_look_at_nobody() -> String:
	set_up()
	_look_at_nobody()
	var out := await _call(KEY_V)
	tear_down()
	return out

func _call(k: Key) -> String:
	key(k)
	if net.all("voice_begin") != [["voice_begin", "manager"]]: return "voice_begin: %s" % [net.calls]
	recorder.speak(0.8)
	pass_time(hud.radio, 0.1)
	hud._process(0.016)
	if hud.radio.state != "recording" or hud.radio.level() <= 0.0: return "it does not show that it hears you: %s" % hud.radio.state
	if player.is_held() or hud.mode != "play": return "one cannot walk while one calls"
	if player.walkie.goal != "talk": return "no radio in the hand: %s" % player.walkie.goal
	key(k, false)
	var req := "r%d" % net._n
	if net.all("voice_end") != [["voice_end", req, "say"]]: return "it is not sent at once: %s" % [net.all("voice_end")]
	if hud.radio.state != "hearing": return "state %s" % hud.radio.state
	Bus.transcript_ready.emit(req, " make it warmer in here ", "")
	if hud.radio.state != "thinking" or hud.radio.words != "make it warmer in here": return "the words are not shown: '%s'" % hud.radio.words
	if not net.all("say").is_empty(): return "it is said twice"
	Bus.manager_said.emit({"id": "m1", "text": "Done.", "spoken": "Done.", "reply_to": req, "urgency": "normal", "at": 0})
	return "" if hud.radio.state == "" else "the words stay after the answer"

func test_escape_cancels_and_a_tap_is_no_call() -> String:
	set_up()
	key(KEY_G)
	recorder.speak(0.8)
	tap(KEY_ESCAPE)
	key(KEY_G, false)
	var out := ""
	if net.all("voice_end").map(func(c: Array) -> String: return c[2]) != ["cancel"]: out = "Esc: %s" % [net.all("voice_end")]
	if hud.mode != "play" or hud.radio.is_open(): out = "Esc opened something else: %s" % hud.mode
	key(KEY_G)
	recorder.speak(0.1)
	key(KEY_G, false)
	if hud.radio.state != "refused" or net.all("voice_end")[-1][2] != "cancel": out = "a tap was sent"
	tear_down()
	return out

func test_one_press_starts_and_one_ends_it() -> String:
	set_up()
	Settings.press_once = ["call_manager"]
	tap(KEY_G)
	recorder.speak(0.8)
	pass_time(hud.radio, 0.1)
	var on := hud.radio.state
	tap(KEY_G)
	var ends := net.all("voice_end")
	Settings.press_once = []
	tear_down()
	return "" if on == "recording" and ends.size() == 1 and ends[0][2] == "say" else "%s, %s" % [on, ends]

func test_it_says_why_nobody_answers() -> String:
	set_up()
	Store.hello = {"voice": {"stt": false}}
	key(KEY_G)
	key(KEY_G, false)
	var deaf := hud.radio._say_why
	Store.manager["mode"] = "off"
	key(KEY_G)
	key(KEY_G, false)
	var off := hud.radio._say_why
	var asked := net.all("voice_begin").size()
	tear_down()
	if not "type" in deaf: return "without a speech engine: '%s'" % deaf
	return "" if "Nobody" in off and asked == 0 else "with nobody there: '%s', %d calls" % [off, asked]

func test_typing_to_the_manager() -> String:
	set_up()
	_look_at_nobody()
	tap(KEY_T)
	var to := hud.talk.window
	await get_tree().process_frame
	type_words("who is stuck")
	await get_tree().process_frame
	tap(KEY_ENTER)
	var said := net.all("say")
	var state := hud.radio.state
	tear_down()
	if to != "manager": return "T writes to '%s'" % to
	return "" if said == [["say", "manager", "who is stuck"]] and state == "thinking" else "%s, %s" % [said, state]

func test_hands_free_sends_what_it_hears_and_pauses_for_panels() -> String:
	set_up()
	var ear := hud.radio.detector
	ear.began.emit(PackedByteArray([0, 0, 0, 0]))
	ear.state = "hearing"
	var on := hud.radio.state
	ear.went_on.emit(PackedByteArray([0, 0]))
	ear.ended.emit()
	var out := ""
	if on != "recording" or not hud.radio.hands_free: out = "a voice opens nothing: %s" % on
	if net.all("voice_chunk").size() != 2: out = "%d pieces of sound" % net.all("voice_chunk").size()
	if net.all("voice_end").size() != 1 or net.all("voice_end")[0][2] != "say": out = "not sent: %s" % [net.all("voice_end")]
	hud.radio._set_state("")
	Settings.hands_free = true
	ear.state = "listening"
	hud.open_menu()
	hud._process(0.016)
	if ear.state != "waiting": out = "it listens while a panel is open: %s" % ear.state
	Settings.hands_free = false
	tear_down()
	return out

## Before the hello nobody knows whether there is anybody who hears, and in a recording there is not.
func test_hands_free_waits_for_somebody_who_hears() -> String:
	set_up()
	var ear := FakeRecorder.new()
	hud.radio.detector.recorder.free()
	hud.radio.detector.recorder = ear
	hud.radio.detector.add_child(ear)
	Settings.hands_free = true
	var out := ""
	for l: Array in [[{}, false], [{"recorded": true}, false], [{"voice": {"stt": true}}, true]]:
		Store.hello = l[0]
		hud.radio.listen()
		if ear.recording != l[1]: out = "after %s the microphone is %s" % [l[0], "open" if ear.recording else "shut"]
	Store.hello = {"recorded": true}
	Bus.connected.emit(Store.hello)
	if ear.recording: out = "it stays open in a recording"
	Settings.hands_free = false
	tear_down()
	return out

## Hands-free gets what came in before the key, and may be sure of a voice in that very moment. But the key is for Ada, and for nobody else.
func test_who_speaks_while_the_key_goes_down_is_heard_by_one() -> String:
	set_up()
	Recorder._switch = func(_on: bool) -> Error: return OK
	Settings.hands_free = true
	hud.radio.listen()
	var ear := hud.radio.detector
	ear.state = "listening"
	var voice := AudioStreamPlayer.new()
	voice.stream = AudioStreamGenerator.new()
	voice.bus = &"Mic"
	add_child(voice)
	voice.play()
	var into := voice.get_stream_playback() as AudioStreamGeneratorPlayback
	for i in into.get_frames_available():
		into.push_frame(Vector2.ONE * sin(i * 0.1) * 0.4)
	OS.delay_msec(350)       # a slow picture
	look_at_window("ada")
	key(KEY_V)
	hud._process(0.016)
	var out := "" if net.all("voice_begin") == [["voice_begin", "ada"]] and net.all("voice_end").is_empty() and not hud.radio.is_open() else "it goes to %s, and ends: %s" % [net.all("voice_begin"), net.all("voice_end")]
	ear.state = "listening"
	Recorder._share()
	OS.delay_msec(100)
	Recorder._share()
	if ear._rest.is_empty() and ear._kept.is_empty(): out = "nothing came in, so this test says nothing"
	key(KEY_V, false)
	voice.free()
	Settings.hands_free = false
	tear_down()
	Recorder._switch = AudioServer.set_input_device_active
	Recorder._is_open = false
	return out

func test_the_person_in_front_of_you_still_gets_v() -> String:
	set_up()
	look_at_window("ada")
	key(KEY_V)
	var began := net.all("voice_begin")
	key(KEY_V, false)
	tear_down()
	return "" if began == [["voice_begin", "ada"]] else "%s" % [began]

## There is no box in which half a sentence could wait for the person.
func test_the_office_hears_no_half_sentence() -> String:
	set_up()
	key(KEY_G)
	recorder.speak(1.0)
	hud.radio._process(0.02)
	hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var ends := net.all("voice_end").map(func(c: Array) -> String: return c[2])
	var state := hud.radio.state
	tear_down()
	return "" if ends == ["cancel"] and state == "refused" else "%s, %s" % [ends, state]

## Where one press opens the line and one sends, V and G are letters all the same for who writes meanwhile.
func test_letters_in_a_box_do_not_send_the_call() -> String:
	var out := ""
	for line: String in ["call_manager", "talk"]:
		for who: String in ["bob", "cleo"]:
			set_up()
			Settings.press_once = [line]
			Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "question", "actions": ["text"], "lines": ["Which one?"], "options": [], "risk": []}
			tap(KEY_G if line == "call_manager" else KEY_V)
			recorder.speak(0.5)
			look_at_window(who)
			if who == "cleo":
				tap(KEY_Y)
				pass_time(hud.prompt, 0.6)
			tap(KEY_T)
			type_words("very good, go on")
			var box := get_viewport().gui_get_focus_owner() as TextEdit
			if box == null or box.text != "very good, go on": out = "%s, %s: the box has '%s'" % [line, who, box.text if box else "no focus"]
			elif not net.all("voice_end").is_empty() or not hud.radio.is_open_to_you(): out = "%s, %s: a letter sent half a call" % [line, who]
			Settings.press_once = []
			Store.prompts.erase("cleo")
			tear_down()
	return out
