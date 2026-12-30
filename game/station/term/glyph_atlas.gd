class_name GlyphAtlas
extends RefCounted
## All glyphs that any pane shows, each in a slot of one texture array that every CRT shares.
## A glyph keeps its slot for as long as a pane shows it. After that it stays until somebody needs the slot, so that a
## full atlas never takes a letter away from a pane that stands still. When all slots are in use, new glyphs are a box.
## Letters come from JetBrains Mono (then system fonts). Lines, blocks and the marks that coding agents
## draw all day are made here, so that they join at the cell edges and look the same on every machine.

const FONT_SIZE := 45
const CELL := Vector2i(27, 59)       ## pixels of a cell inside its slot; the rest of the slot repeats its edge
const SLOT := Vector2i(32, 64)
const LAYER := 512                   ## pixels
const PER_ROW := 16
const PER_LAYER := 128
const LAYERS := 64
const CAPACITY := PER_LAYER * LAYERS ## a wide character takes two; the shader has 13 bits for it
const FULL := -1
const LETTERS := 95                  ## from the space to the tilde: the first slots, and the same bold after them
const BASELINE := 46
const PAD := Vector2i(2, 2)
const BOLD := 1 << 24

## Arms of U+2500..257F as left, up, right, down. 1 light, 2 heavy, 3 double.
const BOX := "10102020010102020000000000000000000000000000000000110021001200221001200110022002011001200210022011002100120022000111012102110112021202210122022211012101120111021202220121022202101120111021202110122012102220221110211011202120121022101220222011112111112121211211111212122211122121121122222121222212122222220000000000000000303003030031001300333001100330030130031003303100130033000131031303333101130333033031101330333130131033303131131333330000000000000000000000000000100001000010000120000200002000021020010220100201"

static var texture: Texture2DArray
static var made := 0                 ## glyphs drawn so far. Each costs time, so whoever asks for many looks at the clock
static var kept := 0                 ## slots below this hold the alphabet and the box, and are never given away
static var refs := PackedInt32Array()    ## how many cells show each slot
static var box := 0                  ## what stands for a glyph that no font has: one cell, then the two halves of a wide one
static var top := PackedInt32Array()     ## light of the ink in the upper half of each slot, 0..256, in the curve of a screen, for thumbnails
static var bottom := PackedInt32Array()

static var _layers: Array[Image] = []
static var _dirty: Array[bool] = []
static var _map := {}                ## glyph -> its slot, or both of them, 16 bits each
static var _glyphs := []             ## slot -> glyph, or null
static var _nowhere := {}            ## glyphs that no font has
static var _next := 0
static var _hand := 0                ## where the search for a slot goes on
static var _full := false            ## the last search found nothing, and nobody gave a slot back since
static var _neighbour := {}          ## block of 256 characters -> the font that the system named for one of them
static var _regular: FontFile
static var _bold: FontFile
static var _pages := {}

static func ensure() -> void:
	if _regular != null:
		return
	LentLetters.lend()
	_regular = load("res://assets/fonts/JetBrainsMonoNerdFontMono-Regular.ttf")
	_bold = load("res://assets/fonts/JetBrainsMonoNerdFontMono-Bold.ttf")
	for i in LAYERS:
		_layers.append(Image.create_empty(LAYER, LAYER, true, Image.FORMAT_L8))
	_dirty.resize(LAYERS)
	texture = Texture2DArray.new()
	texture.create_from_images(_layers)
	_start()

static func _start() -> void:
	top.resize(CAPACITY)
	bottom.resize(CAPACITY)
	refs.resize(CAPACITY)
	_glyphs.resize(CAPACITY)
	var ts := TextServerManager.get_primary_interface()
	for f: FontFile in [_regular, _bold]:
		ts.font_render_range(f.get_rids()[0], Vector2i(FONT_SIZE, 0), 32, 126)
	for bold: bool in [false, true]:
		for cp in range(32, 32 + LETTERS):
			slot(cp, bold)
	_pages.clear()
	box = _next
	for cells: int in [1, 2]:
		var img := _unknown(Vector2i(CELL.x * cells, CELL.y))
		for i in cells:
			_draw(img.get_region(Rect2i(i * CELL.x, 0, CELL.x, CELL.y)), _take())
	kept = _next
	flush()

## Slot of a character one cell wide, or FULL.
static func slot(cp: int, bold: bool) -> int:
	var key := cp | (BOLD if bold else 0)
	var at: Variant = _map.get(key)
	if at != null:
		return at
	if _nowhere.has(key):
		return box
	if _full:
		return FULL
	made += 1
	var img := _drawn(cp, bold)
	if img == null:
		img = _typeset(char(cp), bold, 1)
	return _store(key, img, 1)

