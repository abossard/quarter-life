class_name Level
extends Node3D
## The keep, built from Store.world: floors with rooms round the well, the lift, the gatehouse, the night outside.
## It follows the daemon while it runs: new sessions open rooms, closed ones are walled up, new floors rise.

## A session that came after the start has its room, stations and all, and its door is about to open.
signal room_opened(session_id: String)
## The room of a session was replaced by a new one: stations are new nodes.
signal room_rebuilt(session_id: String)
signal room_sealed(session_id: String)

const FLOOR_HEIGHT := 7.0
const SLOTS: Array[String] = ["N1", "N2", "E1", "E2", "S1", "S2", "W1", "W2"]
const NOWHERE := -1
const MOOD := {"ambient": Color("#4C5F85"), "ambient_energy": 0.75, "fog_density": 0.014, "exposure": 1.12}

var plan := FloorPlan.new()
var floors: Array[KeepFloor] = []
var core := CoreShaft.new()
var lift := KeepLift.new()
var gatehouse := Gatehouse.new()
var office := ManagerOffice.new()   ## what stands in the office behind the hall
var forecourt := Forecourt.new()
var environment: Environment
## Whose eyes decide what is drawn. The active camera when it is not set.
var viewer: Node3D

var _rooms := {}          ## session id -> Room
var _shown := {}          ## session id -> bool, what set_visible_for_player last got
var _busy := {}           ## session ids with a ceremony under way
var _built := false
var _room_now := ""
var _floor_now := NOWHERE
var _mood_key := "?"
var _painted := {}          ## session -> what its door says and in which colours
var _mood_node: Node
var _tick := 0
var _stale_directory := true
var _directory_wait := 0.0

# --- building -----------------------------------------------------------------------------------------------------------

## Builds everything for Store.world. Await it. Emits Bus.build_progress, then Bus.level_ready.
func build() -> void:
	var sessions: Array = Store.world.get("sessions", [])
	plan = FloorPlan.of(sessions)
	var count := plan.storeys.size()
	await _stage("Surveying the ground", 0.01, "%d %s, %d %s" % [sessions.size(), "session" if sessions.size() == 1 else "sessions", count, "floors"])
	_make_environment()
	await _stage("Digging the well", 0.03, "for a quarter of a core")
	add_child(core)
	core.build(count)
	Sfx.play_at("core_hum", core, 0.0, true)
	for i in count:
		await _stage("Raising floor %d" % i, 0.06 + 0.24 * i / count, _floor_detail(i))
		await _raise(i, i == count - 1)
	await _stage("Winding the lift", 0.31, "%d stops" % count)
	add_child(lift)
	lift.build(count, _titles())
	await _stage("Hanging the castle door", 0.33, "two leaves, one opinion")
	add_child(gatehouse)
	gatehouse.build()
	add_child(office)
	office.build(plan)
	await _stage("Letting the night in", 0.36, "moor, ravine, moon")
	add_child(forecourt)
	forecourt.build(count)
	var done := 0
	for i in count:
		for slot in FloorPlan.slots_of(i):
			var id: String = plan.storeys[i].slots.get(slot, "")
			if id == "":
				continue
			var s := Store.session(id)
			if s.is_empty():
				continue
			await _stage("Furnishing %s" % _name_of(s), 0.40 + 0.52 * done / maxf(sessions.size(), 1.0), _room_detail(s))
			await _furnish_room(s, i, slot)
			done += 1
	await _stage("Painting the way", 0.94, "one line for every door")
	for f in floors:
		f.dress()
		_navigate(f)
		await get_tree().process_frame
	_connect()
	_built = true
	# TUIOS went on while all this was being built.
	for s: Dictionary in sessions:
		if not _rooms.has(s["id"]):
			plan.remove(s["id"])
	for id: String in _rooms.keys():
		if Store.sessions.has(id):
			_catch_up(id)
	refresh_signs()
	_update_view(true)
	await _stage("Lighting the torches", 0.99, "mind the quarter")
	Bus.build_progress.emit("The keep stands", 1.0, "")
	Bus.level_ready.emit()
	_reconcile()

