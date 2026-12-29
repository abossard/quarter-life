class_name Studio
extends Node
## Build mode: a room changes in the hands of the person. Owner: studio module.
##
## B opens it in the room that the person is in. Browsing: they stand still, and the panel has the keys and the mouse.
## Placing: they walk, and a thing hangs before them until it is put down.
##
## The bridge has the say. A change goes to it with Net.look_set, and what comes back as Bus.look_changed is what the room
## shows. Only while a slider moves the room runs ahead; when the bridge says no, it goes back.

signal opened()
signal closed()
signal page_changed(page: int)
signal placing_changed(on: bool)
## Something to read for the person. bad: it did not work.
signal said(text: String, bad: bool)

const Keys := preload("res://studio/keys.gd")
const Kinds := preload("res://studio/kinds.gd")
const Ghost := preload("res://studio/ghost.gd")
const Tool := preload("res://studio/tool.gd")
const Panel_ := preload("res://studio/panel.gd")
const PREVIEW_EVERY := 0.12   ## seconds between two looks while a slider moves
const QUIET := 0.35           ## a slider that rests this long has arrived
const HAND_STEP := 0.1        ## metres that an arrow key moves a thing
const TURN_SPEED := 1.6       ## of the view, by key
const REACH := 14.0           ## metres that the mouse picks things up from

var level: Level
var player: Player
var hud: Hud
var room: Room
var session_id := ""
var page := 0
var ghost := Ghost.new()
var tool: Tool
var panel: Panel_

var _here := ""
var _draft := {}              ## what a slider or a field says and the bridge has not heard yet
var _is_new := false          ## not shown yet
var _until_kept := false
var _still := 0.0
var _since := 0.0
var _asked := {}              ## request -> what it was, in words
var _placing := false
var _by_hand := false         ## the thing is moved with the arrows; the view follows it
var _crowbar := false
var _pointed := ""            ## the placed thing that is lit up
var _shine := ShaderMaterial.new()

func _init() -> void:
	name = "Studio"
	add_child(ghost)
	_shine.shader = preload("res://studio/pointed.gdshader")

func _ready() -> void:
	panel = Panel_.new()
	panel.studio = self
	add_child(panel)
	Bus.room_entered.connect(func(id: String) -> void: _here = id)
	Bus.room_left.connect(_on_left)
	Bus.look_changed.connect(_on_look_changed)
	Bus.request_done.connect(_on_request_done)
	Bus.session_removed.connect(func(id: String) -> void:
		if id == session_id:
			close())

func is_open() -> bool:
	return session_id != ""

func is_placing() -> bool:
	return _placing

## Opens in the room where the person is, or in the one that is given.
func open(in_room: Room = null) -> void:
	if is_open():
		return
	var r := in_room if in_room else (level.room(_here) if level and _here != "" else null)
	if r == null:
		Bus.toast.emit("Build mode is for rooms. Step into one first.", "info")
		return
	room = r
	session_id = str(r.session.get("id", ""))
	_draft.clear()
	if player:
		_crowbar = player.crowbar.drawn
		if _crowbar:
			player.crowbar.toggle()
		player.interactor.enabled = false
		tool = Tool.new()
		tool.studio = self
		player.camera.add_child(tool)
	_hold(true)
	panel.open()
	Bus.build_mode_changed.emit(true, session_id)
	opened.emit()

func close() -> void:
	if not is_open():
		return
	_commit()
	stop_placing()
	point_at("")
	var id := session_id
	room = null
	session_id = ""
	panel.close()
	if tool:
		tool.put_away()
		tool = null
	if player:
		player.interactor.enabled = true
		if _crowbar:
			player.crowbar.toggle()
	_hold(false)
	Bus.build_mode_changed.emit(false, id)
	closed.emit()

func show_page(i: int) -> void:
	if i != page:
		_commit()
		point_at("")
		page = i
		page_changed.emit(i)

## The look as the person sees it: saved, and what is still in their hands on top.
func look() -> Dictionary:
	var l := Store.look(session_id).duplicate(true)
	for k: String in _draft:
		if _draft[k] == null:
			l.erase(k)
		else:
			l[k] = _draft[k]
	return l

# --- changes ---------------------------------------------------------------------------------------------------------

