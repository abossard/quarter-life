class_name TermGrid
extends RefCounted
## Turns the text of a pane into the two small textures that the CRT shader reads: one texel for each cell
## with glyph and colours, and a thumbnail for the distance. Only lines that changed are parsed again.
## The text is untrusted: every escape that is not a colour is dropped, and every size has a limit.

const MAX_COLS := 400
const MAX_ROWS := 160
const MAX_LINE := 40000
const MAX_MARKS := 4             ## for one character, as in the bridge
const MAX_CLUSTER := 10          ## code points, enough for a kiss of two people with skin tones
const STRIDE := 64               ## characters between two looks at the clock
const COOLING := 0.8             ## seconds in which a line that was just written loses two thirds of its glow
const FEW := 5                   ## so many new lines glow as they can; a whole new page is no flash
const FG_NONE := 1 << 24
const BOLD := 1
const DIM := 2
const INVERSE := 4
const UNDER := 8
const STRIKE := 16
const PLAIN := FG_NONE | FG_NONE << 25

## Code points that take two cells, as pairs (first, last).
const WIDE: PackedInt32Array = [
	0x1100, 0x115F, 0x231A, 0x231B, 0x2329, 0x232A, 0x23E9, 0x23EC, 0x23F0, 0x23F0, 0x23F3, 0x23F3, 0x25FD, 0x25FE,
	0x2614, 0x2615, 0x2630, 0x2637, 0x2648, 0x2653, 0x267F, 0x267F, 0x268A, 0x268F, 0x2693, 0x2693, 0x26A1, 0x26A1, 0x26AA, 0x26AB, 0x26BD, 0x26BE,
	0x26C4, 0x26C5, 0x26CE, 0x26CE, 0x26D4, 0x26D4, 0x26EA, 0x26EA, 0x26F2, 0x26F3, 0x26F5, 0x26F5, 0x26FA, 0x26FA,
	0x26FD, 0x26FD, 0x2705, 0x2705, 0x270A, 0x270B, 0x2728, 0x2728, 0x274C, 0x274C, 0x274E, 0x274E, 0x2753, 0x2755,
	0x2757, 0x2757, 0x2795, 0x2797, 0x27B0, 0x27B0, 0x27BF, 0x27BF, 0x2B1B, 0x2B1C, 0x2B50, 0x2B50, 0x2B55, 0x2B55,
	0x2E80, 0x303E, 0x3041, 0x3247, 0x3250, 0xA4CF, 0xA960, 0xA97F, 0xAC00, 0xD7A3,
	0xF900, 0xFAFF, 0xFE10, 0xFE19, 0xFE30, 0xFE6F, 0xFF00, 0xFF60, 0xFFE0, 0xFFE6, 0x16FE0, 0x18DFF, 0x1AFF0, 0x1AFFE, 0x1B000, 0x1B2FF, 0x1D300, 0x1D376,
	0x1F004, 0x1F004, 0x1F0CF, 0x1F0CF, 0x1F18E, 0x1F18E, 0x1F191, 0x1F19A, 0x1F1E6, 0x1F1FF, 0x1F200, 0x1F265, 0x1F300, 0x1F320,
	0x1F32D, 0x1F335, 0x1F337, 0x1F37C, 0x1F37E, 0x1F393, 0x1F3A0, 0x1F3CA, 0x1F3CF, 0x1F3D3, 0x1F3E0, 0x1F3F0,
	0x1F3F4, 0x1F3F4, 0x1F3F8, 0x1F43E, 0x1F440, 0x1F440, 0x1F442, 0x1F4FC, 0x1F4FF, 0x1F53D, 0x1F54B, 0x1F54E,
	0x1F550, 0x1F567, 0x1F57A, 0x1F57A, 0x1F595, 0x1F596, 0x1F5A4, 0x1F5A4, 0x1F5FB, 0x1F64F, 0x1F680, 0x1F6C5,
	0x1F6CC, 0x1F6CC, 0x1F6D0, 0x1F6D2, 0x1F6D5, 0x1F6D7, 0x1F6DC, 0x1F6DF, 0x1F6EB, 0x1F6EC, 0x1F6F4, 0x1F6FC,
	0x1F7E0, 0x1F7EB, 0x1F7F0, 0x1F7F0, 0x1F90C, 0x1F93A, 0x1F93C, 0x1F945, 0x1F947, 0x1F9FF, 0x1FA70, 0x1FAFF,
	0x20000, 0x2FFFD, 0x30000, 0x3FFFD]
