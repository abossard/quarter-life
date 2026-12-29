extends "res://ui/tests/rig.gd"
## Names that were given, and the ones that TUIOS knows.

const Words := preload("res://ui/words.gd")

func _name_ada() -> void:
	Store.agent("ada").merge({"display_name": "Ada Rebound", "title": "Builder of the retry", "pronouns": "she/her"}, true)

func test_r_opens_the_plate_and_enter_engraves_it() -> String:
	set_up()
	_name_ada()
	look_at_window("ada")
	key(KEY_R)
	var out := ""
	if hud.mode != "rename" or not player.is_held(): out = "R opens nothing: %s" % hud.mode
	if hud.rename._name.text != "Ada Rebound" or hud.rename._title.text != "Builder of the retry": out = "the plate begins with '%s'" % hud.rename._name.text
	key(KEY_R, true, false, true)
	key(KEY_R, false)
	await get_tree().process_frame
	type_words("mina")
	await get_tree().process_frame
	hud.rename._pronouns.text = "they/them"
	tap(KEY_ENTER)
	if net.all("name_set") != [["name_set", "ada", "mina", "Builder of the retry", "they/them", true]]: out = "name_set: %s" % [net.all("name_set")]
	Bus.request_done.emit("r%d" % net._n, false, {"message": "Somebody else has that name."}, {})
	if hud.mode != "rename" or not "Somebody else" in hud.rename._status.text: out = "a refusal closes the panel"
	tap(KEY_ENTER)
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	if hud.mode != "play" or player.is_held(): out = "it does not close when it is done"
	tear_down()
	return out

func test_nobody_loses_their_name() -> String:
	set_up()
	hud.open_rename("ada")
	hud.rename._name.text = "  "
	hud.rename.save()
	var out := "" if net.all("name_set").is_empty() and hud.rename._name.text == "ada" else "an empty name was sent"
	tap(KEY_ESCAPE)
	if hud.mode != "play": out = "Esc does not leave"
	tear_down()
	return out

func test_the_manager_is_named_in_the_settings() -> String:
	set_up()
	hud.open_rename("manager")
	var at := [hud.mode, hud.menu._tab]
	tear_down()
	return "" if at == ["menu", "manager"] else "%s" % [at]

func test_the_real_name_is_always_next_to_the_given_one() -> String:
	set_up()
	_name_ada()
	var both := Words.both_names("ada")
	var plain := Words.both_names("bob")
	var rows := hud.directory
	hud.open_directory()
	await get_tree().process_frame
	rows._filter.text = "ada"
	rows._filter.text_changed.emit("ada")
	await get_tree().process_frame
	var by_real := rows._rows.any(func(r: Dictionary) -> bool: return r.get("window", "") == "ada")
	rows._filter.text = "rebound"
	rows._filter.text_changed.emit("rebound")
	await get_tree().process_frame
	var by_given := rows._rows.any(func(r: Dictionary) -> bool: return r.get("window", "") == "ada")
	tear_down()
	if both != "Ada Rebound (ada)": return both
	if plain != "bob": return "one name is said twice: %s" % plain
	return "" if by_real and by_given else "the directory finds by real name %s, by given name %s" % [by_real, by_given]

func test_age_and_time_in_words() -> String:
	var now := Store.now_ms()
	var hour := 3600000.0
	var young := {"pronouns": "he/him", "since": now - 1000.0}
	if Words.age(young) != "new here": return Words.age(young)
	var old := {"pronouns": "she/her", "since": now - hour * 200.0}
	if not Words.age(old).begins_with("in her "): return Words.age(old)
	Settings.aging = false
	var none := Words.age(old)
	Settings.aging = true
	if none != "": return "they age although the person switched it off: " + none
	return "" if Words.served(old) == "8 days on duty" and Words.age({"pronouns": "", "since": now - hour * 20.0}).begins_with("in their") else Words.served(old)

func test_what_tuios_knows_of_a_desk() -> String:
	set_up()
	Store.window("ada").merge({"branch": "fix/retry", "hold": {"by": "bob", "reason": "a deploy is running"}}, true)
	Store.session("s1").merge({"tasks": [{"id": 1, "title": "retry with jitter", "state": "doing", "window": "ada"}, {"id": 2, "title": "old", "state": "done", "window": "ada"}], "ports": [{"port": 8080, "program": "api", "window": "ada"}, {"port": 9, "program": "x", "window": "bob"}]}, true)
	var kinds := Words.work_of("ada").map(func(w: Dictionary) -> String: return w["kind"])
	var held := Words.hold_of("ada")
	tear_down()
	if kinds != ["held", "task", "port", "branch"]: return "%s" % [kinds]
	return "" if "bob" in held and "deploy" in held else held

## Whoever writes keeps the box. What they write would be keys of the game without it.
func test_the_plate_does_not_close_under_typing_hands() -> String:
	set_up()
	_name_ada()
	hud.open_rename("ada")
	type_words("min")
	closes("ada")
	type_words("a")
	var out := ""
	if hud.mode != "rename" or hud.rename._name.text.to_lower() != "mina" or not hud.rename._name.has_focus(): out = "the box is gone: %s, '%s'" % [hud.mode, hud.rename._name.text]
	if not "left" in hud.rename._status.text: out = "it does not say that they have left"
	tap(KEY_ENTER)
	if not net.all("name_set").is_empty(): out = "somebody who is gone got a name"
	tap(KEY_ESCAPE)
	if hud.mode != "play": out = "ESC does not leave"
	# The answer to the first name comes while the second one is being written.
	hud.open_rename("bob")
	type_words("bo")
	tap(KEY_ENTER)
	type_words("ris")
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	if hud.mode != "rename" or hud.rename._name.text.to_lower() != "boris": out = "it closed in the middle of a name: %s '%s'" % [hud.mode, hud.rename._name.text]
	tap(KEY_ENTER)
	if net.all("name_set").size() != 2: out = "the second name does not go out"
	Bus.request_done.emit("r%d" % net._n, true, {}, {})
	if hud.mode != "play": out = "it does not close when it is done"
	tear_down()
	return out

## Whatever closes a box while somebody writes in it.
func test_a_box_that_goes_away_takes_the_rest_of_the_word_with_it() -> String:
	set_up()
	hud.open_rename("ada")
	type_words("min")
	hud.rename.close()
	look_at_window("bob")
	type_words("t")
	var out := "" if hud.mode == "play" else "the next letter opens %s" % hud.mode
	hud.quiet._process(1.1)
	tap(KEY_T)
	if hud.mode != "talk": out = "the keys stay dead"
	tap(KEY_ESCAPE)
	tap(KEY_T)
	if hud.mode != "talk": out = "after ESC the keys work at once"
	tear_down()
	return out

func test_the_tag_over_a_head_shows_both_names() -> String:
	var c := Character.new()
	var tag := CharacterTag.new()
	c.agent = {"name": "builder", "display_name": "Ada Rebound", "state": "working"}
	c.state = "working"
	tag._c = c
	tag.refresh()
	var said := "%s | %s" % [tag._name.text, tag._state.text]
	c.agent["display_name"] = "Builder"
	tag.refresh()
	var same := "%s | %s" % [tag._name.text, tag._state.text]
	for n: Node in [tag._name, tag._state, tag._icon, tag, c]:
		n.free()
	if said != "Ada Rebound | WORKING  ·  builder": return said
	return "" if same == "builder | WORKING" else same
