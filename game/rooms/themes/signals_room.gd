extends RoomTheme
## A listening post. Red darkroom lamps, a wall of receivers, and the world on dark glass with every link that is up.
## The busier the session, the more links, the faster the tape.

const Kit := preload("res://rooms/kit_tech.gd")
const RED := Color("#FF2A14")
const BLUE := Color("#59B4FF")
const MAP_CELLS := Vector2i(224, 88)
## Land seen from 78 N to 56 S, one bit for each cell, deflated. From Natural Earth (public domain).
const LAND := "eNqFlL1uE0EQx+e44DOS4SIFgYvgMxIPkJIi5ELFaxhBSeEySEl2oxQpQwmVi5Q8AGUOUaQAiQYJCqRcKkBCwhYROmBzw+7Ofp2dmCmyF/92Znb+M7sAAANY2R4jYgrQAmU8Bms8/5hDpZm0MQAyKA" \
	+ "3egPIGlJYtQ4GZ8xNsDaMCkba2ukLGV2GjAuATW8GUmPyp9RmVMeWEkxFu3c0liwCqDApiiJtxLf/+Fbe2uE5S4wt0lgu9ZGIHk3V5wtCWadlnnME28MPD2jNVl9pSQQ5dKN8Hbgz0vpwnsCbTVV8C" \
	+ "lkH9Qy+Z9JLsyKOTBCpZhfQbRaruas+h13LvICpVaC3KkB/4ZD2ARSmflIRYeeKT9XQb5OdIC/2uFJ5d0+pqplT5/tsfJWpZhpqVZwEDx9iS20VmequTbCi/QBTjV9kY6lRIguYhi4m9ytClt2ykPp" \
	+ "4fi9iwNPZMz5E4mESrFHMniJlodvsXMsOCmDqE6D827A03bGxLFfCoJva2mGaLDD7QUY5ODFMl0yammyJtb9XeB5pUJZBlScuz3LCf30x5l+yFOMN7Xlhi7rLU6QqtSsgp9ift2wE4phoSx049O8TT" \
	+ "oHvSvtK2QodMVdYrjhXJwDKGWWXLJZbuRkYDycZ5fdMzvh93rV+dlplY8gwwWjcMRVKmVdz2TEQ2H55FRVIl7TCh1RyfQhGXacDAs0yzbsA69iy4J9+RPmlhrF3HZjxRsdZiwMZaQfPmJH0YBIxr5Q" \
	+ "1bWG8woDeqoi4XEDcYmpMq9ozHjZh60gpzD0+igBWOqbzl+GWTxbSo8xaTywsNlvotfHL1SYOhD813O8JnLGlGuOl4fL180PCLXSnQMZ2xNRimYw3nMLgD3VAX/at7c5qaIYSsF53D7tPZeoGiQjOZ" \
	+ "9iHVlPkbod4DYhtBr13jGbVxDsvvmhTpDKuJydgZD1jWZPn0oEnWbbwchumC6gwuZCJ18ob1Rf9jVWIlZCGjxcjIqpDRd2X+lZc+YGmzZ0XARNZkPAN3z8SUn7zJw+Zr0DB3d8U06fhpmmFtSY1tzo" \
	+ "6X6+7aLHPTtA0X21qYacp6c/x67YvZ6hy/4Tm//QO72xIk"
## Longitude and latitude of the stations on the map.
const NODES: Array[Vector2] = [Vector2(-123, 49), Vector2(-118, 34), Vector2(-74, 41), Vector2(-47, -23), Vector2(-22, 64), Vector2(0, 51), Vector2(3, 6), Vector2(18, -33),
	Vector2(13, 52), Vector2(37, -1), Vector2(55, 25), Vector2(73, 19), Vector2(104, 1), Vector2(140, 36), Vector2(151, -33), Vector2(37, 56)]
const LINKS: Array[Vector2i] = [Vector2i(2, 5), Vector2i(1, 13), Vector2i(5, 8), Vector2i(0, 2), Vector2i(8, 10), Vector2i(3, 6), Vector2i(11, 12), Vector2i(4, 2), Vector2i(12, 14),
	Vector2i(7, 9), Vector2i(8, 15), Vector2i(13, 12), Vector2i(1, 3), Vector2i(10, 9), Vector2i(15, 13), Vector2i(5, 6)]

var _pulse := Kit.Pulse.new()
var _screens: Kit.Cards
var _dials: Kit.Cards
var _lamps: Kit.Cards
var _faces: Kit.Cards
var _clocks: Kit.Cards
var _sheets: Kit.Cards
var _clock_mat: ShaderMaterial
var _reels: Array[Node3D] = []
var _printers: Array[Node3D] = []
var _loops: Array[Node3D] = []
var _phone: Node3D
var _phone_home := Transform3D.IDENTITY
var _map_light: OmniLight3D
var _scope_light: OmniLight3D
var _side: Array[OmniLight3D] = []
var _title: Label3D
var _title_at: Vector3
var _title_wide := 0.0
var _motto: Label3D             ## the small line under the name
var _air: Label3D
var _time := 0.0
var _day := 0.0
var _front := 0.0
var _half := 6.0
var _rng := RandomNumberGenerator.new()


func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("painted_concrete", 2.8, Color("#93A09A")), "floor": Mats.get_mat("checkered_pavement_tiles", 3.2, Color("#A8A29C"), 0.55),
		"ceiling": Mats.get_mat("concrete_wall_006", 2.4, Color("#84807C")), "trim": Mats.get_mat("concrete_wall_006", 1.4, Color("#5E6266")),
		"ceiling_kind": "flat", "height": 4.5, "windows": 0, "sign": "none", "rule": "Loose lips drop packets."}

func mood() -> Dictionary:
	return {"ambient": Color("#46343C"), "ambient_energy": 0.95, "fog": Color("#94605A"), "fog_density": 0.022, "fog_emission": Color("#120304"), "exposure": 1.25}

func idle_spots() -> Array:
	return [
		{"transform": Kit.at(-1.7, 0, _front + 0.1), "anim": "look"},
		{"transform": Kit.at(1.8, 0, _front + 0.2, -0.3), "anim": "stand"},
		{"transform": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-_half + 1.75, 0, -2.4)), "anim": "stand"},
	]

func set_activity(level: float) -> void:
	_pulse.aim(level)


func dress(focal: AABB, strips: Array[AABB]) -> void:
	_rng.seed = 1997
	_pulse.jump(0.3)
	_screens = Kit.Cards.new(_pulse.shader(Kit.SCREEN))
	_dials = Kit.Cards.new(_pulse.shader(Kit.DIAL))
	_lamps = Kit.Cards.new(_pulse.shader(Kit.LAMP))
	_faces = Kit.Cards.new(_pulse.shader(Kit.RACK))
	_clock_mat = _pulse.shader(CLOCK)
	_clocks = Kit.Cards.new(_clock_mat)
	_sheets = Kit.Cards.new(_pulse.shader(SHEET))
	_front = focal.position.z + 2.75
	_half = focal.size.x * 0.5
	var now := Time.get_time_dict_from_system()
	_day = now["hour"] * 3600.0 + now["minute"] * 60.0 + now["second"]
	var b := Kit.Build.new()
	_map(b, focal)
	await Breath.take()
	_consoles(b, focal)
	await Breath.take()
	_radar_table(b, focal)
	await Breath.take()
	_overhead(b, focal, strips)
	await Breath.take()
	# Both stand clear of the pilasters.
	_dispatch(b, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-_half + 0.15, 0, focal.position.z + 2.7)), focal.size.y)
	await Breath.take()
	_plan(b, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(_half - 0.15, 2.05, focal.position.z + 2.7)))
	await Breath.take()
	_left(b, Kit.Strip.new(strips[0]))
	await Breath.take()
	_right(b, Kit.Strip.new(strips[1]))
	await Breath.take()
	_lights(b, focal, strips)
	await Breath.take()
	b.commit(self, "Works")
	await Breath.take()
	_screens.commit(self, "Screens")
	_dials.commit(self, "Dials")
	_lamps.commit(self, "Lamps")
	_faces.commit(self, "Faces")
	_clocks.commit(self, "Clocks")
	_sheets.commit(self, "Sheets")

func set_name_sign(words: String, small: String) -> void:
	Kit.write_name(_title, _motto, _title_at, _title_wide, 0.46, words.to_upper(), small)


#region the back wall

