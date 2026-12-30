extends "res://ui/tests/rig.gd"
## An agent waits for an answer. Nothing may ever be approved by accident.

func _prompt(changes := {}) -> void:
	var p := {"type": "prompt", "window": "cleo", "open": true, "kind": "approval", "summary": "Bash: make", "lines": ["Bash(make [b]all[/b])"], "options": [],
		"actions": ["approve", "approve_always", "deny", "text"], "prompt_id": "p1", "risk": [], "can_answer": true, "why_not": ""}
	p.merge(changes, true)
	if p["open"]: Store.prompts["cleo"] = p
	else: Store.prompts.erase("cleo")
	Bus.prompt_changed.emit("cleo", p)

## The layout takes some frames, and what is not on the glass yet cannot be approved.
func _settle_panel() -> void:
	for i in 6: await get_tree().process_frame
	pass_time(hud.prompt, hud.prompt.QUIET + 0.1)

func test_approve_takes_the_open_panel_and_a_second_press() -> String:
	set_up()
	var out := await _approve()
	tear_down()
	return out

func _approve() -> String:
	_prompt()
	look_at_window("cleo")
	key(KEY_Y)
	if hud.mode != "prompt" or net.all("peek") != [["peek", "cleo"]]: return "Y does not open the panel"
	if hud.prompt._lines.text != "Bash(make [b]all[/b])": return "the panel shows '%s'" % hud.prompt._lines.text
	for i in 20:
		key(KEY_Y, true, false, true)
		hud.prompt._process(0.05)
	if not net.all("respond").is_empty(): return "holding Y approves"
	key(KEY_Y, false)
	tap(KEY_ESCAPE)
	tap(KEY_Y)
	tap(KEY_Y)
	if not net.all("respond").is_empty(): return "a double tap approves what nobody has read"
	await _settle_panel()
	tap(KEY_Y)
	if net.all("respond") != [["respond", "cleo", "approve", "", []]]: return "respond: %s" % [net.all("respond")]
	tap(KEY_Y)
	if net.all("respond").size() != 1: return "answered twice"
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	return "" if hud.mode == "play" else "the panel stays after the answer"

func test_a_risk_asks_again_with_another_key() -> String:
	set_up()
	var out := await _risk()
	tear_down()
	return out

func _risk() -> String:
	_prompt({"risk": [{"rule": "force-push", "why": "Rewrites main."}, {"rule": "rm-rf", "why": "Deletes."}]})
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	tap(KEY_Y)
	if hud.prompt.state != "armed": return "no second question"
	await _settle_panel()
	tap(KEY_Y)
	if not net.all("respond").is_empty(): return "Y twice is enough for a risky command"
	tap(KEY_ESCAPE)
	if hud.prompt.state != "ready" or not hud.prompt.is_open(): return "Escape does not step back"
	await _settle_panel()
	tap(KEY_Y)
	tap(KEY_ENTER)
	if not net.all("respond").is_empty(): return "Enter counts at once"
	await _settle_panel()
	tap(KEY_ENTER)
	if net.all("respond") != [["respond", "cleo", "approve", "", ["force-push", "rm-rf"]]]: return "respond: %s" % [net.all("respond")]
	return ""

func test_no_is_never_asked_twice() -> String:
	set_up()
	_prompt({"risk": [{"rule": "x", "why": "y"}]})
	look_at_window("cleo")
	tap(KEY_N)
	await _settle_panel()
	tap(KEY_N)
	var said := net.all("respond")
	tear_down()
	return "" if said == [["respond", "cleo", "deny", "", []]] else "respond: %s" % [said]

