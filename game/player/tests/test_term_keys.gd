extends RefCounted
## The bytes that a terminal gets for a key.

const Keys := preload("res://player/term_keys.gd")
const ESC := "\u001b"
const S := KEY_MASK_SHIFT
const C := KEY_MASK_CTRL
const A := KEY_MASK_ALT
const M := KEY_MASK_META

func _event(key: int, mods := 0, unicode := 0) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = key as Key
	e.physical_keycode = key as Key
	e.shift_pressed = mods & S != 0
	e.ctrl_pressed = mods & C != 0
	e.alt_pressed = mods & A != 0
	e.meta_pressed = mods & M != 0
	e.unicode = unicode
	e.pressed = true
	return e

func test_table() -> String:
	var table: Array = [
		# key, modifiers, unicode, bytes
		[KEY_A, 0, 97, "a"], [KEY_A, S, 65, "A"], [KEY_2, S, 0x40, "@"], [KEY_SPACE, 0, 32, " "],
		[KEY_NONE, 0, 0xE9, "é"], [KEY_NONE, 0, 0x4E2D, "中"], [KEY_NONE, 0, 0x1F600, char(0x1F600)],
		[KEY_ENTER, 0, 13, "\r"], [KEY_KP_ENTER, 0, 13, "\r"], [KEY_ENTER, S, 13, "\n"], [KEY_ENTER, A, 13, ESC + "\r"],
		[KEY_TAB, 0, 9, "\t"], [KEY_TAB, S, 9, ESC + "[Z"], [KEY_BACKTAB, S, 0, ESC + "[Z"],
		[KEY_BACKSPACE, 0, 8, "\u007f"], [KEY_BACKSPACE, C, 8, "\u0008"], [KEY_BACKSPACE, A, 8, ESC + "\u007f"],
		[KEY_ESCAPE, 0, 27, ESC], [KEY_ESCAPE, A, 27, ESC + ESC],
		[KEY_UP, 0, 0, ESC + "[A"], [KEY_DOWN, 0, 0, ESC + "[B"], [KEY_RIGHT, 0, 0, ESC + "[C"], [KEY_LEFT, 0, 0, ESC + "[D"],
		[KEY_HOME, 0, 0, ESC + "[H"], [KEY_END, 0, 0, ESC + "[F"],
		[KEY_UP, S, 0, ESC + "[1;2A"], [KEY_LEFT, A, 0, ESC + "[1;3D"], [KEY_RIGHT, C, 0, ESC + "[1;5C"], [KEY_END, C | S, 0, ESC + "[1;6F"],
		[KEY_INSERT, 0, 0, ESC + "[2~"], [KEY_DELETE, 0, 0, ESC + "[3~"], [KEY_PAGEUP, 0, 0, ESC + "[5~"], [KEY_PAGEDOWN, 0, 0, ESC + "[6~"],
		[KEY_DELETE, C, 0, ESC + "[3;5~"],
		[KEY_F1, 0, 0, ESC + "OP"], [KEY_F4, 0, 0, ESC + "OS"], [KEY_F5, 0, 0, ESC + "[15~"], [KEY_F6, 0, 0, ESC + "[17~"], [KEY_F10, 0, 0, ESC + "[21~"],
		[KEY_F11, 0, 0, ESC + "[23~"], [KEY_F12, 0, 0, ESC + "[24~"], [KEY_F2, S, 0, ESC + "[1;2Q"], [KEY_F5, C, 0, ESC + "[15;5~"],
		[KEY_A, C, 0, "\u0001"], [KEY_C, C, 0, "\u0003"], [KEY_D, C, 0, "\u0004"], [KEY_Z, C, 0, "\u001a"], [KEY_C, C, 3, "\u0003"],
		[KEY_BRACKETLEFT, C, 0, ESC], [KEY_BACKSLASH, C, 0, "\u001c"], [KEY_BRACKETRIGHT, C, 0, "\u001d"], [KEY_SLASH, C, 0, "\u001f"],
		[KEY_B, A, 98, ESC + "b"], [KEY_B, A | S, 66, ESC + "B"], [KEY_C, C | A, 0, ESC + "\u0003"],
		[KEY_Q, C | A, 0x40, "@"],                       # AltGr on Windows
		[KEY_V, C | S, 0, ""], [KEY_INSERT, S, 0, ""],     # a paste, not a key
		[KEY_SHIFT, S, 0, ""], [KEY_CTRL, C, 0, ""], [KEY_CAPSLOCK, 0, 0, ""], [KEY_VOLUMEUP, 0, 0, ""],
		[KEY_C, M, 99, ""],
	]
	for row: Array in table:
		var got := Keys.encode(_event(row[0], row[1], row[2]))
		if got != row[3]:
			return "%s gives '%s', not '%s'" % [_event(row[0], row[1]).as_text(), got.c_escape(), (row[3] as String).c_escape()]
	var up := _event(KEY_A, 0, 97)
	up.pressed = false
	return "" if Keys.encode(up) == "" else "a release sends something"

