extends Node
## Finds what the person looks at and tells the rest of the game through Bus.focus_changed.
##
## People and workstations are known by class. Anything else (lift buttons, doors, props) says what it is, on the
## collider or on one of its parents, with set_meta("interact", {kind, title, label, window, reach}) or a method
## interact_info() -> Dictionary. When it is used, its method interact(player), use(player) or activate() is called.

const REACH_PERSON := 5.0
const REACH_STATION := 3.2
const REACH_THING := 2.8
const LINGER := 0.22      ## seconds that a target stays when the eye slips off it
const MASK_WORLD := 1
const MASK_PEOPLE := 4
const MASK_THINGS := 8

var player: Player
var target := {"kind": ""}
var enabled := true

var _lost := 0.0
var _tick := 0

func _ready() -> void:
	Bus.agent_changed.connect(func(window: String, _a: Dictionary, _s: String) -> void: _refresh(window))
	Bus.prompt_changed.connect(func(window: String, _p: Dictionary) -> void: _refresh(window))
	Bus.window_changed.connect(func(w: Dictionary) -> void: _refresh(w["id"]))
	Bus.manager_changed.connect(func(_m: Dictionary) -> void: _refresh("manager"))

func _physics_process(delta: float) -> void:
	_tick += 1
	if _tick % 2 == 1:
		return
	var found := {"kind": ""} if not enabled or player.is_held() else scan()
	if found["kind"] == "" and target["kind"] != "" and enabled and not player.is_held() and is_instance_valid(target.get("node")):
		_lost += delta * 2.0
		if _lost < LINGER:
			return
	_lost = 0.0
	if found["kind"] != target["kind"] or found.get("node") != target.get("node"):
		_set_target(found)

func clear() -> void:
	if target["kind"] != "":
		_set_target({"kind": ""})

## The person or the station that a window has in the current target, or "".
func window() -> String:
	return target.get("window", "")

func use() -> void:
	var node: Object = target.get("node")
	if node == null or not is_instance_valid(node) or target["kind"] in ["character", "station", ""]:
		return
	var n := node as Node
	while n:
		for method in ["interact", "use", "activate"]:
			if n.has_method(method):
				if n.get_method_argument_count(method) == 0:
					n.call(method)
				else:
					n.call(method, player)
				return
		n = n.get_parent()

# --- looking ----------------------------------------------------------------------------------------------------------

func scan() -> Dictionary:
	var eye := player.camera.global_transform
	var dir := -eye.basis.z.normalized()
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye.origin, eye.origin + dir * REACH_PERSON, MASK_WORLD | MASK_PEOPLE | MASK_THINGS)
	q.collide_with_areas = true
	q.hit_from_inside = true
	var skip: Array[RID] = [player.get_rid()]
	for i in 6:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var t := _resolve(hit["collider"] as Node)
		if t["kind"] != "" and eye.origin.distance_to(hit["position"]) <= float(t["reach"]):
			return t
		if hit["collider"] is Area3D:
			skip.append(hit["rid"])   # some other module's trigger; look through it
			continue
		break
	return _scan_cone(space, eye.origin, dir)

## The nearest thing to the line of sight within a few degrees, if nothing is in the way.
func _scan_cone(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3) -> Dictionary:
	var ball := SphereShape3D.new()
	ball.radius = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collide_with_areas = true
	q.collision_mask = MASK_PEOPLE | MASK_THINGS
	q.exclude = [player.get_rid()]
	var best := {"kind": ""}
	var best_angle := deg_to_rad(8.0)
	for reach: float in [1.6, 3.6]:
		q.transform = Transform3D(Basis.IDENTITY, from + dir * reach)
		for hit in space.intersect_shape(q, 12):
			var t := _resolve(hit["collider"] as Node)
			if t["kind"] == "":
				continue
			var aim: Vector3 = _aim_point(t, hit["collider"] as Node3D, from, dir)
			var d := from.distance_to(aim)
			var angle := dir.angle_to(aim - from)
			if d > float(t["reach"]) or angle >= best_angle:
				continue
			var ray := PhysicsRayQueryParameters3D.create(from, aim, MASK_WORLD)
			ray.exclude = [player.get_rid()]
			var wall := space.intersect_ray(ray)
			if not wall.is_empty() and from.distance_to(wall["position"]) < d - 0.7:
				continue
			best = t
			best_angle = angle
	return best

