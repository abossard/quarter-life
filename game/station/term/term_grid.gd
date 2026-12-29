class_name TermGrid
extends RefCounted
## Turns the text of a pane into the two small textures that the CRT shader reads: one texel for each cell
## with glyph and colours, and a thumbnail for the distance. Only lines that changed are parsed again.
## The text is untrusted: every escape that is not a colour is dropped, and every size has a limit.

const MAX_COLS := 400
const MAX_ROWS := 160
const MAX_LINE := 40000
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
	0x2614, 0x2615, 0x2648, 0x2653, 0x267F, 0x267F, 0x2693, 0x2693, 0x26A1, 0x26A1, 0x26AA, 0x26AB, 0x26BD, 0x26BE,
	0x26C4, 0x26C5, 0x26CE, 0x26CE, 0x26D4, 0x26D4, 0x26EA, 0x26EA, 0x26F2, 0x26F3, 0x26F5, 0x26F5, 0x26FA, 0x26FA,
	0x26FD, 0x26FD, 0x2705, 0x2705, 0x270A, 0x270B, 0x2728, 0x2728, 0x274C, 0x274C, 0x274E, 0x274E, 0x2753, 0x2755,
	0x2757, 0x2757, 0x2795, 0x2797, 0x27B0, 0x27B0, 0x27BF, 0x27BF, 0x2B1B, 0x2B1C, 0x2B50, 0x2B50, 0x2B55, 0x2B55,
	0x2E80, 0x303E, 0x3041, 0x33FF, 0x3400, 0x4DBF, 0x4E00, 0x9FFF, 0xA000, 0xA4CF, 0xA960, 0xA97F, 0xAC00, 0xD7A3,
	0xF900, 0xFAFF, 0xFE10, 0xFE19, 0xFE30, 0xFE6F, 0xFF00, 0xFF60, 0xFFE0, 0xFFE6, 0x16FE0, 0x18AFF, 0x1B000, 0x1B2FF,
	0x1F004, 0x1F004, 0x1F0CF, 0x1F0CF, 0x1F18E, 0x1F18E, 0x1F191, 0x1F19A, 0x1F200, 0x1F265, 0x1F300, 0x1F320,
	0x1F32D, 0x1F335, 0x1F337, 0x1F37C, 0x1F37E, 0x1F393, 0x1F3A0, 0x1F3CA, 0x1F3CF, 0x1F3D3, 0x1F3E0, 0x1F3F0,
	0x1F3F4, 0x1F3F4, 0x1F3F8, 0x1F43E, 0x1F440, 0x1F440, 0x1F442, 0x1F4FC, 0x1F4FF, 0x1F53D, 0x1F54B, 0x1F54E,
	0x1F550, 0x1F567, 0x1F57A, 0x1F57A, 0x1F595, 0x1F596, 0x1F5A4, 0x1F5A4, 0x1F5FB, 0x1F64F, 0x1F680, 0x1F6C5,
	0x1F6CC, 0x1F6CC, 0x1F6D0, 0x1F6D2, 0x1F6D5, 0x1F6D7, 0x1F6DC, 0x1F6DF, 0x1F6EB, 0x1F6EC, 0x1F6F4, 0x1F6FC,
	0x1F7E0, 0x1F7EB, 0x1F7F0, 0x1F7F0, 0x1F90C, 0x1F93A, 0x1F93C, 0x1F945, 0x1F947, 0x1F9FF, 0x1FA70, 0x1FAFF,
	0x20000, 0x2FFFD, 0x30000, 0x3FFFD]
## Marks that sit on the character before them.
const JOINS: PackedInt32Array = [
	0x0300, 0x036F, 0x0483, 0x0489, 0x0591, 0x05BD, 0x05BF, 0x05BF, 0x05C1, 0x05C2, 0x05C4, 0x05C5, 0x0610, 0x061A,
	0x064B, 0x065F, 0x0670, 0x0670, 0x06D6, 0x06DC, 0x06DF, 0x06E4, 0x06E7, 0x06E8, 0x06EA, 0x06ED, 0x0730, 0x074A,
	0x0900, 0x0902, 0x093A, 0x093A, 0x093C, 0x093C, 0x0941, 0x0948, 0x094D, 0x094D, 0x0951, 0x0957, 0x0E31, 0x0E31,
	0x0E34, 0x0E3A, 0x0E47, 0x0E4E, 0x135D, 0x135F, 0x1AB0, 0x1AFF, 0x1DC0, 0x1DFF, 0x200B, 0x200F, 0x202A, 0x202E,
	0x2060, 0x2064, 0x20D0, 0x20F0, 0x302A, 0x302D, 0x3099, 0x309A, 0xFE00, 0xFE0F, 0xFE20, 0xFE2F, 0xFEFF, 0xFEFF,
	0x1F3FB, 0x1F3FF, 0xE0000, 0xE01EF]

var cols := 0
var rows := 0
var cells: ImageTexture
var thumb: ImageTexture
var average := Color.BLACK       ## mean colour of everything on the screen
var fg := 0xE2DCD4               ## of cells without a colour, as 0xBBGGRR like the texels
var bg := 0x0C0906
var busy := false                ## a new content is not on the glass yet

var _pending := PackedStringArray()
var _lines := PackedStringArray()
var _starts := PackedInt64Array()
var _ends := PackedInt64Array()
var _front := PackedInt32Array()
var _back := PackedInt32Array()
var _small := PackedInt32Array()
var _row := 0
var _style := PLAIN
var _changed := false
var _generation := -1

