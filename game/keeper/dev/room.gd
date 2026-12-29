extends Node3D
## The office and the hall in front of it, without the rest of the keep, from the fixture.
## tools/shot.sh res://keeper/dev/room.gd OUT [--only=door,desk] [--nobody=1] [--fine=1] [--hall=0]

const Shell := preload("res://level/office_shell.gd")

var hall := Gatehouse.new()
var office := ManagerOffice.new()
var manager: Character
var eye := Camera3D.new()
var _done := false

func _ready() -> void:
	Settings.quality = 2 if Net.user_arg("fine") != "" else 1
	Net.start_fixture("res://dev/fixtures/keep.json")
	Store.manager = {"mode": "builtin", "name": "Odile Marchetti", "pronouns": "she/her", "avatar": "business_female_02", "state": "working", "voice": -1} if Net.user_arg("nobody") == "" else {"mode": "off"}
	var we := WorldEnvironment.new()
	we.environment = Moods.make(Level.MOOD)
	add_child(we)
	if Net.user_arg("hall") != "0":
		add_child(hall)
		await hall.build()
	else:
		var walls := Shell.new()
		add_child(walls)
		walls.build()
	add_child(office)
	await office.build(FloorPlan.of(Store.sessions.values()))
	for w: Array in [["w-builder", "w-reviewer"], ["w-deploy", "w-builder"], ["w-reviewer", "w-deploy"]]:
		Bus.mail_received.emit({"from": {"window": w[0]}, "to": {"window": w[1]}})
	if ManagerOffice.is_manned():
		manager = CharacterFactory.create(ManagerOffice.desk_window())
		add_child(manager)
		manager.assign(office.desk)
	# Somebody is on the line, so that a lamp is lit.
	var caller: Dictionary = Store.agents()[3]["agent"].duplicate()
	caller["state"] = "needs_input"
	Net.receive({"type": "agent", "window": Store.agents()[3]["id"], "agent": caller})
	add_child(eye)
	eye.current = true
	eye.fov = 70.0
	for i in 5:
		await get_tree().process_frame
	_done = true

func ready_for_shot() -> bool:
	return _done

## The manager gets up and goes somewhere, without drawing, and then speaks to whoever stands there.
func _meet(id: String, from: Vector3, to: Vector3, fov: float, speaks: bool) -> void:
	RenderingServer.render_loop_enabled = false
	_look(from, to, fov)
	manager.walk_to(office.spot(id))
	for i in 900:
		await get_tree().process_frame
		if manager.posture == Character.Posture.STANDING and manager.global_position.distance_to(office.spot(id).origin) < 0.4:
			break
	for i in 45:
		await get_tree().process_frame
	if speaks:
		manager.turn_to(eye.global_position)
		manager.look_at_node(eye)
		var mouth := []
		for i in 60:
			mouth.append([i * 130, (i * 5) % 13 + 1, 0.9])
		manager.speak(null, mouth, "face")
	else:
		manager.turn_to(office.sight(id))
		manager.play_once(&"present")
	for i in 80:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true

## In the space of the office.
func _look(from: Vector3, to: Vector3, fov := 70.0) -> void:
	var t := Shell.place()
	eye.fov = fov
	eye.look_at_from_position(t * from, t * to)

func shots() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for s: Array in [
		["hall", Vector3(1.4, 1.65, 7.6), Vector3(0.0, 1.7, 0.0), 70.0],
		["away", Vector3(-1.0, 1.65, 2.3), Vector3(-1.25, 1.6, 0.0), 50.0],
		["door", Vector3(0.0, 1.65, 0.7), Vector3(0.15, 1.35, -5.0), 78.0],
		["inside", Vector3(2.9, 1.65, -0.9), Vector3(-1.6, 1.25, -5.6), 78.0],
		["other", Vector3(-3.4, 1.65, -1.4), Vector3(3.0, 1.35, -5.0), 78.0],
		["desk", Vector3(0.5, 1.62, -1.75), Vector3(0.7, 0.95, -4.4), 62.0],
		["switchboard", Vector3(0.5, 1.65, -5.85), Vector3(-0.1, 1.5, -8.0), 70.0],
		["names", Vector3(2.75, 1.65, -2.4), Vector3(4.5, 2.05, -3.0), 70.0],
		["keys", Vector3(3.2, 1.65, -5.6), Vector3(4.5, 1.8, -6.3), 60.0],
		["monitors", Vector3(-2.4, 1.65, -5.8), Vector3(-3.1, 1.8, -8.0), 66.0],
		["model", Vector3(-1.3, 1.6, -2.6), Vector3(-2.4, 1.05, -3.6), 55.0],
		["cat", Vector3(-0.25, 1.28, -3.05), Vector3(-0.42, 0.86, -3.62), 42.0],
		["kettle", Vector3(-2.2, 1.5, -1.75), Vector3(-3.0, 1.0, -0.4), 60.0],
		["window", Vector3(-1.6, 1.5, -2.2), Vector3(-4.8, 1.5, -4.0), 62.0],
		["seat", Vector3(1.5, 1.5, -6.9), Vector3(0.6, 1.0, -4.4), 72.0],
	]:
		list.append({"name": s[0], "do": _look.bind(s[1], s[2], s[3])})
	if ManagerOffice.is_manned():
		list.append({"name": "working", "do": _meet.bind("switchboard", Vector3(1.9, 1.6, -5.5), Vector3(-0.1, 1.35, -7.4), 66.0, false)})
		list.append({"name": "talking", "do": _meet.bind("model", Vector3(-2.95, 1.64, -2.75), Vector3(-1.38, 1.42, -4.35), 50.0, true)})
	return list
