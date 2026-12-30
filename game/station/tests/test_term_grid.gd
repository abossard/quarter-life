extends RefCounted
## The parser gets text that anyone can write into a pane, so most of these are hostile.

const E := "\u001b"

func _grid(text: String, cols := 20, rows := 5) -> TermGrid:
	var g := TermGrid.new()
	g.set_content(text, cols, rows)
	while not g.work(Time.get_ticks_usec() + 1000000):
		pass
	return g

func _slot(g: TermGrid, x: int, y: int) -> int:
	var i := y * g.cols + x
	return (g._front[i] >> 24 & 255) | (g._back[i] >> 24 & 31) << 8

func _fg(g: TermGrid, x: int, y: int) -> int: return g._front[y * g.cols + x] & 0xFFFFFF
func _bg(g: TermGrid, x: int, y: int) -> int: return g._back[y * g.cols + x] & 0xFFFFFF

func _is(g: TermGrid, x: int, y: int, c: String, bold := false) -> bool:
	return _slot(g, x, y) == GlyphAtlas.slot(c.unicode_at(0), bold)

func test_plain_text_lands_in_its_cells() -> String:
	var g := _grid("ab\ncd")
	if not (_is(g, 0, 0, "a") and _is(g, 1, 0, "b") and _is(g, 0, 1, "c") and _is(g, 2, 0, " ")):
		return "wrong cells"
	return "" if g.cells.get_size() == Vector2(20, 10) else "texture size"

func test_colours_bold_inverse_reset() -> String:
	var g := _grid(E + "[1;38;2;10;20;30;48;2;40;50;60mX" + E + "[7mY" + E + "[0mZ")
	if _fg(g, 0, 0) != 0x1E140A or _bg(g, 0, 0) != 0x3C3228: return "truecolour"
	if not _is(g, 0, 0, "X", true): return "bold"
	if _fg(g, 1, 0) != 0x3C3228 or _bg(g, 1, 0) != 0x1E140A: return "inverse"
	if _fg(g, 2, 0) != g.fg or _bg(g, 2, 0) != g.bg or not _is(g, 2, 0, "Z"): return "reset"
	return ""

func test_style_runs_over_line_ends_and_the_cache_knows() -> String:
	var g := _grid(E + "[38;2;1;2;3mA\nB")
	if _fg(g, 0, 1) != 0x030201: return "colour lost at the line end"
	g.set_content(E + "[38;2;9;9;9mA\nB", 20, 5)
	g.work(Time.get_ticks_usec() + 1000000)
	return "" if _fg(g, 0, 1) == 0x090909 else "an unchanged line kept an old colour"

## A page that scrolls would flash with every line if each row counted as new.
func test_only_new_lines_glow() -> String:
	var g := _grid("one\ntwo\nthree\nfour\nfive")
	var glow := func(y: int) -> float: return g._glow().get_pixel(0, y).r
	for y in 5:
		if glow.call(y) > 0.0: return "the first page glows"
	g.set_content("two\nthree\nfour\nfive\nsix", 20, 5)
	g.work(Time.get_ticks_usec() + 1000000)
	if glow.call(4) < 0.9: return "a new line does not glow"
	for y in 4:
		if glow.call(y) > 0.0: return "a line that only moved glows"
	var whole := _grid("", 20, 40)
	whole.set_content("\n".join(range(40).map(func(i: int) -> String: return "line %d" % i)), 20, 40)
	whole.work(Time.get_ticks_usec() + 1000000)
	return "" if whole._glow().get_pixel(0, 9).r < 0.3 else "a whole new page is a flash"

func test_truncated_and_foreign_escapes() -> String:
	for bad: String in [E, E + "[", E + "[38;2;1", E + "[38;2;1;2m", E + "[38m", E + "[;;;m", E + "[999999999999999999999m", E + "[-5m", E + "[38;5m", E + "]0;title", E + "P1$r", E + "(", E + "[?25", E + "[38;2;300;-4;x7m"]:
		var g := _grid(bad)
		if g.busy: return "stuck on " + bad.c_escape()
	var a := _grid("a" + E + "]0;evil title\u0007b" + E + "]8;;http://x" + E + "\\c" + E + "[2J" + E + "[10;10Hd" + E + "(Be" + E + "[?25lf")
	for i in 6:
		if not _is(a, i, 0, "abcdef"[i]): return "text after a foreign escape, place %d" % i
	var h := _grid(E + "[31;" + "\u0001" + "ok")
	return "" if _is(h, 0, 0, "o") else "text after a broken escape"