## What sits on the character before it: marks, vowel signs, joiners. Asked of TUIOS 0.13.3, one by one.
const JOINS: PackedInt32Array = [
	0x0300, 0x036F, 0x0483, 0x0489, 0x0591, 0x05BD, 0x05BF, 0x05BF, 0x05C1, 0x05C2, 0x05C4, 0x05C5, 0x05C7, 0x05C7, 0x0600, 0x0605, 0x0610, 0x061A,
	0x061C, 0x061C, 0x064B, 0x065F, 0x0670, 0x0670, 0x06D6, 0x06DD, 0x06DF, 0x06E4, 0x06E7, 0x06E8, 0x06EA, 0x06ED, 0x070F, 0x070F, 0x0711, 0x0711,
	0x0730, 0x074A, 0x07A6, 0x07B0, 0x07EB, 0x07F3, 0x07FD, 0x07FD, 0x0816, 0x0819, 0x081B, 0x0823, 0x0825, 0x0827, 0x0829, 0x082D, 0x0859, 0x085B,
	0x0890, 0x089F, 0x08CA, 0x0903, 0x093A, 0x093C, 0x093E, 0x094F, 0x0951, 0x0957, 0x0962, 0x0963, 0x0981, 0x0983, 0x09BC, 0x09BC, 0x09BE, 0x09CD,
	0x09D7, 0x09D7, 0x09E2, 0x09E3, 0x09FE, 0x0A03, 0x0A3C, 0x0A51, 0x0A70, 0x0A71, 0x0A75, 0x0A75, 0x0A81, 0x0A83, 0x0ABC, 0x0ABC, 0x0ABE, 0x0ACD,
	0x0AE2, 0x0AE3, 0x0AFA, 0x0B03, 0x0B3C, 0x0B3C, 0x0B3E, 0x0B57, 0x0B62, 0x0B63, 0x0B82, 0x0B82, 0x0BBE, 0x0BCD, 0x0BD7, 0x0BD7, 0x0C00, 0x0C04,
	0x0C3C, 0x0C3C, 0x0C3E, 0x0C56, 0x0C62, 0x0C63, 0x0C81, 0x0C83, 0x0CBC, 0x0CBC, 0x0CBE, 0x0CD6, 0x0CE2, 0x0CE3, 0x0CF3, 0x0D03, 0x0D3B, 0x0D3C,
	0x0D3E, 0x0D4D, 0x0D57, 0x0D57, 0x0D62, 0x0D63, 0x0D81, 0x0D83, 0x0DCA, 0x0DDF, 0x0DF2, 0x0DF3, 0x0E31, 0x0E31, 0x0E33, 0x0E3A, 0x0E47, 0x0E4E,
	0x0EB1, 0x0EB1, 0x0EB3, 0x0EBC, 0x0EC8, 0x0ECE, 0x0F18, 0x0F19, 0x0F35, 0x0F35, 0x0F37, 0x0F37, 0x0F39, 0x0F39, 0x0F3E, 0x0F3F, 0x0F71, 0x0F84,
	0x0F86, 0x0F87, 0x0F8D, 0x0FBC, 0x0FC6, 0x0FC6, 0x102D, 0x1037, 0x1039, 0x103E, 0x1056, 0x1059, 0x105E, 0x1060, 0x1071, 0x1074, 0x1082, 0x1082,
	0x1084, 0x1086, 0x108D, 0x108D, 0x109D, 0x109D, 0x135D, 0x135F, 0x1712, 0x1715, 0x1732, 0x1734, 0x1752, 0x1753, 0x1772, 0x1773, 0x17B4, 0x17D3,
	0x17DD, 0x17DD, 0x180B, 0x180F, 0x1885, 0x1886, 0x18A9, 0x18A9, 0x1920, 0x193B, 0x1A17, 0x1A1B, 0x1A55, 0x1A60, 0x1A62, 0x1A62, 0x1A65, 0x1A7F,
	0x1AB0, 0x1B04, 0x1B34, 0x1B44, 0x1B6B, 0x1B73, 0x1B80, 0x1B82, 0x1BA1, 0x1BAD, 0x1BE6, 0x1BF3, 0x1C24, 0x1C37, 0x1CD0, 0x1CD2, 0x1CD4, 0x1CE8,
	0x1CED, 0x1CED, 0x1CF4, 0x1CF4, 0x1CF7, 0x1CF9, 0x1DC0, 0x1DFF, 0x200B, 0x200F, 0x2028, 0x202E, 0x2060, 0x206F, 0x20D0, 0x20F0, 0x2CEF, 0x2CF1,
	0x2D7F, 0x2D7F, 0x2DE0, 0x2DFF, 0x302A, 0x302F, 0x3099, 0x309A, 0xA66F, 0xA672, 0xA674, 0xA67D, 0xA69E, 0xA69F, 0xA6F0, 0xA6F1, 0xA802, 0xA802,
	0xA806, 0xA806, 0xA80B, 0xA80B, 0xA823, 0xA827, 0xA82C, 0xA82C, 0xA880, 0xA881, 0xA8B4, 0xA8C5, 0xA8E0, 0xA8F1, 0xA8FF, 0xA8FF, 0xA926, 0xA92D,
	0xA947, 0xA953, 0xA980, 0xA983, 0xA9B3, 0xA9C0, 0xA9E5, 0xA9E5, 0xAA29, 0xAA36, 0xAA43, 0xAA43, 0xAA4C, 0xAA4D, 0xAA7C, 0xAA7C, 0xAAB0, 0xAAB0,
	0xAAB2, 0xAAB4, 0xAAB7, 0xAAB8, 0xAABE, 0xAABF, 0xAAC1, 0xAAC1, 0xAAEB, 0xAAEF, 0xAAF5, 0xAAF6, 0xABE3, 0xABEA, 0xABEC, 0xABED, 0xFB1E, 0xFB1E,
	0xFE00, 0xFE0F, 0xFE20, 0xFE2F, 0xFEFF, 0xFEFF, 0xFF9E, 0xFF9F, 0xFFF9, 0xFFFB, 0x101FD, 0x101FD, 0x102E0, 0x102E0, 0x10376, 0x1037A, 0x10A01,
	0x10A0F, 0x10A38, 0x10A3F, 0x10AE5, 0x10AE6, 0x10D24, 0x10D27, 0x10EAB, 0x10EAC, 0x10EFD, 0x10EFF, 0x10F46, 0x10F50, 0x10F82, 0x10F85, 0x11000,
	0x11002, 0x11038, 0x11046, 0x11070, 0x11070, 0x11073, 0x11074, 0x1107F, 0x11082, 0x110B0, 0x110BA, 0x110BD, 0x110BD, 0x110C2, 0x110CD, 0x11100,
	0x11102, 0x11127, 0x11134, 0x11145, 0x11146, 0x11173, 0x11173, 0x11180, 0x11182, 0x111B3, 0x111C0, 0x111C9, 0x111CC, 0x111CE, 0x111CF, 0x1122C,
	0x11237, 0x1123E, 0x1123E, 0x11241, 0x11241, 0x112DF, 0x112EA, 0x11300, 0x11303, 0x1133B, 0x1133C, 0x1133E, 0x1134D, 0x11357, 0x11357, 0x11362,
	0x11374, 0x11435, 0x11446, 0x1145E, 0x1145E, 0x114B0, 0x114C3, 0x115AF, 0x115C0, 0x115DC, 0x115DD, 0x11630, 0x11640, 0x116AB, 0x116B7, 0x1171D,
	0x1171F, 0x11722, 0x1172B, 0x1182C, 0x1183A, 0x11930, 0x1193E, 0x11940, 0x11940, 0x11942, 0x11943, 0x119D1, 0x119E0, 0x119E4, 0x119E4, 0x11A01,
	0x11A0A, 0x11A33, 0x11A39, 0x11A3B, 0x11A3E, 0x11A47, 0x11A47, 0x11A51, 0x11A5B, 0x11A8A, 0x11A99, 0x11C2F, 0x11C3F, 0x11C92, 0x11CB6, 0x11D31,
	0x11D45, 0x11D47, 0x11D47, 0x11D8A, 0x11D97, 0x11EF3, 0x11EF6, 0x11F00, 0x11F01, 0x11F03, 0x11F03, 0x11F34, 0x11F42, 0x13430, 0x13440, 0x13447,
	0x13455, 0x16AF0, 0x16AF4, 0x16B30, 0x16B36, 0x16F4F, 0x16F4F, 0x16F51, 0x16F92, 0x16FE4, 0x16FF1, 0x1BC9D, 0x1BC9E, 0x1BCA0, 0x1CF46, 0x1D165,
	0x1D169, 0x1D16D, 0x1D182, 0x1D185, 0x1D18B, 0x1D1AA, 0x1D1AD, 0x1D242, 0x1D244, 0x1DA00, 0x1DA36, 0x1DA3B, 0x1DA6C, 0x1DA75, 0x1DA75, 0x1DA84,
	0x1DA84, 0x1DA9B, 0x1DAAF, 0x1E000, 0x1E02A, 0x1E08F, 0x1E08F, 0x1E130, 0x1E136, 0x1E2AE, 0x1E2AE, 0x1E2EC, 0x1E2EF, 0x1E4EC, 0x1E4EF, 0x1E8D0,
	0x1E8D6, 0x1E944, 0x1E94A, 0x1F3FB, 0x1F3FF, 0xE0000, 0xE01EF]