func _map(b: Kit.Build, focal: AABB) -> void:
	var z := focal.position.z
	var top := focal.size.y - 0.74
	var low := 1.42
	var h := top - low
	var w := minf(focal.size.x - 2.9, h * 2.75)
	var c := Vector3(0, (top + low) * 0.5, z + 0.3)
	var steel := Kit.paint(Color("#23282C"), 0.25, 0.2)
	b.box(steel, Kit.at(0, c.y, z + 0.13), Vector3(w + 0.24, h + 0.24, 0.26), 0.02)
	for s: float in [-1.0, 1.0]:
		b.box(steel, Kit.at(s * (w * 0.5 + 0.09), c.y, z + 0.3), Vector3(0.18, h + 0.36, 0.14), 0.02)
		b.box(steel, Kit.at(0, c.y + s * (h * 0.5 + 0.09), z + 0.3), Vector3(w + 0.1, 0.18, 0.14), 0.02)
	Kit.bolts(b, Kit.steel(), Vector3(-w * 0.5, low - 0.09, z + 0.37), Vector3(w * 0.5, low - 0.09, z + 0.37), Vector3.BACK, 17, 0.013)
	var glass := QuadMesh.new()
	glass.size = Vector2(w, h)
	var m := MeshInstance3D.new()
	m.name = "Map"
	m.mesh = glass
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var nodes := PackedVector2Array()
	for n in NODES:
		nodes.append(Vector2((n.x + 180.0) / 360.0, (78.0 - n.y) / 134.0))
	var from := PackedVector2Array()
	var to := PackedVector2Array()
	for l in LINKS:
		from.append(nodes[l.x])
		to.append(nodes[l.y])
	# The glass is wider or lower than the map: cut the poles, never stretch the land.
	var tall := (w / h) / (360.0 / 134.0)
	var map := _pulse.shader(MAP, {"land": _land(), "cells": Vector2(MAP_CELLS), "ink": BLUE, "from": from, "to": to, "crop": 1.0 / tall if tall > 1.0 else 1.0, "aspect": w / h})
	dye(func(ink: Color) -> void: map.set_shader_parameter("hot", ink))
	m.material_override = map
	m.position = c
	add_child(m)
	# Names on the glass.
	Kit.text(self, Kit.at(-0.045 * w, c.y - 0.27 * h, c.z + 0.012), "HERE BE\nDAEMONS", "terminal", w * 0.12, 0.24, Color(0.45, 0.75, 1.0) * 1.2, false)
	Kit.text(self, Kit.at(0.425 * w, c.y - 0.42 * h, c.z + 0.012), "YOU ARE HERE\n(PROBABLY)", "terminal", w * 0.13, 0.24, Color(1.0, 0.35, 0.2) * 1.3, false)
	_title_wide = minf(w * 0.72, 4.6)
	_title = Kit.light_box(b, self, Kit.at(0, top + 0.42, z + 0.18), _title_wide, 0.46, " ", Color("#A06050"))
	_title_at = _title.position
	_motto = Kit.text(self, _title.transform, " ", "sign", 1.0, 0.2, Color("#E8D9B8"), false)
	dye(func(ink: Color) -> void:
		_title.modulate = ink * 2.2
		_title.outline_modulate = _title.modulate)
	# Receivers from the bench to the ceiling on both sides.
	var gap := focal.size.x * 0.5 - w * 0.5 - 0.42
	var cols := maxi(1, int(gap / 0.58))
	var cw := gap / cols
	for s: float in [-1.0, 1.0]:
		var x0 := s * (w * 0.5 + 0.24)
		b.box(steel, Kit.at(x0 + s * gap * 0.5, 0.42, z + 0.36), Vector3(gap, 0.84, 0.7), 0.02)
		for k in cols:
			_faces.add(Kit.at(x0 + s * (k + 0.5) * cw, 0.44, z + 0.713), Vector2(cw * 0.86, 0.62), Palette.AMBER, Color(k % 3, _rng.randf(), cw * 0.86 / 0.62, 0))
		for k in cols:
			var y := 0.86
			while y < focal.size.y - 0.55:
				var u := minf([0.30, 0.36, 0.42][_rng.randi() % 3], focal.size.y - 0.35 - y)
				_radio(b, Kit.at(x0 + s * (k + 0.5) * cw, y + u * 0.5, z + 0.02), cw - 0.02, u - 0.02, 0.44 + _rng.randf() * 0.1)
				y += u
		Kit.solid(self, Kit.at(x0 + s * gap * 0.5, 1.4, z + 0.36), Vector3(gap, 2.8, 0.75))
	# Patch field under the map
	b.box(steel, Kit.at(0, 0.62, z + 0.2), Vector3(w + 0.2, 1.24, 0.4), 0.015)
	var n := int(w / 0.9)
	for k in n:
		_faces.add(Kit.at((k - (n - 1) * 0.5) * w / n, 1.02, z + 0.403), Vector2(w / n * 0.94, 0.42), RED if k % 3 == 1 else Palette.AMBER, Color(1, _rng.randf(), w / n * 0.94 / 0.42, 0))
	for k in 16:
		var x := _rng.randf_range(-w * 0.45, w * 0.45)
		_cord(b, Vector3(x, 1.02 + _rng.randf_range(-0.15, 0.15), z + 0.42), Vector3(clampf(x + _rng.randf_range(-1.3, 1.3), -w * 0.47, w * 0.47), 1.02 + _rng.randf_range(-0.15, 0.15), z + 0.42), _rng.randf_range(0.12, 0.42))

func _cord(b: Kit.Build, from: Vector3, to: Vector3, drop: float) -> void:
	var mat := Mats.plain([Color("#A3231A"), Color("#D8A21A"), Color("#24506E"), Color("#1A1B1E"), Color("#C9C2AE")][_rng.randi() % 5], 0.6)
	var pts := Kit.sag(from, to, drop, 12)
	for i in pts.size():
		var t := float(i) / (pts.size() - 1)
		pts[i] += Vector3(0, 0, sin(t * PI) * 0.08 + 0.03)
	b.tube(mat, pts, 0.011, 6)
	for p: Vector3 in [from, to]:
		b.cylinder(mat, Kit.along(p, Vector3.BACK), 0.016, 0.05, 8)

func _land() -> ImageTexture:
	var bits := Marshalls.base64_to_raw(LAND).decompress(MAP_CELLS.x * MAP_CELLS.y / 8, FileAccess.COMPRESSION_DEFLATE)
	var bytes := PackedByteArray()
	bytes.resize(MAP_CELLS.x * MAP_CELLS.y)
	for i in bytes.size():
		bytes[i] = 255 if bits[i >> 3] & (1 << (i & 7)) else 0
	return ImageTexture.create_from_image(Image.create_from_data(MAP_CELLS.x, MAP_CELLS.y, false, Image.FORMAT_R8, bytes))

## One receiver. Four fronts, and any paint the army had left over.
func _radio(b: Kit.Build, t: Transform3D, w: float, h: float, d: float) -> void:
	var color := [Color("#4C5A45"), Color("#3C4348"), Color("#6A675A"), Color("#2B3034"), Color("#59503C"), Color("#46606A")][_rng.randi() % 6] as Color
	b.box(Kit.paint(color, 0.4), t.translated_local(Vector3(0, 0, d * 0.5)), Vector3(w, h, d), 0.012)
	var f := t.translated_local(Vector3(0, 0, d))
	b.box(Kit.paint(color.darkened(0.35), 0.3), f, Vector3(w - 0.05, h - 0.05, 0.016), 0.004)
	var front := f.translated_local(Vector3(0, 0, 0.009))
	for s: float in [-1.0, 1.0]:
		b.tube(Kit.steel(), PackedVector3Array([front * Vector3(s * (w * 0.5 - 0.035), -h * 0.28, 0), front * Vector3(s * (w * 0.5 - 0.035), -h * 0.28, 0.04), front * Vector3(s * (w * 0.5 - 0.035), h * 0.28, 0.04), front * Vector3(s * (w * 0.5 - 0.035), h * 0.28, 0)]), 0.006, 5)
	match _rng.randi() % 4:
		0:
			# Tuning scale, big knob
			_screens.add(front.translated_local(Vector3(-w * 0.08, h * 0.16, 0.004)), Vector2(w * 0.56, h * 0.26), Palette.AMBER, Kit.screen_data(Kit.Tube.LEVEL, _rng.randf(), 5.0))
			_knob(b, front.translated_local(Vector3(-w * 0.12, -h * 0.18, 0)), h * 0.17)
			for k in 3:
				_knob(b, front.translated_local(Vector3(w * (0.12 + 0.11 * k), -h * 0.2, 0)), h * 0.06)
			Kit.lamp(b, _lamps, front.translated_local(Vector3(w * 0.34, h * 0.2, 0)), 0.013, RED, Kit.lamp_data(Kit.Lamp.CHATTER, _rng.randf(), 0.6))
		1:
			# Scope and louvre
			var r := h * 0.33
			b.lathe(Kit.iron(), front * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-w * 0.2, 0, 0)), PackedVector2Array([Vector2(r * 1.2, 0), Vector2(r * 1.2, 0.025), Vector2(r * 1.04, 0.035), Vector2(r, 0.006)]), 24)
			_screens.add(front.translated_local(Vector3(-w * 0.2, 0, 0.007)), Vector2(r, r) * 2.0, [BLUE, Color("#59E08B"), Palette.AMBER][_rng.randi() % 3], Kit.screen_data(Kit.Tube.RADAR, _rng.randf(), 1.0))
			_faces.add(front.translated_local(Vector3(w * 0.22, h * 0.14, 0.003)), Vector2(w * 0.32, h * 0.42), Color.WHITE, Color(2, 0, 1.4, 0))
			for k in 3:
				_knob(b, front.translated_local(Vector3(w * (0.12 + 0.1 * k), -h * 0.24, 0)), h * 0.06)
		2:
			# Meters and switches
			for k in 2:
				Kit.gauge(b, _dials, front.translated_local(Vector3(w * (-0.24 + 0.27 * k), h * 0.1, -0.004)), h * 0.2, Kit.dial_data(0.12 + _rng.randf() * 0.2, 0.55, 0.3, _rng.randf()))
			for k in 6:
				var p := front.translated_local(Vector3(w * (-0.32 + 0.115 * k), -h * 0.3, 0))
				b.cylinder(Kit.iron(), Kit.along(p.origin, p.basis.z), 0.011, 0.008, 8)
				b.rod(Kit.steel(), p.origin, p * Vector3(0, 0.02 if _rng.randf() < 0.5 else -0.02, 0.026), 0.004, 5)
			for k in 3:
				Kit.lamp(b, _lamps, front.translated_local(Vector3(w * 0.33, h * (0.24 - 0.14 * k), 0)), 0.012, [RED, Palette.AMBER, Color("#3BE07A")][k], Kit.lamp_data(Kit.Lamp.CHATTER, _rng.randf(), _rng.randf()))
		_:
			# Loudspeaker and a spectrum strip
			b.lathe(Kit.rubber(), front * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-w * 0.2, 0, 0)), PackedVector2Array([Vector2(h * 0.38, 0.0), Vector2(h * 0.38, 0.012), Vector2(h * 0.33, 0.016), Vector2(h * 0.14, -0.01), Vector2(h * 0.08, 0.002), Vector2(0, 0.008)]), 20)
			for k in 5:
				b.rod(Kit.steel(), front * Vector3(-w * 0.2 - h * 0.34, h * (-0.24 + 0.12 * k), 0.02), front * Vector3(-w * 0.2 + h * 0.34, h * (-0.24 + 0.12 * k), 0.02), 0.004, 4)
			_screens.add(front.translated_local(Vector3(w * 0.22, h * 0.14, 0.004)), Vector2(w * 0.32, h * 0.34), Color("#59E08B"), Kit.screen_data(Kit.Tube.SPECTRUM, _rng.randf(), 1.3))
			for k in 2:
				_knob(b, front.translated_local(Vector3(w * (0.15 + 0.14 * k), -h * 0.22, 0)), h * 0.08)