func test_control_bytes_do_not_take_a_cell() -> String:
	var g := _grid("a\u0001\u0008\r\u007f\u0085b\tc")
	return "" if _is(g, 0, 0, "a") and _is(g, 1, 0, "b") and _is(g, 8, 0, "c") else "misplaced"

func test_long_lines_and_too_many_rows() -> String:
	var started := Time.get_ticks_msec()
	var g := _grid("x".repeat(3000000) + "\n" + (E + "[1m").repeat(200000) + "\nz\n4\n5\n6\n7", 20, 5)
	if not _is(g, 19, 0, "x") or not _is(g, 0, 2, "z", true) and not _is(g, 0, 2, "z"): return "content"
	var huge := _grid("y", 100000, 100000)
	if huge.cols != TermGrid.MAX_COLS or huge.rows != TermGrid.MAX_ROWS: return "size has no limit"
	var none := _grid("", 0, -3)
	if none.cols != 1 or none.rows != 1: return "empty size"
	return "" if Time.get_ticks_msec() - started < 4000 else "slow: %d ms" % (Time.get_ticks_msec() - started)

func test_wide_and_combining() -> String:
	var g := _grid("\u6f22x" + "e\u0301y" + "\U01f600z")
	if not (_is(g, 2, 0, "x") and _is(g, 4, 0, "y") and _is(g, 7, 0, "z")): return "widths"
	if _slot(g, 1, 0) != _slot(g, 0, 0) + 1: return "halves of a wide character"
	if _is(g, 3, 0, "e"): return "the accent is lost"
	var z := _grid("\U01f469\u200d\U01f4bbA" + "\u2764\ufe0fB" + "\U01f1e9\U01f1eaC")
	if not (_is(z, 2, 0, "A") and _is(z, 5, 0, "B") and _is(z, 8, 0, "C")): return "clusters"
	return ""

func test_wide_at_the_edge_and_stray_marks() -> String:
	var g := _grid("0123456789012345678\u6f22!\n\u0301\u200da\n" + "a" + "\u0301".repeat(5000) + "b")
	if not _is(g, 19, 0, " "): return "half a character at the edge"
	if not _is(g, 0, 1, "a"): return "a mark with nothing before it"
	return "" if _is(g, 1, 2, "b") else "a pile of marks"

func test_width_table() -> String:
	for pair: Array in [["a", 1], ["\u2500", 1], ["\u4e00", 2], ["\u3000", 2], ["\u0301", 0], ["\ufe0f", 0], ["\u200d", 0], ["\U01f680", 2], ["\ue0b0", 1], ["\u23fa", 1], ["\u2728", 2], ["\u273b", 1], ["\uac00", 2], ["\uff21", 2], ["\u28ff", 1]]:
		var w := TermGrid.width_of((pair[0] as String).unicode_at(0))
		if w != pair[1]: return "U+%X is %d" % [(pair[0] as String).unicode_at(0), w]
	return ""

func test_sizes_and_budget() -> String:
	for size: Vector2i in [Vector2i(20, 5), Vector2i(100, 30), Vector2i(250, 80)]:
		var line := ""
		for i in size.x:
			line += E + "[38;2;%d;80;200m" % (i % 256) + char(33 + i % 90) if i % 4 == 0 else char(33 + i % 90)
		var lines := PackedStringArray()
		for y in size.y:
			lines.append(line + str(y))
		var g := TermGrid.new()
		g.set_content("\n".join(lines), size.x, size.y)
		var slices := 0
		var worst := 0
		while true:
			var t := Time.get_ticks_usec()
			var done := g.work(t + 2000)
			worst = maxi(worst, Time.get_ticks_usec() - t)
			slices += 1
			if done: break
		if g.cells.get_size() != Vector2(size.x, size.y * 2): return "texture of %s" % size
		if slices > 400: return "%s took %d slices" % [size, slices]
		if worst > 60000: return "%s had a slice of %d us" % [size, worst]
		# One changed line must be cheap.
		lines[1] = "changed"
		g.set_content("\n".join(lines), size.x, size.y)
		var t2 := Time.get_ticks_usec()
		while not g.work(Time.get_ticks_usec() + 100000): pass
		if Time.get_ticks_usec() - t2 > 40000: return "one line of %s took %d us" % [size, Time.get_ticks_usec() - t2]
	return ""

