class_name Workstation
extends Node3D
## One TUIOS window. Owner: station module. Origin: floor under the front edge of the desk; sitter at +Z facing -Z.

var window_id := ""
var accent := Color.ORANGE
## "castle", "lab" or "" for either. Set it before setup() to match the furniture to a room.
var style_hint := ""
## Markers, all direct children. A character's root goes on them as is.
var seat := Marker3D.new()      ## seated at the desk, faces -Z
var stand := Marker3D.new()     ## standing behind the chair, faces the room (+Z)
var visitor := Marker3D.new()   ## where someone stands to talk to the sitter
var hands := Marker3D.new()     ## middle of the keyboard's home row, for the wrists of the sitter
var screen: TerminalScreen
var phone: DeskPhone
var beacon: StationBeacon
var state := ""
var kind := ""

const PLATE_FONT: Font = preload("res://assets/fonts/Cinzel.ttf")
const SIGN_FONT: Font = preload("res://assets/fonts/Rajdhani-Bold.ttf")
const CHAIR_AWAY := Vector3(0.10, 0, 1.02)

var _set: DeskSet
var _desk: Node3D
var _chair: Node3D
var _pole: Node3D
var _plate: Node3D
var _title: Array[Label3D] = []
var _line: Label3D
var _badge: Label3D
var _badge_card: MeshInstance3D
var _lamp: Node3D
var _machine: ProcessMachine
var _fx: StationFx
var _drones := {}
var _drone_anchor: Node3D
var _exited := false
var _occupied := true
var _read := false
var _solid: Array[CollisionShape3D] = []
var _moving: Tween

func _init() -> void:
	seat.name = "Seat"; stand.name = "Stand"; visitor.name = "Visitor"; hands.name = "Hands"
	for m: Marker3D in [seat, stand, visitor, hands]:
		add_child(m)
	seat.position = Vector3(0, 0, 0.44)
	stand.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.75, 0, 1.0))
	visitor.transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(1.1, 0, 1.9))
	hands.position = Vector3(0, 0.76, 0.09)

func setup(window: Dictionary, room_accent: Color) -> void:
	window_id = str(window.get("id", ""))
	accent = room_accent
	var seed := Palette.hash_of(window_id)
	_set = DeskSet.new(seed, style_hint)
	_desk = _set.desk()
	add_child(_desk)
	var tray := StationKit.make("tray")
	tray.position = Vector3(0, 0.728, 0.09)
	_desk.add_child(tray)
	var keys := StationKit.make("keyboard", {"shell": _set.shell_material()})
	keys.position = Vector3(0, 0.728, 0.085)
	_desk.add_child(keys)
	var cables := StationKit.make("cables")
	cables.position = Vector3(0, DeskSet.TOP, -DeskSet.DEPTH)
	_desk.add_child(cables)
	for n: Node3D in [tray, keys, cables]:
		StationKit.detail(n, 22.0)

	screen = TerminalScreen.new()
	screen.name = "Screen"
	screen.window_id = window_id
	var tube := _set.screen_style()
	screen.build(tube, _set.shell_material(), _set.phosphor(), seed % 1000 / 100.0)
	screen.position = Vector3(0, DeskSet.TOP + [0.3425, 0.352, 0.338][tube], -0.36)
	add_child(screen)
	_make_plate(tube)
	_make_badge(tube)

	phone = DeskPhone.new()
	phone.name = "Phone"
	phone.number = str(4000 + seed % 997)
	phone.desk_edge = 0.27
	phone.build(seed / 3)
	phone.transform = Transform3D(Basis(Vector3.UP, -0.42), Vector3(0.67, DeskSet.TOP, -0.27))
	add_child(phone)
	StationKit.detail(phone, 26.0)

	_pole = StationKit.make("pole")
	_pole.position = Vector3(0.90, DeskSet.TOP, -DeskSet.DEPTH)
	add_child(_pole)
	beacon = StationBeacon.new()
	beacon.name = "Beacon"
	beacon.position = Vector3(0, 0.978, -0.022)
	_pole.add_child(beacon)

	_chair = _set.chair()
	add_child(_chair)
	_fx = StationFx.new()
	_fx.position = screen.position + Vector3(0, 0.27, -0.24)
	_fx.sparked.connect(screen.stutter)
	add_child(_fx)
	_make_solid()

	kind = str(window.get("kind", "shell"))
	var busy := kind != "shell"
	var free: Array[String] = ["left", "top"]
	free.append("back_right" if kind != "process" else "back_left")
	if kind == "agent":
		free.append("back_left")
	_lamp = _set.lamp(Vector3(0.66 if kind == "process" else -0.80, DeskSet.TOP + 0.001, -0.66), busy)
	add_child(_lamp)
	if kind == "process":
		free.erase("left")
		free.erase("back_left")
	_set.clutter(self, free, screen.position + Vector3(0, TerminalScreen.TOP[tube], 0), busy)
	_occupied = kind == "agent"
	_chair.transform = _chair_pose(_occupied)
	kind = ""
	apply(window)
	var last: Dictionary = Store.screens.get(window_id, {})
	if not last.is_empty():
		screen.show_screen(last)

