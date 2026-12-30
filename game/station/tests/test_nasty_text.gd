extends Node3D
## Many panes at once that print whatever they like. The game goes on, and a plain pane among them is still shown.

const E := "\u001b"
var _dice := RandomNumberGenerator.new()
var _han := 0x3400

func test_no_text_stops_the_game() -> String:
	_dice.seed = 11
	var screens: Array[TerminalScreen] = []
	for i in 12:
		var s := TerminalScreen.new()
		add_child(s)
		s.position = Vector3(i * 0.5 - 3.0, 0, -1)
		s.build(i % 3)
		screens.append(s)
	var plain := screens[-1]
	var kinds: Array[Callable] = [_random, _chinese, _families, _backwards, _marks_alone, _heaps, _broken_escapes, _colours]
	var rev := 0
	for i in 11:
		screens[i].show_screen(_page(kinds[i % kinds.size()], i))
	plain.show_screen({"rev": 1, "cols": 80, "rows": 24, "content": "$ make\nok"})
	var took: Array[int] = []
	var shown_after := -1
	for f in 400:
		if f % 3 == 0:
			# All the time something else, long before the last page is drawn.
			rev += 1
			screens[rev % 11].show_screen(_page(kinds[(rev + rev / 11) % kinds.size()], rev))
		var from := Time.get_ticks_usec()
		TerminalScreen._pumped = -1
		TerminalScreen._pump()
		took.append(Time.get_ticks_usec() - from)
		if shown_after < 0 and plain._grid.cells != null:
			shown_after = f
		await get_tree().process_frame
	for s in screens:
		s.queue_free()
	await get_tree().process_frame
	if shown_after < 0: return "the plain pane waits for ever"
	# It takes some milliseconds. A busy machine may hold us up once or twice, but the text may not.
	took.sort()
	return "" if took[-3] < 300000 else "three frames took %s ms and more" % (took[-3] / 1000)

## A crowd of glyphs takes every slot, and then goes. A pane that stands still gets the letters that it missed.
func test_a_box_does_not_stay_for_good() -> String:
	var crowd := TermGrid.new()
	var lines := PackedStringArray()
	for y in 100: lines.append(_many(50, _chinese_one))
	crowd.set_content("\n".join(lines), 100, 100)
	while not crowd.work(Time.get_ticks_usec() + 1000000): pass
	var still := TerminalScreen.new()
	add_child(still)
	still.build(0)
	still.show_screen({"rev": 1, "cols": 20, "rows": 2, "content": "ok\n\u8a9e late"})
	var first := func() -> int: return still._grid._front[20] >> 24 & 255 | (still._grid._back[20] >> 24 & 31) << 8
	var until := Time.get_ticks_msec() + 20000
	while (still._grid.cells == null or still._parsing) and Time.get_ticks_msec() < until: await get_tree().process_frame
	var box: bool = first.call() == GlyphAtlas.box + 1
	crowd = null
	until = Time.get_ticks_msec() + 20000
	while still.is_processing() and Time.get_ticks_msec() < until: await get_tree().process_frame
	var wrong := "" if first.call() == GlyphAtlas.cluster("\u8a9e", false, 2) & 0xFFFF else "the box stays"
	if not box: wrong = "there was a slot, so this shows nothing"
	if still.is_processing(): wrong = "it never comes to rest"
	still.queue_free()
	await get_tree().process_frame
	return wrong

func _page(line: Callable, rev: int) -> Dictionary:
	var lines := PackedStringArray()
	for y in 20: lines.append(line.call())
	return {"rev": rev + 2, "cols": 400, "rows": 60, "content": "\n".join(lines)}

func _some(from: int, to: int) -> String:
	var cp := _dice.randi_range(from, to)
	return char(cp if cp < 0xD800 or cp > 0xDFFF else 63)

func _many(count: int, one: Callable) -> String:
	var out := PackedStringArray()
	for i in count: out.append(one.call())
	return "".join(out)

func _random() -> String: return _many(400, func() -> String: return _some(1, 0x10FFFF))

func _chinese() -> String: return _many(200, _chinese_one)

func _chinese_one() -> String:
	_han = _han + 1 if _han < 0x9FFF else 0x3400
	return char(_han)

func _families() -> String:
	return _many(200, func() -> String: return _some(0x1F300, 0x1F64F) + _many(_dice.randi_range(0, 9), func() -> String: return "\u200d" + _some(0x1F300, 0x1F9FF) + "\ufe0f"))

func _backwards() -> String: return _many(400, func() -> String: return _some(0x5D0, 0x64A) + _some(0x64B, 0x65F) + "\u202e")
func _marks_alone() -> String: return _many(2000, func() -> String: return _some(0x300, 0x36F))
func _heaps() -> String: return _many(400, func() -> String: return _some(33, 126) + _many(31, func() -> String: return _some(0x300, 0x36F)))
func _broken_escapes() -> String: return _many(1500, func() -> String: return E + ["[", "]", "P", "[38;2;1", "[1;2;3;4;5;6;7m", "(", "\\", "[31;"][_dice.randi() % 8])
func _colours() -> String: return _many(400, func() -> String: return E + "[38;2;%d;7;9;48;2;1;%dm" % [_dice.randi() % 256, _dice.randi() % 256] + _some(33, 126))

## Every program may give its pane a title. The machine looks for the letters of these each time that one asks how long they are,
## so nobody asks that once for each letter.
func test_a_title_is_not_measured_letter_by_letter() -> String:
	_dice.seed = 3
	var titles: Array[String] = []
	for i in 24: titles.append(_many(80, func() -> String: return _some(0x1F300, 0x1F64F)))
	var once := 0
	var all := 0
	for i in 24:
		var from := Time.get_ticks_usec()
		if i % 2:
			NamePlate.shorten(titles[i], NamePlate.NAME_FONT, 96, 1200.0)
			all += Time.get_ticks_usec() - from
		else:
			NamePlate.NAME_FONT.get_string_size(titles[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 96)
			once += Time.get_ticks_usec() - from
	return "" if all < once * 16 else "as long as to measure it %d times" % (all / once)

func test_a_title_is_cut_as_long_as_it_can_be() -> String:
	var font: Font = NamePlate.NAME_FONT
	var wide := func(s: String) -> float: return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
	var title := "feature/keep-the-longest-name-that-fits-on-brass"
	for room: float in [90.0, 700.0, 1100.0, 1500.0, 9999.0]:
		var cut := NamePlate.shorten(title, font, 96, room)
		if cut == title and wide.call(title) <= room: continue
		if cut.length() > 4 and wide.call(cut) > room: return "%s is too long for %d" % [cut, room]
		var keep := cut.length()       # one more letter than now
		var more := title.left(ceili(keep * 0.5)) + "\u2026" + title.right(keep - ceili(keep * 0.5))
		if wide.call(more) <= room: return "%s could be %s" % [cut, more]
	var lines := TaskBoard.two_lines("Rewrite everything that is slow and then the rest of it as well, twice", 900.0)
	for l in lines.split("\n"):
		if TaskBoard.HAND.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x > 900.0: return "%s is too long" % l
	return "" if lines.contains("\n") and lines.ends_with("\u2026") else lines