## For sliders and fields: the room shows it now, and it is saved when the hand rests. null: what the room has of its own.
## until_kept: it is saved with keep() and not before.
func preview(key: String, value: Variant, until_kept := false) -> void:
	_draft[key] = value
	_until_kept = until_kept
	_is_new = true
	_still = 0.0

## Saves what is only previewed.
func keep(words := "") -> void:
	_commit(words)

## Saves at once.
func change(part: Dictionary, words := "") -> void:
	_commit()
	_send(part, words)

func undo() -> void:
	_draft.clear()
	_remember(Net.look_undo(session_id), "Undone.")

## Everything as the theme has it, and the theme that the room had first.
func reset() -> void:
	var part := {}
	for k: String in Looks.PLAIN:
		part[k] = null
	change(part, "As it was built.")

## The look of another room, all of it or without its name.
func copy_from(id: String) -> void:
	var from := Store.look(id)
	var part := {}
	for k: String in Looks.PLAIN:
		if k in ["name", "motto"]:
			continue
		part[k] = from.get(k)
	if part["theme"] == null and level and level.room(id):
		part["theme"] = level.room(id).theme
	if part["accent"] == null:
		part["accent"] = "#" + Looks.accent_of(Store.session(id)).to_html(false).to_upper()
	change(part, "Looks like %s now." % Looks.name_of(Store.session(id)))

func _commit(words := "") -> void:
	if _draft.is_empty():
		return
	var part := _draft.duplicate(true)
	_draft.clear()
	_until_kept = false
	_send(part, words)

func _send(part: Dictionary, words: String) -> void:
	_remember(Net.look_set(session_id, part), words)

func _remember(req: String, words: String) -> void:
	if req == "":
		_refused("Nobody is on the line.")
		return
	_asked[req] = words
	if hud:
		hud.told_elsewhere[req] = true

func _on_request_done(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if not _asked.has(req):
		return
	var words: String = _asked[req]
	_asked.erase(req)
	if not ok:
		_refused(str(error.get("message", "The bridge says no.")))
	elif words != "" and is_open():
		said.emit(words, false)

func _refused(why: String) -> void:
	Sfx.play("ui_error")
	if is_open():
		_draft.clear()
		room.restyle(Store.look(session_id))
		said.emit(why, true)
		panel.refresh()
	else:
		Bus.toast.emit(why, "error")

func _on_look_changed(id: String, _look: Dictionary, by: String) -> void:
	if id != session_id:
		return
	# Whoever builds the rooms does this too. For the same look it is nothing the second time.
	if _draft.is_empty():
		room.restyle(Store.look(id))
	if by == "manager":
		said.emit("%s changed something here." % Store.manager.get("name", "The manager"), false)
	panel.refresh()

func _on_left(id: String) -> void:
	if _here == id:
		_here = ""
	if session_id == id:
		close()

# --- things ----------------------------------------------------------------------------------------------------------

## The placed things of the look, as the bridge has them.
func things() -> Array:
	var list: Variant = Store.look(session_id).get("props", [])
	return list if list is Array else []

func thing(key: String) -> Dictionary:
	for p: Dictionary in things():
		if p["key"] == key:
			return p
	return {}

## Takes a new thing in the hand, or one that is there already: then `prop` has its key.
func start_placing(prop: Dictionary) -> void:
	if prop.get("key", "") == "" and things().size() >= Looks.MOST_PROPS:
		_refused("%d things are enough for one room. Take one away first." % Looks.MOST_PROPS)
		return
	_commit()
	point_at("")
	ghost.begin(room, prop)
	var old := room.props.node_of(ghost.key) if ghost.key != "" else null
	if old:
		old.hide()
	_placing = true
	_by_hand = false
	if player:
		if ghost.key != "":
			_by_hand = true
			_look_at_ghost(1.0)
		else:
			ghost.start_near(player.camera.global_position, -player.camera.global_basis.z)
	_hold(false)
	placing_changed.emit(true)
	Sfx.play("ui_focus")

func stop_placing() -> void:
	if not _placing:
		return
	var old := room.props.node_of(ghost.key) if ghost.key != "" else null
	if old:
		old.show()
	ghost.end()
	_placing = false
	_hold(true)
	placing_changed.emit(false)

## Puts the thing down where it is. more: another one of the same follows.
func put_down(more := false) -> void:
	if not _placing:
		return
	if ghost.fault != "":
		said.emit(ghost.fault, true)
		Sfx.play("ui_error")
		return
	var p := ghost.prop()
	var list := things().duplicate(true)
	p["key"] = ghost.key if ghost.key != "" else _new_key(list)
	var found := false
	for i in list.size():
		if list[i]["key"] == p["key"]:
			list[i] = p
			found = true
	if not found:
		list.append(p)
	var again := {"id": p["id"], "yaw": p["yaw"], "scale": p["scale"]} if more and not found else {}
	stop_placing()
	change({"props": list}, "%s: %s." % [Kinds.title_of(p["id"]), "moved" if found else "placed"])
	if not again.is_empty() and list.size() < Looks.MOST_PROPS:
		start_placing(again)

func remove(key: String) -> void:
	var p := thing(key)
	if p.is_empty():
		return
	change({"props": things().filter(func(q: Dictionary) -> bool: return q["key"] != key)}, "%s: gone." % Kinds.title_of(p["id"]))

static func _new_key(list: Array) -> String:
	var taken := {}
	for p: Dictionary in list:
		taken[p["key"]] = true
	var n := 1
	while taken.has("p%d" % n):
		n += 1
	return "p%d" % n

## The placed thing on a line from the eye, "" when there is none. Small ones have no body, so their boxes count.
func thing_at(from: Vector3, way: Vector3) -> String:
	var hit := room.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * REACH, 1))
	# A body is rarely larger than what one sees of it.
	var nearest := REACH if hit.is_empty() else from.distance_to(hit["position"]) + 0.3
	var found := ""
	for p: Dictionary in things():
		var node := room.props.node_of(p["key"])
		if node == null or not node.visible:
			continue
		var inverse := node.global_transform.affine_inverse()
		var at: Variant = Props.bounds(p["id"]).grow(0.03).intersects_ray(inverse * from, inverse.basis * way)
		if at is Vector3 and from.distance_to(node.global_transform * (at as Vector3)) < nearest:
			nearest = from.distance_to(node.global_transform * (at as Vector3))
			found = p["key"]
	return found

