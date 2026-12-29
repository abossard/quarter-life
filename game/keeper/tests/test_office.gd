extends Node
## The manager's office and what hangs in it, against a small world that changes.

var _level: Level
var _office: ManagerOffice

func _world(asks := "") -> void:
	Store.manager = {"mode": "builtin", "name": "Odile Marchetti", "pronouns": "she/her", "avatar": "business_female_02", "state": "idle", "voice": -1}
	var sessions := []
	for s: Array in [["s1", "api", ["ada", "bob"]], ["s2", "docs", ["cleo"]], ["s3", "dots", []]]:
		var windows := []
		for w: String in s[2]:
			windows.append({"id": w, "session": s[0], "title": w, "kind": "agent", "cols": 80, "rows": 24, "agent": {"name": w, "display_name": w.capitalize() + " Smith", "title": "Engineer", "pronouns": "", "state": "needs_input" if w == asks else "working", "harness": "claude", "state_since": 0, "subagents": []}})
		sessions.append({"id": s[0], "name": s[1], "label": s[1].capitalize(), "windows": windows})
	Store.apply_world({"rev": 1, "sessions": sessions})

func _open() -> ManagerOffice:
	var office := ManagerOffice.new()
	add_child(office)
	await office.build(FloorPlan.of(Store.sessions.values()))
	return office

func _close(office: Node) -> void:
	office.queue_free()
	Store.manager = {"mode": "off"}
	Store.apply_world({"rev": 0, "sessions": []})
	await get_tree().process_frame

func test_the_switchboard_lights_where_somebody_needs_you() -> String:
	_world()
	var office := await _open()
	var quiet: bool = ["s1", "s2", "s3"].any(func(s: String) -> bool: return office.switchboard.is_calling(s))
	_world("cleo")
	office.refresh()
	var lit := ["s1", "s2", "s3"].filter(func(s: String) -> bool: return office.switchboard.is_calling(s))
	await _close(office)
	if quiet: return "a lamp is lit although nobody needs you"
	return "" if lit == ["s2"] else "lit: %s" % [lit]

func test_everybody_has_a_plate() -> String:
	_world()
	var office := await _open()
	var out := ""
	if office.name_board.plates() < 3: out = "%d plates for three people" % office.name_board.plates()
	for w: String in ["ada", "bob", "cleo"]:
		if office.name_board.plate_of(w) == null: out = "%s has no plate" % w
	Store.agent("ada")["display_name"] = "Augusta King"
	office.refresh()
	await get_tree().create_timer(0.5).timeout     # the plate turns round
	var words := office.name_board.plate_of("ada").find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text)
	if not words.any(func(t: String) -> bool: return "AUGUSTA KING" in t.to_upper()): out = "a new name is not engraved: %s" % [words]
	if not words.any(func(t: String) -> bool: return "ada" in t.to_lower()): out = "the name in TUIOS is missing: %s" % [words]
	await _close(office)
	return out

func test_the_model_has_light_where_there_is_work() -> String:
	_world()
	var office := await _open()
	var lit := office.model.rooms_lit()
	await _close(office)
	return "" if lit == 2 else "%s rooms with light, two have work" % lit

func test_nobody_is_in_when_the_manager_is_off() -> String:
	_world()
	var office := await _open()
	var out := ""
	if office._away.visible: out = "the card hangs there although somebody is in"
	Store.manager = {"mode": "off"}
	Bus.manager_changed.emit(Store.manager)
	if not office._away.visible or office._open_sign.emission_energy_multiplier > 0.0: out = "no word about when somebody will be back"
	await _close(office)
	return out

## Every place where the manager goes is a place where one can stand.
func test_the_spots_are_free() -> String:
	_world()
	var office := await _open()
	var out := ""
	for id: String in ManagerOffice.SPOTS:
		var at := office.spot(id).origin
		if not ManagerOffice.holds(at): out = "%s is not in the office" % id
		for o: Array in office.obstacles():
			var p := (o[2] as Basis).inverse() * (at - (o[0] as Vector3))
			var half: Vector2 = (o[1] as Vector2) * 0.5 + Vector2.ONE * 0.22
			if absf(p.x) < half.x and absf(p.z) < half.y:
				out = "%s lies in something at %s" % [id, o[0]]
	await _close(office)
	return out

func test_the_board_grows_with_the_people() -> String:
	for q: Array in [[0, Vector2i(2, 6)], [12, Vector2i(2, 6)], [13, Vector2i(2, 8)], [17, Vector2i(3, 9)], [400, Vector2i(3, 9)]]:
		if NameBoard.grid(q[0]) != q[1]:
			return "%d people get %s" % [q[0], NameBoard.grid(q[0])]
		if NameBoard.grid(q[0]).x * NameBoard.grid(q[0]).y < mini(q[0], NameBoard.MOST):
			return "%d people have no room" % q[0]
	return ""
