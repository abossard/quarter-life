class_name Room
extends Node3D
## One session. Owner: rooms module. Origin: middle of the threshold, on the floor; the room extends to -Z.
##
## Walls and furniture follow from the theme, and go when the theme changes. Desks, people, props and the speaker stay.

## mood() gives other values now. The environment should be there after so many seconds.
signal mood_changed(seconds: float)
## restyle() has done everything that was asked of it.
signal settled()

const DEFAULTS := {"ceiling_kind": "barrel", "height": 5.0, "windows": 0, "layout": "rows", "sign": "neon", "rule": "Do not feed the daemon."}
const DESKS := {"great_hall": "castle", "archive": "castle", "observatory": "castle", "guard_room": "castle",
	"alchemy_lab": "lab", "signals_room": "lab", "foundry": "lab", "reactor_crypt": "lab"}   ## the glasshouse has both
## What shines at the end of a room, and its lamps. From far away one sees no more of it through the door.
const SHINE := {"great_hall": ["#FFA050", "#FFC27A"], "archive": ["#FFC47A", "#FFB45E"], "observatory": ["#FFC98A", "#7F9CF5"], "alchemy_lab": ["#9CFF6A", "#FFC07A"],
	"signals_room": ["#58A8FF", "#FF5A3C"], "foundry": ["#FF7A2C", "#FFC890"], "reactor_crypt": ["#5CD8FF", "#FFA050"], "glasshouse": ["#C6F07A", "#F07ACB"], "guard_room": ["#FFA35C", "#FFD8A0"]}
const EYE_CLEAR := 2.55      ## lowest point of anything that hangs over a way
const FALL_ASLEEP := 5.0     ## seconds from the last yawn to night light
const WAKE_UP := 1.4

var session := {}
var theme := ""
var own_theme := ""          ## what the room has without a look
var look := Looks.PLAIN.duplicate(true)   ## tidy, see Looks
var accent := Color.ORANGE
var size := Vector3(13, 5.8, 20)   ## what the shell takes; at most this
var dressing: RoomTheme      ## the theme node
var shell := RoomShell.new()
var layout: RoomLayout
var props := RoomProps.new(self)
var air := RoomAir.new()
var ground := RoomGround.new()
var lamps := RoomLamps.new()

var _stations := {}
var _placed_as := {}         ## window id -> what it was when its desk was put up while the room was being built
var _vacant := {}            ## slot -> its floor marks
var _bay_signs: Array[Node3D] = []
var _name_sign: NameSign
var _papers: Array[Node3D] = []        ## the house rules, and the board for windows without a desk
var _boards := {}            ## class name -> what the station module hangs up here
var _pa: PaSpeaker
var _duck: NightLight
var _naming := 0             ## how often the name was asked for since the sign was begun
var _probe: ReflectionProbe
var _spec := {}
var _wanted := 0.35
var _level := -1.0
var _dressed := false        ## the theme's node is complete
var _drawn := true
var _veiled: Array[Node3D] = []
var _peeped := false         ## some desks are left out: see peep()
var _door := 0.0             ## how far the door is open
var _restyling := false
var _asked := {}             ## the look that is asked for last
var _colouring: Tween
var _watch := 0.0

## Builds shell, theme, stations and navigation. Await it.
func build() -> void:
	var windows: Array = session.get("windows", [])
	add_child(air)
	add_child(lamps)
	add_child(ground)
	add_child(props)
	_asked = look
	air.take(look, 0.0)
	var next := _read_theme()
	layout = RoomLayout.plan(windows, _spec["layout"], _spec["height"], _is_mirrored())
	size = layout.size
	add_child(shell)
	await shell.build(_spec, layout)
	shell.door.move(_door)
	await _breathe()
	await _dress(next)
	await _breathe()
	var by_id := {}
	for w: Dictionary in windows:
		by_id[w["id"]] = w
	for slot in layout.slots:
		if slot["window"] != "":
			_place(slot, by_id[slot["window"]])
			_placed_as[slot["window"]] = by_id[slot["window"]]
	await _breathe()
	_pa = PaSpeaker.new()
	add_child(_pa)
	_pa.position = Vector3(1.95, 3.45, -RoomLayout.WALL)
	_pa.rotation.y = PI
	_duck = NightLight.new()
	add_child(_duck)
	_duck.position = Vector3(1.95, 0.52, -RoomLayout.WALL)
	_duck.rotation.y = PI
	props.take(look["props"], 0.0)
	await _furnish()
	_make_probe()
	_measure()
	_fall_asleep(0.0)
	set_activity(_wanted)

