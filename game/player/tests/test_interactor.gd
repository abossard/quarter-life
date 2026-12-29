extends Node3D
## What the crosshair finds: a person, a desk, a thing, and nothing through a wall.

class Thing extends StaticBody3D:
	var used := 0
	func _init() -> void:
		collision_layer = 8
	func interact_info() -> Dictionary: return {"kind": "lift", "title": "Floor 2", "label": "press", "reach": 2.4}
	func interact(_player: Node) -> void: used += 1

var p: Player

func _shape(size: Vector3) -> CollisionShape3D:
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	s.shape = b
	return s

func _look(at: Vector3) -> String:
	p.look_toward(to_global(at))
	await get_tree().process_frame
	await get_tree().physics_frame
	return p.interactor.scan()["kind"]

func test_finds_things_people_and_desks() -> String:
	position = Vector3(400, 0, 400)   # away from what other tests may have left in this world
	Store.apply_world({"sessions": [{"id": "s", "name": "s", "windows": [{"id": "w", "session": "s", "title": "w", "kind": "agent", "agent": {"name": "ada", "state": "working"}}]}]})
	var floor_body := StaticBody3D.new()
	floor_body.add_child(_shape(Vector3(30, 1, 30)))
	floor_body.position.y = -0.5
	add_child(floor_body)
	p = Player.new()
	add_child(p)
	p.place(global_transform)
	var out := ""
	var button := Thing.new()
	button.add_child(_shape(Vector3(0.1, 0.1, 0.1)))
	button.position = Vector3(0, 1.6, -2)
	add_child(button)
	if await _look(button.position) != "lift": out = "misses a button in the crosshair"
	if await _look(button.position + Vector3(0.18, 0, 0)) != "lift": out = "misses a button right beside the crosshair"
	if await _look(button.position + Vector3(1.0, 0, 0)) != "": out = "finds a button far beside the crosshair"
	await _look(button.position)
	for i in 4: await get_tree().physics_frame
	p.interactor.use()
	if button.used != 1: out = "use does not press the button"
	button.position.z = -2.8
	if await _look(button.position) != "": out = "reaches too far"
	button.position.z = -2
	var wall := StaticBody3D.new()
	wall.add_child(_shape(Vector3(3, 3, 0.1)))
	wall.position = Vector3(0, 1.5, -1)
	add_child(wall)
	if await _look(button.position) != "": out = "looks through a wall"
	var desk := Area3D.new()
	desk.collision_layer = 8
	desk.add_child(_shape(Vector3(1, 1, 1)))
	var ws := Workstation.new()
	add_child(ws)
	ws.setup(Store.window("w"), Color.ORANGE)
	ws.add_child(desk)
	ws.position = Vector3(2, 1.0, 0)
	if await _look(Vector3(2, 1.0, 0)) != "station": out = "misses a desk"
	var t: Dictionary = p.interactor.scan()
	if t.get("window", "") != "w" or t["title"] != "ada": out = "the desk belongs to %s" % [t]
	var names := (p.interactor.actions_for("w") as Array).map(func(a: Dictionary) -> String: return a["action"])
	if names != ["talk", "type", "listen", "rename", "use", "interrupt"]: out = "actions %s" % [names]
	Store.prompts["w"] = {"kind": "approval", "can_answer": true}
	if p.interactor.actions_for("w")[0]["action"] != "approve": out = "approve is not first when it is asked for"
	for n: Node in [button, wall, ws, floor_body, p]:
		n.free()
	Store.apply_world({"sessions": []})
	return out
