class_name RoomProps
extends Node3D
## What the person and the manager have put into a room: the props of its look. They stay when the theme changes.

const SOLID := 0.12          ## what is lower than this one steps over
const PLACED := &"placed"    ## meta on every prop: its key, for whoever points at it

var _things := {}            ## key -> {node, id, pos, yaw, scale}
var _room: Room

func _init(room: Room = null) -> void:
	name = "Props"
	_room = room

## Puts everything where a tidy look has it: what is new grows out of the floor, what has moved slides, what is gone shrinks.
## True when the paths of the people change with it.
func take(list: Array, seconds: float) -> bool:
	var wanted := {}
	var ways := false
	for p: Dictionary in list:
		wanted[p["key"]] = p
	for key: String in _things.keys():
		if not wanted.has(key) or wanted[key]["id"] != _things[key]["id"]:
			ways = ways or _is_solid(_things[key])
			_remove(key, seconds)
	for key: String in wanted:
		var p: Dictionary = wanted[key].duplicate()
		p["pos"] = _inside(p)
		var t: Dictionary = _things.get(key, {})
		if t.is_empty():
			ways = _add(key, p, seconds) or ways
		elif t["pos"] != p["pos"] or t["yaw"] != p["yaw"] or t["scale"] != p["scale"]:
			t.merge(p, true)
			_send(t, seconds)
			ways = ways or _is_solid(t)
	return ways

## After the desks have moved: nobody finds a cupboard on the chair.
func make_way(ground: RoomGround) -> void:
	for key: String in _things:
		var t: Dictionary = _things[key]
		t["pos"] = _free_place(t, key, ground)
		(t["node"] as Node3D).visible = t["pos"] != Vector3.INF
		if t["pos"] != Vector3.INF:
			_send(t, 0.0)

func node_of(key: String) -> Node3D:
	return _things[key]["node"] if _things.has(key) else null

func keys() -> Array:
	return _things.keys()

## Outlines on the floor of those that one can run into.
func outlines() -> Dictionary:
	var out := {}
	for key: String in _things:
		var t: Dictionary = _things[key]
		if _is_solid(t) and t["pos"] != Vector3.INF:
			out[key] = RoomGround.outline(t["id"], t["pos"], t["yaw"], t["scale"])
	return out

static func place_of(p: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(p["yaw"])).scaled(Vector3.ONE * float(p["scale"])), p["pos"])

## Lowest and highest point over the floor.
static func reach(p: Dictionary) -> Vector2:
	var b := Props.bounds(p["id"])
	return Vector2(b.position.y, b.end.y) * float(p["scale"]) + Vector2.ONE * (p["pos"] as Vector3).y

static func _is_solid(p: Dictionary) -> bool:
	var y := reach(p)
	return y.x < 0.3 and y.y - y.x > SOLID

## The bridge knows the largest room; this one may be smaller.
func _inside(p: Dictionary) -> Vector3:
	var at: Vector3 = p["pos"]
	var foot := RoomGround.outline(p["id"], Vector3.ZERO, p["yaw"], p["scale"])
	var low := foot[0]
	var high := foot[0]
	for q in foot:
		low = low.min(q)
		high = high.max(q)
	var wide := _room.layout.inner_x
	var back := RoomLayout.WALL - _room.layout.size.z
	if high.x - low.x < wide * 2.0:
		at.x = clampf(at.x, -wide - low.x, wide - high.x)
	if high.y - low.y < -back - RoomLayout.WALL:
		at.z = clampf(at.z, back - low.y, -RoomLayout.WALL - high.y)
	var y := reach(p)
	at.y = clampf(at.y, at.y - y.x if y.x < 0.0 else 0.0, maxf(0.0, at.y + _room.shell.height - y.y))
	return at

## Where a prop goes when its own place is taken by a desk or a wall: beside it, or into storage (INF).
func _free_place(p: Dictionary, key: String, ground: RoomGround) -> Vector3:
	var wish: Dictionary = p.duplicate()
	for other: Dictionary in _room.look["props"]:
		if other["key"] == key:
			wish["pos"] = other["pos"]
	var home := _inside(wish)
	for ring in 13:
		for i in (1 if ring == 0 else 16):
			wish["pos"] = home + Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0)) * ring * 0.25
			var y := reach(wish)
			if ground.fault_of(RoomGround.outline(p["id"], wish["pos"], p["yaw"], p["scale"]), y.x, y.y, key) == "":
				return wish["pos"]
	return Vector3.INF

func _add(key: String, p: Dictionary, seconds: float) -> bool:
	var solid := _is_solid(p)
	var node := Props.make(p["id"], "box" if solid else "")
	node.name = "Prop_" + key.validate_node_name()
	node.set_meta(PLACED, key)
	add_child(node)
	_things[key] = {"node": node, "key": key}
	(_things[key] as Dictionary).merge(p)
	node.transform = place_of(p)
	if seconds > 0.0:
		var home := node.transform
		node.transform = home.scaled_local(Vector3.ONE * 0.02)
		var tween := node.create_tween()
		tween.tween_property(node, "transform", home, seconds * 1.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		node.set_meta(&"tween", tween)
	return solid

func _send(t: Dictionary, seconds: float) -> void:
	var node: Node3D = t["node"]
	if node.has_meta(&"tween"):
		(node.get_meta(&"tween") as Tween).kill()
	if seconds <= 0.0:
		node.transform = place_of(t)
		return
	var tween := node.create_tween()
	tween.tween_property(node, "transform", place_of(t), seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	node.set_meta(&"tween", tween)

func _remove(key: String, seconds: float) -> void:
	var node: Node3D = _things[key]["node"]
	_things.erase(key)
	if seconds <= 0.0:
		node.queue_free()
		return
	for body: Node in node.find_children("*", "StaticBody3D", true, false):
		body.queue_free()
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * 0.02, seconds * 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.queue_free)
