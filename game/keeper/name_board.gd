class_name NameBoard
extends Node3D
## A plate of brass for everybody: the name that was given to them, their trade, and small beside it the name in TUIOS.
## The tab at the end of a plate says what they are doing. A plate that changes turns over.
##
## Origin: the middle of the board, at the wall. +Z into the room.

const Shell := preload("res://level/office_shell.gd")

const WIDE := 3.7
const HIGH := 2.06
const MOST := 27                ## plates that fit; who comes later is counted below
const HEAD := 0.24              ## the strip with the title

class Plate extends RefCounted:
	var window := ""
	var said := ""
	var node := Node3D.new()
	var name_line: Label3D
	var title_line: Label3D
	var real_line: Label3D
	var tab: MeshInstance3D
	var word: Label3D

static var _tabs := {}          ## state -> material

var _plates: Array[Plate] = []
var _grid := Vector2i.ZERO      ## columns and rows
var _blanks := Node3D.new()     ## plates that wait for somebody
var _blank_shape := []
var _more: Label3D

func build() -> void:
	name = "NameBoard"
	var k := MeshKit.new()
	var wood := Shell.oak()
	var brass := StationKit.surface("brass")
	var w := WIDE * 0.5
	var h := HIGH * 0.5
	k.block(wood, Vector3(-w, -h, 0), Vector3(w, h, 0.035), 0.0)
	k.block(LevelMats.cloth(Color(0.24, 0.045, 0.05)), Vector3(-w + 0.07, -h + 0.07, 0.03), Vector3(w - 0.07, h - HEAD, 0.040), 0.0)
	for s: float in [-1.0, 1.0]:
		k.block(wood, Vector3(s * (w - 0.035) - 0.045, -h - 0.02, 0), Vector3(s * (w - 0.035) + 0.045, h + 0.02, 0.075), 0.016)
	k.block(wood, Vector3(-w - 0.01, -h - 0.02, 0), Vector3(w + 0.01, -h + 0.07, 0.08), 0.016)
	k.block(wood, Vector3(-w - 0.01, h - HEAD, 0), Vector3(w + 0.01, h, 0.07), 0.012)
	k.block(wood, Vector3(-w - 0.05, h, 0), Vector3(w + 0.05, h + 0.05, 0.12), 0.016)
	k.block(wood, Vector3(-w - 0.09, h + 0.05, 0), Vector3(w + 0.09, h + 0.08, 0.16), 0.012)
	# Two lamps on arms, like over a painting.
	for x: float in [-0.95, 0.95]:
		k.tube(brass, PackedVector3Array([Vector3(x, h + 0.06, 0.05), Vector3(x, h + 0.24, 0.10), Vector3(x, h + 0.27, 0.36)]), 0.010, 8, 0.05)
		k.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x + 0.26, h + 0.255, 0.38)))
		k.cylinder(brass, Vector3.ZERO, 0.034, 0.52, 14, 0.006)
		k.pop()
		k.box(Mats.glow(Color("#FFD9A0"), 4.0), Vector3(x, h + 0.222, 0.37), Vector3(0.46, 0.006, 0.036), 0.0)
	add_child(k.instance("Board"))
	var title := KeepSigns.letters("EVERYBODY WHO WORKS HERE", "brass", 0.115, LevelMats.gilt(), 0.010)
	title.position = Vector3(0, h - HEAD * 0.5, 0.075)
	add_child(title)
	_more = KeepSigns.label("", "sign", 0.05, Color("#E8C98A"), false)
	_more.position = Vector3(w - 0.55, -h + 0.025, 0.085)
	add_child(_more)
	add_child(_blanks)
	refresh()

func plates() -> int:
	return _plates.size()

## What stands on the plate of a window, for tests and for the manager who points at it.
func plate_of(window: String) -> Node3D:
	for p in _plates:
		if p.window == window:
			return p.node
	return null

func refresh() -> void:
	var people := KeepRoll.people()
	var shown := people.slice(0, MOST)
	if grid(shown.size()) != _grid:
		_grid = grid(shown.size())
		for p in _plates:
			p.node.queue_free()
		_plates.clear()
	while _plates.size() > shown.size():
		(_plates.pop_back() as Plate).node.queue_free()
	for i in shown.size():
		if i >= _plates.size():
			_plates.append(_make(i))
		_write(_plates[i], shown[i])
	_fill_up(shown.size())
	_more.text = "AND %d MORE UPSTAIRS" % (people.size() - shown.size()) if people.size() > shown.size() else ""

## As large as the number of people allows.
static func grid(count: int) -> Vector2i:
	return Vector2i(2, 6) if count <= 12 else (Vector2i(2, 8) if count <= 16 else Vector2i(3, 9))

func _cell() -> Vector2:
	return Vector2((WIDE - 0.20) / _grid.x, (HIGH - HEAD - 0.11) / _grid.y)

func _size() -> Vector2:
	return _cell() - Vector2(0.045, 0.030)

func _place(i: int) -> Vector3:
	var cell := _cell()
	return Vector3(-WIDE * 0.5 + 0.10 + (floorf(i / float(_grid.y)) + 0.5) * cell.x, HIGH * 0.5 - HEAD - 0.02 - ((i % _grid.y) + 0.5) * cell.y, 0.046)