## Between two of these consonants a sign out of LINKS makes them one character. Asked of TUIOS 0.13.3 as well.
const LINKS: PackedInt32Array = [0x094D, 0x09CD, 0x0ACD, 0x0B4D, 0x0C4D, 0x0D4D, 0x1039, 0x17D2, 0x1A60, 0x1B44, 0x1BAB, 0xA9C0, 0xAAF6,
	0x10A3F, 0x11133, 0x1193E, 0x11A47, 0x11A99, 0x11F42]
const CONSONANTS: PackedInt32Array = [
	0x0915, 0x0915, 0x0915, 0x0939, 0x0958, 0x095F, 0x0978, 0x097F, 0x0995, 0x09A8, 0x09AA, 0x09B0, 0x09B2, 0x09B2, 0x09B6, 0x09B9, 0x09DC, 0x09DD,
	0x09DF, 0x09DF, 0x09F0, 0x09F1, 0x0A95, 0x0AA8, 0x0AAA, 0x0AB0, 0x0AB2, 0x0AB3, 0x0AB5, 0x0AB9, 0x0AF9, 0x0AF9, 0x0B15, 0x0B28, 0x0B2A, 0x0B30,
	0x0B32, 0x0B33, 0x0B35, 0x0B39, 0x0B5C, 0x0B5D, 0x0B5F, 0x0B5F, 0x0B71, 0x0B71, 0x0C15, 0x0C28, 0x0C2A, 0x0C39, 0x0C58, 0x0C5A, 0x0D15, 0x0D3A,
	0x1000, 0x102A, 0x103F, 0x103F, 0x1050, 0x1055, 0x105A, 0x105D, 0x1061, 0x1061, 0x1065, 0x1066, 0x106E, 0x1070, 0x1075, 0x1081, 0x108E, 0x108E,
	0x1780, 0x17B3, 0x1A20, 0x1A54, 0x1B0B, 0x1B0C, 0x1B13, 0x1B33, 0x1B45, 0x1B4C, 0x1B83, 0x1BA0, 0x1BAE, 0x1BAF, 0x1BBB, 0x1BBD, 0xA989, 0xA98B,
	0xA98F, 0xA9B2, 0xA9E0, 0xA9E4, 0xA9E7, 0xA9EF, 0xA9FA, 0xA9FE, 0xAA60, 0xAA6F, 0xAA71, 0xAA73, 0xAA7A, 0xAA7A, 0xAA7E, 0xAA7F, 0xAAE0, 0xAAEA,
	0xABC0, 0xABDA, 0x10A00, 0x10A00, 0x10A10, 0x10A13, 0x10A15, 0x10A17, 0x10A19, 0x10A35, 0x11103, 0x11126, 0x11144, 0x11144, 0x11147, 0x11147,
	0x11900, 0x11906, 0x11909, 0x11909, 0x1190C, 0x11913, 0x11915, 0x11916, 0x11918, 0x1192F, 0x11A00, 0x11A00, 0x11A0B, 0x11A32, 0x11A50, 0x11A50,
	0x11A5C, 0x11A83, 0x11F04, 0x11F10, 0x11F12, 0x11F33]

