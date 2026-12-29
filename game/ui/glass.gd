extends RefCounted
## The look of everything on the visor: fonts, colours, the small drawing vocabulary, and the theme for panels.

const RAJ := preload("res://assets/fonts/Rajdhani-Medium.ttf")
const RAJ_BOLD := preload("res://assets/fonts/Rajdhani-Bold.ttf")
const MONO := preload("res://assets/fonts/JetBrainsMonoNerdFontMono-Regular.ttf")
const VT := preload("res://assets/fonts/VT323.ttf")
const CINZEL := preload("res://assets/fonts/Cinzel.ttf")
const GLASS := preload("res://ui/glass.gdshader")

const ORANGE := Palette.HUD
const RED := Palette.HUD_WARN
const DIM := Color(1.0, 0.70, 0.36, 0.86)
const FAINT := Color(1.0, 0.647, 0.227, 0.32)
const PALE := Color("#FFE3BF")
const PANEL := Color(0.030, 0.032, 0.040, 0.84)
const WELL := Color(0.0, 0.0, 0.0, 0.42)
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT

static var _spaced := {}
static var _theme: Theme

## A font with letters set wider apart, for headings.
static func wide(font: Font, gap: int, weight := 0) -> Font:
	var key := "%d|%d|%d" % [font.get_instance_id(), gap, weight]
	if not _spaced.has(key):
		var f := FontVariation.new()
		f.base_font = font
		f.spacing_glyph = gap
		if weight > 0:
			f.variation_opentype = {"wght": weight}
		_spaced[key] = f
	return _spaced[key]

static func fade(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

## Text with a dark edge, so that it can be read over a bright lamp as well as in the dark.
## at is the left end of the baseline; with a width, CENTER and RIGHT align inside it.
static func text(ci: CanvasItem, font: Font, at: Vector2, s: String, size: int, color: Color, align := LEFT, width := -1.0) -> void:
	if color.a <= 0.01 or s == "":
		return
	ci.draw_string_outline(font, at, s, align, width, size, maxi(4, size / 5), Color(0.02, 0.012, 0.0, 0.55 * color.a))
	ci.draw_string(font, at, s, align, width, size, color)

## "1 room", "2 rooms". many is for words that do not just take an s.
static func count(n: int, one: String, many := "") -> String:
	if n == 1:
		return "1 " + one
	return "%d %s" % [n, many if many != "" else one + ("S" if one == one.to_upper() else "s")]

static func measure(font: Font, s: String, size: int) -> float:
	return font.get_string_size(s, LEFT, -1, size).x

## Cuts a text to a width and marks the cut.
static func fit(font: Font, s: String, size: int, width: float) -> String:
	s = one_line(s)
	if measure(font, s, size) <= width:
		return s
	var low := 0
	var high := s.length()
	while low < high:
		var mid := (low + high + 1) / 2
		if measure(font, s.left(mid).strip_edges() + "…", size) <= width:
			low = mid
		else:
			high = mid - 1
	return s.left(low).strip_edges() + "…"

static func one_line(s: String) -> String:
	return " ".join(s.replace("\t", " ").split("\n", false)).strip_edges()

## A plate with two cut corners.
static func plate_points(r: Rect2, cut: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([a, Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), b, Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut)])

static func plate(ci: CanvasItem, r: Rect2, cut: float, fill: Color, line := Color.TRANSPARENT, width := 1.5) -> void:
	var p := plate_points(r, cut)
	if fill.a > 0.0:
		ci.draw_colored_polygon(p, fill)
	if line.a > 0.0:
		p.append(p[0])
		ci.draw_polyline(p, line, width, true)

## Diagonal warning stripes inside a box.
static func stripes(ci: CanvasItem, r: Rect2, color: Color, step := 14.0) -> void:
	var h := r.size.y
	var x := r.position.x - h
	while x < r.end.x:
		var p := PackedVector2Array()
		for q: Vector2 in [Vector2(x + h, r.position.y), Vector2(x + h + step * 0.5, r.position.y), Vector2(x + step * 0.5, r.end.y), Vector2(x, r.end.y)]:
			p.append(Vector2(clampf(q.x, r.position.x, r.end.x), q.y))
		if p[1].x - p[0].x > 0.1 or p[2].x - p[3].x > 0.1:
			ci.draw_primitive(PackedVector2Array([p[0], p[1], p[2]]), PackedColorArray([color, color, color]), PackedVector2Array())
			ci.draw_primitive(PackedVector2Array([p[0], p[2], p[3]]), PackedColorArray([color, color, color]), PackedVector2Array())
		x += step

