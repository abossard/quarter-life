class_name Workstation
extends Node3D
## One TUIOS window. Owner: station module. Origin: floor under the front edge of the desk; sitter at +Z facing -Z.
## What TUIOS knows about the pane lies on the desk (DeskThings). Whatever does not move is drawn as one mesh once the desk is
## at rest (StationPack); its parts come back when something stirs.

var window_id := ""
var accent := Color.ORANGE
## "castle", "lab" or "" for either. Set it before setup() to match the furniture to a room.
var style_hint := ""
## Markers, all direct children. A character's root goes on them as is.
var seat := Marker3D.new()      ## seated at the desk, faces -Z
var stand := Marker3D.new()     ## standing beside the chair, faces the room. See receive()
var visitor := Marker3D.new()   ## where someone stands to talk to the sitter
var hands := Marker3D.new()     ## middle of the keyboard's home row, for the wrists of the sitter
var screen: TerminalScreen
var phone: DeskPhone
var beacon: StationBeacon
var state := ""
var kind := ""

const NIGHT := 0.14                 ## of the lamp while somebody sleeps at the desk
const REST := 1.2                   ## seconds without a change before the parts become one mesh
const CHAIR_AWAY := Vector3(0.10, 0, 1.02)
const VISIT := Vector3(1.2, 0, 0.5)      ## beside the sitter: from here one sees their face and what is on their screen
const STAND := Vector3(0.75, 0, 1.0)

var _set: DeskSet
var _desk: Node3D
var _chair: Node3D
var _pole: Node3D
var _pole_at := 1                   ## the corner of the desk that it stands on, 1 for the right as the sitter has it
var _plate: NamePlate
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
var _things := DeskThings.new()
var _agent := {}
var _session := ""
var _asleep := false
var _watch := Timer.new()           ## falling asleep has no message: it is a matter of time
var _light := 1.0
var _dim: Tween
var _settled := false               ## true once setup is done; from then on changes are shown and not just there
var _whole: Array[MeshInstance3D] = []       ## the parts at rest, as one mesh for each material
var _hidden: Array[MeshInstance3D] = []      ## the parts that it stands for
var _rest_in := 0.0
var _taken := {}                    ## places on the desk that are not free for clutter
static var _joined := -1

func _init() -> void:
	seat.name = "Seat"; stand.name = "Stand"; visitor.name = "Visitor"; hands.name = "Hands"
	for m: Marker3D in [seat, stand, visitor, hands]:
		add_child(m)
	seat.position = Vector3(0, 0, 0.44)
	receive(1, false)
	hands.position = Vector3(0, 0.76, 0.09)
	set_process(false)

## hand: from which side one comes to this desk, as the sitter has it, 1 for the right. They get up on the other side, and look
## to where people come from: over the desk when the room is before them, else away from it. The pole with the beacon stands
## on the far corner then, so that it does not cut the face in two for whoever comes in.
func receive(hand: int, open: bool) -> void:
	_pole_at = -hand if open else 1
	if _pole and _pole.position.x * _pole_at < 0.0:
		_pole.position.x *= -1.0
		_stir()
	visitor.transform = Transform3D(Basis.looking_at(Vector3(-hand, 0, -0.1)), VISIT * Vector3(hand, 1, 1))
	stand.transform = Transform3D(Basis(Vector3.UP, -0.5 * hand if open else PI), STAND * Vector3(-hand, 1, 1))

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
	_plate = NamePlate.new()
	_plate.name = "Plate"
	_plate.position = screen.position + Vector3(0, TerminalScreen.TOP[tube] - (0.006 if tube == 1 else 0.0), [-0.03, 0.0, -0.02][tube])
	add_child(_plate)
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
	_pole.position = Vector3(0.90 * _pole_at, DeskSet.TOP, -DeskSet.DEPTH)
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
	Contact.under(self, Vector2(2.3, 1.25), false, 0.62, 0.42)
	Contact.under(_chair, Vector2(0.95, 0.95))
	_things.name = "Things"
	_things.window_id = window_id
	_things.stirred.connect(_stir)
	add_child(_things)
	_watch.timeout.connect(_look_after)
	add_child(_watch)

	kind = str(window.get("kind", "shell"))
	var busy := kind != "shell"
	var free: Array[String] = ["left", "top"]
	free.append("back_right" if kind != "process" else "back_left")
	if kind == "agent":
		free.append("back_left")
	_lamp = _set.lamp(Vector3(0.84 if kind == "process" else -0.80, DeskSet.TOP + 0.001, -0.66))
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
	_settled = true
	_things.still = false
	_stir()