func _knob(b: Kit.Build, t: Transform3D, r: float) -> void:
	var out := t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
	b.lathe(Mats.plain(Color("#101113"), 0.4), out, PackedVector2Array([Vector2(r * 1.3, 0), Vector2(r * 1.3, r * 0.15), Vector2(r, r * 0.25), Vector2(r * 0.92, r * 0.9), Vector2(r * 0.8, r), Vector2(0, r)]), 14)
	b.box(Mats.plain(Color("#D8D0B8"), 0.5), t * Transform3D(Basis(Vector3.BACK, _rng.randf_range(-2.2, 2.2)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, r * 0.55, r)), Vector3(r * 0.13, r * 0.6, 0.002))

#endregion


#region the floor of the post

## Three desks in a shallow arc, low enough that the map stays in view.
func _consoles(b: Kit.Build, focal: AABB) -> void:
	var z := focal.position.z + 1.35
	var reach := focal.size.x * 0.5 - 1.2
	var w := minf(2.3, reach * 2.0 / 3.0 - 0.1)
	for k in 3:
		var s := k - 1
		var t := Transform3D(Basis(Vector3.UP, -s * 0.30), Vector3(s * (w + 0.02) * 0.99, 0, z + absf(s) * w * 0.17))
		_console(b, t, w, k)

func _console(b: Kit.Build, t: Transform3D, w: float, which: int) -> void:
	var body := Kit.paint(Color("#4C5A5C"), 0.4, 0.1)
	var dark := Kit.paint(Color("#1B1E21"), 0.2, 0.2)
	var side := PackedVector2Array([Vector2(-0.35, 0), Vector2(0.18, 0), Vector2(0.18, 0.66), Vector2(0.46, 0.72), Vector2(0.46, 0.77), Vector2(0.10, 0.86), Vector2(-0.10, 1.24), Vector2(-0.35, 1.28)])
	var turn := t * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.ZERO)
	b.extrude(body, turn, side, w - 0.06)
	for s: float in [-1.0, 1.0]:
		b.extrude(dark, turn.translated_local(Vector3(0, 0, s * (w * 0.5 - 0.02))), side, 0.04)
	var up := t * Transform3D(Basis(Vector3.RIGHT, -0.485), Vector3(0, 1.05, 0.004))
	b.box(dark, up, Vector3(w - 0.12, 0.38, 0.012), 0.004)
	var kinds: Array = [[Kit.Tube.WATERFALL, Kit.Tube.TEXT, Kit.Tube.SCOPE], [Kit.Tube.SPECTRUM, Kit.Tube.TEXT, Kit.Tube.WATERFALL], [Kit.Tube.SCOPE, Kit.Tube.SNOW, Kit.Tube.TEXT]][which]
	for k in 3:
		var p := up.translated_local(Vector3((k - 1) * w * 0.25 - w * 0.06, 0.02, 0.01))
		b.box(Kit.iron(), p, Vector3(w * 0.225, 0.32, 0.026), 0.008)
		_screens.add(p.translated_local(Vector3(0, 0, 0.0145)), Vector2(w * 0.2, 0.27), [BLUE, Palette.AMBER, Color("#59E08B")][(k + which) % 3], Kit.screen_data(kinds[k], _rng.randf(), w * 0.2 / 0.27))
	for k in 2:
		Kit.gauge(b, _dials, up.translated_local(Vector3(w * 0.37, 0.09 - k * 0.17, 0.006)), 0.072, Kit.dial_data(0.15, 0.6, 0.35, _rng.randf()))
	var top := t * Transform3D(Basis(Vector3.RIGHT, 0.245), Vector3(0, 0.822, 0.28))
	b.box(dark, top, Vector3(w - 0.12, 0.01, 0.3), 0.004)
	for k in 26:
		var x := (int(k % 13) - 6) * w * 0.045 - w * 0.13
		b.box(Mats.plain([Color("#D8D0B8"), Color("#A3231A"), Color("#D8D0B8"), Color("#3A444A")][_rng.randi() % 4], 0.45), top.translated_local(Vector3(x, 0.014, -0.05 + int(k / 13.0) * 0.1)), Vector3(0.045, 0.024, 0.045), 0.007)
	for k in 4:
		_knob(b, top * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(w * (0.24 + 0.055 * k), 0.006, 0.0)), 0.022)
	_headphones(b, t * Transform3D(Basis(Vector3.UP, 0.5 + which) * Basis(Vector3.RIGHT, -PI / 2 + 0.1), Vector3(w * (0.30 - 0.32 * which), 1.31, -0.2)), t * Vector3(w * 0.3, 0.86, 0.12))
	Kit.solid(self, t.translated_local(Vector3(0, 0.6, 0.05)), Vector3(w, 1.2, 0.85))

## Lies or hangs with the band along +Y. The coil goes to `plug`.
func _headphones(b: Kit.Build, t: Transform3D, plug: Vector3) -> void:
	var black := Mats.plain(Color("#141416"), 0.55)
	var band := PackedVector3Array()
	for k in 15:
		var a := PI * k / 14.0
		band.append(t * Vector3(cos(a) * 0.085, 0.05 + sin(a) * 0.1, 0))
	b.tube(black, band, 0.011, 8)
	for s: float in [-1.0, 1.0]:
		var cup := t * Transform3D(Basis(Vector3.BACK, -s * PI / 2), Vector3(s * 0.062, 0.03, 0))
		b.lathe(black, cup, PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0), Vector2(0.046, 0.008), Vector2(0.046, 0.026), Vector2(0.03, 0.044), Vector2(0, 0.046)]), 16)
		b.cylinder(Kit.steel(), cup.translated_local(Vector3(0, 0.044, 0)), 0.018, 0.005, 12)
	var from := t * Vector3(-0.09, 0.0, 0)
	var coil := PackedVector3Array()
	var line := Kit.sag(from, plug, 0.03, 60)
	for i in line.size():
		var a := i * 1.7
		coil.append(line[i] + Vector3(cos(a), sin(a), 0) * 0.011)
	b.tube(black, coil, 0.0035, 4)

## A round table with a radar tube a metre wide, turned up to whoever comes in.
func _radar_table(b: Kit.Build, focal: AABB) -> void:
	var c := Vector3(0, 0, focal.position.z + 3.75)
	var t := Transform3D(Basis.IDENTITY, c)
	var body := Kit.paint(Color("#3C484E"), 0.4, 0.15)
	b.lathe(body, t, PackedVector2Array([Vector2(0, 0), Vector2(0.62, 0), Vector2(0.62, 0.08), Vector2(0.5, 0.12), Vector2(0.36, 0.2), Vector2(0.36, 0.62), Vector2(0.5, 0.74)]), 8, PI / 8)
	var tilt := t * Transform3D(Basis(Vector3.RIGHT, 0.42), Vector3(0, 0.86, 0))
	b.lathe(body, tilt, PackedVector2Array([Vector2(0.3, -0.2), Vector2(0.66, -0.06), Vector2(0.74, -0.04), Vector2(0.74, 0.04), Vector2(0.70, 0.07), Vector2(0.60, 0.07), Vector2(0.56, 0.035)]), 40)
	b.ring(Kit.brass(), tilt.translated_local(Vector3(0, 0.07, 0)), 0.655, 0.012, 40, 6)
	for k in 12:
		var a := TAU * k / 12.0
		b.cylinder(Kit.steel(), tilt.translated_local(Vector3(cos(a) * 0.655, 0.068, sin(a) * 0.655)), 0.012, 0.018, 6)
	_screens.add(tilt * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.045, 0)), Vector2(1.14, 1.14), BLUE, Kit.screen_data(Kit.Tube.RADAR, 0.37, 1.0))
	for k in 5:
		_knob(b, tilt * Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3((k - 2) * 0.13, 0, 0.735)), 0.022)
	Kit.sign_plate(b, self, t * Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(0, 0.4, 0.338)), 0.29, 0.16, "caution", "", "NOT A PIZZA OVEN")
	Kit.prop(self, "modified_thermos", t.translated_local(Vector3(0.95, 0, -0.1)), 0.9)
	Kit.solid_round(self, c, 0.72, 1.1)

