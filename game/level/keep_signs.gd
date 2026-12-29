class_name KeepSigns
extends RefCounted
## Lettering for the keep, and what the management wrote on its walls.

const FREE: Array[String] = [
	"THIS DOOR IS\nDECORATIVE", "OUT TO LUNCH\nSINCE 1997", "ROOM FOR\nIMPROVEMENT", "NOT A ROOM.\nASK AGAIN LATER", "SEALED PENDING\nPAPERWORK",
	"CONTENTS:\nMORE WALL", "404\nROOM NOT FOUND", "VACANT.\nTHE GHOST FREELANCES", "BRICKED UP FOR\nYOUR CONVENIENCE", "TO LET.\nAPPLY WITH A NEW SESSION",
	"NO ENTRY.\nNO EXIT EITHER", "LAST OPENED\nBY MISTAKE", "WET CEMENT.\nDRY HUMOUR", "THE OTHER SIDE\nIS ALSO THIS SIDE", "RESERVED FOR\nSOMEONE PUNCTUAL",
]
const NOTICES: Array[String] = [
	"LOST\none semicolon.\nReward: it compiles.", "CANTEEN\nToday's soup is\nyesterday's soup.\nTomorrow: both.", "PLEASE do not tap\non the glass.\nThe agents can\nhear you.", "FIRE DRILL Thursday.\nFIRE Friday.",
	"RELAY ROOM 4\nDo not feed\nthe daemon.", "DAYS SINCE LAST\nFORK BOMB\n4", "The lift is faster.\nThe stairs are\nmore honest.", "SAFETY IS A STATE.\nPlease report\nyour state.", "FOUND: one mug.\nIt says WORLD'S\nOKAYEST ORACLE.",
	"CHOIR PRACTICE\ncancelled: someone\nkept the lock.", "WHO TOOK THE\nCAT STATUE?\nIt was load-bearing.", "Merge conflicts\nare settled in\nthe courtyard\nat dawn.", "REMINDER\nA terminal is not\na coaster.", "NIGHT SHIFT\nThere is only\nnight shift.",
]
const FACILITY: Array[String] = ["RELAY ROOM 4: DO NOT FEED THE DAEMON", "HARD HATS BEYOND THIS ARCH", "CAUTION: LIVE PROCESSES", "KEEP RIGHT. KEEP LEFT. KEEP.", "NO RUNNING (EXCEPT IN BACKGROUND)", "MIND THE QUARTER"]

static var _fonts := {}

## "stone" and "brass" are KeepCapitals: Cinzel at weight 800 without overlapping contours, which TextMesh cannot fill; "sign" is Rajdhani; "crt" is VT323.
static func font(id: String) -> Font:
	if _fonts.has(id):
		return _fonts[id]
	var f: Font
	match id:
		"stone": f = load("res://level/fonts/KeepCapitals.ttf")
		"crt": f = load("res://assets/fonts/VT323.ttf")
		"text": f = load("res://assets/fonts/Rajdhani-Medium.ttf")
		_: f = load("res://assets/fonts/Rajdhani-Bold.ttf")
	_fonts[id] = f
	return f

## What a session, space or host calls itself, made safe for a sign: one line, no control characters, not too long.
static func clean(text: String, limit := 26) -> String:
	var out := ""
	for ch in text:
		out += ch if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127 else " "
	out = out.strip_edges()
	return out if out.length() <= limit else out.substr(0, limit - 1).strip_edges() + "…"

## Solid letters, centred, facing +Z. `height` is that of one line. Shrinks to fit max_width.
static func letters(text: String, font_id: String, height: float, mat: Material, depth := 0.02, max_width := 0.0) -> MeshInstance3D:
	var t := TextMesh.new()
	t.text = text
	t.font = font(font_id)
	# TextMesh cannot fill a few glyphs when the hinting of a small size folds them. These sizes are good for all we use.
	t.font_size = 48 if font_id == "crt" else 64
	t.pixel_size = height / t.font_size
	t.depth = depth
	t.curve_step = 1.5
	t.line_spacing = -8.0
	t.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if max_width > 0.0:
		var w := t.get_aabb().size.x
		if w > max_width:
			t.pixel_size *= max_width / w
	return mi