func _ready() -> void:
	Bus.screen_updated.connect(_on_screen)
	Bus.agent_changed.connect(_on_agent)
	Bus.window_changed.connect(_on_window)
	Bus.terminal_opened.connect(_on_reading.bind(true))
	Bus.terminal_closed.connect(_on_reading.bind(false))

func apply(window: Dictionary) -> void:
	var agent: Dictionary = window["agent"] if window.get("agent") is Dictionary else {}
	var gone := _exited
	_exited = bool(window.get("exited", false))
	var new_kind := str(window.get("kind", "shell"))
	if new_kind != kind:
		kind = new_kind
		_change_kind()
	screen.set_kind(kind, _exited)
	if gone and not _exited:
		screen.show_screen(Store.screens.get(window_id, {}))
	if _machine:
		var process: Dictionary = window["process"] if window.get("process") is Dictionary else {}
		_machine.set_program(str(process.get("name", "")))
		_machine.run(kind == "process" and not _exited)
	_write_plate(window, agent)
	_write_badge(agent)
	set_state(str(agent.get("state", "unknown")) if not agent.is_empty() else "idle")
	set_subagents(agent.get("subagents", []) if agent.get("subagents") is Array else [])

func set_state(new_state: String) -> void:
	if new_state == state:
		return
	state = new_state
	beacon.set_state(state)
	_fx.burn(state == "errored")

## One drone for each subagent.
func set_subagents(list: Array) -> void:
	var wanted := {}
	for i in mini(list.size(), 8):
		if list[i] is Dictionary:
			wanted[str((list[i] as Dictionary).get("id", i))] = list[i]
	for id: String in _drones.keys():
		if not wanted.has(id):
			(_drones[id] as StationDrone).leave()
			_drones.erase(id)
	for id: String in wanted:
		if _drones.has(id):
			(_drones[id] as StationDrone).apply(wanted[id])
			continue
		var taken: Array = _drones.values().map(func(other: StationDrone) -> int: return other.slot)
		var slot := 0
		while slot in taken:
			slot += 1
		var d := StationDrone.new()
		d.build(wanted[id], slot)
		d.anchor = _drone_anchor
		d.flock = _drones
		d.points = [screen.position + Vector3(0.36, 0.05, -0.05), phone.position + Vector3(0, 0.12, 0), Vector3(-0.6, DeskSet.TOP + 0.05, -0.25), hands.position]
		# Four sit on the name plate like birds, the rest behind it on the tube.
		var x := -0.222 + 0.148 * (slot % 4)
		d.perch = _plate.position + Vector3(x, 0.201, -0.018) if slot < 4 else screen.position + Vector3(x, TerminalScreen.TOP[screen.style] + 0.086, -0.2)
		d.keep_clear(_read)
		add_child(d)
		d.hatch(screen.position + Vector3(0, 0.3, -0.1))
		_drones[id] = d

## Drones circle this node (a character's head or body) instead of the seat. null: the seat again.
func set_drone_anchor(node: Node3D) -> void:
	_drone_anchor = node
	for d: StationDrone in _drones.values():
		d.anchor = node

