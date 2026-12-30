extends "res://ui/tests/rig.gd"
## Talking to a person, from the key to the answer on the glass.

func _record(seconds := 0.8) -> String:
	look_at_window("ada")
	key(KEY_V)
	recorder.speak(seconds)
	hud.talk._process(0.02)
	return hud.talk._req

func test_speak_review_send_and_read_the_answer() -> String:
	set_up()
	var out := await _speak_to_answer()
	tear_down()
	return out

func _speak_to_answer() -> String:
	var req := _record()
	if hud.mode != "talk" or hud.talk.state != "recording": return "V does not record: %s, %s" % [hud.mode, hud.talk.state]
	if not player.is_held(): return "the person can walk away while they speak"
	if net.all("voice_begin") != [["voice_begin", "ada"]]: return "voice_begin %s" % [net.calls]
	var bytes := 0
	for c: Array in net.all("voice_chunk"): bytes += c[1]
	if absf(bytes / 2.0 / 16000.0 - 0.8) > 0.01: return "%d bytes for 0.8 s" % bytes
	key(KEY_V, true, false, true)
	if hud.talk.state != "recording": return "a key repeat disturbs the recording"
	key(KEY_V, false)
	if net.all("voice_end") != [["voice_end", req, "transcribe"]] or hud.talk.state != "hearing": return "letting go does not transcribe"
	Bus.transcript_ready.emit("someone-else", "wrong", "")
	if hud.talk.state != "hearing": return "took a transcript that belongs to another request"
	Bus.transcript_ready.emit(req, " Add [b]jitter[/b] ", "")
	if hud.talk.state != "editing" or hud.talk.edit.text != "Add [b]jitter[/b]": return "transcript: %s '%s'" % [hud.talk.state, hud.talk.edit.text]
	if not net.all("say").is_empty(): return "sent before anybody could read it"
	tap(KEY_ENTER)
	if net.all("say") != [["say", "ada", "Add [b]jitter[/b]"]]: return "say: %s" % [net.all("say")]
	if hud.mode != "play" or player.is_held(): return "the panel did not let go"
	var sent := "r%d" % net._n
	if hud.errands.status_of(sent) != "queued": return "no errand for %s" % sent
	for status: String in ["taken", "working"]:
		Bus.prompt_status.emit(sent, "ada", status, "")
		if hud.errands.status_of(sent) != status: return "errand stays at %s" % hud.errands.status_of(sent)
	Bus.answer_ready.emit("ada", {"req_id": sent, "question": "Add jitter", "text": "Done. [url=x]no link[/url]"})
	if not hud.answer.is_open(): return "the answer does not open for the person one looks at"
	if not "[url=x]no link[/url]" in hud.answer._body.get_parsed_text(): return "BBCode of an agent was parsed: %s" % hud.answer._body.get_parsed_text()
	if hud.errands.status_of(sent) != "": return "the errand stays after its answer"
	tap(KEY_ESCAPE)
	return "Escape does not close the answer" if hud.answer.is_open() or hud.mode != "play" else ""

func test_the_transcript_goes_out_by_itself_unless_you_touch_it() -> String:
	set_up()
	var req := _record()
	key(KEY_V, false)
	Bus.transcript_ready.emit(req, "ship it", "")
	pass_time(hud.talk, hud.talk.REVIEW - 0.3)
	var early := net.all("say").size()
	pass_time(hud.talk, 0.5)
	var alone := net.all("say").size()
	req = _record()
	key(KEY_V, false)
	Bus.transcript_ready.emit(req, "ship i", "")
	tap(KEY_T)
	pass_time(hud.talk, 8.0)
	var touched := net.all("say").size()
	var words := hud.talk.edit.text
	tap(KEY_ESCAPE)
	var after := net.all("say").size()
	var open := hud.talk.is_open()
	Settings.auto_send_voice = false
	req = _record()
	key(KEY_V, false)
	Bus.transcript_ready.emit(req, "never alone", "")
	pass_time(hud.talk, 8.0)
	var manual := net.all("say").size()
	tear_down()
	if early != 0 or alone != 1: return "sent at the wrong time: %d, %d" % [early, alone]
	if touched != 1 or words != "ship it": return "correcting does not stop the clock (%d, '%s')" % [touched, words]
	if after != 1 or open: return "Escape does not cancel"
	return "" if manual == 1 else "it sends by itself although the setting is off"

