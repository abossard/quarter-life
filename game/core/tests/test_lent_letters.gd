extends RefCounted
## A browser has no fonts of the system, and on a Mac the one for Chinese letters cannot be drawn. So our fonts borrow.

const LINE := 0x2588

func test_every_font_has_the_marks() -> String:
	LentLetters.give_back()
	if (load("res://assets/fonts/Rajdhani-Medium.ttf") as Font).has_char("→".unicode_at(0)):
		return "Rajdhani has arrows by itself now: nothing needs to be lent"
	LentLetters.lend()
	LentLetters.lend()
	var wrong := ""
	for one in LentLetters.OURS:
		var f: Font = load(one)
		for c in "←→↑↓✓✕●▸…•“”×":
			if not f.has_char(c.unicode_at(0)):
				wrong += "%s has no %s. " % [one.get_file(), c]
		if f.fallbacks.size() > (2 if OS.has_feature("macos") else 1):
			wrong += "%s has %d lenders. " % [one.get_file(), f.fallbacks.size()]
	return wrong

func test_a_lent_letter_is_there() -> String:
	var bold: Font = load("res://assets/fonts/JetBrainsMonoNerdFontMono-Bold.ttf")
	LentLetters.give_back()
	if not bold.fallbacks.is_empty():
		return "it was not given back"
	LentLetters.lend()
	if OS.has_feature("macos"):
		var letter := "字".unicode_at(0)
		return "" if bold.has_char(letter) and (load("res://assets/fonts/Cinzel.ttf") as Font).has_char(letter) else "no Chinese letters"
	LentLetters.lend_from("res://no such font.ttf")
	if not bold.fallbacks.is_empty():
		return "a font that is not there was lent"
	LentLetters.lend_from("res://assets/fonts/VT323.ttf")
	LentLetters.lend_from("res://assets/fonts/VT323.ttf")
	var wrong := ""
	for one in LentLetters.OURS:
		var f: Font = load(one)
		if f.fallbacks.size() != (1 if "JetBrains" in one else 2) or not f.has_char(LINE):
			wrong += "%s has %d lenders. " % [one, f.fallbacks.size()]
	LentLetters.give_back()
	LentLetters.lend()
	return wrong