## Slots of the cells of a cluster, 16 bits for each: a wide character, or a base with combining marks. Or FULL.
static func cluster(text: String, bold: bool, cells: int) -> int:
	var key := text + ("b" if bold else "r") + str(cells)
	var at: Variant = _map.get(key)
	if at != null:
		return at
	if _nowhere.has(key):
		return box if cells == 1 else box + 1 | (box + 2) << 16
	if _full:
		return FULL
	made += 1
	return _store(key, _typeset(text, bold, cells), cells)

## Uploads what was added since the last call, a layer at a time. False when the time was up before the end.
static func flush(deadline := 0) -> bool:
	for i in LAYERS:
		if _dirty[i]:
			_dirty[i] = false
			_layers[i].generate_mipmaps()
			texture.update_layer(_layers[i], i)
			if deadline > 0 and Time.get_ticks_usec() > deadline:
				return not _dirty.has(true)
	return true

static func is_full() -> bool:
	return _full

## A pane no longer shows these slots, one entry for each cell.
static func give_back(slots: PackedInt32Array) -> void:
	for s in slots:
		refs[s] -= 1
	if not slots.is_empty():
		_full = false

## img is null when no font has the glyph.
static func _store(key: Variant, img: Image, cells: int) -> int:
	if img == null:
		# Nobody lives here, so it takes no slot. Whoever sends random characters gets no more of our memory than this.
		if _nowhere.size() > 20000:
			_nowhere.clear()
		_nowhere[key] = true
		return box if cells == 1 else box + 1 | (box + 2) << 16
	var first := _take()
	var second := 0
	if cells == 2 and first != FULL:
		refs[first] += 1
		second = _take()
		refs[first] -= 1
	if first == FULL or second == FULL:
		_full = true
		return FULL
	for i in cells:
		var s := second if i == 1 else first
		_glyphs[s] = key
		_draw(img.get_region(Rect2i(i * CELL.x, 0, CELL.x, CELL.y)), s)
	_map[key] = first | second << 16
	return _map[key]

## A slot that nobody has used yet, else the next one that no pane shows, else FULL.
static func _take() -> int:
	if _next < CAPACITY:
		_next += 1
		return _next - 1
	for i in CAPACITY:
		_hand = maxi(_hand + 1, kept) if _hand + 1 < CAPACITY else kept
		if refs[_hand] == 0:
			var gone: Variant = _glyphs[_hand]
			if gone != null:
				# Both halves go, else the one that is left could be taken for a whole.
				var at: int = _map[gone]
				_glyphs[at & 0xFFFF] = null
				if at >> 16:
					_glyphs[at >> 16] = null
				_map.erase(gone)
			return _hand
	return FULL

static func _draw(cell: Image, s: int) -> void:
	var layer := s / PER_LAYER
	var k := s % PER_LAYER
	var at := Vector2i((k % PER_ROW) * SLOT.x, (k / PER_ROW) * SLOT.y)
	var page := _layers[layer]
	# The edge runs on into the padding, so that a line still meets its neighbour in the smaller mipmaps.
	var last := CELL - Vector2i.ONE
	for x in SLOT.x:
		var sx := clampi(x - PAD.x, 0, last.x)
		if x < PAD.x or x >= PAD.x + CELL.x:
			page.blit_rect(cell, Rect2i(sx, 0, 1, CELL.y), at + Vector2i(x, PAD.y))
	page.blit_rect(cell, Rect2i(Vector2i.ZERO, CELL), at + PAD)
	for y in SLOT.y:
		if y < PAD.y or y >= PAD.y + CELL.y:
			var from := at + Vector2i(0, PAD.y if y < PAD.y else PAD.y + last.y)
			page.blit_rect(page, Rect2i(from, Vector2i(SLOT.x, 1)), at + Vector2i(0, y))
	_dirty[layer] = true
	top[s] = _ink(cell, 0, CELL.y / 2)
	bottom[s] = _ink(cell, CELL.y / 2, CELL.y - CELL.y / 2)

## Thumbnails are mixed in the curve of a screen, where the plain share of a thin letter would keep a fifth of its light only.
static func _ink(cell: Image, y: int, h: int) -> int:
	var part := cell.get_region(Rect2i(0, y, CELL.x, h))
	part.resize(8, 8, Image.INTERPOLATE_BILINEAR)
	part.generate_mipmaps()
	var bytes := part.get_data()
	return roundi(256.0 * pow(bytes[bytes.size() - 1] / 255.0, 1.0 / 2.2))