func test_escape_while_speaking_sends_nothing() -> String:
	set_up()
	var req := _record()
	tap(KEY_ESCAPE)
	var ends := net.all("voice_end")
	key(KEY_V, false)
	var out := ""
	if ends != [["voice_end", req, "cancel"]] or net.all("voice_end").size() != 1: out = "voice_end %s" % [net.all("voice_end")]
	elif hud.mode != "play" or recorder.recording: out = "still recording"
	tear_down()
	return out

func test_says_why_speech_does_not_work_and_offers_typing() -> String:
	set_up()
	var out := ""
	Store.hello = {"voice": {"stt": false}}
	look_at_window("ada")
	tap(KEY_V)
	if hud.talk.state != "refused" or not net.all("voice_begin").is_empty(): out = "no engine, yet %s" % hud.talk.state
	tap(KEY_ESCAPE)
	Store.hello = {"voice": {"stt": true}}
	recorder.why = "I find no microphone."
	key(KEY_V)
	if hud.talk.state != "refused" or hud.talk._message.text != recorder.why: out = "no microphone, yet %s" % hud.talk.state
	key(KEY_V, false)
	# T goes on with typing, and is no part of the text.
	key(KEY_T)
	key(KEY_T, true, false, true)
	key(KEY_T, false)
	type_words("tea")
	if hud.talk.state != "typing" or hud.talk.edit.text != "tea": out = "typing: %s '%s'" % [hud.talk.state, hud.talk.edit.text]
	key(KEY_ENTER, true, true)
	key(KEY_ENTER, false, true)
	type_words("two")
	tap(KEY_ENTER)
	if net.all("say") != [["say", "ada", "tea\ntwo"]]: out = "say: %s" % [net.all("say")]
	recorder.why = ""
	key(KEY_V)
	hud.talk._process(1.2)
	key(KEY_V, false)
	if not "gives no sound" in hud.talk._message.text: out = "a microphone that has not opened: '%s'" % hud.talk._message.text
	tap(KEY_ESCAPE)
	for silent: bool in [true, false]:
		key(KEY_V)
		recorder.speak(1.0 if silent else 0.1, 0.0 if silent else 0.5)
		hud.talk._process(0.02)
		key(KEY_V, false)
		if hud.talk.state != "refused" or net.all("voice_end").back()[2] != "cancel": out = "%s went to the engine" % ("silence" if silent else "a click")
		tap(KEY_ESCAPE)
	var req := _record()
	key(KEY_V, false)
	Bus.request_done.emit(req, false, {"code": "no_voice", "message": "The engine has crashed."}, {})
	if hud.talk.state != "refused" or hud.talk._message.text != "The engine has crashed.": out = "a failure of the engine is not told"
	tap(KEY_ESCAPE)
	tear_down()
	return out

## Nobody in a recording hears, so the browser must not be asked for a microphone.
func test_a_recording_is_written_to() -> String:
	set_up()
	Store.hello = {"recorded": true, "voice": {"stt": false}}
	var out := ""
	for l: Array in [[KEY_V, "ada", "ada"], [KEY_G, "ada", "manager"], [KEY_V, "", "manager"], [KEY_G, "", "manager"]]:
		Bus.focus_changed.emit({"kind": "character" if l[1] != "" else "", "window": l[1], "node": null, "title": "", "actions": []})
		key(l[0])
		key(l[0], true, false, true)
		key(l[0], false)
		if hud.talk.state != "typing" or hud.talk.window != l[2] or hud.talk.edit.text != "": out = "%s: %s to %s '%s'" % [l, hud.talk.state, hud.talk.window, hud.talk.edit.text]
		if not hud.talk._message.visible or not "recording" in hud.talk._message.text: out = "it does not say why one writes"
		tap(KEY_ESCAPE)
	Store.manager["mode"] = "off"
	tap(KEY_G)
	if hud.talk.is_open() or not "Nobody sits in the office" in hud.radio._say_why: out = "one writes to an empty office"
	hud.radio.cancel()
	Store.manager["mode"] = "builtin"
	if recorder.recording or not net.all("voice_begin").is_empty(): out = "it listens"
	var real: Node = preload("res://player/voice_recorder.gd").new()
	add_child(real)
	if real.start() == "" or real._player != null: out = "a recording opens the microphone"
	real.free()
	tap(KEY_T)
	if hud.talk._message.visible: out = "who writes anyway is told so"
	tap(KEY_ESCAPE)
	tear_down()
	return out