func _ready() -> void:
	Bus.screen_updated.connect(_on_screen)
	Bus.agent_changed.connect(_on_agent)
	Bus.window_changed.connect(_on_window)
	Bus.terminal_opened.connect(_on_reading.bind(true))
	Bus.terminal_closed.connect(_on_reading.bind(false))
	Bus.command_finished.connect(_on_command)
	Bus.session_changed.connect(_on_session)
	Bus.window_added.connect(_on_neighbour)
	Bus.window_removed.connect(func(_id: String, session: String) -> void: _on_neighbour({"session": session}))
	Settings.changed.connect(func(key: String) -> void: if key == "sleep_after": _look_after())

func apply(window: Dictionary) -> void:
	var agent: Dictionary = window["agent"] if window.get("agent") is Dictionary else {}
	_agent = agent
	_session = str(window.get("session", ""))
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
	_things.apply(window)
	_make_room()
	phone.set_waiting(_things.facts["unread"])
	_write_plate(window, agent)
	_write_badge(agent)
	set_state(str(agent.get("state", "unknown")) if not agent.is_empty() else "idle")
	_show_state()
	set_subagents(agent.get("subagents", []) if agent.get("subagents") is Array else [])
	_look_after()

func set_state(new_state: String) -> void:
	if new_state == state:
		return
	state = new_state
	_show_state()
	_fx.burn(state == "errored")

func _show_state() -> void:
	var at_plate := state
	if _exited:
		at_plate = "ended"
	elif kind != "agent":
		at_plate = "running" if kind == "process" else "shell"
	elif _asleep:
		at_plate = "asleep"
	# The lamp is for people.
	beacon.set_state(state if at_plate == state else "off")
	_plate.set_state(at_plate, not _settled)

## Whether the person here sleeps: the lamp is a night light, the screen saver runs, the beacon is dark and the candle out.
func is_asleep() -> bool:
	return _asleep

## Somebody has the terminal of this pane open.
func is_read() -> bool:
	return _read

func set_asleep(on: bool) -> void:
	if on == _asleep:
		return
	_asleep = on
	_show_state()
	screen.set_resting(on)
	_things.set_asleep(on)
	_set_light(2.5 if on else 0.5)
	if _settled:
		Sfx.play_at("relay", self, -6.0)

## Called when something changed, and every second while somebody might fall asleep.
func _look_after() -> void:
	set_asleep(kind == "agent" and not _exited and People.is_asleep(_agent))
	var may := kind == "agent" and not _asleep and str(_agent.get("state", "")) in ["idle", "done"]
	if may and _watch.is_stopped() and _watch.is_inside_tree():
		_watch.start(1.0)
	elif not may:
		_watch.stop()

func _set_light(seconds: float) -> void:
	var goal := 0.0 if kind == "shell" else (NIGHT if _asleep else 1.0)
	if _dim:
		_dim.kill()
	if not _settled or not is_inside_tree():
		_light = goal
		_set.set_light(goal)
	elif goal != _light:
		_dim = create_tween()
		_dim.tween_method(func(v: float) -> void:
			_light = v
			_set.set_light(v), _light, goal, seconds)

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
		d.perch = _plate.position + Vector3(x, 0.235, -0.024) if slot < 4 else screen.position + Vector3(x, TerminalScreen.TOP[screen.style] + 0.086, -0.2)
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
	_part()
	screen.set_power(false, true)
	_fx.burn(false)
	var up := screen.position
	var things: Array[Node3D] = [phone, _lamp]
	if _machine:
		things.append(_machine)
	things.append_array(_set.items)
	things.append_array(_things.present())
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
	_moving.tween_callback(_stir).set_delay(t + 0.4)
	await _moving.finished

