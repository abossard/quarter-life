extends RefCounted
## Turns a key press into the characters a terminal sends (xterm, cursor keys in normal mode).

const CURSOR := {KEY_UP: "A", KEY_DOWN: "B", KEY_RIGHT: "C", KEY_LEFT: "D", KEY_HOME: "H", KEY_END: "F"}
const TILDE := {KEY_INSERT: 2, KEY_DELETE: 3, KEY_PAGEUP: 5, KEY_PAGEDOWN: 6,
	KEY_F5: 15, KEY_F6: 17, KEY_F7: 18, KEY_F8: 19, KEY_F9: 20, KEY_F10: 21, KEY_F11: 23, KEY_F12: 24}
const SS3 := {KEY_F1: "P", KEY_F2: "Q", KEY_F3: "R", KEY_F4: "S"}
## Ctrl with a key that is no letter. Ctrl+Space is NUL, which a Godot String cannot hold, so it is not here.
const CTRL := {KEY_BRACKETLEFT: 0x1B, KEY_BACKSLASH: 0x1C, KEY_BRACKETRIGHT: 0x1D, KEY_ASCIICIRCUM: 0x1E, KEY_6: 0x1E,
	KEY_UNDERSCORE: 0x1F, KEY_MINUS: 0x1F, KEY_SLASH: 0x1F, KEY_3: 0x1B, KEY_4: 0x1C, KEY_5: 0x1D, KEY_7: 0x1F, KEY_8: 0x7F}
const ESC := "\u001b"

## "" when the key sends nothing (a modifier alone, a paste, an unknown key).
static func encode(e: InputEventKey, mac := false) -> String:
	if not e.pressed or is_paste(e, mac):
		return ""
	var key := e.keycode if e.keycode != KEY_NONE else e.physical_keycode
	var mods := 1 + (1 if e.shift_pressed else 0) + (2 if e.alt_pressed else 0) + (4 if e.ctrl_pressed else 0)
	if CURSOR.has(key):
		return ESC + ("[" + CURSOR[key] if mods == 1 else "[1;%d%s" % [mods, CURSOR[key]])
	if TILDE.has(key):
		return ESC + ("[%d~" % TILDE[key] if mods == 1 else "[%d;%d~" % [TILDE[key], mods])
	if SS3.has(key):
		return ESC + ("O" + SS3[key] if mods == 1 else "[1;%d%s" % [mods, SS3[key]])
	var alt := ESC if e.alt_pressed else ""
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			# A line feed is Enter to a shell and "new line" to the agents' prompts, which is what Shift+Enter means there.
			return alt + ("\n" if e.shift_pressed and not e.alt_pressed else "\r")
		KEY_TAB:
			return ESC + "[Z" if e.shift_pressed else alt + "\t"
		KEY_BACKTAB:
			return ESC + "[Z"
		KEY_BACKSPACE:
			return alt + (char(0x08) if e.ctrl_pressed else char(0x7F))
		KEY_ESCAPE:
			return alt + ESC
	if e.meta_pressed:
		return ""
	# AltGr and the Mac's Option key compose a character. It arrives as ready text: half of what a shell needs is made like that
	# on most keyboards. On Linux AltGr is no modifier here, on Windows it is Ctrl and Alt.
	if e.unicode >= 0x20 and e.alt_pressed and (e.ctrl_pressed or mac):
		return " " if e.unicode == 0xA0 else char(e.unicode)
	if e.ctrl_pressed:
		if e.unicode >= 0x5B and e.unicode <= 0x5F:
			return alt + char(e.unicode & 0x1F)       # [ \ ] ^ _ wherever they are printed
		if key > 0x7F and e.physical_keycode >= KEY_A and e.physical_keycode <= KEY_Z:
			key = e.physical_keycode      # Ctrl+C is where it is, whatever alphabet the keys have
		if key >= KEY_A and key <= KEY_Z:
			return alt + char(key - KEY_A + 1)
		return alt + char(CTRL[key]) if CTRL.has(key) else ""
	if e.unicode >= 0x20 and e.unicode != 0x7F:
		return alt + char(e.unicode)
	return ""

static func is_paste(e: InputEventKey, mac := false) -> bool:
	var key := e.keycode if e.keycode != KEY_NONE else e.physical_keycode
	if key == KEY_V:
		return e.meta_pressed if mac else e.ctrl_pressed and e.shift_pressed
	return key == KEY_INSERT and e.shift_pressed and not e.ctrl_pressed and not e.alt_pressed

## Clipboard text, safe to type: no control characters that could close the paste or run something.
## bracketed marks it as one paste, so that a shell or an agent does not run it line by line.
static func paste(text: String, bracketed: bool) -> String:
	var clean := ""
	for line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		var kept := ""
		for i in line.length():
			var c := line.unicode_at(i)
			if c == 9 or (c >= 0x20 and c != 0x7F and not (c >= 0x80 and c < 0xA0)):
				kept += line[i]
		clean += kept + "\r"
	clean = clean.trim_suffix("\r")
	return ESC + "[200~" + clean + ESC + "[201~" if bracketed and "\r" in clean else clean