func test_type_from_the_start_and_empty_text_sends_nothing() -> String:
	set_up()
	look_at_window("bob")
	key(KEY_T)
	key(KEY_T, false)
	tap(KEY_ENTER)
	var empty := net.all("say").size()
	var closed := hud.mode == "play"
	look_at_window("bob")
	tap(KEY_T)
	type_words("ok")
	tap(KEY_ENTER)
	var said := net.all("say")
	tear_down()
	if empty != 0 or not closed: return "an empty text was sent, or the box stayed"
	return "" if said == [["say", "bob", "ok"]] else "say: %s" % [said]

func test_an_answer_that_nobody_waits_for_can_be_read_later() -> String:
	set_up()
	hud.answer.close()
	Bus.answer_ready.emit("cleo", {"req_id": "x", "text": "Later"})
	var pushed := hud.answer.is_open()
	tap(KEY_L)
	var opened := hud.answer.is_open() and hud.answer.window == "cleo"
	hud.answer.close()
	look_at_window("bob")
	tap(KEY_L)
	var asked := net.all("read_answer")
	tear_down()
	if pushed: return "an answer from another room covers the view"
	if not opened: return "L does not open it"
	return "" if asked == [["read_answer", "bob"]] else "L asks %s" % [asked]

func test_interrupt_needs_a_long_press() -> String:
	set_up()
	look_at_window("ada")
	key(KEY_X)
	pass_time(hud, 0.6)
	key(KEY_X, false)
	pass_time(hud, 1.0)
	var short := net.all("interrupt").size()
	key(KEY_X)
	pass_time(hud, 1.2)
	pass_time(hud, 2.0)
	key(KEY_X, false)
	var long := net.all("interrupt")
	look_at_window("bob")
	key(KEY_X)
	pass_time(hud, 1.5)
	key(KEY_X, false)
	var idle := net.all("interrupt").size()
	tear_down()
	if short != 0: return "a short press interrupts"
	if long != [["interrupt", "ada"]]: return "a long press: %s" % [long]
	return "" if idle == 1 else "it interrupts somebody who does nothing"

func test_a_recording_that_you_called_off_does_not_complain_later() -> String:
	set_up()
	var told := []
	var hear := func(text: String, _level: String) -> void: told.append(text)
	Bus.toast.connect(hear)
	var off := _record()
	tap(KEY_ESCAPE)
	key(KEY_V, false)
	Bus.request_done.emit(off, false, {"code": "timeout", "message": "TUIOS did not answer in time."}, {})
	var after_cancel := told.duplicate()
	var broken := _record()
	key(KEY_V, false)
	Bus.request_done.emit(broken, false, {"code": "timeout", "message": "TUIOS did not answer in time."}, {})
	var panel: String = hud.talk._message.text
	var twice := told.duplicate()
	tap(KEY_ESCAPE)
	look_at_window("bob")
	tap(KEY_L)
	Bus.request_done.emit("r%d" % net._n, false, {"code": "x", "message": "No answer yet."}, {})
	var others := told.duplicate()
	Bus.toast.disconnect(hear)
	tear_down()
	if not after_cancel.is_empty(): return "it complains about a cancelled recording: %s" % [after_cancel]
	if panel != "TUIOS did not answer in time." or not twice.is_empty(): return "a failure is not told once, in the panel: '%s', %s" % [panel, twice]
	return "" if others == ["No answer yet."] else "other failures are lost: %s" % [others]