func _stage(stage: String, fraction: float, detail: String) -> void:
	Bus.build_progress.emit(stage, fraction, detail)
	await get_tree().process_frame

func _name_of(s: Dictionary) -> String:
	return KeepSigns.clean(Looks.name_of(s))

func _floor_detail(i: int) -> String:
	var names: Array[String] = []
	for slot in FloorPlan.slots_of(i):
		if plan.storeys[i].slots.has(slot):
			names.append(_name_of(Store.session(plan.storeys[i].slots[slot])))
	return "%s: %s" % [plan.storeys[i].title, ", ".join(names)] if names else plan.storeys[i].title

func _room_detail(s: Dictionary) -> String:
	var windows: Array = s.get("windows", [])
	var people: Array[String] = []
	for w: Dictionary in windows:
		if w.get("agent") is Dictionary:
			people.append(str(w["agent"].get("name", "someone")))
	var text := "%d %s" % [windows.size(), "workstation" if windows.size() == 1 else "workstations"]
	return KeepSigns.clean("%s for %s" % [text, ", ".join(people)], 60) if people else text

func _titles() -> Array:
	return plan.storeys.map(func(s: FloorPlan.Storey) -> String: return s.title)

func _make_environment() -> void:
	environment = Moods.make(Forecourt.MOOD)
	var night := ShaderMaterial.new()
	night.shader = preload("res://level/shaders/night.gdshader")
	night.set_shader_parameter("panorama", load("res://assets/hdri/kloppenheim_02_puresky.hdr"))
	night.set_shader_parameter("moon_dir", Forecourt.moon_direction())
	var sky := Sky.new()
	sky.sky_material = night
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.volumetric_fog_sky_affect = 0.0
	var node := WorldEnvironment.new()
	node.name = "Air"
	node.environment = environment
	add_child(node)

func _raise(i: int, top: bool) -> void:
	var f := KeepFloor.new(i)
	floors.append(f)
	add_child(f)
	f.build(plan.storeys[i].title, top)
	await get_tree().process_frame

func _furnish_room(s: Dictionary, storey: int, slot: String) -> void:
	var portal: RoomPortal = floors[storey].portals[slot]
	var room := _new_room(s, storey, slot)
	portal.assign(s, room.theme)
	await room.build()
	_hide_room(s["id"], room)
	_rooms[s["id"]] = room
	portal.go_live()

func _new_room(s: Dictionary, storey: int, slot: String) -> Room:
	var taken: Array = []
	for id: String in plan.storeys[storey].slots.values():
		if _rooms.has(id) and id != s["id"]:
			taken.append((_rooms[id] as Room).theme)
	var room := RoomFactory.create(s, Palette.theme_for(str(s.get("name", s["id"])), taken))
	add_child(room)
	room.global_transform = floors[storey].global_transform * KeepFloor.slot_transform(slot)
	_follow_mood(room)
	return room

## The air follows a room that changes while the person is in it.
func _follow_mood(room: Room) -> void:
	room.mood_changed.connect(func(seconds: float) -> void:
		if _mood_key == "room:" + str(room.session.get("id", "")):
			_set_mood(room.mood(), seconds))

func _hide_room(id: String, room: Room) -> void:
	room.set_visible_for_player(false)
	_shown[id] = false

func _navigate(f: KeepFloor) -> void:
	if f.index == 0:
		var ground := KeepFloor.rect_faces(Rect2(-4.4, 13.0, 8.8, 21.0), 0.0)
		ground.append_array(OfficeShell.floor_faces())
		f.bake_navigation(ground, gatehouse.obstacles() + office.obstacles() + [[Vector3.ZERO, Vector2(7.8, 7.8), Basis.IDENTITY], [Vector3(-6.6, 0, 0), Vector2(3.0, 3.1), Basis.IDENTITY], [Vector3(-3.3, 0, 13.9), Vector2(1.5, 0.8)], [Vector3(3.3, 0, 13.9), Vector2(1.5, 0.8)]])
	else:
		f.bake_navigation()