# --- letters ---

## null when no font has it.
static func _typeset(text: String, bold: bool, cells: int) -> Image:
	var area := Vector2i(CELL.x * cells, CELL.y)
	var canvas := Image.create_empty(area.x, area.y, false, Image.FORMAT_RGBA8)
	canvas.fill(Color.BLACK)
	var font := _bold if bold else _regular
	var ts := TextServerManager.get_primary_interface()
	var line := ts.create_shaped_text()
	var fonts := font.get_rids().duplicate()
	# To ask the system for a font takes longer than all the rest. The one it named for a neighbour will do.
	var block := text.unicode_at(0) >> 8
	if _neighbour.has(block) and ts.font_has_char(_neighbour[block], text.unicode_at(0)):
		fonts.append(_neighbour[block])
	ts.shaped_text_add_string(line, text, fonts, FONT_SIZE)
	ts.shaped_text_shape(line)
	var glyphs := ts.shaped_text_get_glyphs(line)
	ts.free_rid(line)
	var own: RID = font.get_rids()[0]
	var advance := 0.0
	var foreign := false
	var known := false
	for g: Dictionary in glyphs:
		var rid: RID = g["font_rid"]
		if rid.is_valid() and g["index"] != 0:
			known = known or g["start"] == 0
			advance += g["advance"]
			foreign = foreign or rid != own
			if rid != own and g["start"] == 0:
				_neighbour[block] = rid
	if not known:
		return null      # a mark that no font has is left out, but its letter must be there
	# A symbol of another font can be wider than its cells: it shrinks around its middle.
	var k := minf(1.0, area.x / advance) if foreign and advance > 0.0 else 1.0
	var pen := Vector2((area.x - advance * k) * 0.5 if foreign else 0.0, BASELINE - (1.0 - k) * 17.0)
	var size := Vector2i(FONT_SIZE, 0)
	for g: Dictionary in glyphs:
		var rid: RID = g["font_rid"]
		var index: int = g["index"]
		if not rid.is_valid() or index == 0:
			continue
		ts.font_render_glyph(rid, size, index)
		var uv := ts.font_get_glyph_uv_rect(rid, size, index)
		var target := Vector2i((ts.font_get_glyph_size(rid, size, index) * k).round())
		var page := _page(ts, rid, size, ts.font_get_glyph_texture_idx(rid, size, index), rid == own)
		if page != null and uv.size.x >= 1.0 and target.x > 0 and target.y > 0:
			var img := page.get_region(Rect2i(uv))
			img.convert(Image.FORMAT_RGBA8)
			if img.get_size() != target:
				img.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS if target.x < img.get_width() else Image.INTERPOLATE_BILINEAR)
			var at := pen + (ts.font_get_glyph_offset(rid, size, index) + (g["offset"] as Vector2)) * k
			canvas.blend_rect(img, Rect2i(Vector2i.ZERO, target), Vector2i(at.round()))
		pen.x += float(g["advance"]) * k
	canvas.convert(Image.FORMAT_L8)
	return canvas

## The font's own cache of drawn glyphs. Kept only while the alphabet is loaded, because it grows.
static func _page(ts: TextServer, rid: RID, size: Vector2i, index: int, alphabet: bool) -> Image:
	if index < 0:
		return null
	if not alphabet or _next >= 190:
		return ts.font_get_texture_image(rid, size, index)
	var key := "%d|%d" % [rid.get_id(), index]
	if not _pages.has(key):
		_pages[key] = ts.font_get_texture_image(rid, size, index)
	return _pages[key]

static func _unknown(area: Vector2i) -> Image:
	var img := Image.create_empty(area.x, area.y, false, Image.FORMAT_L8)
	img.fill_rect(Rect2i(5, 14, area.x - 10, 34), Color.WHITE)
	img.fill_rect(Rect2i(8, 17, area.x - 16, 28), Color.BLACK)
	return img

# --- drawn marks ---