func _aim_point(t: Dictionary, collider: Node3D, from: Vector3, dir: Vector3) -> Vector3:
	if t["node"] is Character:
		var c := t["node"] as Character
		var near := Geometry3D.get_closest_points_between_segments(from, from + dir * REACH_PERSON, c.global_position + Vector3(0, 0.6, 0), c.head_position() + Vector3(0, 0.12, 0))
		return near[1]
	return collider.global_position

func _resolve(hit: Node) -> Dictionary:
	var n := hit
	while n:
		if n is Character:
			return _person((n as Character).window_id, n as Node3D, "character", REACH_PERSON)
		if n is Workstation:
			return _person((n as Workstation).window_id, n as Node3D, "station", REACH_STATION)
		if n.has_meta("interact") or n.has_method("interact_info"):
			return _thing(n as Node3D)
		n = n.get_parent()
	return {"kind": ""}

func _person(window_id: String, node: Node3D, kind: String, reach: float) -> Dictionary:
	if not _exists(window_id):
		return {"kind": ""}
	return {"kind": kind, "window": window_id, "node": node, "title": Store.name_of(window_id), "actions": actions_for(window_id), "reach": reach}

static func _exists(window_id: String) -> bool:
	return window_id == "manager" or not Store.window(window_id).is_empty()

func _thing(node: Node3D) -> Dictionary:
	var info: Variant = node.call("interact_info") if node.has_method("interact_info") else node.get_meta("interact")
	var d: Dictionary = info if info is Dictionary else {"title": str(info)}
	if d.is_empty():
		return {"kind": ""}
	var actions: Array = d.get("actions", [{"action": "use", "label": str(d.get("label", "USE")).to_upper()}])
	return {"kind": d.get("kind", "prop"), "window": d.get("window", ""), "node": node, "title": str(d.get("title", node.name)), "actions": actions, "reach": float(d.get("reach", REACH_THING))}

## What can be done with a window now: [{action, label, hold}], in the order that the hints show them.
static func actions_for(window_id: String) -> Array:
	if window_id == "manager":
		return _office_actions()
	var out: Array = []
	var agent := Store.agent(window_id)
	if not agent.is_empty():
		if Store.prompts.has(window_id):
			var p: Dictionary = Store.prompts[window_id]
			if p.get("can_answer", true) and not p.get("kind", "") in ["question", "auth"]:
				out.append({"action": "approve", "label": "APPROVE"})
				out.append({"action": "deny", "label": "DENY"})
			else:
				out.append({"action": "approve", "label": "SEE QUESTION"})
		out.append_array(_ways_to_talk())
		out.append({"action": "listen", "label": "LISTEN"})
		out.append({"action": "rename", "label": "NAME"})
	out.append({"action": "use", "label": "TERMINAL"})
	if agent.get("state", "") == "working":
		out.append({"action": "interrupt", "label": "INTERRUPT", "hold": true})
	return out

## The manager is an agent like the others when one was hired. The built-in one has no pane, but a book that one can read.
static func _office_actions() -> Array:
	var mode: String = Store.manager.get("mode", "off")
	var out: Array = []
	if mode != "off":
		out.append_array(_ways_to_talk())
		out.append({"action": "use", "label": "TERMINAL" if mode == "agent" else "READ THE BOOK"})
	out.append({"action": "rename", "label": "SETTINGS"})
	return out

## Nobody in a recording hears.
static func _ways_to_talk() -> Array:
	var out: Array = [{"action": "type", "label": "TYPE"}]
	if not Store.is_recorded():
		out.push_front({"action": "talk", "label": "SPEAK", "hold": true})
	return out

func _refresh(window_id: String) -> void:
	if target.get("window", "") != window_id or not target["kind"] in ["character", "station"]:
		return
	if not _exists(window_id) or not is_instance_valid(target.get("node")):
		clear()
	else:
		_set_target(_person(window_id, target["node"], target["kind"], target["reach"]))

func _set_target(t: Dictionary) -> void:
	target = t
	Bus.focus_changed.emit(t)