## The mark: a quarter inside a ring. The ring itself has a quarter that stands out.
static func mark(ci: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var w := maxf(radius * 0.11, 1.2)
	ci.draw_arc(center, radius, 0, TAU, 48, fade(color, 0.42), w * 0.6, true)
	ci.draw_arc(center, radius, -PI / 2, 0, 20, color, w * 1.7, true)
	var size := int(radius * 0.86)
	var one := center + Vector2(-radius * 0.50, -radius * 0.02)
	text(ci, RAJ_BOLD, one, "1", size, color)
	text(ci, RAJ_BOLD, center + Vector2(radius * 0.06, radius * 0.60), "4", size, color)
	ci.draw_line(center + Vector2(-radius * 0.40, radius * 0.46), center + Vector2(radius * 0.40, -radius * 0.46), color, w, true)

## A key cap. Returns its width. fill from 0 to 1 is how long a hold key has been held.
static func key_cap(ci: CanvasItem, at: Vector2, name: String, height: float, color: Color, fill := 0.0) -> float:
	var size := int(height * 0.72)
	var w := maxf(measure(RAJ_BOLD, name, size) + height * 0.5, height)
	var r := Rect2(at, Vector2(w, height))
	plate(ci, r, height * 0.18, Color(0.02, 0.015, 0.01, 0.66), color, 1.5)
	if fill > 0.0:
		plate(ci, Rect2(at, Vector2(maxf(w * clampf(fill, 0.0, 1.0), height * 0.3), height)), height * 0.14, fade(color, 0.55))
	ci.draw_string(RAJ_BOLD, at + Vector2(0, height * 0.76), name, CENTER, w, size, color)
	return w

## What the first key of an action is called.
static func key_name(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k := (e as InputEventKey).physical_keycode
			match k:
				KEY_ESCAPE: return "ESC"
				KEY_CTRL: return "CTRL"
				KEY_SHIFT: return "SHIFT"
				KEY_SPACE: return "SPACE"
				KEY_TAB: return "TAB"
			return OS.get_keycode_string(k).to_upper()
	return "?"

## How long ago a time in Unix milliseconds was: "42s", "7m", "3h 05m". "" when the time is not known.
static func ago(ms: float) -> String:
	if ms <= 0.0:
		return ""
	var s := int(maxf(Time.get_unix_time_from_system() - ms / 1000.0, 0.0))
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm" % (s / 60)
	if s < 86400:
		return "%dh %02dm" % [s / 3600, (s / 60) % 60]
	return "%dd %02dh" % [s / 86400, (s / 3600) % 24]

# --- panels -----------------------------------------------------------------------------------------------------------

## Cut corners from a StyleBoxFlat: one segment for each corner is a straight cut.
static func box(fill: Color, line: Color, cut := 14, width := 1, pad := 0.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = line
	b.set_border_width_all(width)
	b.corner_radius_top_right = cut
	b.corner_radius_bottom_left = cut
	b.corner_detail = 1
	b.set_content_margin_all(pad)
	return b

static func glass_material(blur := 3.2, gain := 0.5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GLASS
	m.set_shader_parameter("blur", blur)
	m.set_shader_parameter("gain", gain)
	return m

static func panel(pad := 24.0, line := FAINT, cut := 22) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(PANEL, line, cut, 1, pad))
	p.material = glass_material()
	return p

static func label(s: String, size: int, color := ORANGE, font: Font = RAJ) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = RAJ
	t.default_font_size = 24
	for type in ["Label", "Button", "CheckButton", "OptionButton", "TextEdit", "LineEdit", "PopupMenu", "RichTextLabel"]:
		t.set_color("font_color", type, ORANGE)
	t.set_color("default_color", "RichTextLabel", PALE)
	t.set_constant("line_separation", "RichTextLabel", 3)
	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, box(Color(1, 0.6, 0.2, 0.05), FAINT, 9, 1, 10))
		t.set_stylebox("hover", type, box(Color(1, 0.6, 0.2, 0.20), ORANGE, 9, 1, 10))
		t.set_stylebox("pressed", type, box(ORANGE, ORANGE, 9, 1, 10))
		t.set_stylebox("disabled", type, box(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.08), 9, 1, 10))
		t.set_stylebox("focus", type, box(Color.TRANSPARENT, ORANGE, 9, 2, 10))
		t.set_color("font_hover_color", type, PALE)
		t.set_color("font_focus_color", type, PALE)
		t.set_color("font_pressed_color", type, Palette.INK)
		t.set_color("font_hover_pressed_color", type, Palette.INK)
		t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.25))
		t.set_font("font", type, RAJ_BOLD)
		t.set_font_size("font_size", type, 24)
	t.set_stylebox("panel", "PopupMenu", box(Color(0.04, 0.04, 0.05, 0.98), DIM, 9, 1, 8))
	t.set_stylebox("hover", "PopupMenu", box(Color(1, 0.6, 0.2, 0.25), Color.TRANSPARENT, 0, 0, 4))
	t.set_color("font_hover_color", "PopupMenu", PALE)
	t.set_font_size("font_size", "PopupMenu", 22)
	for type in ["TextEdit", "LineEdit"]:
		t.set_stylebox("normal", type, box(WELL, FAINT, 9, 1, 14))
		t.set_stylebox("focus", type, box(Color.TRANSPARENT, DIM, 9, 1, 14))
		t.set_stylebox("read_only", type, box(WELL, FAINT, 9, 1, 14))
		t.set_color("font_color", type, PALE)
		t.set_color("font_placeholder_color", type, Color(1, 0.75, 0.45, 0.42))
		t.set_color("caret_color", type, ORANGE)
		t.set_color("selection_color", type, Color(1, 0.6, 0.2, 0.35))
		t.set_font_size("font_size", type, 26)
	t.set_constant("caret_width", "TextEdit", 3)
	t.set_constant("caret_width", "LineEdit", 3)
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, box(Color(1, 0.6, 0.2, 0.06), Color.TRANSPARENT, 0, 0, 4))
		t.set_stylebox("grabber", type, box(DIM, Color.TRANSPARENT, 0, 0, 4))
		t.set_stylebox("grabber_highlight", type, box(ORANGE, Color.TRANSPARENT, 0, 0, 4))
		t.set_stylebox("grabber_pressed", type, box(PALE, Color.TRANSPARENT, 0, 0, 4))
	_theme = t
	return t