## Tube post, for messages that do not trust the air. Capsules rush through the glass.
func _dispatch(b: Kit.Build, t: Transform3D, ceiling: float) -> void:
	var body := Kit.paint(Color("#4C5A5C"), 0.4, 0.1)
	var glass := _pulse.shader(TUBE_POST, {"ink": Color("#FFC27A"), "middle": t.origin.z})
	b.box(body, t.translated_local(Vector3(0, 0.45, 0.26)), Vector3(1.8, 0.9, 0.5), 0.025)
	b.box(body, t.translated_local(Vector3(0, 1.08, 0.16)), Vector3(1.8, 0.40, 0.3), 0.02)
	b.box(Mats.get_mat("dark_wooden_planks", 1.0, Color("#B09478")), t.translated_local(Vector3(0, 0.92, 0.30)), Vector3(1.88, 0.05, 0.62), 0.01)
	var words := ["INBOX", "URGENT", "SPAM", "/DEV/NULL", "DEAD LETTERS"]
	for k in 5:
		var x := (k - 2) * 0.345
		var p := t.translated_local(Vector3(x, 0, 0.17))
		for y: float in [1.27, 2.35, ceiling - 0.52]:
			b.lathe(Kit.brass(), p.translated_local(Vector3(0, y, 0)), PackedVector2Array([Vector2(0.064, 0), Vector2(0.088, 0.01), Vector2(0.088, 0.045), Vector2(0.078, 0.055), Vector2(0.078, 0.09), Vector2(0.064, 0.10)]), 18)
			b.box(Kit.iron(), p.translated_local(Vector3(0, y + 0.05, -0.1)), Vector3(0.05, 0.04, 0.16))
		b.lathe(glass, p, PackedVector2Array([Vector2(0.066, 1.3), Vector2(0.066, ceiling)]), 16)
		var flap := t.translated_local(Vector3(x, 1.10, 0.315))
		b.lathe(Kit.brass(), Kit.along(flap.origin, flap.basis.z), PackedVector2Array([Vector2(0.105, 0), Vector2(0.105, 0.012), Vector2(0.09, 0.02), Vector2(0, 0.02)]), 22)
		b.box(Kit.iron(), flap.translated_local(Vector3(0, -0.055, 0.028)), Vector3(0.06, 0.012, 0.03), 0.004)
		Kit.sign_plate(b, self, t.translated_local(Vector3(x, 0.72, 0.512)), 0.31, 0.11, "slate", "", words[k])
		Kit.lamp(b, _lamps, flap.translated_local(Vector3(0.12, 0.11, 0)), 0.013, RED if k == 1 else Palette.AMBER, Kit.lamp_data(Kit.Lamp.BLINK, _rng.randf(), _rng.randf()))
	for k in 4:
		var c := t * Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.6, 0.6)) * Basis(Vector3.BACK, PI / 2), Vector3(-0.5 + k * 0.36, 1.0, 0.46))
		b.lathe(Kit.brass(), c, PackedVector2Array([Vector2(0, -0.10), Vector2(0.052, -0.10), Vector2(0.052, -0.07), Vector2(0.045, -0.06), Vector2(0.045, 0.06), Vector2(0.052, 0.07), Vector2(0.052, 0.10), Vector2(0, 0.10)]), 16)
	Kit.solid(self, t.translated_local(Vector3(0, 0.65, 0.28)), Vector3(1.9, 1.3, 0.6))

## The frequency plan: every band has an owner.
func _plan(b: Kit.Build, t: Transform3D) -> void:
	b.box(Kit.iron(), t.translated_local(Vector3(0, 0, 0.02)), Vector3(2.72, 1.72, 0.05), 0.01)
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 1.6)
	m.name = "Plan"
	m.mesh = q
	m.material_override = _pulse.shader(PLAN)
	m.transform = t.translated_local(Vector3(0, 0, 0.048))
	add_child(m)
	Kit.text(self, t.translated_local(Vector3(-0.42, 0.66, 0.052)), "FREQUENCY PLAN", "sign", 1.6, 0.26, Color("#1B1A18"))
	Kit.text(self, t.translated_local(Vector3(0.86, 0.66, 0.052)), "ALL TAKEN. TRY SMOKE.", "note", 0.74, 0.12, Color("#8C1D12"))
	var arm := t.translated_local(Vector3(0, 1.02, 0.34))
	b.tube(Kit.brass(), PackedVector3Array([t * Vector3(0, 0.86, 0.03), t * Vector3(0, 1.06, 0.12), arm * Vector3(0, 0.02, 0)]), 0.012, 8)
	b.box(Kit.brass(), arm, Vector3(1.1, 0.05, 0.09), 0.02)
	b.box(Mats.glow(Color("#FFD9A0"), 3.0), arm.translated_local(Vector3(0, -0.028, 0)), Vector3(1.0, 0.008, 0.05))
	var l := Kit.spot(self, arm * Vector3(0, -0.03, 0.12), t * Vector3(0, -0.35, 0), Color("#FFD9A0"), 2.4, 62.0)
	l.spot_range = 2.6

## Cable trays, the aerials that turn, and sheets on a line to dry.
func _overhead(b: Kit.Build, focal: AABB, strips: Array[AABB]) -> void:
	var y := focal.size.y - 0.42
	var cables: Array[Material] = [Kit.rubber(), Mats.plain(Color("#7A1D16"), 0.6), Kit.rubber(), Mats.plain(Color("#3A3D42"), 0.6), Mats.plain(Color("#8C6A1E"), 0.6)]
	for s: float in [-1.0, 1.0]:
		var x := s * (_half - 1.45)
		Kit.tray(b, Kit.iron(), cables, PackedVector3Array([Vector3(x, y, focal.position.z + 0.7), Vector3(x, y, strips[0].end.z + 0.6)]), 0.34)
		for k in 6:
			var z := lerpf(focal.position.z + 1.0, strips[0].end.z, k / 5.0)
			b.rod(Kit.steel(), Vector3(x - 0.16, y - 0.04, z), Vector3(x - 0.16, focal.size.y, z), 0.006, 5)
			b.rod(Kit.steel(), Vector3(x + 0.16, y - 0.04, z), Vector3(x + 0.16, focal.size.y, z), 0.006, 5)
		for k in 5:
			Kit.cable(b, cables[k], Vector3(x + s * 0.1, y, focal.position.z + 0.9 + k * 0.08), Vector3(s * (_half - 0.5 - k * 0.2), focal.size.y - 0.75 - k * 0.12, focal.position.z + 0.5), 0.16 + 0.05 * k, 0.012)
		# Direction finder: a brass loop on a turntable under the ceiling.
		var at_ := Vector3(s * (_half - 2.35), focal.size.y - 0.3, focal.position.z + 2.7)
		b.cylinder(Kit.iron(), Transform3D(Basis.IDENTITY, at_ + Vector3(0, -0.1, 0)), 0.14, 0.4, 16, 0.02)
		var loop := Kit.Build.new()
		var stand := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, -0.62, 0))
		loop.ring(Kit.brass(true), stand, 0.40, 0.016, 40, 8)
		loop.ring(Kit.brass(true), stand.translated_local(Vector3(0, 0.035, 0)), 0.36, 0.008, 40, 6)
		loop.ring(Kit.brass(true), stand.translated_local(Vector3(0, -0.035, 0)), 0.36, 0.008, 40, 6)
		loop.rod(Kit.steel(true), Vector3(0, 0.0, 0), Vector3(0, -1.02, 0), 0.013, 8)
		loop.cylinder(Kit.iron(true), Transform3D(Basis.IDENTITY, Vector3(0, -0.26, 0)), 0.05, 0.12, 12, 0.01)
		var node := loop.commit(self, "Loop")
		node.position = at_
		_loops.append(node)
	for k in 2:
		var z := strips[0].end.z - [1.9, 5.2][k] as float
		var from := Vector3(-_half + 0.1, focal.size.y - 0.85, z + 0.25)
		var to := Vector3(_half - 0.1, focal.size.y - 0.85, z - 0.25)
		var line := Kit.sag(from, to, 0.16, 24)
		b.tube(Mats.plain(Color("#B8A98A"), 0.9), line, 0.004, 4)
		var turn := Basis(Vector3.UP, atan2(0.5, _half * 2.0))
		for i in 15:
			if _rng.randf() < 0.2:
				continue
			var p := line[3 + i] if 3 + i < line.size() - 2 else line[line.size() - 3]
			var size := Vector2(0.24, 0.32) if _rng.randf() < 0.6 else Vector2(0.32, 0.22)
			p.x += _rng.randf_range(-0.08, 0.08)
			_sheets.add(Transform3D(turn, p), size, Color.WHITE, Color(_rng.randf(), size.x / size.y, 0, 0))
			for s: float in [-0.3, 0.3]:
				b.box(Mats.plain(Color("#8C6B42"), 0.8), Transform3D(turn, p + turn * Vector3(s * size.x, 0.005, 0.0)), Vector3(0.012, 0.07, 0.014), 0.003)