func _let_drones_out() -> void:
	for d: StationDrone in _drones.values():
		d.visible = true
		d.hatch(screen.position + Vector3(0, 0.3, -0.1))

## The station folds itself into the floor. Await it, then free the station.
func fold() -> void:
	_stop_moving()
	_part()
	set_subagents([])
	_fx.burn(false)
	beacon.set_state("off")
	phone.hang_up()
	screen.set_power(false)
	Sfx.play_at("station_fold", self)
	_moving = create_tween().set_parallel()
	var t := 0.3
	var things: Array[Node3D] = [_plate]
	things.append_array(_things.present())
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

# --- many parts, one mesh ---

## Something moved: the parts are drawn one by one until nothing has changed for a moment.
func _stir() -> void:
	_part()
	_rest_in = REST
	set_process(true)

func _process(delta: float) -> void:
	_rest_in -= delta
	if _rest_in > 0.0 or (_moving and _moving.is_running()) or _joined == Engine.get_process_frames():
		return
	# One desk a frame, or a room that opens would stall.
	_joined = Engine.get_process_frames()
	set_process(false)
	_join()

func _join() -> void:
	_part()
	# A material that only one part has would not become fewer.
	var uses := {}
	var parts: Array[MeshInstance3D] = []
	for c in get_children():
		# The chair rolls, the drones fly, and the telephone hops when it rings.
		if c is Node3D and c != _chair and c != phone and not c is StationDrone:
			_gather(c, parts)
	for mi in parts:
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			uses[m] = int(uses.get(m, 0)) + 1
	var large := StationPack.new()
	var small := StationPack.new()
	for mi in parts:
		var pays := true
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			pays = pays and (StationKit.is_shared(m) or uses[m] > 1)
		if pays:
			(small if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else large).add_node(mi, _place_of(mi), false)
	for pack: StationPack in [large, small]:
		if pack.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Whole"
		mi.mesh = pack.commit(false)
		if pack == small:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 22.0
		add_child(mi)
		_whole.append(mi)
		_hidden.append_array(pack.sources)
	for mi in _hidden:
		mi.visible = false

## Every mesh below this node that is there and does not move by itself.
func _gather(root: Node3D, into: Array[MeshInstance3D]) -> void:
	if not root.visible:
		return
	var mi := root as MeshInstance3D
	if mi and mi.mesh and not mi.has_meta("moves"):
		into.append(mi)
	for c in root.get_children():
		if c is Node3D:
			_gather(c, into)

