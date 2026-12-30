extends RefCounted
## The painted walls of the observatory: a sunburst for the back wall and three charts, all in one picture that is drawn once.
## Red in the picture is gold leaf, green is a paler blue and blue shines by itself; star_chart.gdshader makes paint of it.

const SIZE := Vector2i(2048, 1024)
## Pixels of the picture. The mural has 166 of them for a metre, the charts 287.
const MURAL := Rect2(0, 0, 2048, 512)
const NORTH := Rect2(0, 512, 682, 512)
const MOONS := Rect2(683, 512, 682, 512)
const SOUTH := Rect2(1366, 512, 682, 512)
const PER_METRE := 166.4
const SUN := Vector2(1024, 156)      ## on the mural

const GOLD := Color(1, 0, 0)
const THIN := Color(0.62, 0, 0)
const PALE := Color(0, 1, 0)
const STAR := Color(1, 0, 1)

## The house's own constellations: strokes in a box from -1 to 1, y down.
const FIGURES := {
	"ANAS": [[[-1.0, -0.35], [-0.62, -0.8], [-0.3, -0.5], [-0.28, -0.1], [0.35, -0.05], [1.0, -0.45], [0.7, 0.5], [-0.35, 0.55], [-0.7, 0.15], [-0.62, -0.2], [-1.0, -0.35]]],
	"CLAVIS": [[[-0.35, 0], [-0.5, -0.3], [-0.85, -0.3], [-1.0, 0], [-0.85, 0.3], [-0.5, 0.3], [-0.35, 0], [0.62, 0], [1.0, 0], [1.0, 0.42]], [[0.62, 0], [0.62, 0.32]]],
	"TELEPHONVM": [[[-1.0, -0.2], [-0.8, -0.62], [-0.3, -0.8], [0.3, -0.8], [0.8, -0.62], [1.0, -0.2]], [[-0.3, -0.8], [-0.75, 0.62], [0.75, 0.62], [0.3, -0.8]], [[0, -0.2], [0.26, 0.08], [0, 0.36], [-0.26, 0.08], [0, -0.2]]],
	"PROMPTVS": [[[-0.85, -0.6], [-0.1, 0], [-0.85, 0.6]], [[0.15, 0.6], [0.95, 0.6]]],
	"FELIS": [[[-0.62, -0.5], [-0.55, -1.0], [-0.33, -0.76], [-0.1, -1.0], [0.0, -0.5], [0.32, -0.1], [0.5, 0.85], [-0.42, 0.85], [-0.35, 0.1], [-0.62, -0.5]], [[0.5, 0.85], [0.95, 0.6], [0.9, 0.05]]],
	"TVRRIS": [[[-0.5, 1.0], [-0.5, -0.35], [-0.76, -0.45], [-0.76, -0.95], [-0.3, -0.95], [-0.3, -0.68], [0.3, -0.68], [0.3, -0.95], [0.76, -0.95], [0.76, -0.45], [0.5, -0.35], [0.5, 1.0], [-0.5, 1.0]]],
	"ANCORA": [[[0, 0.95], [0, -0.55], [-0.2, -0.78], [0, -1.0], [0.2, -0.78], [0, -0.55]], [[-0.45, -0.3], [0.45, -0.3]], [[-0.9, 0.25], [-0.6, 0.72], [0, 0.95], [0.6, 0.72], [0.9, 0.25]]],
	"QVADRANS": [[[-0.75, -0.75], [-0.75, 0.85], [-0.1, 0.72], [0.45, 0.38], [0.76, -0.15], [0.85, -0.75], [-0.75, -0.75], [0.45, 0.38]]],
	"CETVS": [[[-1.0, -0.1], [-0.75, -0.42], [-0.2, -0.5], [0.35, -0.2], [0.72, -0.12], [1.0, -0.6], [1.12, -0.1], [0.72, 0.1], [0.2, 0.38], [-0.5, 0.42], [-1.0, -0.1]], [[-0.45, -0.48], [-0.5, -0.85], [-0.72, -1.0]], [[-0.5, -0.85], [-0.25, -1.0]]],
	"NAVIS": [[[-1.0, 0.35], [-0.7, 0.85], [0.65, 0.85], [1.0, 0.25], [-1.0, 0.35]], [[-0.05, 0.3], [-0.05, -1.0], [0.72, 0.05], [-0.05, 0.05]], [[-0.05, -0.8], [-0.7, 0.05], [-0.05, 0.05]]],
}