# --- what others ask ------------------------------------------------------------------------------------------------------

func room(session_id: String) -> Room:
	return _rooms.get(session_id)

func rooms() -> Array:
	return _rooms.values()

## The room that contains a world position, or null.
func room_at(pos: Vector3) -> Room:
	for r: Room in _rooms.values():
		var p := r.global_transform.affine_inverse() * pos
		if absf(p.x) <= 6.5 and p.z <= 0.0 and p.z >= -20.0 and p.y >= -0.5 and p.y <= 6.0:
			return r
	return null

func station(window_id: String) -> Workstation:
	if window_id == "manager":
		return office.desk
	var r := room(Store.window(window_id).get("session", ""))
	return r.station(window_id) if r else null

## Outside on the square, with the bridge and the front of the keep ahead.
func spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 68.0))

func floor_index_at(pos: Vector3) -> int:
	return clampi(floori((pos.y + 0.6) / FLOOR_HEIGHT), 0, maxi(floors.size() - 1, 0))

## [{title, sessions:[id…]}] from the ground up, for the directory.
func directory() -> Array:
	return plan.directory()

## Where to put someone who wants to go to a room: on the gallery in front of the door, facing it.
func door_transform(session_id: String) -> Transform3D:
	var p := portal(session_id)
	if p == null:
		return Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 12.0))
	return p.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 2.7))

## The door of a session, or null.
func portal(session_id: String) -> RoomPortal:
	var at := plan.place_of(session_id)
	if at.is_empty() or int(at[0]) >= floors.size():
		return null
	return floors[at[0]].portals.get(at[1])

## Index of the storey that a session lives on, or -1.
func floor_of(session_id: String) -> int:
	var at := plan.place_of(session_id)
	return at[0] if at else NOWHERE

# --- what is drawn ----------------------------------------------------------------------------------------------------------

func _eye() -> Node3D:
	if is_instance_valid(viewer):
		return viewer
	return get_viewport().get_camera_3d()

func _process(delta: float) -> void:
	if not _built:
		return
	_tick += 1
	if _tick % 3 == 0:
		_update_view()
	_directory_wait -= delta
	if _stale_directory and _directory_wait <= 0.0:
		_stale_directory = false
		_directory_wait = 1.0
		_refresh_directories()
	if _tick % 30 == 0:
		_catch_the_fallen()

func _update_view(all := false) -> void:
	var eye := _eye()
	if eye == null:
		return
	var pos := eye.global_position
	var here := room_at(pos)
	var here_id: String = here.session["id"] if here else ""
	var outside := here == null and pos.z > Gatehouse.DOOR_Z and pos.y < FLOOR_HEIGHT * floors.size() + 30.0
	var hall := here == null and not outside and pos.z > KeepParts.OUTER and pos.y < FLOOR_HEIGHT - 0.5
	var at := floor_index_at(pos + Vector3(0, -1.2, 0))
	var gate := gatehouse.door_amount > 0.0
	var alone := here != null and _amount(here_id) <= 0.0    # in a room with its door shut
	var deep := here != null and (here.global_transform.affine_inverse() * pos).z < -3.0
	forecourt.visible = outside or (gate and at == 0 and not alone)
	gatehouse.visible = outside or hall or (at == 0 and not alone)
	# Through the door of the hall one sees the office from the hall and from the arch at the end of the gallery only.
	office.visible = hall or (outside and gate) or (gatehouse.visible and pos.z > 6.0 and absf(pos.x) < 9.0)
	var inside := (not outside or gate) and not alone
	core.visible = inside
	lift.visible = inside
	for f in floors:
		var dy := absf(pos.y - 1.6 - f.index * FLOOR_HEIGHT)
		var near := inside and (f.index == at or (here == null and dy < 4.6))
		if outside or hall:
			near = inside and f.index == 0
		f.show_as(near, inside and not deep and absi(f.index - at) <= (2 if at > 0 else 3))
	if inside:
		core.light_storeys(at)
	_show_rooms(eye, here_id, inside, all)
	_note_place(here_id, NOWHERE if outside or hall else at)
	_choose_mood("out" if outside else ("room:" + here_id if here else "keep"), here)