func _place_of(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != self:
		t = n.transform * t
		n = n.get_parent()
	return t

func _part() -> void:
	for mi in _whole:
		mi.visible = false
		mi.queue_free()
	_whole.clear()
	for mi in _hidden:
		if is_instance_valid(mi):
			mi.visible = true
	_hidden.clear()

func _stop_moving() -> void:
	if _moving and _moving.is_valid():
		_moving.custom_step(60.0)
		_moving.kill()

# --- parts ---

func _change_kind() -> void:
	_stir()
	set_occupied(kind == "agent")
	if kind == "process" and _machine == null:
		_machine = ProcessMachine.new()
		_machine.name = "Machine"
		_machine.build(_set.seed)
		_machine.position = Vector3(-0.68, DeskSet.TOP, -0.56)
		add_child(_machine)
	elif kind != "process" and _machine:
		_machine.queue_free()
		_machine.visible = false
		_machine = null
	_show_state()
	_make_room()
	_set_light(0.6)

## Clutter goes from where something of TUIOS or the machine wants to stand.
func _make_room() -> void:
	var taken := _things.taken.duplicate()
	if _machine:
		for place: String in ["left", "back_left"]:
			taken[place] = true
		# The lamp stands where the machine goes, unless the desk was a machine's from the start.
		if _lamp.position.x < 0.0:
			taken["lamp"] = true
	if taken == _taken:
		return
	_taken = taken
	_stir()
	_lamp.visible = not taken.has("lamp")
	_set.make_room(taken)

func _chair_pose(occupied: bool) -> Transform3D:
	if occupied:
		return Transform3D(Basis.IDENTITY, seat.position)
	var side := 1.0 if _set.seed % 2 else -1.0
	return Transform3D(Basis(Vector3.UP, side * (0.7 + _set.seed % 7 * 0.12)), Vector3(CHAIR_AWAY.x * side, 0, CHAIR_AWAY.z))

func _make_badge(tube: int) -> void:
	_badge_card = MeshInstance3D.new()
	var card := QuadMesh.new()
	card.size = Vector2(0.134, 0.0235)
	_badge_card.mesh = card
	_badge_card.position = TerminalScreen.BADGE[tube] + Vector3(0, 0, 0.0012)
	screen.add_child(_badge_card)
	_badge = StationKit.label(StationKit.SIGN, 64, Color("#15110C"), 0.0195)
	_badge.position = Vector3(0, 0, 0.0006)
	_badge_card.add_child(_badge)

func _write_plate(window: Dictionary, agent: Dictionary) -> void:
	var real := str(agent.get("name", "")) if str(agent.get("name", "")) != "" else str(window.get("title", ""))
	real = StationKit.clean(real, 80)
	if real == "":
		real = "unnamed"
	var shown := StationKit.clean(str(agent.get("display_name", "")), 60)
	var n := int(window.get("workspace", 1))
	var place := "WORKSPACE %d" % n
	for w: Variant in Store.session(_session).get("workspaces", []):
		if w is Dictionary and int((w as Dictionary).get("n", 0)) == n and str((w as Dictionary).get("name", "")) != "":
			place = "%d  %s" % [n, StationKit.clean(str((w as Dictionary)["name"]), 24).to_upper()]
	var branch: String = _things.facts["branch"]
	if branch != "":
		# A tree for a worktree, a fork for a branch, a star when something is not committed.
		branch = ("\uf1bb " if _things.facts["worktree"] else "\ue0a0 ") + branch + (" *" if _things.facts["dirty"] else "")
	# The real name is what one types, so it is always there.
	if shown != "" and shown != real:
		_plate.write(shown, real + "  \u00b7  " + place, branch)
	else:
		_plate.write(real, place, branch)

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
	StationKit.fit(_badge, 0.124, 0.0250)

## Glows a little, like a lit sign, because the case around it is often in the dark.
static func _enamel(colour: Color) -> StandardMaterial3D:
	var m := Mats.plain(colour, 0.25).duplicate() as StandardMaterial3D
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = Mats.energy(0.45)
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

func _on_agent(id: String, _new: Dictionary, _previous: String) -> void:
	if screen == null:
		return
	if id == window_id:
		apply(Store.window(id))
	else:
		_on_neighbour(Store.window(id))

## Somebody in this room came, went or changed: that may be a child or the parent.
func _on_neighbour(window: Dictionary) -> void:
	var far_parent: bool = _things.facts["parent_name"] != "" and _things.facts["parent"] == ""
	if screen and (window.get("session") == _session or far_parent) and Store.windows.has(window_id):
		var facts := DeskThings.read(Store.window(window_id))
		if facts != _things.facts:
			_things.show_facts(facts)
			_make_room()

func _on_session(session: Dictionary) -> void:
	if screen and session.get("id") == _session and Store.windows.has(window_id):
		apply(Store.window(window_id))

func _on_command(id: String, exit: int, line: String) -> void:
	if id == window_id and screen:
		_things.ring(line, exit)
		_make_room()

func _on_window(window: Dictionary) -> void:
	if window.get("id") == window_id and screen:
		apply(window)