## The clock sent the words while somebody was about to correct them.
func test_a_correction_that_comes_too_late_goes_nowhere() -> String:
	set_up()
	var req := _record()
	key(KEY_V, false)
	Bus.transcript_ready.emit(req, "ship it", "")
	pass_time(hud.talk, hud.talk.REVIEW + 0.1)
	var said := net.all("say").size()
	var before := net.calls.size()
	var light := player.flashlight.visible
	for c in "to staging, and only after lunch. every test first, buddy":
		type_words(c)
		hud.quiet._process(0.7)
	var out := "" if hud.mode == "play" and net.calls.size() == before and player.flashlight.visible == light and not player.crowbar.drawn else "the correction went to the game: %s, %s" % [hud.mode, net.calls.slice(before)]
	if not hud.toasts._list.any(func(t: Dictionary) -> bool: return "do nothing" in str(t)): out = "nobody says that the keys do nothing"
	hud.quiet._process(1.1)
	tap(KEY_T)
	if hud.mode != "talk": out = "the keys stay dead"
	tear_down()
	return out if said == 1 else "the clock sent %d" % said

## Another app takes the keyboard in the middle of a sentence, or the recording is full.
func test_half_a_sentence_waits_for_enter() -> String:
	for how: String in ["another app", "too long"]:
		set_up()
		var req := _record(0.8 if how == "another app" else 61.0)
		if how == "another app": hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		else: pass_time(hud.talk, 0.1)
		var asked := net.all("voice_end")
		Bus.transcript_ready.emit(req, "delete the old migration and", "")
		pass_time(hud.talk, 9.0)
		var out := ""
		if asked != [["voice_end", req, "transcribe"]]: out = "voice_end %s" % [asked]
		if not net.all("say").is_empty() or hud.talk.state != "editing": out = "it went out: %s" % [net.all("say")]
		if not "cut off" in hud.talk._note.text: out = "it does not say so: %s" % hud.talk._note.text
		tap(KEY_ENTER)
		if out == "" and net.all("say").size() != 1: out = "ENTER does not send it"
		# The next one is whole again.
		req = _record()
		key(KEY_V, false)
		Bus.transcript_ready.emit(req, "ship it", "")
		pass_time(hud.talk, hud.talk.REVIEW + 0.1)
		if out == "" and net.all("say").size() != 2: out = "the next one waits, too"
		tear_down()
		if out != "": return "%s: %s" % [how, out]
	return ""

## A browser asks the person first, and its question takes the keyboard. "Too short" helps nobody then.
func test_it_says_what_is_the_matter_with_the_microphone() -> String:
	var out := ""
	for ear: String in ["asking", "refused", "none", ""]:
		set_up()
		look_at_window("ada")
		recorder.ear = ear
		key(KEY_V)
		pass_time(hud.talk, 0.1 if ear != "" else 1.2)
		if ear == "asking": hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		else: key(KEY_V, false)
		var said: String = hud.talk._message.text
		if hud.talk.state != "refused" or recorder.recording or net.all("voice_end").size() != 1 or said != recorder.why_nothing(2.0): out = "'%s': %s, '%s'" % [ear, hud.talk.state, said]
		# Then it is allowed, and the same key speaks.
		recorder.ear = ""
		key(KEY_V)
		recorder.speak(0.8)
		pass_time(hud.talk, 0.1)
		if hud.talk.state != "recording" or net.all("voice_begin").size() != 2: out = "'%s': the key does not speak again: %s" % [ear, hud.talk.state]
		key(KEY_V, false)
		tear_down()
		set_up()
		recorder.ear = ear
		key(KEY_G)
		pass_time(hud.radio, 0.1 if ear != "" else 1.2)
		if ear == "asking": hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		else: key(KEY_G, false)
		if hud.radio.state != "refused" or recorder.recording or hud.radio._say_why != "%s Press T to type." % recorder.why_nothing(2.0): out = "'%s', to the office: '%s'" % [ear, hud.radio._say_why]
		tear_down()
	return out

## A browser can take seconds to open the microphone, and it begins anew with each key.
func test_a_browser_that_opens_the_microphone_slowly() -> String:
	var out := ""
	for of: String in ["talk", "radio"]:
		set_up()
		look_at_window("ada")
		recorder.ear = "opening"
		key(KEY_V if of == "talk" else KEY_G)
		var panel: Control = hud.get(of)
		pass_time(panel, 3.0)
		if panel.get("state") != "opening": out = "%s gives up after 3 seconds: %s" % [of, panel.get("state")]
		recorder.ear = "on"
		recorder.speak(0.8)
		pass_time(panel, 0.1)
		if out == "" and panel.get("state") != "recording": out = "%s does not listen then" % of
		tear_down()
	return out