static func _drawn(cp: int, bold: bool) -> Image:
	if cp < 0x2300 or cp > 0x1FB3B:
		return null
	var img := Image.create_empty(CELL.x, CELL.y, false, Image.FORMAT_L8)
	if cp >= 0x2500 and cp <= 0x257F:
		_box(img, cp, bold)
	elif cp >= 0x2580 and cp <= 0x259F:
		_block(img, cp)
	elif cp >= 0x2800 and cp <= 0x28FF:
		var bits := cp - 0x2800
		const DOTS: Array[int] = [0, 3, 1, 4, 2, 5, 6, 7]   # bit number of each dot, two in a row
		for i in 8:
			if bits >> DOTS[i] & 1:
				_disc(img, Vector2(7.0 + 13.0 * (i % 2), 11.0 + 12.0 * (i / 2)), 3.6)
	elif cp >= 0x1FB00 and cp <= 0x1FB3B:
		var n := cp - 0x1FB00 + 1
		n += 1 if n > 20 else 0
		n += 1 if n > 41 else 0
		for i in 6:
			if n >> i & 1:
				_fill(img, 0.5 * (i % 2), (i / 2) / 3.0, 0.5, 1.0 / 3.0)
	else:
		match cp:
			0x23FA, 0x25CF: _disc(img, Vector2(13.0, 30.0), 9.5)          # ⏺ ●
			0x23BF:                                                          # ⎿
				img.fill_rect(Rect2i(12, 0, 3, 32), Color.WHITE)
				img.fill_rect(Rect2i(12, 29, 15, 3), Color.WHITE)
			0x23F5, 0x25B6: _tri(img, 1.0)
			0x23F4, 0x25C0: _tri(img, -1.0)
			0x23F8:                                                          # ⏸
				img.fill_rect(Rect2i(6, 18, 5, 24), Color.WHITE)
				img.fill_rect(Rect2i(16, 18, 5, 24), Color.WHITE)
			0x23F9, 0x25FC: img.fill_rect(Rect2i(4, 20, 19, 19), Color.WHITE)
			0x273B, 0x273D, 0x2736: _star(img, 6, 11.5, 4.6, 2.2)          # ✻ ✽ ✶
			0x2733, 0x2731: _star(img, 8, 11.0, 3.2, 2.0)
			0x2722, 0x2723: _star(img, 4, 11.0, 4.6, 2.0)                    # ✢
			_: return null
	return img

static func _fill(img: Image, x: float, y: float, w: float, h: float, ink := 1.0) -> void:
	var a := Vector2i(roundi(x * CELL.x), roundi(y * CELL.y))
	var b := Vector2i(roundi((x + w) * CELL.x), roundi((y + h) * CELL.y))
	img.fill_rect(Rect2i(a, b - a), Color(ink, ink, ink))

static func _block(img: Image, cp: int) -> void:
	var n := cp - 0x2580
	if n == 0: _fill(img, 0, 0, 1, 0.5)
	elif n <= 8: _fill(img, 0, 1.0 - n / 8.0, 1, n / 8.0)
	elif n <= 15: _fill(img, 0, 0, (16 - n) / 8.0, 1)
	elif n == 16: _fill(img, 0.5, 0, 0.5, 1)
	elif n <= 19: _fill(img, 0, 0, 1, 1, [0.22, 0.45, 0.7][n - 17])
	elif n == 20: _fill(img, 0, 0, 1, 1.0 / 8.0)
	elif n == 21: _fill(img, 7.0 / 8.0, 0, 1.0 / 8.0, 1)
	else:
		# quadrants as upper left, upper right, lower left, lower right
		var q: int = [4, 8, 1, 13, 9, 7, 11, 2, 6, 14][n - 22]
		for i in 4:
			if q >> i & 1:
				_fill(img, 0.5 * (i % 2), 0.5 * (i / 2), 0.5, 0.5)