## Draws the room that one is in, and those whose open door faces the eye.
func _show_rooms(eye: Node3D, here_id: String, inside: bool, all: bool) -> void:
	var pos := eye.global_position
	var forward := -eye.global_basis.z
	var driven := get_tree().get_node_count_in_group("player") == 0
	for id: String in _rooms:
		var p := portal(id)
		var on := id == here_id
		if p:
			var to := p.global_position + Vector3(0, 1.5, 0) - pos
			var reach := to.length()
			if driven:
				# A camera without a body has nothing that the sensor of the door could feel.
				p.hail(absf(to.y) < 2.5 and Vector2(to.x, to.z).length() < (2.6 if on else 3.4))
			if p.open_amount > 0.0 and inside and not on:
				on = reach < 45.0 and absf(to.y) < 9.0 and (reach < 4.0 or to.dot(forward) > 0.0) and p.global_basis.z.dot(to) < 1.0
		if all or _shown.get(id) != on:
			_shown[id] = on
			(_rooms[id] as Room).set_visible_for_player(on)

func _amount(session_id: String) -> float:
	var p := portal(session_id)
	return p.open_amount if p else 0.0

func _note_place(room_id: String, at: int) -> void:
	if room_id != _room_now:
		if _room_now != "":
			Bus.room_left.emit(_room_now)
		_room_now = room_id
		if room_id != "":
			Bus.room_entered.emit(room_id)
	if at != _floor_now:
		_floor_now = at
		if at != NOWHERE:
			Bus.floor_changed.emit(at, plan.storeys[at].title)

func _choose_mood(key: String, here: Room) -> void:
	if key == _mood_key:
		return
	var first := _mood_key == "?"
	_mood_key = key
	var mood := MOOD
	if key == "out":
		mood = Forecourt.MOOD
	elif here:
		mood = here.mood()
	_set_mood(mood, 0.0 if first else 1.4)

func _set_mood(mood: Dictionary, seconds: float) -> void:
	# The tweens of the last change go with their node.
	if _mood_node:
		_mood_node.queue_free()
	_mood_node = Node.new()
	add_child(_mood_node)
	Moods.set_mood(environment, mood, seconds, _mood_node)

## Nobody should get below the keep. If they do, they find themselves in front of the nearest arch.
func _catch_the_fallen() -> void:
	for n in get_tree().get_nodes_in_group("player"):
		var body := n as Node3D
		if body and (body.global_position.y < -6.0 or body.global_position.y > floors.size() * FLOOR_HEIGHT + 20.0):
			var back := Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 12.0))
			if body.has_method("place"):
				body.call("place", back)
			else:
				body.global_transform = back

# --- while the daemon runs ----------------------------------------------------------------------------------------------

func _connect() -> void:
	Bus.session_added.connect(func(_s: Dictionary) -> void: _reconcile())
	Bus.session_removed.connect(func(_id: String) -> void: _reconcile())
	Bus.session_changed.connect(_on_session_changed)
	Bus.window_added.connect(_on_window_added)
	Bus.window_removed.connect(_on_window_removed)
	Bus.window_changed.connect(_on_window_changed)
	Bus.agent_changed.connect(_on_agent_changed)
	Bus.look_changed.connect(_on_look_changed)

func _on_session_changed(s: Dictionary) -> void:
	var id: String = s["id"]
	if not _rooms.has(id) or _busy.has(id):
		return
	if plan.has_moved(s):
		_reconcile()
		return
	var r: Room = _rooms[id]
	# A room may have signs of its own to rewrite.
	if r.has_method("apply_session"):
		r.call("apply_session", s)
	else:
		r.session = s
	_repaint(s)

## The room does its own part, see Director. Here: what one sees of it from outside.
func _on_look_changed(id: String, _look: Dictionary, _by: String) -> void:
	if _rooms.has(id) and not _busy.has(id):
		_repaint(Store.session(id))