var cols := 0
var rows := 0
var cells: ImageTexture
var thumb: ImageTexture
var warm: ImageTexture           ## one texel for each row: how much of the glow of a new line it had left when this picture was made
var average := Color.BLACK       ## mean colour of everything on the screen
var fg := 0xE2DCD4               ## of cells without a colour, as 0xBBGGRR like the texels
var bg := 0x0C0906
var busy := false                ## a new content is not on the glass yet
var lacks := false               ## boxes stand for glyphs that found no slot, see again()

var _text := ""
var _size := Vector2i.ZERO
var _pending := PackedStringArray()
var _lines := PackedStringArray()
var _starts := PackedInt64Array()
var _ends := PackedInt64Array()
var _front := PackedInt32Array()
var _back := PackedInt32Array()
var _small := PackedInt32Array()
var _slots: Array[PackedInt32Array] = []   ## for each row the slots that its cells keep, without the alphabet
var _gone := PackedInt32Array()             ## slots that only the picture on the glass still shows
var _warm_at := -INF             ## when `warm` was made
var _born := PackedFloat64Array()           ## for each row when its text came, as Store.played
var _lines_before := PackedStringArray()
var _born_before := PackedFloat64Array()
var _now := 0.0
var _new_page := true            ## nothing was on the glass before
var _row := -1                   ## what is being parsed: -1 before the text is cut into lines
var _at := -1                    ## the place in that row's text and its cell; -1 before the row
var _cell := 0
var _style := PLAIN
var _changed := false
var _boxed := false              ## a glyph of this row found no slot
var _again := false

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for slots in _slots:
			GlyphAtlas.give_back(slots)
		GlyphAtlas.give_back(_gone)