## Takes new content. work() then does the parsing, in as many slices as it needs.
func set_content(text: String, new_cols: int, new_rows: int) -> void:
	new_cols = clampi(new_cols, 1, MAX_COLS)
	new_rows = clampi(new_rows, 1, MAX_ROWS)
	GlyphAtlas.ensure()
	if new_cols != cols or new_rows != rows or _generation != GlyphAtlas.generation:
		cols = new_cols
		rows = new_rows
		forget()
	_pending = text.split("\n", true, rows)
	_pending.resize(rows)
	for y in rows:
		if _pending[y].length() > MAX_LINE:
			_pending[y] = _pending[y].left(MAX_LINE)
	_row = 0
	_style = PLAIN
	busy = true

## Makes the next pass parse every line, for example after a change of the default colours.
func forget() -> void:
	_generation = GlyphAtlas.generation
	_lines = PackedStringArray()
	_lines.resize(rows)
	_starts.resize(rows)
	_ends.resize(rows)
	_starts.fill(-1)
	_front.resize(cols * rows)
	_back.resize(cols * rows)
	_small.resize(cols * rows * 2)
	_changed = true

## Parses until `deadline` (Time.get_ticks_usec). True when the textures show the new content.
func work(deadline: int) -> bool:
	if not busy:
		return true
	while _row < rows:
		var line := _pending[_row]
		if _starts[_row] == _style and _lines[_row] == line:
			_style = _ends[_row]
		else:
			_starts[_row] = _style
			_lines[_row] = line
			_parse_line(_row, line)
			_ends[_row] = _style
			_changed = true
			if _generation != GlyphAtlas.generation:
				# The atlas started again under this pane: so does the pane.
				forget()
				_row = 0
				_style = PLAIN
				continue
		_row += 1
		if Time.get_ticks_usec() > deadline:
			break
	if _row < rows:
		return false
	busy = false
	if _changed:
		_changed = false
		_upload()
	return true

func _upload() -> void:
	GlyphAtlas.flush()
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
	else:
		cells = ImageTexture.create_from_image(img)
		thumb = ImageTexture.create_from_image(tiny)

func _parse_line(y: int, line: String) -> void:
	var n := line.length()
	var at := y * cols
	var stop := at + cols
	var x := at
	var i := 0
	var style := _style
	var ink := 0
	var paper := 0
	var flags := 0
	var fresh := true
	var text := ""          # the cluster in the last cells, once it is more than one character
	var base := 0
	var width := 1
	var joined := false
	while i < n:
		var cp := line.unicode_at(i)
		if cp == 27:
			i = _escape(line, i + 1, style)
			style = _style
			fresh = true
			continue
		if x >= stop and cp < 0x300:
			# The row is full: only a later colour still counts.
			i = line.find("\u001b", i)
			if i < 0: break
			continue
		i += 1
		if cp < 32 or (cp >= 127 and cp < 160):
			if cp == 9 and x < stop:
				var to := mini(stop, at + ((x - at) / 8 + 1) * 8)
				while x < to:
					_put(x, 0, _colour(style, false), _colour(style, true), 0)
					x += 1
				base = 0
			continue
		if fresh:
			fresh = false
			ink = _colour(style, false)
			paper = _colour(style, true)
			flags = style >> 50
		var slot := 0
		if cp < 0x300:
			slot = GlyphAtlas.slot(cp, flags & BOLD)
			base = cp
			width = 1
			text = ""
		else:
			var w := width_of(cp)
			var flag := cp >= 0x1F1E6 and cp <= 0x1F1FF
			var pair := flag and base >= 0x1F1E6 and base <= 0x1F1FF and text == ""
			if w == 0 or joined or pair:
				joined = cp == 0x200D
				if base == 0 or x == at or cp == 0x200B or cp == 0xFEFF:
					continue
				text = (char(base) if text == "" else text) + char(cp)
				if text.length() > 32:
					continue
				x -= width
				if (cp == 0xFE0F and base >= 0x203C or pair) and x + 1 < stop:
					width = 2
				x = _put_cluster(x, text, width, ink, paper, flags)
				continue
			if x >= stop:
				i = line.find("\u001b", i)
				if i < 0: break
				continue
			base = cp
			text = ""
			width = w
			if w == 2:
				if x + 1 >= stop:
					width = 1
					_put(x, 0, ink, paper, flags)
					x += 1
				else:
					x = _put_cluster(x, char(cp), 2, ink, paper, flags)
				continue
			slot = GlyphAtlas.slot(cp, flags & BOLD)
		_put(x, slot, ink, paper, flags)
		x += 1
	while x < stop:
		_put(x, 0, fg, bg, 0)
		x += 1

func _put_cluster(x: int, text: String, width: int, ink: int, paper: int, flags: int) -> int:
	var slot := GlyphAtlas.cluster(text, flags & BOLD, width)
	for k in width:
		_put(x + k, slot + k, ink, paper, flags)
	return x + width

func _put(x: int, slot: int, ink: int, paper: int, flags: int) -> void:
	_front[x] = ink | (slot & 255) << 24
	_back[x] = paper | (slot >> 8 | (flags >> 3 & 3) << 4) << 24
	var up: int = GlyphAtlas.top[slot]
	var low: int = GlyphAtlas.bottom[slot]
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
