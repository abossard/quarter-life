extends "res://ui/tests/rig.gd"
## Whom the manager is: the question of the first evening, and the page in the settings.

func test_nothing_is_chosen_beforehand_and_closing_changes_nothing() -> String:
	set_up()
	Store.manager["mode"] = "ask"
	Settings.consent_asked = false
	hud.open_hire()
	var out := ""
	if hud.hire.chosen != "": out = "%s is already chosen" % hud.hire.chosen
	tap(KEY_ENTER)
	if not net.all("manager_set").is_empty() or hud.mode != "hire": out = "Enter hires somebody whom nobody chose"
	if not "account" in hud.hire.MONEY or not "cost money" in hud.hire.MONEY or not "no AI" in hud.hire.MONEY: out = "it does not say what it costs"
	tap(KEY_ESCAPE)
	if hud.mode != "play" or not net.all("manager_set").is_empty(): out = "Esc does something: %s" % [net.all("manager_set")]
	if not Settings.consent_asked: out = "it would ask again"
	tear_down()
	return out

func test_choosing_and_hiring_are_two_steps() -> String:
	set_up()
	hud.open_hire()
	var order: Array = hud.hire.choices().map(func(c: Dictionary) -> String: return c["id"])
	hud.hire.choose("claude")
	var early := net.all("manager_set").size()
	hud.hire.confirm()
	hud.hire.confirm()
	var asked := net.all("manager_set")
	Bus.request_done.emit("r%d" % net._n, false, {"message": "Claude Code did not start."}, {})
	var stays := hud.mode == "hire" and "did not start" in hud.hire._status.text
	hud.hire.confirm()
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	var closes := hud.mode == "play"
	tear_down()
	if order != ["claude", "gemini", "codex"]: return "the one that can start does not come first: %s" % [order]
	if early != 0: return "a choice alone hires"
	if asked != [["manager_set", {"mode": "agent", "harness": "claude"}]]: return "%s" % [asked]
	return "" if stays and closes else "refused: stays %s; done: closes %s" % [stays, closes]

func test_every_control_of_the_page_sends_its_own_key() -> String:
	set_up()
	hud.open_menu("manager")
	await get_tree().process_frame
	var page: Node = hud.menu.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_signal("hire_wanted") and n != hud.menu)[0]
	var out := ""
	for key_name: String in ["name", "personality", "instructions", "model", "speaks_up", "may_restyle", "language", "effort", "pronouns"]:
		if not page.controls.has(key_name): out = "the page has no control for %s" % key_name
	page.put({"name": "Tilda"})
	if net.all("manager_set")[-1] != ["manager_set", {"name": "Tilda"}]: out = "%s" % [net.all("manager_set")]
	Bus.request_done.emit("r%d" % net._n, false, {"message": "That name is taken."}, {})
	if not "taken" in page.status.text: out = "a refusal is not shown: '%s'" % page.status.text
	page.say_something()
	var said := net.all("tts")
	if said.size() != 1 or said[0][1] != "manager": out = "the voice cannot be tried: %s" % [said]
	page.hire_wanted.emit()
	if hud.mode != "hire": out = "an agent is hired without the panel that says what it costs"
	tear_down()
	return out

func test_the_page_says_who_works_and_what_it_costs() -> String:
	set_up()
	var Page := load("res://ui/panels/page_manager.gd") as GDScript
	var built_in: String = Page.at_work()
	Store.manager.merge({"mode": "agent", "harness": "claude"}, true)
	var agent: String = Page.at_work()
	tear_down()
	if not "no AI" in built_in: return built_in
	return "" if "Claude Code" in agent and "your own account" in agent and "money" in agent else agent

## In the recorded evening the manager has one voice. Any other would babble, so there is none to choose.
func test_a_recording_has_no_other_voices() -> String:
	set_up()
	Store.hello["recorded"] = true
	hud.open_menu("manager")
	await get_tree().process_frame
	var page: Node = hud.menu.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_signal("hire_wanted") and n != hud.menu)[0]
	var out := "one can choose another voice" if page.controls.has("voice") else ""
	page.say_something()
	if net.all("tts").size() != 1: out = "the voice cannot be heard: %s" % [net.all("tts")]
	tear_down()
	Store.hello.erase("recorded")
	return out