#endregion


#region the walls

func _left(b: Kit.Build, strip: Kit.Strip) -> void:
	strip.fill([
		[1.3, func(t: Transform3D) -> void: _phone_box(b, t)],
		[2.7, func(t: Transform3D) -> void: _printers_row(b, t)],
		[1.9, func(t: Transform3D) -> void: _radio_shelf(b, t)],
		[1.4, func(t: Transform3D) -> void:
			Kit.prop(self, "drawer_cabinet", t.translated_local(Vector3(0, 0, 0.27)), 1.0, "box")
			Kit.prop(self, "megaphone_01", t * Transform3D(Basis(Vector3.UP, 0.9), Vector3(-0.2, 1.89, 0.3)))
			Kit.prop(self, "cardboard_box_01", t * Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.3, 1.89, 0.27)), 0.8)],
		[1.5, func(t: Transform3D) -> void: _poster(b, t.translated_local(Vector3(0, 1.75, 0)), 1.0, 1.3, "LOOSE LIPS\nDROP PACKETS")],
	])

func _right(b: Kit.Build, strip: Kit.Strip) -> void:
	_clock_row(b, strip)
	strip.fill([
		[1.5, func(t: Transform3D) -> void:
			Kit.prop(self, "wooden_military_crate", t.translated_local(Vector3(0, 0, 0.3)), 1.0, "box")
			Kit.prop(self, "wooden_crate_02", t * Transform3D(Basis(Vector3.UP, PI / 2 + 0.1), Vector3(0.0, 0.47, 0.3)), 0.9)
			Kit.sign_plate(b, self, t.translated_local(Vector3(0, 1.62, 0)), 1.0, 0.6, "notice", "SILENCE", "The walls have ears.\nThe panes have agents.")],
		[2.6, func(t: Transform3D) -> void: _tape_wall(b, t)],
		[2.2, func(t: Transform3D) -> void: _morse_desk(b, t)],
		[1.5, func(t: Transform3D) -> void:
			for k in 2:
				Kit.rack(b, _faces, _lamps, t.translated_local(Vector3((k - 0.5) * 0.7, 0, 0.05)), 0.66, 2.05, 0.7, Color("#3C4348"), _rng)
			Kit.solid(self, t.translated_local(Vector3(0, 1.0, 0.4)), Vector3(1.4, 2.0, 0.75))],
		[1.4, func(t: Transform3D) -> void: _poster(b, t.translated_local(Vector3(0, 1.7, 0)), 1.0, 1.2, "KEEP CALM\nAND RETRY WITH\nBACKOFF")],
	])

## Four clocks that never agreed.
func _clock_row(b: Kit.Build, strip: Kit.Strip) -> void:
	var names := ["HERE", "UTC", "STAGING", "LEGACY"]
	# Hours away from here, and how fast: staging runs hot and legacy goes backwards.
	var rules := [Vector2(0, 1), Vector2(-Time.get_time_zone_from_system()["bias"] / 60.0, 1), Vector2(3.4, 6), Vector2(5, -1)]
	for k in 4:
		var t := strip.at(2.0 + k * 0.72).translated_local(Vector3(0, 2.78, -0.02))
		var out := t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
		b.lathe(Kit.iron(), out, PackedVector2Array([Vector2(0.25, -0.12), Vector2(0.27, 0.02), Vector2(0.27, 0.07), Vector2(0.245, 0.085), Vector2(0.23, 0.05)]), 32)
		_clocks.add(t.translated_local(Vector3(0, 0, 0.05)), Vector2(0.47, 0.47), Color("#E9DFC9"), Color(rules[k].x, rules[k].y, k * 0.2, 0))
		Kit.sign_plate(b, self, t.translated_local(Vector3(0, -0.36, 0)), 0.42, 0.13, "brass", "", names[k])

func _phone_box(b: Kit.Build, t: Transform3D) -> void:
	var hood := Kit.paint(Color("#A3231A"), 0.35, 0.1)
	b.box(hood, t.translated_local(Vector3(0, 1.62, 0.02)), Vector3(0.86, 1.02, 0.36), 0.02)
	for s: float in [-1.0, 1.0]:
		var side := PackedVector2Array([Vector2(0, 1.05), Vector2(0.42, 1.12), Vector2(0.62, 1.35), Vector2(0.62, 2.14), Vector2(0, 2.14)])
		b.extrude(hood, t * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(s * 0.44, 0, 0)), side, 0.035)
	b.box(hood, t.translated_local(Vector3(0, 2.16, 0.31)), Vector3(0.92, 0.05, 0.64), 0.01)
	Kit.light_box(b, self, t.translated_local(Vector3(0, 2.32, 0.52)), 0.9, 0.24, "TELEPHONE", Color("#FFD9A0"))
	b.box(Mats.glow(Color("#FFE2B8"), 4.0), t.translated_local(Vector3(0, 2.125, 0.36)), Vector3(0.6, 0.02, 0.06))
	_phone = Kit.prop(self, "korean_public_payphone_01", t.translated_local(Vector3(0.06, 1.22, 0.32)), 1.05)
	_phone_home = _phone.transform
	Kit.sign_plate(b, self, t.translated_local(Vector3(0, 0.92, 0.12)), 0.74, 0.2, "slate", "", "LOCAL CALLS ONLY. THE DAEMON IS LOCAL.")
	b.box(Kit.iron(), t.translated_local(Vector3(0, 0.5, 0.02)), Vector3(0.14, 1.1, 0.12), 0.01)
	Kit.solid(self, t.translated_local(Vector3(0, 1.1, 0.3)), Vector3(0.95, 2.2, 0.66))
	var l := Kit.spot(self, t * Vector3(0, 2.08, 0.4), t * Vector3(0, 0, 0.55), Color("#FFDCA8"), 3.0, 52.0)
	l.light_volumetric_fog_energy = 2.0

func _printers_row(b: Kit.Build, t: Transform3D) -> void:
	for k in 3:
		_printers.append(Kit.teleprinter(self, _pulse, t.translated_local(Vector3((k - 1) * 0.88, 0, 0.62)), [Color("#5C6B5A"), Color("#4C565C"), Color("#6B5B3C")][k], 0.13 + k * 0.29))
	Kit.solid(self, t.translated_local(Vector3(0, 0.6, 0.55)), Vector3(2.6, 1.2, 0.9))
	Kit.sign_plate(b, self, t.translated_local(Vector3(0, 1.86, 0)), 1.5, 0.42, "danger", "", "ALL OUTPUT IS EVIDENCE")
	b.box(Mats.plain(Color("#B8AE92"), 0.95), t * Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.45, 0.02, 1.02)), Vector3(0.4, 0.03, 0.26), 0.01)

func _radio_shelf(b: Kit.Build, t: Transform3D) -> void:
	var wood := Mats.get_mat("dark_wooden_planks", 1.3, Color("#8A7662"))
	for s: float in [-1.0, 1.0]:
		for d: float in [0.06, 0.56]:
			b.box(Kit.iron(), t.translated_local(Vector3(s * 0.86, 1.0, d)), Vector3(0.05, 2.0, 0.05), 0.005)
	for y: float in [0.32, 0.92, 1.48, 1.98]:
		b.box(wood, t.translated_local(Vector3(0, y, 0.31)), Vector3(1.78, 0.045, 0.58), 0.008)
	Kit.prop(self, "vintage_radio_transceiver", t.translated_local(Vector3(-0.35, 0.945, 0.36)), 1.5)
	Kit.prop(self, "vintage_spacecraft_instrument", t.translated_local(Vector3(0.52, 1.13, 0.34)), 1.25)
	Kit.prop(self, "vintage_radio_transceiver", t * Transform3D(Basis(Vector3.UP, -0.2), Vector3(0.4, 1.505, 0.36)), 1.35)
	Kit.prop(self, "boombox", t.translated_local(Vector3(-0.4, 1.505, 0.34)), 0.9)
	Kit.prop(self, "vintage_binocular", t * Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.55, 2.0, 0.35)), 1.2)
	Kit.prop(self, "metal_toolbox", t.translated_local(Vector3(0.45, 0.345, 0.33)))
	Kit.prop(self, "retro_multimeter", t.translated_local(Vector3(-0.2, 2.0, 0.33)))
	Kit.prop(self, "cardboard_box_01", t * Transform3D(Basis(Vector3.UP, 1.4), Vector3(-0.42, 0.345, 0.3)))
	for k in 3:
		_headphones(b, t.translated_local(Vector3(0.95, 1.72 - k * 0.34, 0.2 + k * 0.05)) * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), t * Vector3(0.95, 0.9 - k * 0.2, 0.3))
	Kit.solid(self, t.translated_local(Vector3(0, 1.0, 0.31)), Vector3(1.8, 2.0, 0.6))

