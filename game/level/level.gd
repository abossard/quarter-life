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
const VEIL := 15.0       ## metres; from there on one sees only light in an open door, with the renderer of browsers
const MOOD := {"ambient": Color("#4C5F85"), "ambient_energy": 0.75, "fog_density": 0.014, "exposure": 1.12, "stone": 0.4}

const PATIENCE := 40.0    ## seconds that warm_up() may take before the rooms that are left stay for later
const PART_BUILT := 0.6   ## of the bar while loading; the rest is for warm_up()
const LATER := 1 << 16    ## the layer of what warm_up() has not shown yet

var plan := FloorPlan.new()
var _places := 0
var _seen_paints := {}    ## ids of the materials and shaders that were drawn once
var _cold := {}           ## rooms that nobody has seen yet, because loading took too long already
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
var _growing := false
var _holes := {}          ## session id, or "hall" -> Peephole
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
	await core.build(count)
	Sfx.play_at("core_hum", core, 0.0, true)
	for i in count:
		await _stage("Raising floor %d" % i, 0.06 + 0.24 * i / count, _floor_detail(i))
		await _raise(i, i == count - 1)
	await _stage("Winding the lift", 0.31, "%d stops" % count)
	add_child(lift)
	lift.build(count, _titles())
	await _stage("Hanging the castle door", 0.33, "two leaves, one opinion")
	add_child(gatehouse)
	await gatehouse.build()
	add_child(office)
	await office.build(plan)
	await _stage("Letting the night in", 0.36, "moor, ravine, moon")
	add_child(forecourt)
	await forecourt.build(count)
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
	Bus.build_progress.emit("The keep stands", PART_BUILT, "")
	Bus.level_ready.emit()
	_reconcile()

## What a place needs is made when it is first seen: the programs of its materials with OpenGL, and everywhere the shadows and mirror
## pictures of all its lamps at once. That takes long enough to stumble over it, and too long for a weak graphics card on a Mac: macOS
## stops the work and the game draws black from then on. So each place is looked at once behind the loading screen, in a picture too
## small to cost anything. Call it after build().
## Nobody should wait for rooms that they may never enter: when the patience is over, the rest waits for its door to open.
func warm_up(patience := PATIENCE) -> void:
	var until := Time.get_ticks_msec() + int(patience * 1000.0)
	var view := get_viewport()
	var size := view.scaling_3d_scale
	var way := view.scaling_3d_mode
	var before := view.get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 100.0
	add_child(cam)
	cam.make_current()
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 0.1
	_built = false
	_places = 0
	_seen_paints.clear()
	for place: Node3D in [forecourt, gatehouse, office, core, lift]:
		place.visible = true
	gatehouse.show_inside(true)
	for f in floors:
		f.show_as(true, true)
	var looks: Array[Array] = [["The front", Vector3(0, 2.0, 58), Vector3(0, 8, 30)], ["The hall", Vector3(0, 2.0, 30), Vector3(0, 2, 0)], ["The well", Vector3(9, 8, 9), Vector3(0, 0, 0)],
		["The office", office.spot("kettle").origin + Vector3(0, 1.7, 0), office.global_transform * Vector3(0, 1, -5)]]
	for look: Array in looks:
		await _glance(cam, look[0], look[1], look[2])
	for f in floors:
		f.show_as(false, false)
	# Every room from its door, and if there is time left, every door from its room.
	for back: bool in [false, true]:
		for id: String in _rooms.keys():
			if Time.get_ticks_msec() > until:
				if not back:
					_cold[id] = true
				continue
			var room: Room = _rooms[id]
			room.set_visible_for_player(true)
			var t := room.global_transform
			await _glance(cam, _name_of(room.session), t * Vector3(0, 1.8, -5.0 if back else -0.8), t * Vector3(0, 1.4, 0.0 if back else -12.0))
			# It may have been built anew meanwhile, with one more desk.
			if is_instance_valid(room):
				room.set_visible_for_player(false)
	cam.queue_free()
	Bus.build_progress.emit("Lighting every room once", 1.0, "")
	if is_instance_valid(before):
		before.make_current()
	view.scaling_3d_mode = way
	view.scaling_3d_scale = size
	_shown.clear()
	_built = true
	_update_view(true)
	_reconcile()      # what came and went while nobody listened