func station(window_id: String) -> Workstation: return _stations.get(window_id)
func stations() -> Array: return _stations.values()

## Brings the desks in line with the windows that the session has now: who left, who came, and people before empty shells when
## there are more windows than desks. False when that takes a larger room.
func keep_up(windows: Array) -> bool:
	var now := {}
	for w: Dictionary in windows:
		now[w["id"]] = w
	var waited := _waiting()
	layout.left_over = layout.left_over.filter(func(w: Dictionary) -> bool: return now.has(w["id"])).map(func(w: Dictionary) -> Dictionary: return now[w["id"]])
	for id: String in _stations.keys():
		if not now.has(id):
			remove_window(id)
	var fits := true
	for w: Dictionary in windows:
		var ws := station(w["id"])
		if ws == null:
			if add_window(w) == null and can_grow():
				fits = false
		elif _placed_as.get(w["id"], w) != w:
			ws.apply(w)
	_placed_as.clear()
	_people_first(now)
	if _waiting() != waited:
		_hang_papers()
	return fits

## An agent who waits gets the desk of an empty shell, or of a program when there is none.
func _people_first(windows: Dictionary) -> void:
	for w: Dictionary in layout.left_over.duplicate():
		if w.get("kind") != "agent" or station(w["id"]):
			continue
		var desk: Workstation = null
		for ws: Workstation in _stations.values():
			if ws.kind != "agent" and not ws.is_read() and (desk == null or ws.kind == "shell" and desk.kind != "shell"):
				desk = ws
		if desk == null:
			return
		var id := desk.window_id
		remove_window(id)      # its place is for the first agent who waits
		layout.left_over.append(windows[id])

## Titles on the board for windows without a desk.
func _waiting() -> Array:
	return layout.left_over.map(func(w: Dictionary) -> String: return str(w["id"], w.get("title", "")))

## A window opened: puts a station at a free place. Returns null when the room is full: the level then builds a larger one if
## can_grow(), else the window waits on the board until somebody leaves.
func add_window(window: Dictionary) -> Workstation:
	if _stations.has(window["id"]):
		return _stations[window["id"]]
	var slot := layout.free_slot(int(window.get("workspace", 1)))
	if slot < 0:
		if not can_grow() and not layout.left_over.any(func(w: Dictionary) -> bool: return w["id"] == window["id"]):
			layout.left_over.append(window)
			_hang_papers()
		return null
	layout.take(slot, window)
	if _vacant.has(slot):
		_vacant[slot].queue_free()
		_vacant.erase(slot)
	var ws := _place(layout.slots[slot], window)
	RoomArrival.play(self, ws, accent, true)
	_hang_bay_signs()
	_measure()
	return ws

## A window closed. Its station goes in a puff of light, and the place is for the next one who waits.
func remove_window(window_id: String) -> void:
	var waiting := layout.left_over.size()
	layout.left_over = layout.left_over.filter(func(w: Dictionary) -> bool: return w["id"] != window_id)
	var ws: Workstation = _stations.get(window_id)
	if ws:
		_stations.erase(window_id)
		var slot := layout.release(window_id)
		_vacant[slot] = RoomSigns.vacant(self, layout.slots[slot])
		RoomArrival.play(self, ws, accent, false)
		_hang_bay_signs()
		_measure()
		if not layout.left_over.is_empty():
			layout.left_over.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.get("kind") == "agent" and b.get("kind") != "agent")
			add_window(layout.left_over.pop_front())
	if layout.left_over.size() != waiting:
		_hang_papers()