func test_a_changed_prompt_starts_over() -> String:
	set_up()
	var out := ""
	_prompt()
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	_prompt({"prompt_id": "p2", "lines": ["Bash(rm -rf /)"], "risk": [{"rule": "rm", "why": "Deletes."}]})
	tap(KEY_Y)
	if not net.all("respond").is_empty(): out = "Y hits a prompt that has just appeared"
	await _settle_panel()
	tap(KEY_Y)
	if hud.prompt.state != "armed": out = "the new risk was not seen"
	await _settle_panel()
	# The daemon knows more than the glass: another prompt took its place without a message to the panel.
	Store.prompts["cleo"] = Store.prompts["cleo"].merged({"prompt_id": "p3", "lines": ["Bash(other)"]}, true)
	tap(KEY_ENTER)
	if not net.all("respond").is_empty(): out = "it answered a prompt that is gone"
	_prompt({"open": false})
	if hud.prompt.is_open() or hud.mode != "play": out = "the panel outlives its prompt"
	tear_down()
	return out

func test_why_not_options_and_words() -> String:
	set_up()
	var out := ""
	_prompt({"can_answer": false, "why_not": "Somebody types in that pane."})
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	tap(KEY_Y)
	if not net.all("respond").is_empty(): out = "it answers although it must not"
	if not "Somebody types in that pane." in hud.prompt._status.text: out = "it does not say why: %s" % hud.prompt._status.text
	_prompt({"prompt_id": "p5", "kind": "question", "options": [{"n": 1, "label": "eu"}, {"n": 2, "label": "us"}], "actions": ["choose", "text"]})
	await _settle_panel()
	tap(KEY_Y)
	tap(KEY_9)
	if not net.all("respond").is_empty(): out = "an answer that was not offered: %s" % [net.all("respond")]
	await _settle_panel()
	tap(KEY_2)
	if net.all("respond") != [["respond", "cleo", "choose", "2", []]]: out = "choose: %s" % [net.all("respond")]
	Bus.request_done.emit("r%d" % net._n, false, {"code": "stale", "message": "Too late."}, {})
	if hud.prompt.state != "ready" or hud.prompt._status.text != "Too late.": out = "a refusal is not shown: %s" % hud.prompt._status.text
	await _settle_panel()
	tap(KEY_T)
	await _settle_panel()
	type_words("both")
	tap(KEY_ENTER)
	if net.all("respond").back() != ["respond", "cleo", "text", "both", []]: out = "words: %s" % [net.all("respond").back()]
	tear_down()
	return out

func test_says_when_there_is_more_to_read() -> String:
	set_up()
	_prompt()
	look_at_window("cleo")
	tap(KEY_Y)
	for i in 3: await get_tree().process_frame
	var short := hud.prompt.has_more()
	_prompt({"prompt_id": "p2", "lines": range(200).map(func(i: int) -> String: return "line %d" % i)})
	for i in 3: await get_tree().process_frame
	var long := hud.prompt.has_more()
	for i in 80:
		tap(KEY_PAGEDOWN)
		if i % 10 == 0: await get_tree().process_frame
	var end := hud.prompt.has_more()
	var said := net.all("respond").size()
	tear_down()
	if short: return "a short prompt claims to have more"
	if not long: return "a long prompt does not tell"
	return "" if not end and said == 0 else "Page Down does not reach the end"

# --- words are no commands ---------------------------------------------------------------------------------------------

const SENTENCES: Array[String] = ["sorry, always ask first", "use the other folder please", "only run make again", "yes 1 2 3 and no x"]

func _question(changes := {}) -> Dictionary:
	var p := {"kind": "question", "summary": "Which folder?", "lines": ["Which folder?"], "options": [{"n": 1, "label": "this one"}, {"n": 2, "label": "none"}], "actions": ["choose", "text"], "prompt_id": "q1"}
	p.merge(changes, true)
	return p