## Printed text, cheap, for paper and small plates. Lit by the room unless `lit` is false.
static func label(text: String, font_id: String, height: float, color: Color, lit := true, max_width := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font(font_id)
	l.font_size = 64
	l.outline_size = 0
	l.pixel_size = height / 64.0
	if max_width > 0.0:
		l.pixel_size = minf(l.pixel_size, max_width / l.font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 64).x)
	l.modulate = color
	l.shaded = lit
	l.double_sided = false
	l.line_spacing = -12.0
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l

## The mark of the programme: ¼ in a ring. Two meshes under one node, facing +Z.
static func mark(radius: float, mat: Material, depth := 0.03) -> Node3D:
	var n := Node3D.new()
	var ring := MeshInstance3D.new()
	var kit := MeshKit.new()
	kit.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	kit.torus(mat, radius, radius * 0.07, 40, 6)
	kit.pop()
	ring.mesh = kit.bake()
	n.add_child(ring)
	var kit2 := MeshKit.new()
	quarter(kit2, mat, radius * 1.25, depth)
	var body := MeshInstance3D.new()
	body.mesh = kit2.bake()
	n.add_child(body)
	return n

## The numeral itself, as solid strokes, centred on the origin. `mat` for the body, `face` for an inlay on both sides.
static func quarter(k: MeshKit, mat: Material, height: float, depth: float, face: Material = null) -> void:
	var s := height
	var one := PackedVector2Array([Vector2(-0.30, 0.06), Vector2(-0.20, 0.06), Vector2(-0.20, 0.5), Vector2(-0.29, 0.5), Vector2(-0.44, 0.37), Vector2(-0.44, 0.26), Vector2(-0.30, 0.36)])
	var slash := PackedVector2Array([Vector2(-0.36, -0.5), Vector2(-0.25, -0.5), Vector2(0.36, 0.5), Vector2(0.25, 0.5)])
	# The 4 is one outline with a slit into its counter, too thin to see.
	var four := PackedVector2Array([Vector2(0.25, -0.5), Vector2(0.35, -0.5), Vector2(0.35, -0.38), Vector2(0.43, -0.38), Vector2(0.43, -0.28), Vector2(0.35, -0.28), Vector2(0.35, 0.02), Vector2(0.24, 0.02), Vector2(0.02, -0.29), Vector2(0.02, -0.38), Vector2(0.25, -0.38)])
	var counter := PackedVector2Array([Vector2(0.25, -0.28), Vector2(0.25, -0.12), Vector2(0.14, -0.28)])
	for shape: PackedVector2Array in [one, slash, four]:
		var p := PackedVector2Array()
		for q in shape:
			p.append(q * s)
		k.prism(mat, p, -depth * 0.5, depth * 0.5, depth * 0.12)
		if face:
			var inner := Geometry2D.offset_polygon(p, -0.022 * s, Geometry2D.JOIN_MITER)
			for q in inner:
				k.prism(face, q, -depth * 0.5 - 0.015, depth * 0.5 + 0.015)
	var hole := PackedVector2Array()
	for q in counter:
		hole.append(q * s)
	k.prism(LevelMats.rubber(), hole, -depth * 0.5 - 0.02, depth * 0.5 + 0.02)

## A sheet of paper with a notice on it, pinned a little askew. Facing +Z.
static func paper(text: String, seed_value: int) -> Node3D:
	var n := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var tones: Array[Color] = [Color("#E6DDC4"), Color("#DDE3E0"), Color("#E9D79A"), Color("#D9B7A8")]
	var size := Vector2(0.3, 0.4) * rng.randf_range(0.85, 1.15)
	var kit := MeshKit.new()
	var sheet := Mats.plain(tones[rng.randi() % tones.size()] * 0.8, 0.9)
	kit.box(sheet, Vector3(0, 0, 0.004), Vector3(size.x, size.y, 0.004), 0.0)
	kit.sphere(Mats.plain(Color("#C23B22"), 0.4), Vector3(0, size.y * 0.44, 0.012), 0.012, 8)
	n.add_child(kit.instance("Sheet"))
	var l := label(text, "sign" if rng.randf() < 0.6 else "crt", size.x * 0.13, Color("#23201C"))
	l.position.z = 0.009
	l.width = size.x * 0.95 / l.pixel_size
	n.add_child(l)
	n.rotation.z = rng.randf_range(-0.06, 0.06)
	return n