## False when this is as large as a room gets.
func can_grow() -> bool:
	return layout.capacity() < RoomLayout.MOST

## Places in room space where an idle person can stand: [{transform: Transform3D, anim: "lean"|"stand"|"sit"|"look"}]
func idle_spots() -> Array:
	if not _dressed or _restyling:
		return []
	var out := dressing.idle_spots().filter(func(s: Dictionary) -> bool: return s["anim"] == "sit" or ground.is_free((s["transform"] as Transform3D).origin))
	var x := layout.inner_x - 0.6
	# In the corners by the door, back to the wall, eyes on the room.
	for spot: Array in [[Vector3(-x, 0, -0.75), Vector3(-0.4, 0, -4.0), "lean", "TaskBoard"], [Vector3(x, 0, -0.75), Vector3(0.4, 0, -4.0), "stand", "GuildBanner"],
			[Vector3(1.0, 0, layout.aabb_focal().end.z + 0.35), Vector3(0, 0, layout.aabb_focal().get_center().z), "look", ""]]:
		if not _boards.has(spot[3]) and ground.is_free(spot[0]):
			out.append({"transform": Transform3D(Basis.looking_at((spot[1] - spot[0]) * Vector3(1, 0, 1), Vector3.UP), spot[0]), "anim": spot[2]})
	return out

func pa_speaker() -> Node3D: return _pa if _pa else self

## 0 asleep … 1 frantic. Drives the focal piece and lights. The room moves there within about two seconds.
func set_activity(level: float) -> void:
	_wanted = clampf(level, 0.0, 1.0)
	if _level < 0.0 and _dressed:
		_level = _wanted
		dressing.set_activity(_level)

## A look, whole, see docs/MANAGER.md. Colour, light, name and props change at once. A new theme is built behind a short
## light-out; stations, and the people at them, stay. Await it: what is asked while a theme changes is done right after, and
## of several looks that wait only the last one is shown.
func restyle(new_look: Dictionary) -> void:
	_asked = Looks.tidy(new_look)
	if _restyling:
		await settled
		return
	_restyling = true
	while look != _asked:
		await _change_to(_asked)
	_restyling = false
	settled.emit()

func is_restyling() -> bool:
	return _restyling

func set_visible_for_player(on: bool) -> void:
	visible = on
	_drawn = on
	# Not process_mode: that would take the floor away from under the people in here.
	set_process(on)
	air.set_process(on)
	lamps.set_process(on)
	if _dressed:
		dressing.set_process(on)
	if on and _dressed:
		_fall_asleep(0.0)

## An eye outside sees only a slice of the room through its door. Desks and people beside that slice are not drawn. When the
## door is veiled, only people on this side of it are.
func peep(eye: Vector3, veiled := false) -> void:
	_peeped = true
	if veiled:
		for n in get_children():
			if n is Node3D and (n as Node3D).visible and n.name != "People":
				(n as Node3D).hide()
				_veiled.append(n)
	elif not _veiled.is_empty():
		_unveil()
	if _dressed:
		dressing.set_process(_drawn and not veiled)
	var from := global_transform.affine_inverse() * eye
	for ws: Workstation in _stations.values():
		ws.visible = not veiled and through_door(from, ws.position + Vector3(0, 1.0, 0), 1.7)
	var people := get_node_or_null(^"People") as Node3D
	if people:
		for who: Node in people.get_children():
			if who is Character:
				var at := (who as Character).position
				(who as Character).visible = at.z > -1.0 if veiled else through_door(from, at + Vector3(0, 0.9, 0), 1.1)

func _unveil() -> void:
	for n: Variant in _veiled:
		if is_instance_valid(n):
			(n as Node3D).show()
	_veiled.clear()