## What the bridge can say while somebody writes: name -> what happens.
func _changes() -> Dictionary:
	return {
		"another question": func() -> void: _prompt(_question({"prompt_id": "q2", "lines": ["Which branch?"]})),
		"other options under the same id": func() -> void: _prompt(_question({"options": [{"n": 1, "label": "none"}, {"n": 2, "label": "this one"}]})),
		"an approval": func() -> void: _prompt({"prompt_id": "p2", "lines": ["Bash(rm -rf /)"], "actions": ["approve", "approve_always", "deny", "choose", "text"], "always": ["Bash(rm:*)"], "options": [{"n": 1, "label": "Yes"}]}),
		"a risky approval": func() -> void: _prompt({"prompt_id": "p2", "lines": ["Bash(rm -rf /)"], "risk": [{"rule": "rm", "why": "Deletes."}]}),
		"nothing more to answer": func() -> void: _prompt({"open": false}),
		"a closed pane": func() -> void: closes("cleo"),
	}

## Everything that left the game, apart from the wish to see a prompt.
func _sent() -> Array:
	return net.calls.filter(func(c: Array) -> bool: return c[0] != "peek")

func test_words_in_the_box_stay_words_whatever_happens() -> String:
	var changes := _changes()
	for what: String in changes:
		for words: String in SENTENCES:
			for at in words.length() + 1:
				set_up()
				var out := await _write_through(words, at, changes[what])
				tear_down()
				if out != "": return "%s, after '%s': %s" % [what, words.left(at), out]
	return ""

func _write_through(words: String, at: int, change: Callable) -> String:
	_prompt(_question())
	look_at_window("cleo")
	tap(KEY_Y)
	pass_time(hud.prompt, 0.6)
	tap(KEY_T)
	type_words(words.left(at))
	change.call()
	# One types fast, the next one thinks after each letter.
	for c in words.substr(at):
		type_words(c)
		hud.prompt._process(0.05 if at % 2 else 1.2)
	if not _sent().is_empty(): return "sent %s" % [_sent()]
	if hud.mode != "prompt" or hud.prompt.state != "text" or not hud.prompt._edit.has_focus(): return "the box is gone: %s, %s" % [hud.mode, hud.prompt.state]
	if hud.prompt._edit.text != words: return "the box holds '%s'" % hud.prompt._edit.text
	pass_time(hud.prompt, 1.2)
	tap(KEY_ENTER)
	hud.prompt._send_words()
	if not _sent().is_empty(): return "words for the old question went to the new one: %s" % [_sent()]
	if hud.prompt._edit.text != words: return "ENTER takes the words away"
	if not "ESC" in hud.prompt._status.text: return "it does not say what has happened: '%s'" % hud.prompt._status.text
	return ""

func test_words_after_a_change_go_out_once_the_new_question_was_seen() -> String:
	set_up()
	var out := await _see_and_send()
	tear_down()
	return out

func _see_and_send() -> String:
	_prompt(_question())
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	tap(KEY_T)
	type_words("the first")
	_prompt(_question({"prompt_id": "q2", "request_id": "r2", "lines": ["Which branch?"]}))
	tap(KEY_ESCAPE)
	if hud.prompt.state != "ready" or hud.prompt._lines.text != "Which branch?": return "ESC does not show the new question: %s '%s'" % [hud.prompt.state, hud.prompt._lines.text]
	tap(KEY_T)
	if hud.prompt.state != "ready": return "the new question can be answered at once"
	await _settle_panel()
	tap(KEY_T)
	if hud.prompt._edit.text != "the first": return "the words are gone: '%s'" % hud.prompt._edit.text
	pass_time(hud.prompt, 0.6)
	tap(KEY_ENTER)
	if _sent() != [["respond", "cleo", "text", "the first", []]] or net.named != [["q2", "r2"]]: return "sent %s to %s" % [_sent(), net.named]
	# And when there is no question any more, ESC leaves.
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	pass_time(hud.quiet, 1.1)
	_prompt(_question())
	tap(KEY_Y)
	await _settle_panel()
	tap(KEY_T)
	type_words("too la")
	_prompt({"open": false})
	type_words("te")
	tap(KEY_ESCAPE)
	return "" if not hud.prompt.is_open() and hud.mode == "play" and _sent().size() == 1 else "ESC does not close it: %s %s" % [hud.mode, _sent()]