## The longest call to work(), in milliseconds, until the content is on the glass. -1 when it never gets there.
func _longest(text: String, cols: int, rows: int, seconds := 20.0) -> float:
	var g := TermGrid.new()
	g.set_content(text, cols, rows)
	var started := Time.get_ticks_msec()
	var worst := 0
	while true:
		var t := Time.get_ticks_usec()
		var done := g.work(t + 2000)
		worst = maxi(worst, Time.get_ticks_usec() - t)
		if done:
			return worst / 1000.0
		if Time.get_ticks_msec() - started > seconds * 1000.0:
			return -1.0
	return -1.0

## Letters under a heap of marks, no two alike.
func _heaps(letters: int, marks: int, salt := 0) -> String:
	var out := ""
	for i in letters:
		out += char(0x61 + i % 26)
		for m in marks:
			out += char(0x300 + (salt + i * 7 + m * (1 + i / 26)) % 112)
	return out

## One line like this used to stop the whole game for ever.
func test_no_line_takes_the_clock_away() -> String:
	var line := _heaps(140, 31)
	var ms := _longest(line, 140, 40)
	if ms < 0.0: return "a line of heaps never gets there"
	if ms > 200.0: return "a line of heaps took %d ms in one go" % ms
	var g := _grid(line, 140, 1)
	for x in 140:
		if _slot(g, x, 0) == 0: return "cell %d is empty" % x
	return "" if g._slots[0].size() == 140 else "%d slots for 140 cells" % g._slots[0].size()

func test_marks_have_a_limit_and_one_slot_for_a_stack() -> String:
	GlyphAtlas.ensure()
	var before := GlyphAtlas.made
	var g := _grid("q" + "\u0321\u0322\u0323\u0324\u0325\u0326\u0327" + "b")
	if GlyphAtlas.made != before + 1: return "%d pictures for one letter" % (GlyphAtlas.made - before)
	if not _is(g, 1, 0, "b"): return "the letter after it"
	if _slot(_grid("q\u0321\u0322\u0323\u0324"), 0, 0) != _slot(g, 0, 0): return "the fifth mark counts"
	return ""

## The same width as in TUIOS, else all that follows stands in the wrong column.
func test_clusters_are_as_wide_as_in_tuios() -> String:
	for row: Array in [["\U01f468\u200d\U01f469\u200d\U01f467", 2], ["\U01f469\U01f3fd\u200d\u2764\ufe0f\u200d\U01f48b\u200d\U01f468\U01f3ff", 2], ["\U01f44d\U01f3fd", 2],
			["1\ufe0f\u20e3", 2], ["\u2764", 1], ["\u2764\ufe0f", 2], ["\U01f1e9", 2], ["\U01f1e9\U01f1ea\U01f1eb", 4], ["\u1100\u1161\u11a8", 2], ["\ud55c", 2],
			["\u2800", 1], ["\ue0b0", 1], ["\u3164", 2], ["a\u200db", 2], ["\u0627\u064e\u0644", 2], ["\U01f3f4\U0e0067\U0e0062\U0e007f", 2],
			# Hindi, Bengali and Khmer write consonants that belong together as one.
			["\u0939\u093f\u0928\u094d\u0926\u0940", 2], ["\u0938\u094d\u0924\u094d\u0930\u0940", 1], ["\u0995\u09cd\u09b7\u09ae", 2],
			["\u0915\u094d\u200d\u0937", 1], ["\u0915\u094d\u200c\u0937", 2], ["\u1781\u17d2\u1798\u17c2\u179a", 2], ["\u0915\u094dx", 2], ["\u0ba8\u0bcd\u0ba4", 2]]:
		var g := _grid(row[0] + "X")
		if not _is(g, row[1], 0, "X"):
			var at := range(20).filter(func(x: int) -> bool: return _is(g, x, 0, "X"))
			return "%s: X stands in %s, not %d" % [(row[0] as String).to_utf32_buffer().to_int32_array(), at, row[1]]
	return ""