func _fill_up(from: int) -> void:
	var want := _grid.x * _grid.y - from
	var shape := [_grid, want]
	if shape == _blank_shape:
		return
	_blank_shape = shape
	for b in _blanks.get_children():
		_blanks.remove_child(b)
		b.queue_free()
	for i in want:
		var b := MeshInstance3D.new()
		b.mesh = _plate_mesh(_size())
		b.position = _place(from + i)
		_blanks.add_child(b)

func _make(i: int) -> Plate:
	var p := Plate.new()
	p.node.position = _place(i)
	var size := _size()
	var plate := MeshInstance3D.new()
	plate.mesh = _plate_mesh(size)
	p.node.add_child(plate)
	var ink := Color("#1B0F05")
	p.name_line = KeepSigns.label("", "sign", size.y * 0.46, ink)
	p.title_line = KeepSigns.label("", "sign", size.y * 0.29, Color("#24140A"))
	p.real_line = KeepSigns.label("", "crt", size.y * 0.30, Color("#24140A"))
	for l: Label3D in [p.name_line, p.title_line, p.real_line]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.position = Vector3(-size.x * 0.5 + 0.035, size.y * (0.15 if l == p.name_line else -0.25), 0.0075)
		p.node.add_child(l)
	p.real_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.real_line.position = Vector3(size.x * 0.5 - size.y * 1.16 - 0.05, size.y * 0.15, 0.0075)
	p.tab = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.y * 1.16, size.y * 0.72, 0.006)
	p.tab.mesh = box
	p.tab.position = Vector3(size.x * 0.5 - size.y * 0.58 - 0.024, 0, 0.007)
	p.node.add_child(p.tab)
	p.word = KeepSigns.label("", "sign", size.y * 0.29, Color("#120C08"), false)
	p.word.position = p.tab.position + Vector3(0, 0, 0.0045)
	p.node.add_child(p.word)
	add_child(p.node)
	return p

static func _plate_mesh(size: Vector2) -> ArrayMesh:
	return KeepParts.shared("keeper_plate_%.3f_%.3f" % [size.x, size.y], func(k: MeshKit) -> void:
		k.box(LevelMats.stone("concrete_wall_006", 0.5, Color(1.0, 0.76, 0.42), {"recolor": 1.0, "metallic_add": 0.22, "rough": 0.55, "bump": 0.12, "local_space": true}), Vector3.ZERO, Vector3(size.x, size.y, 0.012), 0.004)
		for s: float in [-1.0, 1.0]:
			k.sphere(LevelMats.iron(true), Vector3(s * (size.x * 0.5 - 0.014), 0, 0.005), 0.006, 8))

func _write(p: Plate, window: String) -> void:
	var a := Store.agent(window)
	var given := KeepSigns.clean(Store.name_of(window), 30)
	var real := KeepSigns.clean(Store.real_name_of(window), 24)
	var title := KeepSigns.clean(str(a.get("title", "")), 44)
	var state := "asleep" if People.is_asleep(a) else str(a.get("state", "idle"))
	if title == "":
		title = KeepSigns.clean(str(a.get("harness_label", a.get("harness", ""))), 30)
	var says := "%s|%s|%s" % [given, real, title]
	if says != p.said:
		var turn := p.said != "" and p.window == window and is_inside_tree() and not Settings.calm
		p.said = says
		p.window = window
		if turn:
			var t := create_tween()
			t.tween_property(p.node, "rotation:x", PI * 0.5, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			t.tween_callback(func() -> void:
				p.node.rotation.x = -PI * 0.5
				_letter(p, given, real, title))
			t.tween_property(p.node, "rotation:x", 0.0, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
			Sfx.play_at("relay", p.node, -10.0)
		else:
			_letter(p, given, real, title)
	p.window = window
	p.word.text = {"needs_input": "NEEDS YOU", "working": "AT WORK", "done": "DONE", "idle": "FREE", "errored": "ERROR", "limit_reached": "ON HOLD", "asleep": "ASLEEP"}.get(state, "HERE")
	p.word.pixel_size = minf(_size().y * 0.29 / 64.0, _size().y * 1.03 / maxf(p.word.font.get_string_size(p.word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 1.0))
	p.tab.material_override = _tab(state)

func _letter(p: Plate, given: String, real: String, title: String) -> void:
	var size := _size()
	var room := size.x - size.y * 1.16 - 0.10
	var whole := room
	if real != given:
		p.real_line.text = real
		_fit(p.real_line, size.y * 0.28, room * 0.34)
		room *= 0.62
	else:
		p.real_line.text = ""
	p.name_line.text = given
	_fit(p.name_line, size.y * 0.46, room)
	p.title_line.text = title
	_fit(p.title_line, size.y * 0.29, whole)

static func _fit(l: Label3D, height: float, room: float) -> void:
	l.pixel_size = minf(height / 64.0, room / maxf(l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 1.0))

## Enamel in the colour of the state. The word is there for whoever cannot tell the colours apart.
static func _tab(state: String) -> Material:
	if not _tabs.has(state):
		var c := Color("#8FA0B8") if state == "asleep" else Palette.state_color(state)
		var m := StandardMaterial3D.new()
		m.albedo_color = c.lerp(Color.WHITE, 0.18)
		m.roughness = 0.25
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = Mats.energy(0.55 if state == "needs_input" else 0.22)
		_tabs[state] = m
	return _tabs[state]