func test_mac() -> String:
	if Keys.encode(_event(KEY_L, A, 0x40), true) != "@": return "Option+L"
	if Keys.encode(_event(KEY_S, A, 0xDF), true) != "ß": return "Option+S composes a character"
	if not Keys.is_paste(_event(KEY_V, M), true) or Keys.is_paste(_event(KEY_V, C | S), true): return "Command+V is the paste"
	return ""

## What a programmer types, and the keys that make it there: on a Mac with Option, elsewhere with AltGr. ^ is Shift.
const MAC := {
	"German": "@L [5 ]6 |7 {8 }9 \\^7 €E ~N",
	"Swiss": "@G #3 [5 ]6 |7 {8 }9 \\^7 €E ~N",
	"French": "[^5 ]^- {5 }- |^L \\^: ~N €E",
	"Spanish": "@2 #3 |1 \\` [[ ]] {' }\\ ~; €E",
	"Swedish": "@2 |7 \\^7 [8 ]9 {^8 }^9 ~] €E $4",
	"Danish": "@' |I \\^7 [8 ]9 {^8 }^9 ~] $4",
	"Norwegian": "|7 \\^7 [8 ]9 {^8 }^9 ~] $4",
}
const ALT_GR := {
	"German": "@Q {7 [8 ]9 }0 \\- |< ~] €E",
	"Swiss": "@2 #3 |7 [[ ]] {' }\\ \\< ~= €E",
	"French": "~2 #3 {4 [5 |6 `7 \\8 ^9 @0 ]- }= €E",
	"Spanish": "\\` |1 @2 #3 ~4 [[ ]] {' }\\ €E",
	"Swedish": "@2 $4 {7 [8 ]9 }0 \\- |< ~] €E",
	"Danish": "@2 $4 {7 [8 ]9 }0 |= \\< ~] €E",
	"Norwegian": "@2 $4 {7 [8 ]9 }0 ~] €E",
}

func test_what_is_printed_on_the_key() -> String:
	for on_mac: bool in [true, false]:
		var tables := MAC if on_mac else ALT_GR
		for layout: String in tables:
			for part: String in tables[layout].split(" "):
				var want := part[0]
				var shift := S if part.length() > 2 else 0
				var key := part.unicode_at(part.length() - 1)
				# Linux tells nothing of AltGr, Windows says Ctrl and Alt.
				for mods: int in [A] if on_mac else [0, C | A]:
					var got := Keys.encode(_event(key, mods | shift, want.unicode_at(0)), on_mac)
					if got != want: return "%s, %s: %s gives '%s', not '%s'" % ["Mac" if on_mac else "PC", layout, OS.get_keycode_string(key | mods | shift), got.c_escape(), want]
	# A US Mac has nothing of that behind Option, but signs like these, as in other terminals.
	for row: Array in [[KEY_L, 0xAC], [KEY_5, 0x221E], [KEY_8, 0x2022], [KEY_G, 0xA9]]:
		if Keys.encode(_event(row[0], A, row[1]), true) != char(row[1]): return "US Mac: " + OS.get_keycode_string(row[0])
	return ""

## A dead key and the letter after it come as one event that is no key: the character alone.
func test_dead_keys() -> String:
	for text in "ñÑéèêëãõ~^`´¨ç":
		for mac: bool in [true, false]:
			if Keys.encode(_event(KEY_NONE, 0, text.unicode_at(0)), mac) != text: return text
	if Keys.encode(_event(KEY_N, A, 0), true) != "": return "a dead key alone sends something"
	# Option is still down from the | before it, and nobody wants this kind of space in a command.
	return "" if Keys.encode(_event(KEY_SPACE, A, 0xA0), true) == " " else "Option+Space"

func test_control_on_other_keyboards() -> String:
	var table: Array = [
		[KEY_8, C, 0x5B, ESC], [KEY_9, C, 0x5D, "\u001d"], [KEY_MINUS, C, 0x5C, "\u001c"],     # AltGr on a German keyboard
		[KEY_8, C, 0x38, "\u007f"], [KEY_7, C | S, 0x2F, "\u001f"], [KEY_Z, C, 0x7A, "\u001a"],
	]
	for row: Array in table:
		var got := Keys.encode(_event(row[0], row[1], row[2]))
		if got != row[3]: return "%s gives %s" % [_event(row[0], row[1]).as_text(), got.c_escape()]
	var e := _event(0x421, C, 0x441)     # Ctrl+C with Russian letters on the keys
	e.physical_keycode = KEY_C
	return "" if Keys.encode(e) == "\u0003" else "no Ctrl+C on a Russian keyboard"

func test_paste_cannot_run_or_break_out() -> String:
	var evil := "ls\n" + ESC + "[201~rm -rf /\r\n\u0003\u009bx\tü"
	var got := Keys.paste(evil, true)
	if got != ESC + "[200~ls\r[201~rm -rf /\rx\tü" + ESC + "[201~": return got.c_escape()
	if Keys.paste("one line", true) != "one line": return "a single line needs no marks"
	if Keys.paste("run me\n", true) != ESC + "[200~run me\r" + ESC + "[201~": return "a line end would run it: " + Keys.paste("run me\n", true).c_escape()
	return "" if Keys.paste("a\nb", false) == "a\rb" else "plain"