## Lights a placed thing up. "": none.
func point_at(key: String) -> void:
	if key == _pointed:
		return
	for k: String in [_pointed, key]:
		var node := room.props.node_of(k) if is_instance_valid(room) else null
		if node:
			for g: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
				g.material_overlay = _shine if k == key else null
	_shine.set_shader_parameter("still", 1.0 if Settings.calm else 0.0)
	_pointed = key

## Turns the view to a thing in the room.
func look_at_thing(key: String) -> void:
	var node := room.props.node_of(key)
	point_at(key)
	if node and player:
		_turn_to(node.global_transform * Props.bounds(thing(key).get("id", node.name)).get_center())

func _turn_to(point: Vector3) -> void:
	# The panel covers the right half, so the point goes to the middle of the left one.
	var way := point - player.camera.global_position
	var aside := 0.0 if _placing else deg_to_rad(-21.0)
	player.look_toward(player.camera.global_position + way.rotated(Vector3.UP, aside))

# --- keys and time ---------------------------------------------------------------------------------------------------

## Browsing: the person stands and the pointer is free. Placing and outside: they walk.
func _hold(on: bool) -> void:
	if player:
		player.hold(&"studio", on and is_open())
	if hud:
		hud.set_studio(is_open(), on, panel.width() if on and is_open() else 0.0)

func _input(e: InputEvent) -> void:
	if not is_open():
		return
	var k := e as InputEventKey
	if k and Keys.is_undo(k) and not panel.is_typing():
		undo()
		get_viewport().set_input_as_handled()
	elif _placing and _place_input(e):
		get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if not is_open():
		if e.is_action_pressed("build_mode") and not e.is_echo() and (hud == null or hud.mode == "play") and (player == null or not player.is_held()):
			open()
			get_viewport().set_input_as_handled()
		return
	if _placing:
		return
	var m := e as InputEventMouseMotion
	if m and m.button_mask & MOUSE_BUTTON_MASK_RIGHT and player:
		player.yaw -= m.screen_relative.x * Settings.mouse_sensitivity * 1.4
		player.pitch = clampf(player.pitch - m.screen_relative.y * Settings.mouse_sensitivity * 1.4, -1.5, 1.5)
	elif m and player:
		point_at(_thing_under(m.position))
	var b := e as InputEventMouseButton
	if b and b.pressed and b.button_index == MOUSE_BUTTON_LEFT and player:
		var key := _thing_under(b.position)
		if key != "":
			start_placing(thing(key))
			get_viewport().set_input_as_handled()
		return
	if not e.is_pressed() or e.is_echo():
		return
	if e.is_action_pressed("menu") or e.is_action_pressed("build_mode"):
		close()
		get_viewport().set_input_as_handled()