## What has a material that was not seen yet comes a few at a time: as many as go into a frame that nobody notices.
func _glance(cam: Camera3D, what: String, from: Vector3, to: Vector3) -> void:
	_places += 1
	cam.global_position = from
	cam.look_at(to)
	cam.cull_mask = 0xFFFFF & ~LATER
	var rest: Array[Array] = []      # what comes, and the layers that it is on
	for thing: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if thing.is_visible_in_tree() and thing.layers != LATER and cam.is_position_in_frustum(thing.global_transform * thing.get_aabb().get_center()) and _is_new(thing):
			rest.append([thing, thing.layers])
			thing.layers = LATER
	rest.reverse()
	var all := maxi(rest.size(), 1)
	var pacer := Pacer.new()
	while true:
		Bus.build_progress.emit("Lighting every room once", PART_BUILT + (1.0 - PART_BUILT) * (_places - rest.size() / float(all)) / (_rooms.size() * 2.0 + 4.0), what)
		var since := Time.get_ticks_usec()
		await get_tree().process_frame
		if rest.is_empty():
			break
		for i in mini(pacer.next((Time.get_ticks_usec() - since) / 1000.0), rest.size()):
			var next: Array = rest.pop_back()
			if is_instance_valid(next[0]):
				(next[0] as GeometryInstance3D).layers = next[1]

## The same for a room that was not looked at while loading. It fills up before the eyes of who opens its door, the walls first.
func _light(room: Room) -> void:
	var rest: Array[GeometryInstance3D] = []
	for thing: GeometryInstance3D in room.find_children("*", "GeometryInstance3D", true, false):
		if _is_new(thing):
			rest.append(thing)
			RenderingServer.instance_set_visible(thing.get_instance(), false)
	var pacer := Pacer.new(1, 60)
	while not rest.is_empty():
		var since := Time.get_ticks_usec()
		await get_tree().process_frame
		var many := pacer.next((Time.get_ticks_usec() - since) / 1000.0)
		var cam := get_viewport().get_camera_3d()
		var left := many
		var later: Array[GeometryInstance3D] = []
		for thing in rest:
			if not is_instance_valid(thing):
				continue
			# What is not in the picture costs nothing yet, so its turn comes when one looks at it.
			if left == 0 or (cam and thing.is_visible_in_tree() and not _in_sight(cam, thing)):
				later.append(thing)
				continue
			left -= 1
			RenderingServer.instance_set_visible(thing.get_instance(), thing.is_visible_in_tree())
		rest = later

## Whether some of it can be in the picture. The middle alone does not say it: that of the walls is the middle of the room, where
## one may stand oneself.
static func _in_sight(cam: Camera3D, thing: GeometryInstance3D) -> bool:
	var box := thing.global_transform * thing.get_aabb()
	for side: Plane in cam.get_frustum():
		if side.is_point_over(box.get_support(-side.normal)):
			return false
	return true

func _is_new(thing: GeometryInstance3D) -> bool:
	var paints: Array = [thing.material_override, thing.material_overlay]
	var mesh: Mesh = (thing as MeshInstance3D).mesh if thing is MeshInstance3D else null
	if thing is MultiMeshInstance3D and (thing as MultiMeshInstance3D).multimesh:
		mesh = (thing as MultiMeshInstance3D).multimesh.mesh
	if mesh and thing.material_override == null:
		for i in mesh.get_surface_count():
			paints.append((thing as MeshInstance3D).get_active_material(i) if thing is MeshInstance3D else mesh.surface_get_material(i))
	elif mesh == null:
		paints.append(thing.get_class())
	var out := false
	for paint: Variant in paints:
		if paint == null:
			continue
		var key: Variant = paint
		if paint is Material:
			key = ((paint as ShaderMaterial).shader if paint is ShaderMaterial and (paint as ShaderMaterial).shader else paint as Resource).get_instance_id()
		if not _seen_paints.has(key):
			_seen_paints[key] = true
			out = true
	return out

func _stage(stage: String, fraction: float, detail: String) -> void:
	Bus.build_progress.emit(stage, fraction * PART_BUILT, detail)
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
	add_child(f)
	await f.build(plan.storeys[i].title, top)
	for p: RoomPortal in f.portals.values():
		p.moved.connect(func(amount: float) -> void:
			if _rooms.has(p.session_id):
				(_rooms[p.session_id] as Room).open_door(amount))
		# What is behind a door has to be there before the first gap shows it.
		p.opened.connect(_look_through)
	floors.append(f)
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

## After a cut in a film: the place that the camera is in now is there at once, in its own light, instead of after a moment.
func look_again() -> void:
	_mood_key = "?"
	_update_view(true)