## Someone sat down or stood up: the chair rolls in or out.
func set_occupied(on: bool, seconds := 0.45) -> void:
	if on == _occupied:
		return
	_occupied = on
	if is_inside_tree():
		create_tween().tween_property(_chair, "transform", _chair_pose(on), seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_chair.transform = _chair_pose(on)

## Where the camera goes for the full-screen terminal, in the space of this station. fov is vertical, in degrees;
## 0 takes the player's own. A narrow one (terminal_fov) shows less of the curve of the glass and reads better.
func terminal_view(fov := 0.0) -> Transform3D:
	var aspect := 16.0 / 9.0
	if is_inside_tree():
		var size := get_viewport().get_visible_rect().size
		aspect = size.x / maxf(size.y, 1.0)
	return screen.transform * screen.view_from(fov if fov > 0.0 else Settings.fov, aspect)

## The field of view to use with terminal_view.
func terminal_fov() -> float:
	return 38.0

# --- arriving and leaving ---

## The station rises out of the floor and puts itself together. Call it right after setup() for a window that opened just now.
func deploy() -> void:
	_stop_moving()
	screen.set_power(false, true)
	_fx.burn(false)
	var up := screen.position
	var things: Array[Node3D] = [phone, _lamp]
	if _machine:
		things.append(_machine)
	things.append_array(_set.items)
	things.append(_plate)
	# What a tape machine pushed aside stays away.
	things = things.filter(func(n: Node3D) -> bool: return n.visible)
	for n in things:
		if not n.has_meta("scale"):
			n.set_meta("scale", n.scale)
		n.scale = Vector3.ONE * 0.001
		n.visible = false
	_desk.position.y = -0.86
	_pole.position.y = DeskSet.TOP - 1.95
	screen.position = up + Vector3(0, 1.5, 0)
	screen.scale = Vector3.ONE * 0.001
	var home := _chair_pose(_occupied)
	_chair.transform = Transform3D(Basis(Vector3.UP, 5.2) * home.basis, home.origin + Vector3(0.5, 0, 1.3))
	_chair.visible = false
	for d: StationDrone in _drones.values():
		d.visible = false
	StationFx.dust(self, Vector3(0, 0.05, -0.45), Vector3(1.0, 0.03, 0.45), 30)
	StationFx.furnace(self, Vector3(0, 0.12, -0.45), 1.5)
	Sfx.play_at("station_rise", self)
	_moving = create_tween().set_parallel()
	_moving.tween_property(_desk, "position:y", 0.0, 0.85).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_moving.tween_property(_pole, "position:y", DeskSet.TOP, 0.9).set_delay(0.55).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_moving.tween_property(screen, "scale", Vector3.ONE, 0.25).set_delay(0.75)
	_moving.tween_property(screen, "position", up, 0.55).set_delay(0.85).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_moving.tween_callback(func() -> void: _chair.visible = true).set_delay(0.9)
	_moving.tween_property(_chair, "transform", home, 0.8).set_delay(0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var t := 1.2
	for n in things:
		_moving.tween_callback(n.show).set_delay(t)
		_moving.tween_property(n, "scale", n.get_meta("scale"), 0.34).set_delay(t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t += 0.055
	_moving.tween_callback(screen.set_power.bind(true)).set_delay(1.6)
	_moving.tween_callback(func() -> void: _fx.burn(state == "errored")).set_delay(1.7)
	_moving.tween_callback(_let_drones_out).set_delay(2.0)
	await _moving.finished

func _let_drones_out() -> void:
	for d: StationDrone in _drones.values():
		d.visible = true
		d.hatch(screen.position + Vector3(0, 0.3, -0.1))

## The station folds itself into the floor. Await it, then free the station.
func fold() -> void:
	_stop_moving()
	set_subagents([])
	_fx.burn(false)
	beacon.set_state("idle")
	phone.hang_up()
	screen.set_power(false)
	Sfx.play_at("station_fold", self)
	_moving = create_tween().set_parallel()
	var t := 0.3
	var things: Array[Node3D] = [_plate]
	things.append_array(_set.items)
	if _machine:
		things.append(_machine)
	things.append_array([_lamp, phone] as Array[Node3D])
	for n in things:
		_moving.tween_property(n, "scale", Vector3.ONE * 0.001, 0.22).set_delay(t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		_moving.tween_callback(n.hide).set_delay(t + 0.22)
		t += 0.03
	_moving.tween_property(_pole, "position:y", DeskSet.TOP - 1.95, 0.7).set_delay(0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_moving.tween_property(_chair, "scale", Vector3.ONE * 0.001, 0.3).set_delay(0.7).set_ease(Tween.EASE_IN)
	_moving.tween_property(screen, "position:y", screen.position.y - 1.6, 0.75).set_delay(t).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_moving.tween_property(_desk, "position:y", -1.2, 0.75).set_delay(t + 0.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_moving.tween_callback(StationFx.furnace.bind(self, Vector3(0, 0.12, -0.45), 1.2)).set_delay(t)
	_moving.tween_callback(StationFx.dust.bind(self, Vector3(0, 0.05, -0.45), Vector3(1.0, 0.03, 0.45), 22)).set_delay(t + 0.55)
	for s in _solid:
		s.disabled = true
	await _moving.finished

func _stop_moving() -> void:
	if _moving and _moving.is_valid():
		_moving.custom_step(60.0)
		_moving.kill()

# --- parts ---

func _change_kind() -> void:
	set_occupied(kind == "agent")
	if kind == "process" and _machine == null:
		_machine = ProcessMachine.new()
		_machine.name = "Machine"
		_machine.build(_set.seed)
		_machine.position = Vector3(-0.68, DeskSet.TOP, -0.56)
		# What stood there makes room.
		for n: Node3D in _set.items + ([_lamp] as Array[Node3D]):
			if n.position.x < -0.40 and n.position.z < -0.2 and n.position.y < DeskSet.TOP + 0.1:
				n.visible = false
		add_child(_machine)
	elif kind != "process" and _machine:
		_machine.queue_free()
		_machine = null
		for n: Node3D in _set.items + ([_lamp] as Array[Node3D]):
			n.visible = true
	for l in _set.bulbs:
		l.visible = kind != "shell"

func _chair_pose(occupied: bool) -> Transform3D:
	if occupied:
		return Transform3D(Basis.IDENTITY, seat.position)
	var side := 1.0 if _set.seed % 2 else -1.0
	return Transform3D(Basis(Vector3.UP, side * (0.7 + _set.seed % 7 * 0.12)), Vector3(CHAIR_AWAY.x * side, 0, CHAIR_AWAY.z))

func _make_plate(tube: int) -> void:
	_plate = StationKit.make("plate")
	_plate.position = screen.position + Vector3(0, TerminalScreen.TOP[tube] - (0.006 if tube == 1 else 0.0), [-0.03, 0.0, -0.02][tube])
	add_child(_plate)
	var face := Node3D.new()
	face.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-10)), Vector3(0, 0.066, 0)).translated_local(Vector3(0, 0, 0.0042))
	_plate.add_child(face)
	# Engraving: a dark cut, filled with the luminous paint of old instruments, so that it reads in the dark.
	for i in 2:
		var l := _label(PLATE_FONT, 96, Color("#120A03") if i == 0 else Color("#FFD9A0"))
		l.position = Vector3(0, 0.0125 + (0.0011 if i == 0 else 0.0), 0.0002 * i)
		l.render_priority = i
		l.outline_size = 14 if i == 0 else 0
		l.outline_modulate = Color("#120A03")
		l.shaded = i == 0
		face.add_child(l)
		_title.append(l)
	_line = _label(SIGN_FONT, 64, Color("#E8A860") * 0.8)
	_line.outline_size = 12
	_line.outline_modulate = Color("#120A03")
	_line.shaded = false
	_line.position = Vector3(0, -0.0275, 0.0003)
	_line.pixel_size = 0.00031
	face.add_child(_line)

func _make_badge(tube: int) -> void:
	_badge_card = MeshInstance3D.new()
	var card := QuadMesh.new()
	card.size = Vector2(0.134, 0.0235)
	_badge_card.mesh = card
	_badge_card.position = TerminalScreen.BADGE[tube] + Vector3(0, 0, 0.0012)
	screen.add_child(_badge_card)
	_badge = _label(SIGN_FONT, 64, Color("#15110C"))
	_badge.pixel_size = 0.00030
	_badge.position = Vector3(0, 0, 0.0006)
	_badge.outline_size = 5
	_badge.outline_modulate = _badge.modulate
	_badge_card.add_child(_badge)

func _label(font: Font, size: int, colour: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.modulate = colour
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.visibility_range_end = 20.0
	return l

func _write_plate(window: Dictionary, agent: Dictionary) -> void:
	var title := str(agent.get("name", "")) if str(agent.get("name", "")) != "" else str(window.get("title", ""))
	title = title.strip_escapes().strip_edges()
	if title == "":
		title = "unnamed"
	title = title.left(27) + "\u2026" if title.length() > 28 else title
	var wide := PLATE_FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 96)
	var size := minf(0.00066, 0.435 / maxf(wide.x, 1.0))
	for l in _title:
		l.text = title
		l.pixel_size = size
	var n := int(window.get("workspace", 1))
	var place := "WORKSPACE %d" % n
	for w: Variant in Store.session(str(window.get("session", ""))).get("workspaces", []):
		if w is Dictionary and int((w as Dictionary).get("n", 0)) == n and str((w as Dictionary).get("name", "")) != "":
			place += "  \u00b7  " + str((w as Dictionary)["name"]).to_upper().left(24)
	_line.text = place

func _write_badge(agent: Dictionary) -> void:
	_badge_card.visible = not agent.is_empty()
	if agent.is_empty():
		return
	var harness := str(agent.get("harness", ""))
	var label := str(agent.get("harness_label", harness)).strip_escapes().to_upper().left(20)
	if label == _badge.text:
		return
	var colour := Color(DeskSet.HARNESS[harness]) if DeskSet.HARNESS.has(harness) else Color.from_hsv(Palette.hash_of(harness) % 360 / 360.0, 0.5, 0.85)
	_badge_card.material_override = _enamel(colour)
	_badge.text = label
	_badge.pixel_size = minf(0.00030, 0.124 / maxf(SIGN_FONT.get_string_size(_badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 1.0))

## Glows a little, like a lit sign, because the case around it is often in the dark.
static func _enamel(colour: Color) -> StandardMaterial3D:
	var m := Mats.plain(colour, 0.25).duplicate() as StandardMaterial3D
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = 0.45
	return m

func _make_solid() -> void:
	var body := StaticBody3D.new()
	body.name = "Desk"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	_box(body, Vector3(2.0, DeskSet.TOP, DeskSet.DEPTH), Vector3(0, DeskSet.TOP * 0.5, -DeskSet.DEPTH * 0.5))
	_box(body, Vector3(0.70, 0.62, 0.5), Vector3(0, screen.position.y - 0.02, -0.55))
	var stool := StaticBody3D.new()
	stool.name = "Chair"
	stool.collision_layer = 1
	stool.collision_mask = 0
	_chair.add_child(stool)
	_box(stool, Vector3(0.46, 0.94, 0.46), Vector3(0, 0.47, 0.05))
	var area := Area3D.new()
	area.name = "Interact"
	area.collision_layer = 1 << 3
	area.collision_mask = 0
	area.monitoring = false
	area.set_meta("window_id", window_id)
	add_child(area)
	_box(area, Vector3(2.0, 1.1, 1.15), Vector3(0, 1.0, -0.38))

func _box(owner_body: CollisionObject3D, size: Vector3, at: Vector3) -> void:
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	s.shape = b
	s.position = at
	owner_body.add_child(s)
	_solid.append(s)

func _on_screen(id: String, content: Dictionary) -> void:
	if id == window_id and screen:
		screen.show_screen(content)

## Nobody wants a drone between their eyes and the page.
func _on_reading(id: String, on: bool) -> void:
	if id == window_id:
		_read = on
		for d: StationDrone in _drones.values():
			d.keep_clear(on)

func _on_agent(id: String, _agent: Dictionary, _previous: String) -> void:
	if id == window_id and screen:
		apply(Store.window(id))

func _on_window(window: Dictionary) -> void:
	if window.get("id") == window_id and screen:
		apply(window)