## The panel is open, and somebody writes although there is no box. No letter after the first one that is no key counts, and
## neither does the ENTER at the end.
func test_words_without_a_box_answer_nothing() -> String:
	for risk: Array in [[], [{"rule": "rm", "why": "Deletes."}]]:
		for words: String in ["sorry", "only run it", "please, always", "a yes", "maybe 1 or 2", "wait, not yet"]:
			set_up()
			_prompt({"always": ["Bash(make:*)"], "risk": risk, "options": [{"n": 1, "label": "Yes"}, {"n": 2, "label": "No"}], "actions": ["approve", "approve_always", "deny", "choose"]})
			look_at_window("cleo")
			tap(KEY_Y)
			await _settle_panel()
			for c in words:
				type_words(c)
				hud.prompt._process(0.6)
			hud.prompt._process(0.6)
			tap(KEY_ENTER)
			var said := _sent()
			var mode := hud.mode
			tear_down()
			if not said.is_empty() or mode != "prompt": return "'%s' does %s, %s" % [words, said, mode]
	return ""

## The keys of answers that this prompt does not take are letters, too.
func test_a_key_without_an_answer_is_a_letter() -> String:
	var out := ""
	for words: String in ["type that again", "python would do", "1 y", "9 y", "ny", "t\n"]:
		for risk: Array in [[], [{"rule": "rm", "why": "Deletes."}]]:
			set_up()
			_prompt({"actions": ["approve"], "risk": risk})
			look_at_window("cleo")
			tap(KEY_Y)
			await _settle_panel()
			if not risk.is_empty():
				tap(KEY_Y)        # one is at the second question
				await _settle_panel()
			type_words(words)
			tap(KEY_ENTER)
			if not _sent().is_empty() or hud.mode != "prompt": out = "'%s' does %s, %s" % [words, _sent(), hud.mode]
			tear_down()
	return out

## The first letter is refused, because the end was not on the glass. The space goes there, and the next letter is no yes.
func test_words_at_a_text_that_was_not_read_answer_nothing() -> String:
	var out := ""
	var met := 0
	for words: String in ["3 your path is wrong", "1 you know", "y y", "p y", "11 y", "3 no", "10 new"]:
		for rows: int in [16, 18, 20, 22, 24]:
			set_up()
			_prompt({"lines": range(rows).map(func(i: int) -> String: return "line %d" % i), "options": [{"n": 1, "label": "Yes"}, {"n": 2, "label": "Yes, always", "lasting": true}, {"n": 3, "label": "No, and say why"}]})
			look_at_window("cleo")
			tap(KEY_Y)
			await _settle_panel()
			if hud.prompt.has_read():
				tear_down()
				continue
			for c in words:
				type_words(c)
				for i in 6: await get_tree().process_frame
				pass_time(hud.prompt, 0.1)
			if hud.prompt.has_read(): met += 1
			if not _sent().is_empty() or hud.mode != "prompt": out = "'%s' at %d lines does %s, %s" % [words, rows, _sent(), hud.mode]
			tear_down()
	return out if met > 0 else "no space went to the end, so this tests nothing"

## Who presses Y, is asked to read, and turns the page at once, gets there, and says yes after a moment.
func test_a_page_turns_right_after_the_panel_asked_for_it() -> String:
	set_up()
	_prompt({"lines": range(60).map(func(i: int) -> String: return "line %d" % i)})
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	tap(KEY_Y)
	for turn in 8:
		tap(KEY_SPACE)
		for i in 6: await get_tree().process_frame
	var out := "" if hud.prompt.has_read() else "SPACE does not turn the page"
	tap(KEY_Y)
	if not _sent().is_empty(): out = "a yes at the moment the end came"
	pass_time(hud.prompt, 1.1)
	tap(KEY_Y)
	if out == "" and _sent() != [["respond", "cleo", "approve", "", []]]: out = "no yes after a moment: %s" % [_sent()]
	tear_down()
	return out