static func paint(host: Node) -> Texture2D:
	return await RoomSigns.paint(host, "star_charts", SIZE, _draw)

static func _draw(c: Control, size: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	_mural(c)
	_sphere(c, NORTH, "THE NORTHERN SKY", 0.35, [["ANAS", Vector2(-0.4, -0.36), 0.25, 0.1], ["CLAVIS", Vector2(0.38, -0.42), 0.22, 0.5], ["TELEPHONVM", Vector2(0.42, 0.3), 0.23, -0.12], ["PROMPTVS", Vector2(-0.34, 0.4), 0.2, 0.15]])
	_sphere(c, SOUTH, "THE SOUTHERN SKY", 2.6, [["FELIS", Vector2(-0.42, -0.26), 0.24, -0.1], ["TVRRIS", Vector2(0.3, -0.42), 0.21, 0.12], ["ANCORA", Vector2(0.44, 0.24), 0.23, 0.3], ["QVADRANS", Vector2(-0.3, 0.44), 0.21, 0.0]])
	_moons(c)

## Rays from the sun of the orrery over the whole wall, two graduated arcs that frame it, and the great beasts left and right.
static func _mural(c: Control) -> void:
	var reach := 1300.0
	for i in 48:
		if i % 2 == 0:
			continue
		var a0 := TAU * i / 48.0
		var a1 := TAU * (i + 1) / 48.0
		var points := PackedVector2Array([SUN + Vector2.from_angle(a0) * 60.0, SUN + Vector2.from_angle(a0) * reach, SUN + Vector2.from_angle(a1) * reach, SUN + Vector2.from_angle(a1) * 60.0])
		points = _cut(points, Rect2(0, 0, 2048, 512))
		if points.size() < 3:
			continue
		var colors := PackedColorArray()
		for p in points:
			colors.append(Color(0, clampf(0.95 - p.distance_to(SUN) / 900.0, 0.1, 0.9), 0))
		c.draw_polygon(points, colors)
		# Only lines have soft edges here.
		points.append(points[0])
		colors.append(colors[0])
		c.draw_polyline_colors(points, colors, 1.5, true)
	for r: Array in [[372.0, 4.0], [386.0, 2.0], [424.0, 2.0], [560.0, 1.6], [566.0, 1.6], [742.0, 1.6], [950.0, 1.6]]:
		c.draw_arc(SUN, r[0], 0, TAU, 256, GOLD if r[1] > 1.8 else THIN, r[1], true)
	for i in 144:
		var d := Vector2.from_angle(TAU * i / 144.0)
		c.draw_line(SUN + d * 386.0, SUN + d * (410.0 if i % 6 == 0 else 398.0), GOLD, 2.0, true)
	for i in 24:
		var a := TAU * i / 24.0
		_turned(c, _roman(i + 1), SUN + Vector2.from_angle(a) * 448.0, a + PI / 2 if sin(a) < 0.0 else a - PI / 2, 26, GOLD)
	# Worlds on the outer circles.
	for w: Array in [[560.0, 2.86, 13.0], [560.0, 0.42, 9.0], [742.0, 0.18, 19.0], [742.0, 2.62, 11.0], [950.0, 3.02, 15.0], [950.0, 0.33, 12.0]]:
		var at := SUN + Vector2.from_angle(w[1]) * (w[0] as float)
		c.draw_circle(at, (w[2] as float) + 5.0, Color.BLACK, true, -1.0, true)
		c.draw_circle(at, w[2], GOLD, true, -1.0, true)
		if w[2] > 14.0:
			c.draw_set_transform(at, -0.35, Vector2(1, 0.28))
			c.draw_arc(Vector2.ZERO, (w[2] as float) * 1.9, 0, TAU, 40, GOLD, 4.0, true)
			c.draw_set_transform(Vector2.ZERO)
	_dust(c, Rect2(10, 40, 2028, 430), 420, 7)
	_figure(c, "CETVS", Vector2(236, 352), 118.0, 0.06, 24)
	_figure(c, "NAVIS", Vector2(1812, 340), 104.0, -0.05, 24)
	_crescent(c, Vector2(150, 136), 58.0)
	_comet(c, Vector2(1664, 176), Vector2(250, -86))
	for y: float in [10.0, 22.0, 490.0, 502.0]:
		c.draw_line(Vector2(0, y), Vector2(2048, y), GOLD, 5.0 if y in [10.0, 502.0] else 2.0, true)

## One half of the sky as flat charts show it: the pole in the middle, hours round the rim, the path of the sun as a circle beside it.
static func _sphere(c: Control, box: Rect2, title: String, lean: float, figures: Array) -> void:
	var m := box.get_center() + Vector2(0, 2)
	var r := 236.0
	_frame(c, box)
	c.draw_circle(m, r, Color(0, 0.34, 0), true, -1.0, true)
	# The Milky Way.
	var rng := RandomNumberGenerator.new()
	rng.seed = title.hash()
	for i in 900:
		var along := rng.randf_range(-1.0, 1.0)
		var p := Vector2(along, 0.24 * sin(along * 2.2) + 0.13 * rng.randfn()).rotated(lean) * (r - 34.0)
		if p.length() < r - 38.0:
			c.draw_circle(m + p, rng.randf_range(0.8, 2.6), Color(0, rng.randf_range(0.5, 1.0), 0), true, -1.0, true)
	for i in 12:
		var d := Vector2.from_angle(TAU * i / 12.0)
		c.draw_line(m + d * 20.0, m + d * (r - 30.0), Color(0.3, 0.35, 0), 1.3, true)
	for k: float in [0.25, 0.5, 0.75]:
		c.draw_arc(m, (r - 30.0) * k, 0, TAU, 96, Color(0.34, 0.35, 0), 1.3, true)
	for w: Array in [[r, 5.0], [r - 30.0, 2.4], [r + 7.0, 1.6]]:
		c.draw_arc(m, w[0], 0, TAU, 160, GOLD, w[1], true)
	for i in 120:
		var d := Vector2.from_angle(TAU * i / 120.0)
		c.draw_line(m + d * (r - 30.0), m + d * (r - (20.0 if i % 5 == 0 else 25.0)), GOLD, 1.8, true)
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0 - PI / 2
		_turned(c, _roman(i * 2 + 1), m + Vector2.from_angle(a) * (r - 11.0), a + PI / 2, 15, GOLD)
	var sun := m + Vector2.from_angle(lean + 1.2) * 44.0
	c.draw_arc(sun, r - 78.0, 0, TAU, 128, GOLD, 2.6, true)
	c.draw_arc(sun, r - 85.0, 0, TAU, 128, THIN, 1.4, true)
	for i in 36:
		var d := Vector2.from_angle(TAU * i / 36.0)
		c.draw_line(sun + d * (r - 85.0), sun + d * (r - 78.0), THIN, 1.4, true)
	for i in 90:
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * (r - 40.0)
		_star(c, m + p, rng.randf_range(1.6, 3.4), 4)
	for f: Array in figures:
		_figure(c, f[0], m + (f[1] as Vector2) * r, (f[2] as float) * r, f[3], 15)
	# The corners: a sun, a moon, a star and a comet, as on every honest map.
	_sun(c, box.position + Vector2(66, 70), 30.0)
	_crescent(c, box.position + Vector2(box.size.x - 66, 70), 30.0)
	_star(c, box.position + Vector2(64, box.size.y - 70), 36.0, 8)
	_comet(c, box.position + Vector2(box.size.x - 92, box.size.y - 56), Vector2(54, -44))
	_ring_text(c, title, box.position + Vector2(66, 70), 48.0, 11)

## The moon through its month, over a sea that rises to meet it.
static func _moons(c: Control) -> void:
	_frame(c, MOONS)
	var o := MOONS.position
	var hub := o + Vector2(341, 470)
	var under := PackedVector2Array([o + Vector2(20, 492)])
	for i in 65:
		var x := lerpf(20.0, 662.0, i / 64.0)
		under.append(o + Vector2(x, 424.0 - 34.0 * exp(-pow((x - 341.0) / 120.0, 2.0)) + 5.0 * sin(x * 0.12)))
	under.append(o + Vector2(662, 492))
	c.draw_colored_polygon(under, Color(0, 0.75, 0))
	c.draw_polyline(under.slice(1, 66), GOLD, 3.0, true)
	for k in 3:
		var wave := PackedVector2Array()
		for i in 65:
			var x := lerpf(24.0, 658.0, i / 64.0)
			wave.append(o + Vector2(x, 442.0 + 15.0 * k - (22.0 - 7.0 * k) * exp(-pow((x - 341.0) / 120.0, 2.0)) + 4.0 * sin(x * 0.12 + k)))
		c.draw_polyline(wave, THIN, 1.6, true)
	for i in 31:
		var a := PI + PI * (i + 0.5) / 31.0
		c.draw_line(hub + Vector2.from_angle(a) * 104.0, hub + Vector2.from_angle(a) * (236.0 if i % 2 == 0 else 180.0), Color(0.42, 0.2, 0), 1.4, true)
	c.draw_arc(hub, 302.0, PI * 1.03, PI * 1.97, 96, THIN, 1.6, true)
	c.draw_arc(hub, 250.0, PI * 1.05, PI * 1.95, 96, THIN, 1.6, true)
	for i in 9:
		var a := PI * (1.09 + 0.82 * i / 8.0)
		var at := hub + Vector2.from_angle(a) * 276.0
		_phase(c, at, 34.0 if i == 4 else 27.0, i / 8.0)
	_text(c, "OF MOONS AND TIDES", o + Vector2(341, 58), 34, GOLD)
	_text(c, "NO RELEASES AT FULL MOON", o + Vector2(341, 300), 19, GOLD)
	_star(c, o + Vector2(341, 338), 17.0, 8)
	_dust(c, Rect2(o + Vector2(26, 26), Vector2(630, 180)), 60, 3)

# --- pieces ------------------------------------------------------------------

static func _frame(c: Control, box: Rect2) -> void:
	# The circles of the mural run on into the charts below it.
	c.draw_rect(box, Color.BLACK)
	c.draw_rect(box.grow(-9.0), GOLD, false, 5.0, true)
	c.draw_rect(box.grow(-18.0), THIN, false, 1.8, true)

static func _figure(c: Control, id: String, at: Vector2, scale: float, turn: float, letters: int) -> void:
	var low := 0.0
	for stroke: Array in FIGURES[id]:
		var line := PackedVector2Array()
		for p: Array in stroke:
			line.append(at + Vector2(p[0], p[1]).rotated(turn) * scale)
		c.draw_polyline(line, GOLD, maxf(2.2, scale * 0.032), true)
		for p in line:
			low = maxf(low, p.y)
	var n := 0
	for stroke: Array in FIGURES[id]:
		for p: Array in stroke:
			_star(c, at + Vector2(p[0], p[1]).rotated(turn) * scale, scale * (0.15 if n % 3 == 0 else 0.1), 5 if n % 3 == 0 else 4)
			n += 1
	_text(c, id, Vector2(at.x, low + letters * 1.25), letters, GOLD)

static func _star(c: Control, at: Vector2, r: float, points: int) -> void:
	var p := PackedVector2Array()
	for i in points * 2:
		p.append(at + Vector2.from_angle(TAU * i / (points * 2) - PI / 2) * (r if i % 2 == 0 else r * 0.36))
	c.draw_colored_polygon(p, STAR)
	if r > 6.0:
		p.append(p[0])
		c.draw_polyline(p, STAR, 1.0, true)

static func _dust(c: Control, box: Rect2, count: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		_star(c, box.position + Vector2(rng.randf(), rng.randf()) * box.size, 1.8 + 5.0 * pow(rng.randf(), 4.0), 4)

static func _sun(c: Control, at: Vector2, r: float) -> void:
	for i in 16:
		var d := Vector2.from_angle(TAU * i / 16.0)
		var side := d.orthogonal() * r * 0.13
		c.draw_colored_polygon(PackedVector2Array([at + d * r * 0.62 + side, at + d * r * (1.25 if i % 2 == 0 else 1.0), at + d * r * 0.62 - side]), GOLD)
	c.draw_circle(at, r * 0.55, STAR, true, -1.0, true)

static func _crescent(c: Control, at: Vector2, r: float) -> void:
	var p := PackedVector2Array()
	for i in 33:
		p.append(at + Vector2.from_angle(PI * (0.5 + i / 32.0)) * r)
	for i in range(31, 0, -1):
		p.append(at + Vector2.from_angle(PI * (0.5 + i / 32.0)) * Vector2(r * 0.55, r))
	c.draw_colored_polygon(p, STAR)
	c.draw_polyline(p, STAR, 1.5, true)
	c.draw_arc(at, r, 0, TAU, 64, THIN, 1.6, true)

static func _comet(c: Control, at: Vector2, tail: Vector2) -> void:
	for i in 7:
		var off := tail.orthogonal().normalized() * (i - 3) * tail.length() * 0.045
		c.draw_line(at, at + tail * (1.0 - 0.07 * absf(i - 3.0)) + off * 1.6, GOLD if i % 2 == 1 else THIN, 2.0, true)
	_star(c, at, tail.length() * 0.13, 8)

## month runs from 0, new, over 0.5, full, to 1.
static func _phase(c: Control, at: Vector2, r: float, month: float) -> void:
	c.draw_circle(at, r, Color.BLACK, true, -1.0, true)
	var lit := PackedVector2Array()
	var s := 1.0 if month <= 0.5 else -1.0
	var edge := cos(TAU * month)
	for i in 25:
		var a := PI * (i / 24.0 - 0.5)
		lit.append(at + Vector2(cos(a) * s, sin(a)) * r)
	for i in range(23, 0, -1):
		var a := PI * (i / 24.0 - 0.5)
		lit.append(at + Vector2(cos(a) * s * edge, sin(a)) * r)
	if month > 0.02 and month < 0.98:
		c.draw_colored_polygon(lit, STAR)
	c.draw_arc(at, r + 3.0, 0, TAU, 64, GOLD, 2.4, true)

static func _text(c: Control, text: String, at: Vector2, size: int, color: Color) -> void:
	var font: Font = load(RoomKit.CINZEL)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string(font, at + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

static func _turned(c: Control, text: String, at: Vector2, angle: float, size: int, color: Color) -> void:
	c.draw_set_transform(at, angle)
	_text(c, text, Vector2.ZERO, size, color)
	c.draw_set_transform(Vector2.ZERO)

## Letters round a circle, read from outside, in the middle of the top.
static func _ring_text(c: Control, text: String, at: Vector2, r: float, size: int) -> void:
	for i in text.length():
		var a := -PI / 2 + (i - text.length() * 0.5 + 0.5) * size * 1.0 / r
		_turned(c, text[i], at + Vector2.from_angle(a) * r, a + PI / 2, size, GOLD)

static func _roman(n: int) -> String:
	var out := ""
	for step: Array in [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while n >= (step[0] as int):
			out += step[1]
			n -= step[0]
	return out

static func _cut(points: PackedVector2Array, box: Rect2) -> PackedVector2Array:
	var frame := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	var parts := Geometry2D.intersect_polygons(points, frame)
	return parts[0] if parts.size() > 0 else PackedVector2Array()
