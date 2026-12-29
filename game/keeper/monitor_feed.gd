extends Control
## Draws the pictures for the monitor wall, all nine into one sheet.

const TONES: Array[Color] = [Color("#9FD8C0"), Color("#C9C2A4"), Color("#9FC0DA")]
const MONO: Font = preload("res://assets/fonts/VT323.ttf")

var plan: FloorPlan
var cell := Vector2(384, 288)
var clock := 0.0

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var floors := plan.storeys.size() if plan else 0
	for i in 9:
		var at := Vector2(i % 3, i / 3) * cell
		draw_set_transform(at)
		var tone := TONES[(i * 5 + i / 3) % 3]
		# The top floors first, like in a lift. The last two tubes are always the gate and the well.
		var f := floors - 1 - i
		if i == 7:
			_well(tone)
		elif i == 8:
			_gate(tone)
		elif f >= 0:
			_gallery(f, tone, i)
		else:
			_nothing(tone, i)
	draw_set_transform(Vector2.ZERO)

func _caption(tone: Color, left: String, right: String) -> void:
	draw_rect(Rect2(0, 0, cell.x, 30), Color(0, 0, 0, 0.55))
	draw_string(MONO, Vector2(12, 23), left.left(26), HORIZONTAL_ALIGNMENT_LEFT, cell.x - 90, 26, tone)
	draw_string(MONO, Vector2(cell.x - 92, 23), right, HORIZONTAL_ALIGNMENT_RIGHT, 80, 26, tone)

## Looking down a hall: x and height in metres, z ahead.
func _p(x: float, y: float, z: float) -> Vector2:
	var s := 190.0 / (z + 0.6)
	return Vector2(cell.x * 0.5 + x * s, cell.y * 0.47 - (y - 2.0) * s)