## Takes new content. work() then does the parsing, in as many slices as it needs.
func set_content(text: String, new_cols: int, new_rows: int) -> void:
	GlyphAtlas.ensure()
	_text = text
	_size = Vector2i(clampi(new_cols, 1, MAX_COLS), clampi(new_rows, 1, MAX_ROWS))
	_row = -1
	_again = false
	busy = true

## Parses once more the lines with a box, for the time when others need fewer slots. A pane that stands still would keep
## its boxes for good.
func again() -> void:
	_again = true
	_row = 0
	_at = -1
	_style = PLAIN
	busy = true

func _begin() -> void:
	if _size != Vector2i(cols, rows):
		cols = _size.x
		rows = _size.y
		forget()
	_pending = _text.split("\n", true, rows)
	_text = ""
	_pending.resize(rows)
	for y in rows:
		if _pending[y].length() > MAX_LINE:
			_pending[y] = _pending[y].left(MAX_LINE)
	_lines_before = _lines.duplicate()
	_born_before = _born.duplicate()
	_now = Store.played
	_row = 0
	_at = -1
	_style = PLAIN

## Makes the next pass parse every line, for example after a change of the default colours.
func forget() -> void:
	for slots in _slots:
		_gone.append_array(slots)
	_slots.clear()
	_slots.resize(rows)
	_lines = PackedStringArray()
	_lines.resize(rows)
	_starts.resize(rows)
	_ends.resize(rows)
	_starts.fill(-1)
	_born.resize(rows)
	_born.fill(-INF)
	_new_page = true
	_front.resize(cols * rows)
	_back.resize(cols * rows)
	_small.resize(cols * rows * 2)
	_changed = true

## Parses until `deadline` (Time.get_ticks_usec). True when the textures show the new content.
## No text takes longer than that: the clock is looked at after every glyph that is new, and every few characters.
func work(deadline: int) -> bool:
	if not busy:
		return true
	if _row < 0:
		_begin()
	while _row < rows:
		var line := _pending[_row]
		if _at < 0:
			if _starts[_row] == _style and _lines[_row] == line:
				_style = _ends[_row]
				_row += 1
				continue
			_gone.append_array(_slots[_row])
			_slots[_row] = PackedInt32Array()
			_starts[_row] = -1
			if _lines[_row] != line:
				# A line that only moved is as old as before, so a page that scrolls does not light up.
				var was := _lines_before.find(line)
				_born[_row] = -INF if _new_page else _born_before[was] if was >= 0 else _now
				_lines[_row] = line
			_ends[_row] = _style    # where it began, until it is done
			_at = 0
			_cell = _row * cols
			_changed = true
			_boxed = false
		if not _parse_line(line, deadline):
			return false
		_starts[_row] = _ends[_row] if not _boxed else -1
		_ends[_row] = _style
		_at = -1
		_row += 1
		if Time.get_ticks_usec() > deadline:
			return false
	if _changed:
		if not GlyphAtlas.flush(deadline):
			return false
		_changed = false
		_upload()
		GlyphAtlas.give_back(_gone)
		_gone.clear()
	busy = false
	_new_page = false
	lacks = _starts.has(-1)
	return true