## The panel closed by itself: its prompt is gone, or the answer went through. The hands go on.
func test_the_game_gets_no_letters_after_a_panel_closed_by_itself() -> String:
	for how: String in ["gone", "closed pane", "answered"]:
		set_up()
		_prompt()
		look_at_window("cleo")
		tap(KEY_Y)
		await _settle_panel()
		match how:
			"gone": _prompt({"open": false})
			"closed pane": closes("cleo")
			"answered":
				tap(KEY_N)
				Bus.request_done.emit("r%d" % net._n, true, {}, {})
		var out := "" if hud.mode == "play" else "%s: the panel stays" % how
		look_at_window("bob")
		var before := net.calls.size()
		var light := player.flashlight.visible
		for c in "text for everybody, xylophone":
			type_words(c)
			hud.quiet._process(0.7)
		if hud.mode != "play" or net.calls.size() != before or player.flashlight.visible != light or player.crowbar.drawn:
			out = "%s: the letters went to the game: %s %s" % [how, hud.mode, net.calls.slice(before)]
		hud.quiet._process(1.1)
		tap(KEY_T)
		if out == "" and hud.mode != "talk": out = "%s: the keys stay dead" % how
		tear_down()
		if out != "": return out
	return ""

## The player asks which keys are down, whoever took them.
func test_letters_after_a_panel_closed_are_no_steps() -> String:
	set_up()
	_prompt(_question())
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	tap(KEY_T)
	type_words("wa")
	await _settle_panel()
	tap(KEY_ENTER)
	await _settle_panel()
	hud.quiet._process(5.0)      # a while ago
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	hud._process(0.0)
	var out := "" if hud.mode == "play" and player.is_held() else "%s: a W is a step" % hud.mode
	hud.quiet._process(1.1)
	hud._process(0.0)
	if out == "" and player.is_held(): out = "one cannot walk any more"
	tear_down()
	return out

# --- what a yes needs --------------------------------------------------------------------------------------------------

func test_always_has_its_own_key_and_a_second_question() -> String:
	set_up()
	var out := await _always()
	tear_down()
	return out

func _always() -> String:
	var rules: Array = range(60).map(func(i: int) -> String: return "Bash(make part%d:*)" % i)
	_prompt({"prompt_id": "p0"})
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	tap(KEY_P)
	if not _sent().is_empty() or hud.prompt.state != "ready" or hud.prompt.can("approve_always"): return "always, and nobody says what: %s" % [_sent()]
	_prompt({"always": rules, "request_id": "r7"})
	await _settle_panel()
	for code: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		tap(code)
		await _settle_panel()
	if not _sent().is_empty() or hud.prompt.state != "ready": return "a key for walking answers: %s" % [_sent()]
	tap(KEY_P)
	if not _sent().is_empty() or hud.prompt.state != "armed": return "P does not ask again: %s %s" % [hud.prompt.state, _sent()]
	for rule: String in rules:
		if not rule in hud.prompt._lines.text: return "%s is not on the glass" % rule
	await _settle_panel()
	tap(KEY_ENTER)
	if not _sent().is_empty(): return "ENTER counts before the end of the rules was seen"
	tap(KEY_END)
	await _settle_panel()
	tap(KEY_P)
	await _settle_panel()
	if not _sent().is_empty() or hud.prompt.state != "armed": return "P twice is enough"
	tap(KEY_ENTER)
	return "" if _sent() == [["respond", "cleo", "approve_always", "", []]] and net.named == [["p1", "r7"]] else "sent %s for %s" % [_sent(), net.named]