## A full atlas takes nothing away from a pane that stands still, and gives its slots to whoever comes next.
func test_a_full_atlas_keeps_what_is_shown() -> String:
	# Letters like these come from the fonts of the system, and a bare one has none.
	if GlyphAtlas.cluster("\u6f22", false, 2) & 0xffff == GlyphAtlas.box + 1:
		print("  skipped: no font here has Chinese letters")
		return ""
	var still := _grid("\u6f22 still \u5b57", 20, 2)
	var was := [_slot(still, 0, 0), _slot(still, 1, 0), _slot(still, 9, 0)]
	var hans := func(from: int, count: int) -> String:
		var lines := PackedStringArray()
		for y in range(0, count, 50):
			var line := ""
			for x in mini(50, count - y): line += char(from + y + x)
			lines.append(line)
		return "\n".join(lines)
	# Twice as many as there is room for: some find none, and they are a box.
	var big := _grid(hans.call(0x3400, 5000), 100, 100)
	var boxes := 0
	for y in 100:
		for x in range(0, 100, 2):
			boxes += 1 if _slot(big, x, y) == GlyphAtlas.box + 1 else 0
	if boxes < 500 or boxes > 1500: return "%d boxes" % boxes
	if [_slot(still, 0, 0), _slot(still, 1, 0), _slot(still, 9, 0)] != was or GlyphAtlas.cluster("\u6f22", false, 2) != was[0] | was[1] << 16: return "a still pane lost its letters"
	# What that pane showed is free again as soon as it shows something else.
	big.set_content(hans.call(0x5000, 3000), 100, 100)
	while not big.work(Time.get_ticks_usec() + 1000000): pass
	for y in 60:
		for x in range(0, 100, 2):
			if _slot(big, x, y) == GlyphAtlas.box + 1: return "a box although there is room, in line %d" % y
	return _books([still, big])

## Every slot counts the cells that show it.
func _books(grids: Array) -> String:
	var want := PackedInt32Array()
	want.resize(GlyphAtlas.CAPACITY)
	for g: TermGrid in grids:
		for y in g.rows:
			for x in g.cols:
				var s := _slot(g, x, y)
				if s >= GlyphAtlas.kept: want[s] += 1
	for s in GlyphAtlas.CAPACITY:
		if GlyphAtlas.refs[s] != want[s]: return "slot %d counts %d cells, not %d" % [s, GlyphAtlas.refs[s], want[s]]
	return ""

func test_the_books_are_right_after_anything() -> String:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var grids: Array = []
	for i in 6: grids.append(TermGrid.new())
	for step in 120:
		var g: TermGrid = grids[dice.randi() % grids.size()]
		if dice.randf() < 0.05:
			grids.erase(g)
			g = TermGrid.new()
			grids.append(g)
		g.set_content(_junk(dice, 12), dice.randi_range(1, 30), dice.randi_range(1, 14))
		# Not every content gets to its end before the next one comes.
		for slice in dice.randi_range(0, 4): g.work(0)
		if dice.randf() < 0.5:
			while not g.work(0): pass
	for g: TermGrid in grids:
		g.set_content(_junk(dice, 12), 30, 14)
		while not g.work(0): pass
	return _books(grids)

func _junk(dice: RandomNumberGenerator, lines: int) -> String:
	const FROM: Array[Vector2i] = [Vector2i(0x20, 0x7E), Vector2i(0x300, 0x36F), Vector2i(0x5D0, 0x64F), Vector2i(0x900, 0x97F), Vector2i(0x1100, 0x11FF), Vector2i(0x200B, 0x200F),
		Vector2i(0x2500, 0x28FF), Vector2i(0x4E00, 0x4EFF), Vector2i(0xAC00, 0xACFF), Vector2i(0xFE00, 0xFE0F), Vector2i(0x1F1E6, 0x1F1FF), Vector2i(0x1F3FB, 0x1F3FF), Vector2i(0x1F600, 0x1F64F), Vector2i(1, 0x10FFFF)]
	var out := PackedStringArray()
	for y in lines:
		var line := ""
		for i in dice.randi_range(0, 40):
			if dice.randf() < 0.1: line += E + "[%d;38;2;%d;9;9m" % [dice.randi_range(0, 9), dice.randi_range(0, 255)]
			var r: Vector2i = FROM[dice.randi() % FROM.size()]
			var cp := dice.randi_range(r.x, r.y)
			if cp < 0xD800 or cp > 0xDFFF: line += char(cp)
		out.append(line)
	return "\n".join(out)