func _upload() -> void:
	var bytes := _front.to_byte_array()
	bytes.append_array(_back.to_byte_array())
	var img := Image.create_from_data(cols, rows * 2, false, Image.FORMAT_RGBA8, bytes)
	var tiny := Image.create_from_data(cols, rows * 2, false, Image.FORMAT_RGBA8, _small.to_byte_array())
	tiny.generate_mipmaps()
	var all := tiny.get_data()
	var last := all.size() - 4
	average = Color8(all[last], all[last + 1], all[last + 2])
	if cells != null and cells.get_size() == Vector2(cols, rows * 2):
		cells.update(img)
		thumb.update(tiny)
		warm.update(_glow())
	else:
		cells = ImageTexture.create_from_image(img)
		thumb = ImageTexture.create_from_image(tiny)
		warm = ImageTexture.create_from_image(_glow())

## What is left by now of the glow that `warm` holds.
func glow_left() -> float:
	return exp((_warm_at - Store.played) / COOLING)

func _glow() -> Image:
	_warm_at = Store.played
	var fresh := _born.count(_now)
	var late := COOLING * log(minf(1.0, float(FEW) / maxi(fresh, 1)))
	var bytes := PackedByteArray()
	bytes.resize(rows)
	for y in rows:
		if _born[y] == _now:
			_born[y] += late
		bytes[y] = int(255.0 * exp((_born[y] - _warm_at) / COOLING))
	return Image.create_from_data(1, rows, false, Image.FORMAT_R8, bytes)

## Goes on with the row at _at and _cell. False when the time was up before its end.
func _parse_line(line: String, deadline: int) -> bool:
	var n := line.length()
	var at := _row * cols
	var stop := at + cols
	var x := _cell
	var i := _at
	var style := _style
	var ink := 0
	var paper := 0
	var flags := 0
	var fresh := true
	var made := GlyphAtlas.made
	var look := i + STRIDE
	while i < n:
		if i >= look or made != GlyphAtlas.made:
			made = GlyphAtlas.made
			look = i + STRIDE
			if Time.get_ticks_usec() > deadline:
				_at = i
				_cell = x
				return false
		var cp := line.unicode_at(i)
		if cp == 27:
			i = _escape(line, i + 1, style)
			style = _style
			fresh = true
			continue
		if x >= stop:
			# The row is full: only a later colour still counts.
			i = line.find("\u001b", i)
			if i < 0: break
			continue
		i += 1
		if cp < 32 or (cp >= 127 and cp < 160):
			if cp == 9:
				var to := mini(stop, at + ((x - at) / 8 + 1) * 8)
				while x < to:
					_put(x, 0, _colour(style, false), _colour(style, true), 0)
					x += 1
			continue
		if fresh:
			fresh = false
			ink = _colour(style, false)
			paper = _colour(style, true)
			flags = style >> 50
		if cp < 127 and (i >= n or line.unicode_at(i) < 0x300):
			_put(x, cp - 32 + (GlyphAtlas.LETTERS if flags & BOLD else 0), ink, paper, flags)
			x += 1
			continue
		var width := 1
		if cp >= 0x300:
			width = width_of(cp)
			if width == 0:
				continue            # a mark with nothing before it, or one too many
		if i < n and line.unicode_at(i) >= 0x300:
			var end := _cluster_end(line, i, cp)
			if end > i:
				var text := line.substr(i - 1, end - i + 1)
				i = end
				if text.contains("\ufe0f"):
					width = 2
				x = _put_cluster(x, text, mini(width, stop - x), ink, paper, flags)
				continue
		if width == 2:
			if x + 1 >= stop:
				_put(x, 0, ink, paper, flags)
				x += 1
			else:
				x = _put_cluster(x, char(cp), 2, ink, paper, flags)
			continue
		_put(x, _slot_of("", cp, flags & BOLD, 1), ink, paper, flags)
		x += 1
	while x < stop:
		_put(x, 0, fg, bg, 0)
		x += 1
	return true