func _thing_under(at: Vector2) -> String:
	return thing_at(player.camera.project_ray_origin(at), player.camera.project_ray_normal(at))

## True when the key was for the thing in the hand.
func _place_input(e: InputEvent) -> bool:
	var b := e as InputEventMouseButton
	if b:
		if b.pressed:
			match b.button_index:
				MOUSE_BUTTON_LEFT: put_down(b.shift_pressed)
				MOUSE_BUTTON_RIGHT: stop_placing()
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					var way := 1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
					if b.shift_pressed:
						ghost.grow(way)
					else:
						ghost.turn(way)
				_: return false
		return b.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	var m := e as InputEventMouseMotion
	if m:
		if m.relative.length() > 2.0:
			_by_hand = false
		return false
	var k := e as InputEventKey
	if k == null:
		return false
	match k.physical_keycode:
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			if k.pressed:
				_step({KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}[k.physical_keycode], k.shift_pressed)
			return true
		KEY_Q, KEY_E:
			if k.pressed:
				ghost.turn(1.0 if k.physical_keycode == KEY_Q else -1.0)
			return true
		KEY_R, KEY_F:
			if k.pressed:
				ghost.grow(1.0 if k.physical_keycode == KEY_R else -1.0)
			return true
		KEY_ENTER, KEY_KP_ENTER:
			if k.pressed and not k.echo:
				put_down(k.shift_pressed)
			return true
		KEY_ESCAPE, KEY_B:
			if k.pressed and not k.echo:
				stop_placing()
			return true
		KEY_DELETE, KEY_BACKSPACE:
			if k.pressed and not k.echo and ghost.key != "":
				var key := ghost.key
				stop_placing()
				remove(key)
			return true
		KEY_W, KEY_A, KEY_S, KEY_D:
			_by_hand = false
	return k.physical_keycode in [KEY_1, KEY_V, KEY_T, KEY_TAB]

## An arrow key. Up is away from the person, or higher for what hangs on a wall. fast: with Shift.
func _step(way: Vector2, fast: bool) -> void:
	_by_hand = true
	var far := HAND_STEP * (4.0 if fast else 1.0)
	var eye := player.camera.global_basis if player else Basis.IDENTITY
	var right := room.global_basis.inverse() * eye.x
	# Along the walls of the room, whichever is closest to what the person takes for right.
	right = Vector3(signf(right.x), 0, 0) if absf(right.x) >= absf(right.z) else Vector3(0, 0, signf(right.z))
	if ghost.mount == Kinds.Mount.WALL:
		ghost.step(right * way.x * far + Vector3(0, -way.y * far, 0))
	else:
		ghost.step((right * way.x - Vector3.UP.cross(right) * way.y) * far)

func _look_at_ghost(part: float) -> void:
	if player == null:
		return
	var to := ghost.global_transform * (ghost.at + Vector3(0, Props.bounds(ghost.id).get_center().y * ghost.scale_by, 0))
	var was := Vector2(player.yaw, player.pitch)
	player.look_toward(to)
	player.yaw = lerp_angle(was.x, player.yaw, part)
	player.pitch = lerpf(was.y, player.pitch, part)

func _process(delta: float) -> void:
	if not is_open():
		return
	if not is_instance_valid(room):
		# Rebuilt for another desk while we were in it.
		room = level.room(session_id) if level else null
		if room == null:
			if hud:
				hud.quiet.begin(panel.is_typing())
			close()
			return
	if _placing:
		if _by_hand:
			_look_at_ghost(1.0 - exp(-7.0 * delta))
		elif player:
			ghost.aim(player.camera.global_position, -player.camera.global_basis.z)
		return
	if player and not panel.is_typing():
		var turn := (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0)
		player.yaw += turn * TURN_SPEED * delta
	if _draft.is_empty():
		return
	_still += delta
	_since += delta
	if _is_new and _since >= PREVIEW_EVERY:
		_is_new = false
		_since = 0.0
		_remember(Net.look_set(session_id, _draft, true), "")
		room.restyle(look())
	if _still >= QUIET and not _until_kept and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_commit()
