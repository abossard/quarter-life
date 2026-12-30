extends RefCounted
## On a Mac our fonts get Chinese letters from another one. Here one of ours lends the other its lines.

const LINE := 0x2588

func test_a_lent_letter_is_there() -> String:
	var font: Font = load("res://assets/fonts/Cinzel.ttf")
	if font.has_char(LINE):
		return "Cinzel has this letter by itself: take another one"
	LentLetters.give_back()
	LentLetters.lend_from("res://no such font.ttf")
	if not font.fallbacks.is_empty():
		return "a font that is not there was lent"
	LentLetters.lend_from("res://assets/fonts/JetBrainsMonoNerdFontMono-Bold.ttf")
	LentLetters.lend_from("res://assets/fonts/JetBrainsMonoNerdFontMono-Bold.ttf")
	var wrong := ""
	for one in LentLetters.OURS:
		var f: Font = load(one)
		if f.fallbacks.size() != 1 or not f.has_char(LINE):
			wrong += "%s has %d lenders. " % [one, f.fallbacks.size()]
	LentLetters.give_back()
	if not font.fallbacks.is_empty():
		wrong += "it was not given back"
	LentLetters.lend()
	return wrong