func _repaint(s: Dictionary) -> void:
	var p := portal(s["id"])
	var look := Looks.of(s)
	var recoloured := p.accent != Looks.accent_of(s)
	var writing := [_name_of(s), Looks.small_line(s), look["theme"], Looks.accent_of(s), s.get("label"), s.get("space")]
	if _painted.get(s["id"]) != writing:
		_painted[s["id"]] = writing
		p.restyle(s, look["theme"] if look["theme"] != "" else (_rooms[s["id"]] as Room).own_theme)
	if recoloured:
		floors[floor_of(s["id"])].dress()
	refresh_signs()

func _on_window_added(w: Dictionary) -> void:
	var id: String = w.get("session", "")
	_touch(id)
	if _rooms.has(id) and not _busy.has(id):
		_fit(id)

func _on_window_removed(window_id: String, session_id: String) -> void:
	_touch(session_id)
	if _rooms.has(session_id):
		(_rooms[session_id] as Room).remove_window(window_id)

func _on_window_changed(w: Dictionary) -> void:
	_touch(w.get("session", ""))
	_ask_for_desk(w["id"])

## A window that waits for a desk has another title now, or somebody works in it.
func _ask_for_desk(window_id: String) -> void:
	var id: String = Store.window(window_id).get("session", "")
	if _rooms.has(id) and not _busy.has(id) and (_rooms[id] as Room).station(window_id) == null:
		_fit(id)

func _on_agent_changed(window_id: String, agent: Dictionary, previous: String) -> void:
	var id: String = Store.window(window_id).get("session", "")
	_touch(id)
	_ask_for_desk(window_id)
	var state: String = agent.get("state", "")
	if state != previous and state in ["needs_input", "errored"]:
		core.surge(Palette.state_color(state))

## The lamps by the door, the lights in the beam and the directories follow at once or soon.
func _touch(session_id: String) -> void:
	var p := portal(session_id)
	if p and p.session_id == session_id:
		p.refresh(Store.session(session_id))
	core.refresh_pulses()
	_stale_directory = true

## Gives every window of a room its station; a room that is full is built again, unless it has the most desks already.
func _fit(id: String) -> void:
	if not _fits(id):
		_rebuild(id)

func _fits(id: String) -> bool:
	return (_rooms[id] as Room).keep_up(Store.session(id).get("windows", []))

## A room was built from what the daemon said when the work began. Whatever it said since is done now.
func _catch_up(id: String) -> void:
	var s := Store.session(id)
	var r: Room = _rooms[id]
	r.restyle(Store.look(id))
	if r.session != s:
		r.apply_session(s)
	_painted.erase(id)
	_repaint(s)
	_fit(id)

## Starts whatever is needed so that the keep has the rooms that the daemon has sessions. Safe to call at any time.
func _reconcile() -> void:
	if not _built:
		return
	for id: String in _rooms.keys():
		if not _busy.has(id) and (not Store.sessions.has(id) or plan.has_moved(Store.session(id))):
			_close(id)
	for id: String in Store.sessions:
		if not _rooms.has(id) and not _busy.has(id):
			_open(id)

func _open(id: String) -> void:
	_busy[id] = true
	var s := Store.session(id)
	var at := plan.add(s)
	await _grow()
	refresh_signs()
	var p: RoomPortal = floors[at[0]].portals[at[1]]
	while p.mode != RoomPortal.Mode.FREE:
		await get_tree().create_timer(0.3).timeout
	if Store.sessions.has(id):
		s = Store.session(id)
	var r := _new_room(s, at[0], at[1])
	r.set_visible_for_player(false)
	p.assign(s, r.theme)
	await r.build()
	_hide_room(id, r)
	_rooms[id] = r
	if Store.sessions.has(id):
		_fits(id)
	floors[at[0]].dress()
	room_opened.emit(id)
	await p.open_with_ceremony()
	_settle(id)