func _gallery(f: int, tone: Color, i: int) -> void:
	draw_rect(Rect2(Vector2.ZERO, cell), Color(tone.r, tone.g, tone.b) * 0.035 + Color(0, 0, 0, 1))
	# Floor and walls, by bands that get darker with the distance.
	for b in range(6, -1, -1):
		var z0 := 0.5 + b * 1.8
		var z1 := z0 + 1.8
		var d := pow(0.80, b)
		var ground := Color(tone.r, tone.g, tone.b) * (0.20 * d) * (1.0 if b % 2 else 0.8)
		var wall := Color(tone.r, tone.g, tone.b) * (0.13 * d)
		ground.a = 1.0
		wall.a = 1.0
		draw_colored_polygon([_p(-2.4, 0, z0), _p(2.4, 0, z0), _p(2.4, 0, z1), _p(-2.4, 0, z1)], ground)
		for s: float in [-1.0, 1.0]:
			draw_colored_polygon([_p(s * 2.4, 0, z0), _p(s * 2.4, 0, z1), _p(s * 2.4, 4.4, z1), _p(s * 2.4, 4.4, z0)], wall)
		var arch := PackedVector2Array()
		for q in 13:
			var a := PI * q / 12.0
			arch.append(_p(cos(a) * 2.4, 2.9 + sin(a) * 1.5, z1))
		draw_polyline(arch, Color(tone, 0.55 * d), maxf(5.0 * d, 1.0), true)
	var ids: Array = []
	for slot in FloorPlan.slots_of(f):
		if plan.storeys[f].slots.has(slot):
			ids.append(plan.storeys[f].slots[slot])
	for n in mini(ids.size(), 8):
		_door(ids[n], n, tone)
	_walkers(ids, tone, f)
	_caption(tone, "%d %s" % [f, plan.storeys[f].title.to_upper()], "CAM%02d" % (i + 1))
	if fposmod(clock, 1.6) < 1.0:
		draw_circle(Vector2(16, cell.y - 18), 5, Color(1.0, 0.35, 0.25))
	draw_string(MONO, Vector2(28, cell.y - 11), Time.get_time_string_from_system(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(tone, 0.8))

func _door(id: String, n: int, tone: Color) -> void:
	var s := -1.0 if n % 2 == 0 else 1.0
	var z := 1.5 + (n / 2) * 2.5
	var state := KeepRoll.state_of(Store.session(id))
	var lit := {"needs_input": 0.95, "errored": 0.6, "working": 0.75, "process": 0.55, "done": 0.5}.get(state, 0.10) as float
	var c := Color(tone.r, tone.g, tone.b) * lit
	c.a = 1.0
	var leaf := PackedVector2Array()
	for q: Vector2 in [Vector2(0, 0), Vector2(0, 2.1), Vector2(0.25, 2.6), Vector2(0.6, 2.8), Vector2(0.95, 2.6), Vector2(1.2, 2.1), Vector2(1.2, 0)]:
		leaf.append(_p(s * 2.38, q.y, z + q.x))
	draw_colored_polygon(leaf, c)
	draw_polyline(leaf, Color(tone, 0.8), 1.5, true)
	if lit > 0.4:
		draw_colored_polygon([_p(s * 2.38, 0, z), _p(s * 2.38, 0, z + 1.2), _p(s * 1.1, 0, z + 1.5), _p(s * 0.9, 0, z - 0.1)], Color(tone, 0.22 * lit))
	var lamp := _p(s * 2.3, 3.15, z + 0.6)
	var r := maxf(60.0 / (z + 1.2) * 0.22, 2.0)
	if state == "needs_input":
		# A triangle, as everywhere else for "needs you".
		var up := 1.0 if Settings.calm or fposmod(clock, 0.8) < 0.5 else 0.35
		draw_colored_polygon([lamp + Vector2(0, -r * 1.6), lamp + Vector2(r * 1.5, r), lamp + Vector2(-r * 1.5, r)], Color(1.0, 0.72, 0.25, up))
	elif state != "":
		draw_circle(lamp, r * 0.8, Color(tone, 0.9 if lit > 0.4 else 0.3))
	if n < 4:
		var words := KeepRoll.label_of(Store.session(id)).to_upper()
		var at := _p(s * 2.3, 3.15, z + 0.6) + Vector2(0, -r * 2.4)
		var fs := 22 if n < 2 else 16
		var w := minf(MONO.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 120.0)
		at.x = clampf(at.x - w * 0.5, 6.0, cell.x - w - 6.0)
		draw_string(MONO, at, words, HORIZONTAL_ALIGNMENT_LEFT, 120, fs, Color(tone, 0.95))

## People who are at work are sometimes seen between two doors.
func _walkers(ids: Array, tone: Color, f: int) -> void:
	var up := 0
	for id: String in ids:
		for w: Dictionary in Store.session(id).get("windows", []):
			if w.get("agent") is Dictionary and w["agent"].get("state", "") in ["working", "needs_input"]:
				up += 1
	for n in mini(up, 3):
		var t := clock * (0.05 + 0.012 * n) + n * 0.37 + f * 0.21
		var z := 1.6 + 7.0 * absf(fposmod(t, 2.0) - 1.0)
		_figure(Vector3(sin(t * 5.0 + n) * 0.5 + (n - 1) * 0.9, 0, z), tone, clock * 7.0 + n)

func _figure(at: Vector3, tone: Color, step: float) -> void:
	var s := 190.0 / (at.z + 0.6)
	var foot := _p(at.x, 0, at.z)
	var c := Color(tone, 1.0).lerp(Color.WHITE, 0.2) * clampf(1.6 - at.z * 0.12, 0.4, 1.0)
	c.a = 1.0
	var swing := sin(step) * 0.16 * s
	draw_line(foot + Vector2(swing, 0), foot + Vector2(0, -0.85 * s), c, 0.13 * s)
	draw_line(foot + Vector2(-swing, 0), foot + Vector2(0, -0.85 * s), c, 0.13 * s)
	draw_line(foot + Vector2(0, -0.80 * s), foot + Vector2(0, -1.42 * s), c, 0.32 * s)
	draw_circle(foot + Vector2(0, -1.62 * s), 0.125 * s, c, true, -1.0, true)

## The well with the Core, from above.
func _well(tone: Color) -> void:
	draw_rect(Rect2(Vector2.ZERO, cell), Color(tone.r, tone.g, tone.b) * 0.05 + Color(0, 0, 0, 1))
	var c := cell * Vector2(0.5, 0.54)
	for r in 6:
		var a := 1.0 - r * 0.13
		draw_arc(c, 118.0 - r * 17.0, 0, TAU, 8 if r < 2 else 40, Color(tone, 0.7 * a), 5.0 - r * 0.6, true)
	var busy := 0
	for w in KeepRoll.people():
		busy += 1 if Store.agent(w).get("state", "") == "working" else 0
	var beat := 0.7 + 0.3 * sin(clock * (2.0 + minf(busy, 8) * 0.5)) if not Settings.calm else 0.85
	draw_circle(c, 26, Color(1.0, 0.62, 0.25, beat), true, -1.0, true)
	for i in 4:
		var d := Vector2.from_angle(clock * 0.25 + i * PI * 0.5)
		draw_line(c + d * 28, c + d * 60, Color(1.0, 0.62, 0.25, 0.4 * beat), 4.0, true)
	_caption(tone, "THE WELL", "%d BUSY" % busy)

## The gate, seen from the hall.
func _gate(tone: Color) -> void:
	draw_rect(Rect2(Vector2.ZERO, cell), Color(tone.r, tone.g, tone.b) * 0.05 + Color(0, 0, 0, 1))
	var c := Vector2(cell.x * 0.5, cell.y - 34)
	var arch := PackedVector2Array([c + Vector2(-78, 0), c + Vector2(-78, -110)])
	for i in 13:
		var a := PI - PI * i / 12.0
		arch.append(c + Vector2(cos(a) * 78, -110 - sin(a) * 78))
	arch.append(c + Vector2(78, 0))
	draw_colored_polygon(arch, Color(tone.r, tone.g, tone.b) * 0.12 + Color(0, 0, 0, 1))
	draw_circle(c + Vector2(34, -128), 14, Color(tone, 0.95), true, -1.0, true)
	for x in range(-3, 4):
		var top := -110.0 - sqrt(maxf(78.0 * 78.0 - x * x * 484.0, 0.0))
		draw_line(c + Vector2(x * 22, 0), c + Vector2(x * 22, top), Color(tone, 0.45), 4.0)
	for y: float in [-28.0, -68.0, -108.0]:
		draw_line(c + Vector2(-76, y), c + Vector2(76, y), Color(tone, 0.45), 4.0)
	draw_polyline(arch, Color(tone, 0.9), 5.0, true)
	draw_line(Vector2(0, c.y), Vector2(cell.x, c.y), Color(tone, 0.5), 3.0)
	for s: float in [-1.0, 1.0]:
		draw_circle(c + Vector2(s * 122, -118), 9 + 1.5 * sin(clock * 9.0 + s), Color(1.0, 0.70, 0.35), true, -1.0, true)
		draw_line(c + Vector2(s * 122, -108), c + Vector2(s * 122, -84), Color(tone, 0.7), 5.0)
	_caption(tone, "GATE", "SHUT")

func _nothing(tone: Color, i: int) -> void:
	draw_rect(Rect2(Vector2.ZERO, cell), Color(0.01, 0.012, 0.012))
	for n in 26:
		var y := fposmod(n * 37.0 + clock * 90.0 + i * 53.0, cell.y)
		draw_line(Vector2(0, y), Vector2(cell.x, y), Color(tone, 0.05 + 0.05 * (n % 3)), 2.0)
	draw_string(MONO, Vector2(0, cell.y * 0.5 + 6), "NOT BUILT YET", HORIZONTAL_ALIGNMENT_CENTER, cell.x, 36, Color(tone, 0.75))
	draw_string(MONO, Vector2(0, cell.y * 0.5 + 36), "OPEN MORE SESSIONS", HORIZONTAL_ALIGNMENT_CENTER, cell.x, 24, Color(tone, 0.5))