## Where the character ends that `base` begins, when the next one is at `i`. What is too much for a character is left
## behind, and then has nothing to stand on.
static func _cluster_end(line: String, i: int, base: int) -> int:
	var end := mini(line.length(), i + MAX_CLUSTER - 1)
	var marks := 0
	var joined := false
	var linked := false
	while i < end:
		var cp := line.unicode_at(i)
		if cp == 0x200D or (cp >= 0xE0020 and cp <= 0xE007F):
			joined = cp == 0x200D
		elif cp >= 0x300 and width_of(cp) == 0:
			marks += 1
			if marks > MAX_MARKS or cp == 0x200B or cp == 0xFEFF:
				break
			joined = false
			linked = cp != 0x200C and (linked or LINKS.has(cp))
		elif joined and _is_picture(cp):
			marks = 0
			joined = false
		elif linked and _within(CONSONANTS, cp) and _within(CONSONANTS, base):
			marks = 0
			linked = false
		elif _is_flag(base) and _is_flag(cp):
			return i + 1
		elif cp >= 0x1160 and cp <= 0x11FF and (base >= 0x1100 and base <= 0x115F or base >= 0xAC00 and base <= 0xD7A3):
			joined = false          # file names of a Mac spell Korean letter by letter
		else:
			break
		i += 1
	return i

static func _is_flag(cp: int) -> bool:
	return cp >= 0x1F1E6 and cp <= 0x1F1FF

static func _is_picture(cp: int) -> bool:
	return cp >= 0x1F000 or (cp >= 0x2190 and cp <= 0x2BFF)

## Slots for the character cp, or for a cluster when cp is 0, and a hold on them for this row. When the atlas is full, the last picture of this pane gives up its own.
func _slot_of(text: String, cp: int, bold: bool, width: int) -> int:
	var both := GlyphAtlas.slot(cp, bold) if cp else GlyphAtlas.cluster(text, bold, width)
	if both == GlyphAtlas.FULL and not _gone.is_empty() and not _again:
		GlyphAtlas.give_back(_gone)
		_gone.clear()
		both = GlyphAtlas.slot(cp, bold) if cp else GlyphAtlas.cluster(text, bold, width)
	if both == GlyphAtlas.FULL:
		_boxed = true
		both = GlyphAtlas.box if width == 1 else GlyphAtlas.box + 1 | (GlyphAtlas.box + 2) << 16
	for k in width:
		var s := both >> 16 * k & 0xFFFF
		if s >= GlyphAtlas.kept:
			GlyphAtlas.refs[s] += 1
			_slots[_row].append(s)
	return both

func _put_cluster(x: int, text: String, width: int, ink: int, paper: int, flags: int) -> int:
	var both := _slot_of(text, 0, flags & BOLD, width)
	for k in width:
		_put(x + k, both >> 16 * k & 0xFFFF, ink, paper, flags)
	return x + width

func _put(x: int, slot: int, ink: int, paper: int, flags: int) -> void:
	_front[x] = ink | (slot & 255) << 24
	_back[x] = paper | (slot >> 8 | (flags >> 3 & 3) << 5) << 24
	var up: int = GlyphAtlas.top[slot]
	var low: int = GlyphAtlas.bottom[slot]
	if (ink & 0xFF00) < (paper & 0xFF00):
		# Dark letters take less light from a bright page than bright ones give to a dark one.
		up = up * up >> 9
		low = low * low >> 9
	var row := x / cols
	var k := x + row * cols
	# Red and blue are mixed in one go, green in another.
	_small[k] = (((ink & 0xFF00FF) * up + (paper & 0xFF00FF) * (256 - up)) >> 8 & 0xFF00FF) | (((ink & 0xFF00) * up + (paper & 0xFF00) * (256 - up)) >> 8 & 0xFF00) | 0xFF000000
	_small[k + cols] = (((ink & 0xFF00FF) * low + (paper & 0xFF00FF) * (256 - low)) >> 8 & 0xFF00FF) | (((ink & 0xFF00) * low + (paper & 0xFF00) * (256 - low)) >> 8 & 0xFF00) | 0xFF000000

## A style is one int: 25 bits of foreground (bit 24: default), 25 bits of background, flags.
func _colour(style: int, back: bool) -> int:
	var flags := style >> 50
	var f := style & 0x1FFFFFF
	var b := style >> 25 & 0x1FFFFFF
	f = fg if f & FG_NONE else f
	b = bg if b & FG_NONE else b
	if flags & INVERSE:
		var swap := f
		f = b
		b = swap
	if back:
		return b
	if flags & DIM:
		f = ((f & 0xFEFEFE) >> 1) + ((b & 0xFEFEFE) >> 1)
	return f

