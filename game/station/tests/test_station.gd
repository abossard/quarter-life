extends Node
## Behaviour of the workstation without a picture.

func _window(kind := "agent", state := "working") -> Dictionary:
	return {"id": "t-" + kind, "session": "s", "title": "x\u001b[31m\nevil", "workspace": 2, "kind": kind, "cols": 80, "rows": 24, "exited": false,
		"process": {"name": "go"}, "agent": {"name": "ada", "harness": "codex", "harness_label": "Codex", "state": state, "subagents": []} if kind == "agent" else null}

func _station(w: Dictionary) -> Workstation:
	var ws := Workstation.new()
	add_child(ws)
	ws.setup(w, Color.ORANGE)
	return ws

func test_contract() -> String:
	var ws := _station(_window())
	var out := ""
	for m: Marker3D in [ws.seat, ws.stand, ws.visitor, ws.hands]:
		if m.get_parent() != ws: out = "a marker is not a direct child"
	if ws.seat.global_basis.z.dot(Vector3.BACK) < 0.99: out = "the seat does not face -Z"
	if ws.stand.basis.z.dot(Vector3.FORWARD) < 0.99: out = "stand does not face the room"
	var area := ws.get_node("Interact") as Area3D
	if area.collision_layer != 8 or area.get_meta("window_id") != "t-agent": out = "Interact"
	if (ws.get_node("Desk") as StaticBody3D).collision_layer != 1: out = "the desk is not solid"
	var view := ws.terminal_view()
	if view.origin.z <= ws.screen.position.z + 0.1 or -view.basis.z != Vector3.FORWARD: out = "terminal_view looks wrong"
	ws.queue_free()
	return out

func test_kind_state_and_subagents_follow_the_window() -> String:
	var ws := _station(_window())
	var out := ""
	if ws.beacon.state != "working": out = "beacon %s" % ws.beacon.state
	ws.set_subagents([{"id": "a", "name": "one", "state": "working"}, {"id": "b", "name": "two", "state": "idle"}])
	if ws._drones.size() != 2: out = "drones"
	ws.set_subagents([{"id": "b", "name": "two", "state": "working"}])
	if ws._drones.size() != 1 or not ws._drones.has("b"): out = "a drone stayed"
	ws.apply(_window("process"))
	if ws._machine == null or not ws._machine.running or ws._occupied: out = "process"
	ws.apply(_window("shell"))
	if ws._machine != null: out = "the machine stayed"
	ws.set_state("errored")
	if not ws._fx.burning: out = "no smoke"
	ws.set_state("done")
	if ws._fx.burning: out = "smoke stays"
	var gone := _window("shell")
	gone["exited"] = true
	ws.apply(gone)
	if ws.screen._mode != TerminalScreen.CARRIER_LOST: out = "an exited pane has a carrier"
	ws.queue_free()
	return out

func test_phone_survives_whoever_holds_it() -> String:
	var p := DeskPhone.new()
	add_child(p)
	p.build(0)
	p.ring(true)
	var h := p.lift()
	if h == null or h.get_parent() != null: return "lift must give a handset without a parent"
	if p.ringing: return "it still rings"
	var hand := Node3D.new()
	add_child(hand)
	hand.position = Vector3(0.4, 1.0, 0.6)
	hand.add_child(h)
	for i in 5:
		await get_tree().process_frame
	var last := p._points[DeskPhone.LINKS - 1]
	if last.distance_to(p.to_local(h.to_global(Vector3(0, -0.134, -0.008)))) > 0.02: return "the cord does not follow"
	hand.free()
	p.hang_up()
	if not is_instance_valid(p._handset) or p._handset.get_parent() != p: return "no handset after its holder left"
	p.lift()
	for i in 5:
		await get_tree().process_frame
	if p._handset.get_parent() != p: return "a handset that nobody took is lost"
	p.hang_up()
	p.queue_free()
	return ""