static func _box(img: Image, cp: int, bold: bool) -> void:
	var thin := 4 if bold else 3
	var c := Vector2i(CELL.x / 2, CELL.y / 2)
	var n := cp - 0x2500
	if (n >= 4 and n <= 11) or (n >= 0x4C and n <= 0x4F):
		var parts := 2 if n >= 0x4C else (3 if n < 8 else 4)
		var heavy := thin * 2 if n % 2 == 1 else thin
		var upright := n % 4 >= 2
		var length := CELL.y if upright else CELL.x
		for i in parts:
			var from := roundi((i + 0.15) * length / parts)
			var run := roundi(0.7 * length / parts)
			img.fill_rect(Rect2i(c.x - heavy / 2, from, heavy, run) if upright else Rect2i(from, c.y - heavy / 2, run, heavy), Color.WHITE)
		return
	if n >= 0x6D and n <= 0x70:
		# rounded corners: ╭ ╮ ╯ ╰
		var sx := 1 if n == 0x6D or n == 0x70 else -1
		var sy := 1 if n == 0x6D or n == 0x6E else -1
		var r := 12.0
		var mid := Vector2(c.x + 0.5, c.y + 0.5) - (Vector2(0.5, 0.5) if thin % 2 == 0 else Vector2.ZERO)
		var o := mid + Vector2(sx, sy) * r
		for y in CELL.y:
			for x in CELL.x:
				var p := Vector2(x + 0.5, y + 0.5)
				var d := absf(p.distance_to(o) - r)
				if (p.x - o.x) * sx > 0.0: d = absf(p.y - mid.y) if (p.y - o.y) * sy < 0.0 else 99.0
				elif (p.y - o.y) * sy > 0.0: d = absf(p.x - mid.x)
				var ink := clampf(thin * 0.5 + 0.5 - d, 0.0, 1.0)
				if ink > 0.0: img.set_pixel(x, y, Color(ink, ink, ink))
		return
	if n >= 0x71 and n <= 0x73:
		for y in CELL.y:
			for x in CELL.x:
				var u := (x + 0.5) / CELL.x
				var v := (y + 0.5) / CELL.y
				var d := 99.0
				if n != 0x72: d = absf(u + v - 1.0)
				if n != 0x71: d = minf(d, absf(u - v))
				var ink := clampf(thin * 0.5 + 0.5 - d * 24.5, 0.0, 1.0)
				if ink > 0.0: img.set_pixel(x, y, Color(ink, ink, ink))
		return
	var arm: Array[int] = []
	for i in 4:
		arm.append(BOX.unicode_at(n * 4 + i) - 48)
	const GAP := 4   # from the middle to each stroke of a double line
	var thick: Array[int] = [0, thin, thin * 2 + 1, thin]
	for i in 4:
		var w := arm[i]
		if w == 0:
			continue
		var upright := i % 2 == 1
		var low := i < 2                                  # left and up start at the edge with coordinate 0
		var side_a := arm[0] if upright else arm[1]
		var side_b := arm[2] if upright else arm[3]
		var own := -GAP if low else GAP                   # the stroke of a crossing double line that this arm meets first
		for stroke: int in ([-GAP, GAP] if w == 3 else [0]):
			var meets := 0
			var fill := maxi(thick[side_a], thick[side_b])
			if w == 3:
				var near := side_a if stroke < 0 else side_b
				var far_side := side_b if stroke < 0 else side_a
				meets = own if near == 3 else (-own if far_side == 3 else 0)
			elif side_a == 3 or side_b == 3:
				if arm[(i + 2) % 4] != 0: fill = 0
				else: meets = own if side_a == side_b else -own
			var end := (c.y if upright else c.x) + meets - fill / 2
			var from := 0 if low else end
			var to := end + fill if low else (CELL.y if upright else CELL.x)
			var across := (c.x if upright else c.y) + stroke - thick[w] / 2
			img.fill_rect(Rect2i(across, from, thick[w], to - from) if upright else Rect2i(from, across, to - from, thick[w]), Color.WHITE)

static func _disc(img: Image, o: Vector2, r: float) -> void:
	for y in range(maxi(0, int(o.y - r - 1)), mini(CELL.y, int(o.y + r + 2))):
		for x in range(maxi(0, int(o.x - r - 1)), mini(CELL.x, int(o.x + r + 2))):
			var ink := clampf(r + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(o), 0.0, 1.0)
			if ink > 0.0: img.set_pixel(x, y, Color(ink, ink, ink))

static func _tri(img: Image, dir: float) -> void:
	for y in CELL.y:
		for x in CELL.x:
			var p := Vector2((x + 0.5 - 13.5) * dir + 9.0, absf(y + 0.5 - 30.0))
			var ink := clampf(minf(p.x, (18.0 - p.x) * 0.61 - p.y + 0.5), 0.0, 1.0)
			if ink > 0.0: img.set_pixel(x, y, Color(ink, ink, ink))

## Drop-shaped spokes, the asterisk that a thinking agent turns.
static func _star(img: Image, spokes: int, radius: float, outer: float, inner: float) -> void:
	var o := Vector2(13.5, 30.0)
	for y in CELL.y:
		for x in CELL.x:
			var p := Vector2(x + 0.5, y + 0.5) - o
			var step := TAU / spokes
			var a := wrapf(p.angle() + PI * 0.5, -step * 0.5, step * 0.5)
			var along := p.length() * cos(a)
			var across := absf(p.length() * sin(a))
			var half := lerpf(inner, outer, clampf(along / radius, 0.0, 1.0)) * 0.5
			var ink := clampf(minf(half + 0.5 - across, radius + 0.5 - along), 0.0, 1.0)
			if ink > 0.0: img.set_pixel(x, y, Color(ink, ink, ink))