func _look_through() -> void:
	if _built:
		_update_view()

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
	# Its door and window look at the hall. One sees in from there, from the arch at the end of the gallery, and from the bridge.
	office.visible = hall or (outside and gate) or (gatehouse.visible and pos.z > 6.0 and absf(pos.x) < 9.0)
	if Moods.plain() and outside:
		gatehouse.show_inside(gate)
		office.visible = gate and pos.z < 46.0
	elif Moods.plain():
		gatehouse.show_inside(true)
	var inside := (not outside or gate) and not alone
	var hole := _hole(here_id, pos) if Moods.plain() else null
	core.visible = inside
	lift.visible = inside
	# Through the slits of a stair turret one sees less far up and down the well.
	var stairs := Moods.plain() and absf(pos.x - KeepParts.TURRET * signf(pos.x)) < KeepParts.TURRET_R and absf(pos.z + KeepParts.TURRET * signf(pos.x)) < KeepParts.TURRET_R
	var span := 1 if stairs else 2 if at > 0 else 3
	for f in floors:
		var dy := absf(pos.y - 1.6 - f.index * FLOOR_HEIGHT)
		var near := inside and (f.index == at or (here == null and dy < 4.6))
		if outside or hall:
			near = inside and f.index == 0
		f.show_as(near, inside and not deep and absi(f.index - at) <= span, pos, hole)
	if inside:
		core.light_storeys(at)
	_show_rooms(eye, here_id, inside, all)
	_note_place(here_id, NOWHERE if outside or hall else at)
	_choose_mood("out" if outside else ("room:" + here_id if here else "keep"), here)

## The opening through which one sees the storeys: the door of the room that one is in, or the arch between hall and well.
func _hole(here_id: String, pos: Vector3) -> Peephole:
	var key := here_id if here_id != "" else "hall" if pos.z > Gatehouse.INNER and pos.y < FLOOR_HEIGHT - 0.5 or pos.z > Gatehouse.FACE_Z else ""
	if key == "":
		return null
	if not _holes.has(key):
		var p := portal(here_id)
		if here_id != "" and p == null:
			return null
		_holes[key] = Peephole.new(p.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), RoomPortal.HALF, RoomPortal.HEIGHT) if p else Peephole.new(Transform3D(Basis.IDENTITY, Vector3(0, 0, Gatehouse.INNER)), Gatehouse.ARCH_HALF, Gatehouse.ARCH_TOP)
	return _holes[key]

## Draws the room that one is in, and those whose open door faces the eye.
func _show_rooms(eye: Node3D, here_id: String, inside: bool, all: bool) -> void:
	var pos := eye.global_position
	var forward := -eye.global_basis.z
	var driven := get_tree().get_node_count_in_group("player") == 0
	for id: String in _rooms:
		var p := portal(id)
		var on := id == here_id
		var veil := 0.0
		if p:
			var to := p.global_position + Vector3(0, 1.5, 0) - pos
			var reach := to.length()
			if driven:
				# A camera without a body has nothing that the sensor of the door could feel.
				p.hail(absf(to.y) < 2.5 and Vector2(to.x, to.z).length() < (2.6 if on else 3.4))
			if p.open_amount > 0.0 and inside and not on:
				on = reach < 45.0 and absf(to.y) < 9.0 and (reach < 4.0 or to.dot(forward) > 0.0) and p.global_basis.z.dot(to) < 1.0
				if on and Moods.plain():
					veil = smoothstep(VEIL, VEIL + 5.0, reach)
			if veil > 0.0:
				p.veil(veil, (_rooms[id] as Room).glow(), (_rooms[id] as Room).lamplight())
			elif Moods.plain():
				p.veil(0.0)
			if inside and p.open_amount > 0.0:
				p.spill((_rooms[id] as Room).glow().lerp((_rooms[id] as Room).lamplight(), 0.35))
		if all or _shown.get(id) != on:
			_shown[id] = on
			(_rooms[id] as Room).set_visible_for_player(on)
			if on and _cold.erase(id):
				_light(_rooms[id])
		if not Moods.plain():
			continue
		if on and id != here_id:
			(_rooms[id] as Room).peep(pos, veil >= 1.0)
		else:
			(_rooms[id] as Room).peep_no_more()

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
	_holes.erase(id)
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
	while old.is_restyling():
		await old.settled
	if not Store.sessions.has(id):
		_busy.erase(id)
		_reconcile()
		return
	var at := plan.place_of(id)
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

## New storeys on top, when the plan has more than the keep. Sessions often come together, and each asks for its storey:
## only one of them builds.
func _grow() -> void:
	while _growing:
		await get_tree().process_frame
	_growing = true
	while floors.size() < plan.storeys.size():
		var i := floors.size()
		floors[i - 1].continue_up()
		await _raise(i, i == plan.storeys.size() - 1)
		core.set_storeys(i + 1)
		lift.set_storeys(i + 1, _titles())
		await forecourt.set_storeys(i + 1)
		_navigate(floors[i - 1])
		_navigate(floors[i])
		_stale_directory = true
		_update_view(true)
	_growing = false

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