func test_deploy_and_fold_end_where_they_should() -> String:
	var ws := _station(_window())
	var at := ws.screen.position
	ws.deploy()
	ws._stop_moving()
	if ws.screen.position.distance_to(at) > 0.001 or ws._desk.position.y != 0.0: return "deploy leaves things in the air"
	for n: Node3D in ws._set.items:
		if n.scale.x < 0.1: return "a thing stayed small"
	ws.queue_free()
	return ""

func test_malformed_windows() -> String:
	for w: Dictionary in [{}, {"id": "m1", "agent": 7, "process": [], "kind": 3, "title": null}, {"id": "m2", "kind": "agent", "agent": {"subagents": [1, null, {"id": 4}], "state": "odd"}}]:
		var ws := _station(w)
		ws.screen.show_screen({"content": null, "cols": "x", "rows": -1, "cursor": [1]})
		ws.screen.show_screen({"content": "a", "cursor": "no"})
		await get_tree().process_frame
		ws.queue_free()
	return ""

func test_drones_of_one_agent_keep_apart() -> String:
	var ws := _station(_window())
	ws.set_subagents([{"id": "a", "name": "one", "state": "working"}, {"id": "b", "name": "two", "state": "working"}, {"id": "c", "name": "three", "state": "working"}])
	var all := ws._drones.values()
	var out := ""
	var close := 0
	for i in 400:
		for d: StationDrone in all:
			d._process(1.0 / 30.0)
		if i > 60:
			for a: int in 3:
				for b in range(a + 1, 3):
					if (all[a] as Node3D).position.distance_to((all[b] as Node3D).position) < 0.17: close += 1
	if close > 12: out = "they overlap in %d of 1020 looks" % close
	for d: StationDrone in all:
		if d.position.length() > 4.0: out = "one flew away"
	ws.set_subagents([{"id": "a", "name": "one", "state": "idle"}, {"id": "b", "name": "two", "state": "done"}, {"id": "c", "name": "three", "state": "idle"}])
	for i in 150:
		for d: StationDrone in all:
			d._process(1.0 / 30.0)
	for d: StationDrone in all:
		if d.position.distance_to(d.perch) > 0.03: out = "%s does not sit on its perch" % d.id
	ws.queue_free()
	return out

func test_a_prop_of_many_pieces_is_one_mesh() -> String:
	var a := StationKit.prop("chess_set") as MeshInstance3D
	var b := StationKit.prop("chess_set") as MeshInstance3D
	var out := ""
	if a.mesh != b.mesh: out = "not shared"
	if a.mesh.get_surface_count() > 4: out = "%d surfaces" % a.mesh.get_surface_count()
	if absf(a.mesh.get_aabb().position.y) > 0.01: out = "it does not stand on the ground"
	a.free()
	b.free()
	return out

func test_drones_leave_the_page_to_its_reader() -> String:
	var ws := _station(_window())
	ws.set_subagents([{"id": "a", "name": "one", "state": "working"}])
	var d := ws._drones["a"] as StationDrone
	Bus.terminal_opened.emit("t-agent")
	for i in 150:
		d._process(1.0 / 30.0)
	var out := ""
	if d.position.distance_to(d.perch) > 0.1: out = "it is not on its perch"
	if not ws.screen._reading: out = "the screen does not know that it is read"
	Bus.terminal_closed.emit("t-agent")
	for i in 60:
		d._process(1.0 / 30.0)
	if d.position.distance_to(d.perch) < 0.2: out = "it stays on its perch"
	ws.queue_free()
	return out

func test_deploy_keeps_hidden_what_a_machine_replaced() -> String:
	var ws := _station(_window("agent"))
	ws.apply(_window("process"))
	var hidden := ws._set.items.filter(func(n: Node3D) -> bool: return not n.visible)
	ws.deploy()
	ws._stop_moving()
	var out := ""
	for n: Node3D in hidden:
		if n.visible: out = "%s came back" % n.name
	for n: Node3D in ws._set.items:
		if not n in hidden and (not n.visible or n.scale.x < 0.05): out = "%s did not appear" % n.name
	ws.queue_free()
	return out