## Three tape machines. The reels turn, and faster when there is more to keep.
func _tape_wall(b: Kit.Build, t: Transform3D) -> void:
	for k in 3:
		var p := t.translated_local(Vector3((k - 1) * 0.84, 0, 0.0))
		var color := [Color("#59503C"), Color("#46606A"), Color("#59503C")][k] as Color
		b.box(Kit.paint(color, 0.35, 0.1), p.translated_local(Vector3(0, 1.0, 0.31)), Vector3(0.8, 1.92, 0.6), 0.02)
		b.box(Kit.iron(), p.translated_local(Vector3(0, 0.05, 0.3)), Vector3(0.74, 0.1, 0.54))
		var face := p.translated_local(Vector3(0, 1.36, 0.612))
		b.box(Kit.paint(Color("#A9A79C"), 0.3, 0.35), face, Vector3(0.72, 0.92, 0.014), 0.005)
		var hubs := PackedVector3Array()
		for s: float in [-1.0, 1.0]:
			var hub := face.translated_local(Vector3(s * 0.17, 0.2 * -s * 0.6 + 0.12, 0.03))
			hubs.append(hub.origin)
			b.cylinder(Kit.steel(), Kit.along(face * Vector3(s * 0.17, 0.2 * -s * 0.6 + 0.12, 0.0), face.basis.z), 0.02, 0.055, 10)
			_reels.append(_reel(hub, 0.165))
		# Heads and rollers, and the tape that runs over them.
		var tape := Mats.plain(Color("#2A1710"), 0.3)
		var path := PackedVector3Array([hubs[0] + face.basis.x * -0.13 + face.basis.y * -0.02])
		for r: Vector2 in [Vector2(-0.26, -0.22), Vector2(-0.12, -0.27), Vector2(0.12, -0.27), Vector2(0.26, -0.22)]:
			var q := face * Vector3(r.x, r.y, 0.03)
			b.cylinder(Kit.steel(), Kit.along(face * Vector3(r.x, r.y, 0), face.basis.z), 0.018, 0.045, 12)
			path.append(q - face.basis.y * 0.019)
		path.append(hubs[1] + face.basis.x * 0.13 + face.basis.y * 0.02)
		b.tube(tape, path, 0.006, 4)
		b.box(Kit.iron(), face.translated_local(Vector3(0, -0.24, 0.02)), Vector3(0.13, 0.075, 0.04), 0.008)
		for s: float in [-1.0, 1.0]:
			_screens.add(face.translated_local(Vector3(s * 0.17, -0.385, 0.009)), Vector2(0.28, 0.07), Palette.AMBER, Kit.screen_data(Kit.Tube.LEVEL, _rng.randf(), 4.0))
		_faces.add(p.translated_local(Vector3(0, 0.62, 0.613)), Vector2(0.68, 0.34), Palette.AMBER, Color(0, _rng.randf(), 2.0, 0))
		_faces.add(p.translated_local(Vector3(0, 0.27, 0.613)), Vector2(0.68, 0.26), Palette.AMBER, Color(2, 0, 2.6, 0))
		Kit.lamp(b, _lamps, p.translated_local(Vector3(0.31, 1.88, 0.612)), 0.016, RED, Kit.lamp_data(Kit.Lamp.BLINK, _rng.randf(), 0.4))
	Kit.solid(self, t.translated_local(Vector3(0, 1.0, 0.31)), Vector3(2.55, 2.0, 0.66))
	Kit.sign_plate(b, self, t.translated_local(Vector3(-0.84, 0.62, 0.62)), 0.5, 0.16, "paper", "", "DO NOT ERASE\n(ALREADY ERASED)")

func _reel(t: Transform3D, r: float) -> Node3D:
	var g := Kit.Build.new()
	var metal := Kit.steel(true)
	var flat := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
	g.lathe(metal, flat, PackedVector2Array([Vector2(r * 0.86, 0.0), Vector2(r, 0.0), Vector2(r, 0.004), Vector2(r * 0.86, 0.004)]), 36)
	g.cylinder(metal, flat, r * 0.3, 0.006, 24)
	g.lathe(Mats.plain(Color("#24130D"), 0.25), flat.translated_local(Vector3(0, -0.014, 0)), PackedVector2Array([Vector2(0, 0), Vector2(r * 0.74, 0), Vector2(r * 0.74, 0.010), Vector2(0, 0.010)]), 32)
	for k in 3:
		var a := TAU * k / 3.0
		g.box(metal, Transform3D(Basis(Vector3.BACK, a), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, r * 0.58, 0.002)), Vector3(r * 0.36, r * 0.62, 0.004))
	g.cylinder(Mats.plain(Color("#A3231A"), 0.4), flat, r * 0.13, 0.014, 12, 0.003)
	var node := g.commit(self, "Reel", false)
	node.transform = t
	node.set_meta("home", t.basis)
	return node

## Someone still does it by hand.
func _morse_desk(b: Kit.Build, t: Transform3D) -> void:
	Kit.prop(self, "woodentable_01", t.translated_local(Vector3(0, 0, 0.42)) * Transform3D(Basis.from_scale(Vector3(1.05, 1.4, 1.0)), Vector3.ZERO))
	var y := 0.77
	Kit.prop(self, "vintage_radio_transceiver", t.translated_local(Vector3(-0.42, y, 0.4)), 1.4)
	Kit.prop(self, "desk_lamp_arm_01", t * Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.72, y, 0.24)), 0.7)
	Kit.prop(self, "vintage_electric_kettle", t * Transform3D(Basis(Vector3.UP, 0.8), Vector3(0.32, y, 0.26)), 0.8)
	Kit.prop(self, "metal_stool_01", t.translated_local(Vector3(-0.2, 0, 1.0)), 0.62)
	Kit.prop(self, "office_notepads", t * Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.18, y + 0.002, 0.52)), 0.4)
	Kit.solid(self, t.translated_local(Vector3(0, 0.4, 0.42)), Vector3(1.9, 0.8, 0.7))
	Kit.sign_plate(b, self, t.translated_local(Vector3(0.2, 1.45, 0)), 0.62, 0.72, "paper", "", "- .-. -.--\n- ..- .-. -. .. -. --.\n.. -\n--- ..-. ..-.\n\n(ask again\nafter lunch)")
	_poster(b, t.translated_local(Vector3(-0.6, 1.62, 0)), 0.62, 0.84, "SPEAK\nUP")
	var l := Kit.spot(self, t * Vector3(0.45, 1.5, 0.42), t * Vector3(0.05, 0.75, 0.45), Color("#FFC98A"), 7.0, 58.0)
	l.spot_range = 3.0

## A propaganda sheet: rings of a transmitter, a tower, two flat colours.
func _poster(b: Kit.Build, t: Transform3D, w: float, h: float, words: String) -> void:
	b.box(Kit.iron(), t.translated_local(Vector3(0, 0, -0.07)), Vector3(w + 0.06, h + 0.06, 0.16), 0.006)
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	m.mesh = q
	var sheet := _pulse.shader(POSTER, {"aspect": w / h})
	dye(func(c: Color) -> void: sheet.set_shader_parameter("ink", c))
	m.material_override = sheet
	m.transform = t.translated_local(Vector3(0, 0, 0.012))
	add_child(m)
	Kit.text(self, t.translated_local(Vector3(0, -h * 0.32, 0.016)), words, "sign", w * 0.86, h * 0.26, Color("#EFE3C6"))

#endregion


func _lights(b: Kit.Build, focal: AABB, strips: Array[AABB]) -> void:
	_map_light = Kit.omni(self, Vector3(0, 2.7, focal.position.z + 1.9), Color("#4FA0FF"), 4.0, 11.0, true)
	_map_light.light_volumetric_fog_energy = 1.6
	_scope_light = Kit.omni(self, Vector3(0, 1.35, focal.position.z + 4.0), Color("#6CC4FF"), 1.0, 3.2)
	# It stands for the light of the radar tube, so it must not be mirrored in it.
	_scope_light.light_specular = 0.0
	for s: float in [-1.0, 1.0]:
		for k in 2:
			var strip := strips[0]
			var p := Vector3(s * (_half - 1.0), focal.size.y - 0.62, strip.end.z - strip.size.z * (0.2 + 0.56 * k))
			# Red across from red, a work light across from a work light: with four red ones nobody has a face.
			var red := (k == 0) == (s < 0.0)
			_side_lamp(b, p, focal.size.y, Color("#FF3018") if red else Color("#FFB060"))
			var l := Kit.omni(self, p + Vector3(-s * 0.15, -0.35, 0), Color("#FF4630") if red else Color("#FFB878"), 5.0, 7.0, k == 0 and s < 0.0)
			l.light_volumetric_fog_energy = 1.6
			_side.append(l)
	_air = Kit.light_box(b, self, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.54, strips[0].end.z + 1.18)), 1.5, 0.36, "ON AIR", RED)
	Kit.motes(self, AABB(Vector3(-_half + 1, 0.5, focal.position.z + 1), Vector3(_half * 2 - 2, 3.4, -focal.position.z - 2)), 120, Color(1.0, 0.45, 0.35, 0.35), 0.012, 0.05)