## 0 shut … 1 open. The level says it for every step of the door in the hall. A room without a hall stays shut.
func open_door(amount: float) -> void:
	_door = amount
	if shell.door:
		shell.door.move(amount)

func peep_no_more() -> void:
	if not _peeped:
		return
	_peeped = false
	_unveil()
	if _dressed:
		dressing.set_process(_drawn)
	for ws: Workstation in _stations.values():
		ws.visible = true
	var people := get_node_or_null(^"People") as Node3D
	if people:
		for who: Node in people.get_children():
			if who is Character:
				(who as Character).visible = true

## Whether a ball in the room can be seen through the door. Everything as the room measures it: the door is at the origin and the
## room towards -Z. With some room to spare, because it is only asked for now and then.
static func through_door(eye: Vector3, ball: Vector3, radius: float) -> bool:
	if eye.z < 0.6 or ball.z > -radius:
		return true
	var t := eye.z / (eye.z - ball.z)
	var at := eye.lerp(ball, t)
	var spare := radius * t + 0.5
	return absf(at.x) < 1.25 + spare and at.y > -spare and at.y < 3.1 + spare

## The colour of the light that comes out of the door: that of the fire, tank or tree at the end of the room.
func glow() -> Color: return _shine(0)
## And that of the lamps before it.
func lamplight() -> Color: return _shine(1)

func _shine(which: int) -> Color:
	var own := Color((SHINE.get(theme, SHINE["guard_room"]) as Array)[which])
	return Color(own * air.tint.lerp(RoomAir.MOONLIT, air.night * 0.6) * air.brightness_now(), 1.0)

## What Moods.set_mood takes when the person is in here.
func mood() -> Dictionary: return air.mood_of(dressing.mood()) if dressing else {}

## Name, colour or workspace names changed: writes the signs again.
func apply_session(changed: Dictionary) -> void:
	session = changed
	_colour(0.5)
	_hang_bay_signs()
	_hang_papers()
	_hang_boards()
	await _hang_name()

## A station's place without what is on its way there.
func rest_of(ws: Workstation) -> Transform3D:
	return ws.get_meta(&"rest", ws.transform)

func _process(delta: float) -> void:
	if _duck == null:
		return   # still being built
	if _dressed and _level >= 0.0 and not is_equal_approx(_level, _wanted):
		_level = move_toward(_level, _wanted, delta * 0.5)
		dressing.set_activity(_level)
	_watch -= delta
	if _watch <= 0.0:
		_watch = 1.0
		_fall_asleep(-1.0)
	_duck.glow(air.night)
	if is_instance_valid(_probe):
		_probe.intensity = air.brightness_now()

## Lets a frame through between two heavy steps, so that the loading screen stays alive.
func _breathe() -> void:
	if is_inside_tree():
		await get_tree().process_frame

# --- the theme -------------------------------------------------------------------------------------------------------

func _read_theme() -> RoomTheme:
	var next := RoomFactory.make_theme(theme)
	next.room = self
	_spec = DEFAULTS.merged(next.shell(), true)
	_spec["height"] = clampf(_spec["height"], 3.6, 5.6)
	_spec["door"] = theme
	return next

## Builds the furniture of `next` for the shell and layout that are there.
func _dress(next: RoomTheme) -> void:
	dressing = next
	dressing.name = "Theme"
	add_child(dressing)
	# Some wait for a painted cloth in the middle of it, and are not ready for a frame before.
	dressing.set_process(false)
	dressing.visible = not _restyling
	@warning_ignore("redundant_await")
	await dressing.dress(layout.aabb_focal(), layout.aabb_strips())
	air.adopt(shell)
	air.adopt(dressing)
	dressing.set_activity(maxf(_level, 0.0))
	dressing.set_process(_drawn)
	_dressed = true