func _close(id: String) -> void:
	_busy[id] = true
	var p := portal(id)
	var r: Room = _rooms[id]
	var gone := func() -> bool: return not Store.sessions.has(id) or plan.has_moved(Store.session(id))
	if not await _clear_out(r, p, gone):
		_settle(id)        # it came back while somebody was still inside
		return
	await p.seal_with_ceremony()
	for body in _people_in(r):
		body.call("place", door_transform(id))
	_rooms.erase(id)
	_shown.erase(id)
	var storey := floor_of(id)
	plan.remove(id)
	r.queue_free()
	floors[storey].dress()
	refresh_signs()
	_busy.erase(id)
	room_sealed.emit(id)
	_reconcile()

func _rebuild(id: String) -> void:
	if _busy.has(id):
		return
	_busy[id] = true
	var p := portal(id)
	var old: Room = _rooms[id]
	var too_small := func() -> bool: return not Store.sessions.has(id) or not _fits(id)
	if not await _clear_out(old, p, too_small):
		_settle(id)        # somebody inside, and meanwhile a window closed
		return
	if not Store.sessions.has(id):
		_busy.erase(id)
		_reconcile()
		return
	var at := plan.place_of(id)
	while old.is_restyling():
		await old.settled
	var r := RoomFactory.create(Store.session(id), old.own_theme)
	add_child(r)
	_follow_mood(r)
	r.set_visible_for_player(false)
	r.global_transform = old.global_transform
	await r.build()
	_hide_room(id, r)
	_rooms[id] = r
	old.queue_free()
	room_rebuilt.emit(id)
	p.assign(Store.session(id) if Store.sessions.has(id) else r.session, r.theme)
	p.go_live()
	floors[at[0]].dress()
	_settle(id)

## The room is ready.
func _settle(id: String) -> void:
	_busy.erase(id)
	_touch(id)
	_reconcile()
	if _rooms.has(id) and not _busy.has(id) and Store.sessions.has(id):
		_catch_up(id)

## Shuts the door of a room with nobody in it: it stays open until the person has left, and opens again for one who slips in
## while it shuts. False when there is no need any more; then the door is as it was.
func _clear_out(r: Room, p: RoomPortal, needed: Callable) -> bool:
	while true:
		while _is_somebody_in(r):
			p.held_open = true
			p.hail(true)
			await get_tree().create_timer(0.4).timeout
			if not needed.call():
				p.held_open = false
				p.hail(false)
				return false
		p.held_open = false
		p.hail(false)
		p.lock()
		while p.open_amount > 0.0:
			await get_tree().process_frame
		if not _is_somebody_in(r):
			return true
		p.go_live()
	return true

func _is_somebody_in(r: Room) -> bool:
	return (_room_now != "" and _room_now == r.session["id"]) or not _people_in(r).is_empty()

func _people_in(r: Room) -> Array[Node]:
	return get_tree().get_nodes_in_group("player").filter(func(n: Node) -> bool: return n.has_method("place") and room_at((n as Node3D).global_position) == r)

## New storeys on top, when the plan has more than the keep.
func _grow() -> void:
	while floors.size() < plan.storeys.size():
		var i := floors.size()
		floors[i - 1].continue_up()
		await _raise(i, i == plan.storeys.size() - 1)
		core.set_storeys(i + 1)
		lift.set_storeys(i + 1, _titles())
		forecourt.set_storeys(i + 1)
		_navigate(floors[i - 1])
		_navigate(floors[i])
		_stale_directory = true
		_update_view(true)

## Titles on friezes, lift and directories, lamps by the doors, windows of the south front.
func refresh_signs() -> void:
	for f in floors:
		f.retitle(plan.storeys[f.index].title)
		for slot: String in ["S1", "S2"]:
			if f.index > 0:
				var id: String = plan.storeys[f.index].slots.get(slot, "")
				forecourt.set_window(f.index, slot, Looks.accent_of(Store.session(id)), id != "")
	lift.set_storeys(floors.size(), _titles())
	core.refresh_pulses()
	_stale_directory = true

func _refresh_directories() -> void:
	var d := directory()
	for f in floors:
		f.set_directory(d)
	gatehouse.directory.refresh(d)
