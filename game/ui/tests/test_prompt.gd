extends "res://ui/tests/rig.gd"
## An agent waits for an answer. Nothing may ever be approved by accident.

func _prompt(changes := {}) -> void:
	var p := {"type": "prompt", "window": "cleo", "open": true, "kind": "approval", "summary": "Bash: make", "lines": ["Bash(make [b]all[/b])"], "options": [],
		"actions": ["approve", "approve_always", "deny", "text"], "prompt_id": "p1", "risk": [], "can_answer": true, "why_not": ""}
	p.merge(changes, true)
	if p["open"]: Store.prompts["cleo"] = p
	else: Store.prompts.erase("cleo")
	Bus.prompt_changed.emit("cleo", p)

func _settle_panel() -> void:
	pass_time(hud.prompt, hud.prompt.GUARD + 0.1)

func test_approve_takes_the_open_panel_and_a_second_press() -> String:
	set_up()
	var out := _approve()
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
	_settle_panel()
	tap(KEY_Y)
	if net.all("respond") != [["respond", "cleo", "approve", "", []]]: return "respond: %s" % [net.all("respond")]
	tap(KEY_Y)
	if net.all("respond").size() != 1: return "answered twice"
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	return "" if hud.mode == "play" else "the panel stays after the answer"

func test_a_risk_asks_again_with_another_key() -> String:
	set_up()
	var out := _risk()
	tear_down()
	return out

func _risk() -> String:
	_prompt({"risk": [{"rule": "force-push", "why": "Rewrites main."}, {"rule": "rm-rf", "why": "Deletes."}]})
	look_at_window("cleo")
	tap(KEY_Y)
	_settle_panel()
	tap(KEY_Y)
	if hud.prompt.state != "armed": return "no second question"
	_settle_panel()
	tap(KEY_Y)
	if not net.all("respond").is_empty(): return "Y twice is enough for a risky command"
	tap(KEY_ESCAPE)
	if hud.prompt.state != "ready" or not hud.prompt.is_open(): return "Escape does not step back"
	_settle_panel()
	tap(KEY_Y)
	tap(KEY_ENTER)
	if not net.all("respond").is_empty(): return "Enter counts at once"
	_settle_panel()
	tap(KEY_ENTER)
	if net.all("respond") != [["respond", "cleo", "approve", "", ["force-push", "rm-rf"]]]: return "respond: %s" % [net.all("respond")]
	return ""

func test_no_is_never_asked_twice() -> String:
	set_up()
	_prompt({"risk": [{"rule": "x", "why": "y"}]})
	look_at_window("cleo")
	tap(KEY_N)
	_settle_panel()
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
	_settle_panel()
	_prompt({"prompt_id": "p2", "lines": ["Bash(rm -rf /)"], "risk": [{"rule": "rm", "why": "Deletes."}]})
	tap(KEY_Y)
	if not net.all("respond").is_empty(): out = "Y hits a prompt that has just appeared"
	_settle_panel()
	tap(KEY_Y)
	if hud.prompt.state != "armed": out = "the new risk was not seen"
	_settle_panel()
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
	_settle_panel()
	tap(KEY_Y)
	tap(KEY_N)
	if not net.all("respond").is_empty(): out = "it answers although it must not"
	if not "Somebody types in that pane." in hud.prompt._status.text: out = "it does not say why: %s" % hud.prompt._status.text
	_prompt({"prompt_id": "p5", "kind": "question", "options": [{"n": 1, "label": "eu"}, {"n": 2, "label": "us"}], "actions": ["choose", "text"]})
	_settle_panel()
	tap(KEY_Y)
	tap(KEY_9)
	if not net.all("respond").is_empty(): out = "an answer that was not offered: %s" % [net.all("respond")]
	tap(KEY_2)
	if net.all("respond") != [["respond", "cleo", "choose", "2", []]]: out = "choose: %s" % [net.all("respond")]
	Bus.request_done.emit("r%d" % net._n, false, {"code": "stale", "message": "Too late."}, {})
	if hud.prompt.state != "ready" or hud.prompt._status.text != "Too late.": out = "a refusal is not shown"
	_settle_panel()
	tap(KEY_T)
	_settle_panel()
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