## What a new shell needs besides its theme.
func _furnish() -> void:
	for i in layout.slots.size():
		if layout.slots[i]["window"] == "":
			_vacant[i] = RoomSigns.vacant(self, layout.slots[i])
	await _hang_name()
	_hang_bay_signs()
	_hang_papers()
	_hang_boards()

func _change_to(wanted: Dictionary) -> void:
	var before := look
	look = wanted
	var seconds := 0.7 if is_visible_in_tree() else 0.0
	air.take(look, seconds)
	_colour(seconds)
	var next_theme: String = look["theme"] if look["theme"] != "" else own_theme
	if next_theme != theme:
		await _change_theme(next_theme)
		return
	if props.take(look["props"], seconds * 0.6):
		_measure()
	if look["name"] != before["name"] or look["motto"] != before["motto"]:
		await _hang_name()
	mood_changed.emit(seconds)

func _change_theme(id: String) -> void:
	var seen := is_visible_in_tree()
	var fx := RoomChange.new(air, accent)
	add_child(fx)
	var people := _people()
	for c in people:
		c.behaviour.interrupt()
	var old: Array[Node] = [shell, dressing]
	for n: Node in _vacant.values() + _bay_signs + _papers + [_name_sign]:
		if is_instance_valid(n):
			old.append(n)
	_vacant.clear()
	_bay_signs.clear()
	_papers.clear()
	_name_sign = null
	if seen:
		await fx.close(old)
	theme = id
	_dressed = false
	var next := _read_theme()
	var plan := _plan_again()
	var new_shell := RoomShell.new()
	shell.name = "OldShell"
	dressing.name = "OldTheme"
	layout = plan
	size = layout.size
	# The new floor is there before the old one goes.
	await new_shell.build(_spec, layout)
	new_shell.door.move(_door)
	add_child(new_shell)
	shell = new_shell
	for n in old:
		if n is Node3D:
			(n as Node3D).hide()
		n.queue_free()
	if seen:
		fx.hide_new([shell])
	mood_changed.emit(0.9 if seen else 0.0)
	var glide := RoomGlide.new(self, people)
	add_child(glide)
	glide.start(1.5 if seen else 0.0)
	await _breathe()
	await _dress(next)
	if seen:
		fx.hide_new([dressing])
	dressing.show()
	props.take(look["props"], 0.0)
	await _furnish()
	if not glide.is_done:
		await glide.done
	glide.queue_free()
	_measure()
	props.make_way(ground)
	_measure()
	_unstick(people)
	if seen:
		await fx.open(_eye(), [shell, dressing])
	air.set_out(0.0)
	fx.queue_free()
	_make_probe()   # it takes one picture, and that should not be of the dark
	for c in people:
		if is_instance_valid(c) and c.is_inside_tree():
			c.behaviour.resume()

## The same places as before where the new theme wants the desks in the same order, else new ones for the same windows.
func _plan_again() -> RoomLayout:
	var windows: Array = []
	for id: String in _stations:
		windows.append({"id": id, "workspace": _workspace_of(id), "kind": (_stations[id] as Workstation).kind})
	var style: String = "nave" if _spec["layout"] == "nave" and windows.size() <= RoomLayout.NAVE_MOST else "rows"
	if style == layout.style:
		layout.size.y = _spec["height"] + 0.2
		return layout
	var plan := RoomLayout.plan(windows, _spec["layout"], _spec["height"], _is_mirrored())
	plan.left_over = layout.left_over
	return plan

## On which side of the aisle the first person sits who has the door in view: not the same in every room.
func _is_mirrored() -> bool:
	return Palette.hash_of(str(session.get("id", ""))) / 17 % 2 == 1

func _workspace_of(window_id: String) -> int:
	for slot in layout.slots:
		if slot["window"] == window_id:
			return slot["n"]
	return 1

## Everybody who lives in the room, except those who are on their way out.
func _people() -> Array[Character]:
	var out: Array[Character] = []
	var home := get_node_or_null(^"People")
	if home:
		for c: Node in home.get_children():
			if c is Character and (c as Character).skeleton:
				out.append(c)
	return out