func _side_lamp(b: Kit.Build, p: Vector3, ceiling: float, color: Color) -> void:
	b.rod(Kit.iron(), p + Vector3(0, 0.1, 0), Vector3(p.x, ceiling, p.z), 0.014, 8)
	var t := Transform3D(Basis.IDENTITY, p)
	b.lathe(Kit.iron(), t, PackedVector2Array([Vector2(0.2, 0.02), Vector2(0.21, 0.035), Vector2(0.1, 0.12), Vector2(0.04, 0.16), Vector2(0, 0.16)]), 20)
	b.lathe(Kit.iron(), t, PackedVector2Array([Vector2(0.05, 0.11), Vector2(0.1, 0.10), Vector2(0.2, 0.02)]), 20)
	b.ball(Mats.glow(color, 7.0), p, 0.065, 14, 1.25)
	for k in 6:
		var a := TAU * k / 6.0
		var out := Vector3(cos(a), 0, sin(a))
		b.tube(Kit.iron(), PackedVector3Array([p + out * 0.09 + Vector3(0, 0.08, 0), p + out * 0.105 + Vector3(0, -0.04, 0), p + out * 0.05 + Vector3(0, -0.12, 0), p + Vector3(0, -0.13, 0)]), 0.004, 4)
	b.ring(Kit.iron(), t.translated_local(Vector3(0, -0.03, 0)), 0.105, 0.004, 18, 4)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_pulse.step(delta)
	var act := _pulse.act
	var p := _pulse.phase
	_clock_mat.set_shader_parameter(&"secs", _day + _time)
	for i in _reels.size():
		_reels[i].basis = (_reels[i].get_meta("home") as Basis) * Basis(Vector3.BACK, -p * (1.5 if i % 2 == 0 else 1.32))
	for m in _printers:
		Kit.print_step(m, _pulse)
	# A busy line: two rings and a rest. Nobody has ever dared to answer.
	var ring := fposmod(_time, 6.0)
	var rings := act > 0.55 and (ring < 0.8 or ring > 1.2 and ring < 2.0)
	_phone.transform = _phone_home.rotated_local(Vector3.BACK, sin(_time * 90.0) * 0.012) if rings else _phone_home
	for i in _loops.size():
		_loops[i].rotation.y = p * 0.35 * (1.0 if i == 0 else -1.0) + 0.5
	_map_light.light_energy = lerpf(1.4, 8.0, act) * (0.94 + 0.06 * sin(p * 11.0))
	_scope_light.light_energy = lerpf(0.5, 1.6, act)
	for i in _side.size():
		# One of the lamps has a bad contact.
		var flaw := 0.5 if i == 1 and fposmod(_time * 0.37, 1.0) < 0.12 and fposmod(_time * 13.0, 1.0) < 0.5 else 1.0
		# When everything talks at once, the lamps take turns.
		var alarm := 1.0 + 0.55 * smoothstep(0.75, 0.95, act) * sin(_time * 7.0 + i * PI)
		_side[i].light_energy = lerpf(3.6, 6.4, act) * flaw * alarm
	_air.modulate = RED * lerpf(0.25, 3.0, smoothstep(0.12, 0.3, act) * (0.8 + 0.2 * sin(p * 5.0)))


const MAP := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform sampler2D land : filter_nearest, repeat_disable;
uniform vec2 cells;
uniform vec3 ink : source_color;
uniform vec3 hot : source_color;
uniform vec2 from[16];
uniform vec2 to[16];
uniform float crop = 1.0;
uniform float aspect = 2.7;
uniform float act = 0.5;
uniform float phase = 0.0;
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void fragment() {
	vec2 m = vec2(UV.x, (UV.y - 0.5) * crop + 0.44);
	vec2 g = m * cells;
	vec2 cell = floor(g);
	float on = texture(land, (cell + 0.5) / cells).r;
	float r = length(fract(g) - 0.5);
	float e = fwidth(g.x) * 0.8;
	float dot_ = mix(smoothstep(0.40 + e, 0.40 - e, r), 0.5, clamp(e * 1.2 - 0.3, 0.0, 1.0));
	// A band of daylight goes round.
	float sun = 0.5 + 0.5 * cos((m.x - phase * 0.006) * 6.2831853);
	float spark = step(0.985 - act * 0.03, hash1(dot(cell, vec2(1.0, 57.0)) + floor(phase * 2.0)));
	vec3 c = to_light(ink) * on * dot_ * (0.16 + 0.30 * sun + spark * 0.9);
	// Graticule
	vec2 grid = abs(fract(m * vec2(12.0, 134.0 / 30.0)) - 0.5);
	vec2 ge = fwidth(m * vec2(12.0, 134.0 / 30.0));
	c += to_light(ink) * 0.05 * (smoothstep(0.5 - ge.x, 0.5, grid.x) + smoothstep(0.5 - ge.y, 0.5, grid.y));
	vec2 q = vec2(m.x * 2.6866, m.y);
	for (int k = 0; k < 16; k++) {
		float f = float(k);
		vec2 a = vec2(from[k].x * 2.6866, from[k].y);
		vec2 b = vec2(to[k].x * 2.6866, to[k].y);
		float up = clamp(act * 17.0 + 1.5 - f, 0.0, 1.0) * step(0.08, fract(phase * (0.13 + 0.05 * hash1(f)) + hash1(f * 3.1)));
		vec2 d = b - a;
		float len = length(d);
		vec2 dir = d / len;
		vec2 n = vec2(dir.y, -dir.x);
		if (n.y > 0.0) { n = -n; }
		float t = clamp(dot(q - a, dir) / len, 0.0, 1.0);
		float bow = 0.26 * len;
		float curve = 4.0 * t * (1.0 - t) * bow;
		float slope = 4.0 * (1.0 - 2.0 * t) * 0.26;
		float dist = abs(dot(q - a, n) - curve) / sqrt(1.0 + slope * slope);
		float ends = step(0.001, t) * step(t, 0.999);
		float line = (smoothstep(0.0042, 0.0012, dist) + 0.25 * exp(-dist * 160.0)) * ends;
		float run = fract(phase * (0.35 + 0.3 * hash1(f * 5.0)) + hash1(f * 9.0));
		float pulse = exp(-abs(t - run) * 34.0) * step(t, run + 0.03);
		c += to_light(hot) * line * up * (0.38 + 0.5 * act + pulse * 4.2);
		for (int s = 0; s < 2; s++) {
			vec2 p = s == 0 ? a : b;
			float w = length(q - p);
			float beat = fract(phase * 0.6 + hash1(p.x * 91.0));
			c += to_light(hot) * (smoothstep(0.013, 0.008, w) * (0.5 + 1.2 * up) + up * 0.8 * smoothstep(0.004, 0.0, abs(w - beat * 0.055)) * (1.0 - beat));
		}
	}
	// The red mark that says where you are.
	float me = length(q - vec2(0.925 * 2.6866, 0.44 + 0.26 * crop));
	c += vec3(1.0, 0.10, 0.03) * (smoothstep(0.016, 0.011, me) * step(0.4, fract(phase * 0.8 + 0.2)) * 2.0 + smoothstep(0.004, 0.0, abs(me - 0.027)));
	vec2 edge = min(UV, 1.0 - UV) * vec2(aspect, 1.0);
	c *= smoothstep(0.0, 0.05, min(edge.x, edge.y));
	ALBEDO = to_screen(vec3(0.004, 0.006, 0.010));
	EMISSION = to_screen(c * mix(1.1, 2.7, act) + to_light(ink) * 0.010);
	// The lamp that stands for the light of this map hangs right in front of it: no mirror image, please.
	ROUGHNESS = 0.35;
	SPECULAR = 0.02;
}
"""

const CLOCK := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
uniform float secs = 36000.0;
varying flat vec4 d;
varying flat vec3 ink;
void vertex() { d = INSTANCE_CUSTOM; ink = COLOR.rgb; }
float hand(vec2 q, float turns, float len, float wide) {
	float a = turns * 6.2831853;
	vec2 dir = vec2(sin(a), cos(a));
	float along = dot(q, dir);
	return smoothstep(wide + 0.012, wide, abs(dot(q, vec2(dir.y, -dir.x)))) * step(-0.16, along) * step(along, len);
}
void fragment() {
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(q);
	if (r > 1.0) { discard; }
	float a = atan(q.x, q.y) / 6.2831853;
	float hours = abs(fract(a * 12.0 + 0.5) - 0.5) / 12.0;
	float mins = abs(fract(a * 60.0 + 0.5) - 0.5) / 60.0;
	vec3 c = ink * (0.95 - 0.2 * r);
	float e = 0.003;
	c = mix(c, vec3(0.02), smoothstep(0.009 + e, 0.009, hours) * step(0.74, r) * step(r, 0.92));
	c = mix(c, vec3(0.02), smoothstep(0.0025 + e, 0.0025, mins) * step(0.85, r) * step(r, 0.92));
	float t = secs * d.y + d.x * 3600.0;
	c = mix(c, vec3(0.02), hand(q, t / 43200.0, 0.5, 0.045));
	c = mix(c, vec3(0.02), hand(q, t / 3600.0, 0.76, 0.03));
	c = mix(c, vec3(0.55, 0.03, 0.01), hand(q, floor(t) / 60.0, 0.82, 0.012));
	c = mix(c, vec3(0.03), smoothstep(0.07, 0.06, r));
	ALBEDO = to_screen(c);
	EMISSION = to_screen(c * vec3(1.0, 0.75, 0.5) * 0.22);
	ROUGHNESS = 0.2;
}
"""