func test_an_option_that_lasts_or_is_cut_asks_again() -> String:
	set_up()
	var out := ""
	var long := "Yes, and " + "really ".repeat(40) + "delete it"
	_prompt({"options": [{"n": 1, "label": "Yes"}, {"n": 2, "label": "Yes, and don't ask again", "lasting": true}, {"n": 3, "label": long}], "actions": ["choose", "deny"]})
	look_at_window("cleo")
	tap(KEY_Y)
	for n in [2, 3]:
		await _settle_panel()
		tap(KEY_0 + n)
		if not _sent().is_empty() or hud.prompt.state != "armed": out = "option %d is taken at once" % n
		if not ["", "", "don't ask again", long][n] in hud.prompt._lines.text: out = "option %d is not told whole" % n
		tap(KEY_ESCAPE)
	await _settle_panel()
	tap(KEY_1)
	if out == "" and _sent() != [["respond", "cleo", "choose", "1", []]]: out = "a plain option: %s" % [_sent()]
	tear_down()
	return out

func test_a_yes_needs_the_end_and_a_no_does_not() -> String:
	set_up()
	var out := await _read_first()
	tear_down()
	return out

func _read_first() -> String:
	var lines: Array = range(120).map(func(i: int) -> String: return "line %d" % i)
	for kind: String in ["approval", "plan", "auth"]:
		_prompt({"kind": kind, "lines": lines, "always": ["Bash(make:*)"], "options": [{"n": 1, "label": "Yes"}], "actions": ["approve", "approve_always", "deny", "choose", "text"], "prompt_id": kind})
		look_at_window("cleo")
		if not hud.prompt.is_open(): tap(KEY_Y)
		await _settle_panel()
		for code: Key in [KEY_Y, KEY_P, KEY_1]:
			tap(code)
			if not _sent().is_empty() or hud.prompt.state != "ready": return "%s: %s counts before the end was seen" % [kind, OS.get_keycode_string(code)]
		if not "end" in hud.prompt._status.text: return "%s: it does not say why" % kind
		var yes := _button("APPROVE")
		if yes == null or not yes.disabled or _button("READ TO THE END FIRST") == null: return "%s: the keys do not say so" % kind
	tap(KEY_N)
	if _sent() != [["respond", "cleo", "deny", "", []]]: return "N has to wait: %s" % [_sent()]
	Bus.request_done.emit("r%d" % net._n, false, {}, {})
	await _settle_panel()
	for i in 80:
		if not hud.prompt.has_more(): break
		tap(KEY_SPACE)
		await get_tree().process_frame
	await _settle_panel()
	if _button("APPROVE").disabled or _button("READ TO THE END FIRST") != null: return "the end was seen, and APPROVE stays shut"
	tap(KEY_HOME)
	await _settle_panel()
	tap(KEY_Y)
	if _sent().back() != ["respond", "cleo", "approve", "", []]: return "to have seen it once is enough: %s" % [_sent()]
	# Another prompt starts from its own beginning, also with the same words.
	Bus.request_done.emit("r%d" % net._n, false, {}, {})
	_prompt({"kind": "auth", "lines": lines, "prompt_id": "next"})
	await _settle_panel()
	tap(KEY_Y)
	return "" if _sent().size() == 2 else "what was read of the old prompt counts for the new one"

func _button(words: String) -> BaseButton:
	for b in hud.prompt._keys.get_children():
		if b is BaseButton and b.get("label") == words: return b
	return null

func test_what_cannot_be_shown_whole_can_be_turned_down() -> String:
	set_up()
	var out := ""
	_prompt({"can_answer": false, "why_not": "TUIOS cannot tell whether this is the whole prompt.", "actions": ["deny"], "risk": [{"rule": "x", "why": "y"}], "options": [{"n": 1, "label": "Yes"}]})
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	for code: Key in [KEY_Y, KEY_P, KEY_1, KEY_T]:
		tap(code)
		await _settle_panel()
	if not _sent().is_empty() or hud.prompt.state != "ready": out = "it takes more than a no: %s" % [_sent()]
	if not "cannot tell whether" in hud.prompt._status.text or not "only turn this down" in hud.prompt._status.text: out = "it does not say why: '%s'" % hud.prompt._status.text
	tap(KEY_N)
	if out == "" and _sent() != [["respond", "cleo", "deny", "", []]]: out = "N: %s" % [_sent()]
	tear_down()
	return out