## Nobody stands in a cupboard that was not there before.
func _unstick(people: Array[Character]) -> void:
	for c in people:
		if is_instance_valid(c) and c.posture != Character.Posture.SEATED:
			c.global_position = to_global(ground.nearest_free(to_local(c.global_position)))
	for n in get_tree().get_nodes_in_group("player") if is_inside_tree() else []:
		var body := n as Node3D
		var at := to_local(body.global_position)
		if absf(at.x) < layout.inner_x + 0.4 and at.z < -RoomLayout.WALL and at.z > -size.z and at.y > -0.5 and at.y < size.y:
			body.global_position = to_global(ground.nearest_free(at))

## Where the wave begins: at the eyes of whoever looks, or at the door.
func _eye() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam and AABB(Vector3(-size.x * 0.5, -1, -size.z), Vector3(size.x, 8, size.z)).has_point(to_local(cam.global_position)):
		return cam.global_position
	return to_global(Vector3(0, 1.2, 0))

# --- colour and night ------------------------------------------------------------------------------------------------

func _colour(seconds: float) -> void:
	var to := Color(look["accent"]) if look["accent"] != "" else Palette.accent_of(session)
	if _colouring:
		_colouring.kill()
	if seconds <= 0.0 or not is_inside_tree():
		_paint(to)
	elif to != accent:
		_colouring = create_tween()
		_colouring.tween_method(_paint, accent, to, seconds)
		_colouring.tween_callback(_hang_bay_signs)

func _paint(c: Color) -> void:
	accent = c
	if _dressed:
		dressing.set_accent(c)
	if is_instance_valid(_name_sign):
		_name_sign.set_accent(c)
	for ws: Workstation in _stations.values():
		if ws.has_method(&"set_accent"):
			ws.call(&"set_accent", c)
		else:
			ws.accent = c

## Night when there are people and all of them sleep. seconds < 0: as long as it takes.
func _fall_asleep(seconds: float) -> void:
	var asleep := false
	for w: Dictionary in Store.session(session.get("id", "")).get("windows", session.get("windows", [])):
		var a: Variant = w.get("agent")
		if a is Dictionary and not (a as Dictionary).is_empty():
			asleep = People.is_asleep(a)
			if not asleep:
				break
	if asleep != air.is_night:
		if seconds < 0.0:
			seconds = FALL_ASLEEP if asleep else WAKE_UP
		air.set_night(asleep, seconds)
		mood_changed.emit(seconds)

# --- desks -----------------------------------------------------------------------------------------------------------

func _place(slot: Dictionary, window: Dictionary) -> Workstation:
	var ws := Workstation.new()
	add_child(ws)
	ws.style_hint = DESKS.get(theme, "")
	ws.setup(window, accent)
	set_down(ws, slot)
	lamps.adopt(ws)
	_stations[window["id"]] = ws
	return ws

## Puts a station on its place in the layout.
func set_down(ws: Workstation, slot: Dictionary) -> void:
	ws.transform = Transform3D(Basis(Vector3.UP, slot["yaw"]), slot["pos"])
	ws.set_meta(&"rest", ws.transform)
	ws.receive(slot["hand"], slot["open"])

# --- signs -----------------------------------------------------------------------------------------------------------

## Painting a cloth takes some frames. Who comes meanwhile leaves word, and the sign is made once more.
func _hang_name() -> void:
	_naming += 1
	if _naming > 1:
		return
	var job := 0
	while job != _naming:
		job = _naming
		await _make_name()
	_naming = 0