const SHEET := """
shader_type spatial;
render_mode cull_disabled;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat vec4 d;
""" + KitTech.NOISE + """
void vertex() {
	d = INSTANCE_CUSTOM;
	// The quad hangs from its top edge.
	VERTEX.y -= 0.5;
	float down = -VERTEX.y;
	float a = sin(TIME * (1.1 + d.x * 0.7) + d.x * 40.0) * 0.10 + sin(TIME * 0.43 + d.x * 9.0) * 0.08;
	VERTEX.z += (sin(a) * down + 0.10 * sin(down * 3.0 + d.x * 6.0) * (VERTEX.x + 0.3)) * 1.2;
	VERTEX.y += down * (1.0 - cos(a));
}
void fragment() {
	vec2 q = UV;
	float inside = step(0.07, q.x) * step(q.x, 0.93) * step(0.07, q.y) * step(q.y, 0.93);
	vec3 paper = vec3(0.70, 0.66, 0.56);
	vec3 c = paper;
	if (d.x < 0.55) {
		// A photograph: hills, a mast, something in the sky.
		float ridge = 0.62 + 0.16 * (noise1(q.x * 5.0 + d.x * 50.0) - 0.5) + 0.05 * noise1(q.x * 19.0 + d.x * 9.0);
		float sky = 0.10 + 0.45 * smoothstep(0.0, 0.7, q.y);
		float v = mix(sky, 0.035 + 0.05 * noise2(q * 40.0), step(ridge, q.y));
		float mx = 0.3 + d.x * 0.7;
		v = mix(v, 0.02, step(abs(q.x - mx), 0.012 * (q.y - 0.18) * 2.0) * step(0.2, q.y) * step(q.y, ridge + 0.02));
		v += smoothstep(0.03, 0.02, length((q - vec2(1.0 - mx, 0.24)) * vec2(d.y, 1.0))) * 0.8;
		c = mix(paper, vec3(v), inside);
	} else {
		float line = floor(q.y * 20.0);
		float ink = step(0.35, fract(q.y * 20.0)) * step(q.x, 0.3 + 0.6 * hash1(line + d.x * 90.0)) * step(0.25, hash2(vec2(floor(q.x * 44.0), line + d.x * 31.0)));
		c = mix(paper, vec3(0.05), ink * inside * 0.8);
	}
	ALBEDO = to_screen(c);
	ROUGHNESS = 0.7;
	BACKLIGHT = vec3(0.20);
}
"""

const POSTER := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float aspect = 0.75;
uniform vec3 ink : source_color;
uniform float act = 0.5;
uniform float phase = 0.0;
""" + KitTech.NOISE + """
void fragment() {
	vec2 q = vec2((UV.x - 0.5) * aspect, UV.y);
	vec2 c0 = q - vec2(0.0, 0.26);
	float r = length(c0);
	vec3 night = vec3(0.028, 0.055, 0.085);
	vec3 c = night;
	float rays = step(0.5, fract(atan(c0.x, c0.y) * 3.8197186));
	c = mix(c, night * 1.9, rays);
	float wave = step(0.5, fract(r * 9.0)) * step(0.055, r) * step(r, 0.36) * step(abs(c0.x), abs(c0.y) * 6.0 + 0.30);
	c = mix(c, to_light(ink) * 0.55, wave * step(c0.y, 0.12));
	// The mast, and the hill it stands on
	float lean = 0.02 + 0.09 * clamp((UV.y - 0.26) / 0.4, 0.0, 1.0);
	float mast = step(abs(q.x), lean) * step(0.26, UV.y) * step(UV.y, 0.66);
	float lattice = step(abs(abs(q.x) - lean), 0.008) + step(abs(fract(UV.y * 11.0) - 0.5 - q.x / lean * 0.45), 0.09) + step(abs(fract(UV.y * 11.0) - 0.5 + q.x / lean * 0.45), 0.09);
	c = mix(c, vec3(0.60, 0.53, 0.40), mast * clamp(lattice, 0.0, 1.0));
	c = mix(c, vec3(0.60, 0.53, 0.40), smoothstep(0.024, 0.02, r));
	float hill = 0.64 + 0.05 * q.x * q.x * 9.0;
	c = mix(c, vec3(0.42, 0.045, 0.02), step(hill, UV.y));
	float fold = smoothstep(0.004, 0.0, abs(UV.y - 0.5)) + smoothstep(0.004, 0.0, abs(UV.x - 0.5));
	float worn = fbm2(UV * vec2(9.0, 13.0));
	c = mix(c, vec3(0.45, 0.40, 0.30), smoothstep(0.66, 0.80, worn) * 0.6 + fold * 0.18);
	ALBEDO = to_screen(c * (0.8 + 0.3 * worn));
	ROUGHNESS = 0.85;
}
"""

const TUBE_POST := """
shader_type spatial;
render_mode depth_draw_opaque;
#include "res://core/plain.gdshaderinc"
uniform vec3 ink : source_color;
uniform float middle;
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void vertex() { lp = VERTEX; }
void fragment() {
	float id = floor((lp.z - middle) / 0.345 + 2.5);
	float dir = hash1(id) < 0.4 ? -1.0 : 1.0;
	float run = lp.y * 0.16 - dir * phase * (0.9 + 0.5 * hash1(id * 1.7)) + hash1(id * 3.1);
	// Few capsules when the room sleeps, a stream of them when it does not.
	float there = step(hash1(floor(run) + id * 7.0), 0.12 + act * 0.85);
	float y = (fract(run) - 0.5) / 0.16;
	float body = step(abs(y), 0.16) * there;
	float cap = step(0.11, abs(y)) * body;
	float streak = exp(-max(-y * dir - 0.16, 0.0) * 3.0) * step(y * dir, 0.16) * there * act;
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - face, 2.0);
	ALBEDO = to_screen(mix(vec3(0.30, 0.36, 0.34), mix(vec3(0.55, 0.12, 0.06), vec3(0.75, 0.55, 0.25), cap), body));
	EMISSION = to_screen(to_light(ink) * (body * (0.7 + 0.8 * face) * (1.0 - cap * 0.6) + streak * 0.35));
	METALLIC = body * 0.4;
	ROUGHNESS = 0.08;
	ALPHA = clamp(0.10 + rim * 0.55 + body + streak * 0.25, 0.0, 1.0);
}
"""

const PLAN := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 q = vec2(UV.x, (UV.y - 0.20) / 0.76);
	vec3 paper = vec3(0.62, 0.57, 0.44) * (0.92 + 0.08 * hash2(floor(UV * vec2(500.0, 300.0))));
	vec3 c = paper;
	float rows = 7.0;
	float row = floor(q.y * rows);
	float in_row = fract(q.y * rows);
	if (q.y > 0.0 && q.y < 1.0 && UV.x > 0.03 && UV.x < 0.97) {
		// Bands of uneven width: walk along the row until the block is found.
		float x = 0.03;
		float next = x;
		float id = 0.0;
		for (int k = 0; k < 24; k++) {
			float w = 0.018 + 0.085 * pow(hash2(vec2(float(k), row)), 2.0);
			next = x + w;
			id = float(k);
			if (UV.x < next) { break; }
			x = next;
		}
		float h = hash2(vec2(id * 3.7, row * 1.9));
		vec3 inks[6] = vec3[6](vec3(0.50, 0.07, 0.03), vec3(0.62, 0.32, 0.04), vec3(0.06, 0.19, 0.26), vec3(0.17, 0.27, 0.12), vec3(0.45, 0.38, 0.22), vec3(0.05, 0.06, 0.08));
		vec3 block = inks[int(h * 5.999)];
		// Some blocks are shared: two inks, hatched.
		float share = step(0.6, hash2(vec2(id, row + 9.0)));
		block = mix(block, inks[int(hash2(vec2(id, row + 4.0)) * 5.999)], share * step(0.5, fract((UV.x * 1.6 + q.y * 0.62) * 34.0)));
		float line = step(min(UV.x - x, next - UV.x), 0.0012);
		float gap = step(in_row, 0.08) + step(0.80, in_row);
		c = mix(mix(block, paper * 0.35, line), paper, clamp(gap, 0.0, 1.0));
		// Ruler under each row
		float tick = step(fract(UV.x * 100.0), 0.18) * step(0.88, in_row) + step(fract(UV.x * 10.0), 0.02) * step(0.82, in_row);
		c = mix(c, vec3(0.05), clamp(tick, 0.0, 1.0));
	}
	ALBEDO = to_screen(c);
	ROUGHNESS = 0.7;
}
"""