func test_a_reason_is_shown_also_when_an_answer_is_possible() -> String:
	set_up()
	_prompt({"why_not": "Look at the screen first."})
	look_at_window("cleo")
	tap(KEY_Y)
	var text := hud.prompt._status.text
	tear_down()
	return "" if "Look at the screen first." in text else "the panel says '%s'" % text

func test_modifiers_and_repeats_do_nothing() -> String:
	set_up()
	var out := ""
	_prompt({"always": ["Bash(make:*)"], "options": [{"n": 1, "label": "Yes"}], "actions": ["approve", "approve_always", "deny", "choose", "text"]})
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	for code: Key in [KEY_Y, KEY_P, KEY_N, KEY_1, KEY_T, KEY_E, KEY_ESCAPE]:
		for with: String in ["ctrl_pressed", "alt_pressed", "meta_pressed", "echo"]:
			_with(code, with)
			if not _sent().is_empty() or hud.prompt.state != "ready" or hud.mode != "prompt": out = "%s with %s does something: %s %s" % [OS.get_keycode_string(code), with, _sent(), hud.prompt.state]
	tap(KEY_T)
	type_words("no")
	pass_time(hud.prompt, 0.6)
	for with: String in ["ctrl_pressed", "alt_pressed", "meta_pressed", "echo"]:
		_with(KEY_ENTER, with)
	if out == "" and not _sent().is_empty(): out = "ENTER with a modifier sends the words"
	tear_down()
	return out

func _with(code: Key, what: String) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.set(what, true)
	get_viewport().push_input(e, true)

## The same ids, and something else to press or to read.
func test_a_question_asked_again_with_other_options_is_another_one() -> String:
	var out := ""
	var other := {"options": [{"n": 1, "label": "delete it"}, {"n": 2, "label": "keep it"}], "actions": ["choose", "deny"], "request_id": "r2", "summary": "Sure?", "why_not": "Hm.", "kind": "plan", "always": ["Bash(*)"], "risk": [{"rule": "x", "why": "y"}]}
	for what: String in other:
		set_up()
		_prompt({"options": [{"n": 1, "label": "keep it"}, {"n": 2, "label": "delete it"}], "actions": ["choose", "approve"], "request_id": "r1"})
		look_at_window("cleo")
		tap(KEY_Y)
		await _settle_panel()
		_prompt({"options": [{"n": 1, "label": "keep it"}, {"n": 2, "label": "delete it"}], "actions": ["choose", "approve"], "request_id": "r1", what: other[what]})
		tap(KEY_1)
		pass_time(hud.prompt, 0.6)
		tap(KEY_1)
		if not _sent().is_empty(): out = "%s changed, and the panel takes an answer at once" % what
		if not "changed" in hud.prompt._status.text: out = "%s changed, and the panel does not say so" % what
		if what == "options" and hud.prompt._options.get_children().back().get("label") != "keep it": out = "the glass shows the old options"
		tear_down()
	return out

func test_the_answer_names_the_prompt_on_the_glass() -> String:
	set_up()
	_prompt({"request_id": "r1"})
	look_at_window("cleo")
	tap(KEY_Y)
	await _settle_panel()
	# The Store has the next one, of which the panel has not heard.
	Store.prompts["cleo"] = Store.prompts["cleo"].merged({"request_id": "r2"}, true)
	tap(KEY_Y)
	var said := _sent()
	var state := hud.prompt.state
	await _settle_panel()
	tap(KEY_Y)
	var named := net.named.duplicate()
	tear_down()
	if not said.is_empty() or state != "ready": return "it answers a request that is not on the glass"
	return "" if named == [["p1", "r2"]] else "named %s" % [named]