func _make_name() -> void:
	var words := NameSign.words_of(session, look, _spec.get("caption", ""))
	if _spec["sign"] == "none":
		dressing.set_name_sign(words["title"], Looks.small_line(session, look))
		return
	var last := _name_sign
	var next := NameSign.new()
	_name_sign = next
	add_child(next)
	var z := layout.aabb_focal().end.z + 0.25
	if _spec["sign"] == "banner":
		next.position = Vector3(0, minf(shell.height - 0.25, 4.75), z)
		await next.banner(words, accent, shell.height - next.position.y)
	else:
		# Below the ties of a glass roof, which would run through the letters; under flat beams as high as there is room.
		next.position = Vector3(0, {"glass": shell.wall_height - 0.5, "flat": shell.height - 0.88}.get(_spec["ceiling_kind"], minf(shell.height - 0.95, 4.3)), z)
		next.neon(words, accent, shell.height - next.position.y)
	if is_instance_valid(last):
		last.queue_free()

func _hang_bay_signs() -> void:
	for s in _bay_signs:
		s.queue_free()
	_bay_signs.clear()
	var names := {}
	for ws: Dictionary in session.get("workspaces", []):
		names[int(ws.get("n", 0))] = str(ws.get("name", ""))
	for bay in layout.bays:
		var text: String = names.get(bay["n"], "")
		if text != "":
			_bay_signs.append(RoomSigns.bay(self, bay["n"], text, layout.sign_place(bay) + Vector3(0, EYE_CLEAR + 0.2, 0), shell.height, accent))

func _hang_papers() -> void:
	for p in _papers:
		p.queue_free()
	_papers.clear()
	_papers.append(RoomSigns.rules(self, Vector3(1.95, 1.6, -RoomLayout.WALL - 0.02), PI, session, _spec["rule"]))
	if not layout.left_over.is_empty():
		_papers.append(RoomSigns.overflow(self, Vector3(layout.inner_x - 0.75, 0, -1.0), -150.0, layout.left_over))

## The front wall is the same in every theme and nothing else hangs there: the tasks to the left of the door as one looks
## back at it from the room, the guild's banner to the right. Both only when the session has them.
func _hang_boards() -> void:
	var wide := layout.inner_x - RoomLayout.PILASTER
	_board("TaskBoard", session.get("tasks") is Array and not (session["tasks"] as Array).is_empty(),
		Vector3(-minf((1.62 + wide) * 0.5, 3.4), 1.75, -RoomLayout.WALL - 0.03))
	_board("GuildBanner", str(session.get("group", "")) not in ["", "<null>"], Vector3(3.05, 2.72, -RoomLayout.WALL - 0.02))

func _board(kind: String, wanted: bool, at: Vector3) -> void:
	var there: Node3D = _boards.get(kind)
	if wanted and there == null:
		there = _make_of_class(kind)
		if there == null:
			return
		_boards[kind] = there
		if &"slate_side" in there:
			there.set(&"slate_side", -1)   # away from the door
		add_child(there)
		there.rotation.y = PI
		there.call(&"setup", session)
	elif not wanted and there:
		there.queue_free()
		_boards.erase(kind)
		return
	elif there and there.has_method(&"apply"):
		there.call(&"apply", session)
	if there:
		there.position = at

## A class of the station module that may not be there.
static func _make_of_class(kind: String) -> Node3D:
	for c: Dictionary in ProjectSettings.get_global_class_list():
		if c["class"] == kind:
			var script := load(c["path"]) as GDScript
			if script and script.can_instantiate():
				var node: Object = script.new()
				if node is Node3D:
					return node
				if node is Node:
					(node as Node).free()
	return null

# --- floor and reflections -------------------------------------------------------------------------------------------

func _measure() -> void:
	if _dressed:
		ground.measure(self)

func _make_probe() -> void:
	if _probe:
		_probe.queue_free()
	_probe = ReflectionProbe.new()
	_probe.name = "Probe"
	_probe.size = size
	_probe.position = Vector3(0, size.y * 0.5 - 0.1, -size.z * 0.5)
	_probe.origin_offset = Vector3(0, -0.4, 0)
	_probe.box_projection = true
	_probe.interior = true
	_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_probe.max_distance = 30.0
	_probe.enable_shadows = false
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(_probe)
