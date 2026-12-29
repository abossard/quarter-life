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
	return (g._front[i] >> 24 & 255) | (g._back[i] >> 24 & 15) << 8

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

func test_atlas_starts_again_when_full() -> String:
	var g := _grid("hello")
	var before := GlyphAtlas.generation
	var text := ""
	for i in 4300:
		text += char(0x4E00 + i)
	var big := TermGrid.new()
	big.set_content(text.substr(0, 1000), 400, 5)
	big.work(Time.get_ticks_usec() + 60000000)
	for i in 5:
		var lines := PackedStringArray()
		for y in 5:
			lines.append(text.substr(i * 850 + y * 170, 170))
		big.set_content("\n".join(lines), 400, 5)
		big.work(Time.get_ticks_usec() + 60000000)
	if GlyphAtlas.generation == before: return "never full"
	g.set_content("hello", 20, 5)
	g.work(Time.get_ticks_usec() + 1000000)
	return "" if _is(g, 0, 0, "h") and _is(g, 4, 0, "o") else "a pane with stale slots"
