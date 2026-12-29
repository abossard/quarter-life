extends Node
## The task board and the banner of a guild.

const Samples := preload("res://station/dev/samples.gd")

func _task(id: String, state: String, title := "x") -> Dictionary:
	return {"id": id, "title": title, "state": state, "window": "", "by": ""}

func _finish(b: TaskBoard) -> void:
	for i in 200:
		if not b.is_moving():
			return
		b._process(0.05)

func test_cards_follow_the_tasks() -> String:
	var b := TaskBoard.new()
	add_child(b)
	b.setup({"id": "s", "tasks": [_task("a", "todo"), _task("b", "doing"), _task("c", "review")]})
	var out := ""
	if b.count("todo") != 1 or b.count("doing") != 1 or b.count("review") != 1 or b._note.visible: out = "setup"
	Bus.session_changed.emit({"id": "other", "tasks": []})
	if b._cards.size() != 3: out = "it listens to another session"
	Bus.session_changed.emit({"id": "s", "tasks": [_task("a", "doing"), _task("b", "dropped"), _task("c", "done"), _task("d", "todo")]})
	if not b.is_moving(): out = "nothing moves"
	if b._cards.has("b") or b.count("doing") != 1 or b.count("done") != 1: out = "columns"
	_finish(b)
	for c: TaskBoard.Card in b._cards.values():
		if c.root.position.distance_to(c.goal) > 0.001: out = "%s is still in the air" % c.id
		if absf(c.goal.x - TaskBoard._column_x(TaskBoard.COLUMNS.find(c.state))) > 0.05: out = "%s hangs in the wrong column" % c.id
	if not b._fallen.is_empty() or b._paper.visible_instance_count != 3 or b._pins.visible_instance_count != 3: out = "the paper"
	Bus.session_changed.emit({"id": "s"})
	if not b._note.visible or not b._cards.is_empty(): out = "an empty board"
	b.free()
	return out

func test_quick_moves_end_in_the_last_place() -> String:
	var b := TaskBoard.new()
	add_child(b)
	b.setup({"id": "s", "tasks": []})
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var last := []
	for i in 150:
		last = []
		for k in rng.randi_range(0, 24):
			last.append(_task("t%d" % k, (TaskBoard.COLUMNS + (["dropped"] as Array[String]))[rng.randi_range(0, 4)], "task %d %d" % [k, i % 5]))
		b.apply({"id": "s", "tasks": last})
		if b.is_moving():
			b._process(0.016)
	_finish(b)
	var wanted := TaskBoard.read({"tasks": last})
	var out := ""
	if b._cards.size() != wanted.size() or b._paper.visible_instance_count != wanted.size(): out = "%d cards for %d tasks" % [b._cards.size(), wanted.size()]
	for t in wanted:
		var c: TaskBoard.Card = b._cards[t["id"]]
		if c.state != t["state"] or c.title != t["title"] or c.root.position != c.goal: out = "%s is wrong" % t["id"]
	b.free()
	return out

func test_a_full_column_stays_on_the_board() -> String:
	var b := TaskBoard.new()
	add_child(b)
	var many := []
	for i in 24:
		many.append(_task("t%d" % i, "todo", "A rather long title of a task that does not fit on one line of a card at all"))
	b.setup({"id": "s", "tasks": many})
	var out := ""
	for c: TaskBoard.Card in b._cards.values():
		if c.goal.y < -0.68 or c.goal.y > 0.49: out = "a card hangs at %.2f" % c.goal.y
		if c.words.text.count("\n") > 1: out = "more than two lines"
		for line: String in c.words.text.split("\n"):
			if TaskBoard.HAND.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * c.words.pixel_size > TaskBoard.TEXT_WIDE + 0.001: out = "too wide"
	b.free()
	return out

func test_nonsense_on_the_board() -> String:
	var b := TaskBoard.new()
	add_child(b)
	for tasks: Variant in [null, 5, {}, [1, null, [], {}, {"id": 3, "title": ["x"], "state": 9}, {"id": "a"}, {"id": "a"}, {"title": "no id\u001b[2J\n"}]]:
		b.setup({"id": "s", "tasks": tasks})
	var out := "" if b._cards.size() == 3 and b.count("todo") == 3 else "%d cards" % b._cards.size()
	b.setup({})
	b.free()
	return out

func test_the_guild_keeps_the_tally() -> String:
	var sessions := []
	for i in 9:
		var tasks := []
		for k in 10:
			tasks.append(_task("t%d" % k, "done" if k < i else "todo"))
		sessions.append({"id": "s%d" % i, "name": "n%d" % i, "branch": "fan/%d" % i, "group": "g" if i > 0 else "", "windows": [], "tasks": tasks})
	Store.apply_world({"type": "world", "sessions": sessions})
	var b := GuildBanner.new()
	add_child(b)
	b.setup(Store.session("s1"))
	var out := ""
	if not b.visible or b.attempts.size() != 8 or b.attempts[0]["id"] != "s8": out = "the order"
	if not b._names.text.ends_with("fan/1") or b._names.text.count("\n") != GuildBanner.ROWS - 1: out = "its own line is not there: %s" % b._names.text
	if not b._star.visible or not b._arrow.visible or b._star.position.y <= b._arrow.position.y: out = "who is ahead"
	if b._tally.visible_instance_count != 8 + 7 + 6 + 5 + 4 + 1: out = "%d strokes" % b._tally.visible_instance_count
	if GuildBanner.colour_of("g") != GuildBanner.colour_of("g"): out = "two colours for one guild"
	b.setup(Store.session("s0"))
	if b.visible: out = "a banner without a guild"
	b.free()
	Store.apply_world({"type": "world", "sessions": []})
	return out