## Reads the escape that starts at `i` (after ESC), changes _style when it is a colour, and returns where the text goes on.
func _escape(line: String, i: int, style: int) -> int:
	_style = style
	var n := line.length()
	if i >= n:
		return n
	var kind := line.unicode_at(i)
	if kind == 0x5B:                              # CSI
		var from := i + 1
		var j := from
		while j < n:
			var c := line.unicode_at(j)
			if c >= 0x40 and c <= 0x7E:
				if c == 0x6D and j - from < 256:
					_sgr(line.substr(from, j - from))
				return j + 1
			if c < 0x20 or c > 0x7E:
				return j                              # broken off: what follows is text
			j += 1
		return n
	if kind == 0x5D or kind == 0x50 or kind == 0x58 or kind == 0x5E or kind == 0x5F:   # OSC, DCS and other strings
		var bell := line.find("\u0007", i)
		var st := line.find("\u001b\\", i)
		if bell >= 0 and (st < 0 or bell < st):
			return bell + 1
		return st + 2 if st >= 0 else n
	if kind >= 0x20 and kind <= 0x2F:
		return mini(i + 2, n)
	return i + 1 if kind >= 0x30 and kind <= 0x7E else i

func _sgr(params: String) -> void:
	var f := _style & 0x1FFFFFF
	var b := _style >> 25 & 0x1FFFFFF
	var flags := _style >> 50
	var p := params.replace(":", ";").split(";")
	var i := 0
	while i < p.size():
		var code := _number(p[i])
		i += 1
		match code:
			0:
				f = FG_NONE
				b = FG_NONE
				flags = 0
			1: flags |= BOLD
			2: flags |= DIM
			4: flags |= UNDER
			7: flags |= INVERSE
			9: flags |= STRIKE
			22: flags &= ~(BOLD | DIM)
			24: flags &= ~UNDER
			27: flags &= ~INVERSE
			29: flags &= ~STRIKE
			39: f = FG_NONE
			49: b = FG_NONE
			38, 48:
				if i >= p.size():
					break
				var c := -1
				if p[i] == "2" and i + 3 < p.size():
					c = clampi(_number(p[i + 1]), 0, 255) | clampi(_number(p[i + 2]), 0, 255) << 8 | clampi(_number(p[i + 3]), 0, 255) << 16
					i += 4
				elif p[i] == "5" and i + 1 < p.size():
					c = _indexed(clampi(_number(p[i + 1]), 0, 255))
					i += 2
				else:
					break
				if code == 38: f = c
				else: b = c
			_:
				if code >= 30 and code <= 37: f = _indexed(code - 30)
				elif code >= 40 and code <= 47: b = _indexed(code - 40)
				elif code >= 90 and code <= 97: f = _indexed(code - 82)
				elif code >= 100 and code <= 107: b = _indexed(code - 92)
	_style = f | b << 25 | flags << 50

static func _number(text: String) -> int:
	if text == "":
		return 0
	return text.to_int() if text.length() < 6 and text.is_valid_int() else -1

const ANSI: PackedInt32Array = [0x2E2A26, 0x5C60E0, 0x65C06A, 0x4FB8E6, 0xE8945A, 0xC678C6, 0xC8B450, 0xD0D0D0, 0x6E665E, 0x7A80FF, 0x8CE090, 0x80D8FF, 0xFFB484, 0xE89CE8, 0xE6D87A, 0xFFFFFF]

static func _indexed(n: int) -> int:
	if n < 16:
		return ANSI[n]
	if n >= 232:
		return (8 + (n - 232) * 10) * 0x010101
	var c := n - 16
	var level := func(v: int) -> int: return 0 if v == 0 else 55 + v * 40
	return level.call(c / 36) | level.call(c / 6 % 6) << 8 | level.call(c % 6) << 16

static func width_of(cp: int) -> int:
	if cp < 0x300:
		return 1
	if _within(JOINS, cp):
		return 0
	return 2 if cp >= 0x1100 and _within(WIDE, cp) else 1

static func _within(table: PackedInt32Array, cp: int) -> bool:
	# Every pair is (first, last): an odd place, or an exact hit, is inside.
	var i := table.bsearch(cp)
	return i < table.size() and (table[i] == cp or i % 2 == 1)
