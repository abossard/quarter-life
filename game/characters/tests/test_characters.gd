extends Node
## Behaviour of people, checked on the bones and without a screen.

const StationMock := preload("res://characters/dev/mock_station.gd")

func _person(id: String, state := "idle", at := Vector3.ZERO, seated := false) -> Character:
	Character.always_animate = true
	var c := CharacterFactory.create({"id": id, "agent": {"name": id, "state": state, "avatar": "medical_male_01", "harness": "claude-code"}})
	add_child(c)
	c.global_position = at
	if seated:
		var ws: Workstation = StationMock.new()
		add_child(ws)
		ws.global_position = at
		ws.setup({"id": id}, Color.ORANGE)
		c.assign(ws)
	return c

func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()

func _done(nodes: Array) -> void:
	for n: Node in nodes:
		if is_instance_valid(n):
			n.queue_free()
	Engine.time_scale = 1.0
	await get_tree().process_frame

func test_roster_is_complete() -> String:
	var count := {}
	for e: Dictionary in Cast.roster():
		if not ResourceLoader.exists(Cast.scene_path(e["id"])):
			return "no avatar " + e["id"]
		if not e["gender"] in ["m", "f"]:
			return "gender of " + e["id"]
		for h: String in e["harness"]:
			count[h] = count.get(h, 0) + 1
		if (e["harness"] as Array).is_empty():
			count["*"] = count.get("*", 0) + 1
	for h: String in ["claude-code", "codex", "gemini-cli", "cursor-agent", "opencode", "copilot", "aider", "*"]:
		if count.get(h, 0) < 2:
			return "too few looks for " + h
	return ""

func test_avatar_choice_is_stable() -> String:
	var w := {"id": "w1", "agent": {"harness": "something-new"}}
	if Cast.avatar_for(w) != Cast.avatar_for(w):
		return "changes"
	return "" if Cast.avatar_for({"id": "w2", "agent": {"harness": "codex"}}).begins_with("construction") else "codex wears no hard hat"

func test_clips_have_every_bone() -> String:
	for g: String in ["m", "f"]:
		var lib := Cast.clips(g)
		for n in lib.get_animation_list():
			if lib.get_animation(n).get_track_count() < 53:
				return "%s/%s has %d tracks" % [g, n, lib.get_animation(n).get_track_count()]
	return ""

func test_walk_arrives_and_turns() -> String:
	var c := _person("walker")
	await _run(0.2)
	var hits := [0]
	c.arrived.connect(func() -> void: hits[0] += 1)
	var target := Transform3D(Basis(Vector3.UP, 1.2), Vector3(2.0, 0, -1.5))
	c.walk_to(target)
	await _run(7.0)
	var out := ""
	if hits[0] != 1:
		out = "arrived %d times" % hits[0]
	elif c.global_position.distance_to(target.origin) > 0.05:
		out = "stands at %s" % c.global_position
	elif absf(wrapf(c.global_rotation.y - 1.2, -PI, PI)) > 0.05:
		out = "heading %.2f" % c.global_rotation.y
	await _done([c])
	return out

func test_a_pause_stops_everybody() -> String:
	var c := _person("paused", "idle", Vector3(0, 0, -20))
	await _run(0.2)
	c.walk_to(Transform3D(Basis.IDENTITY, Vector3(0, 0, -26)))
	await _run(1.5)
	c.process_mode = Node.PROCESS_MODE_DISABLED
	var at := c.global_position
	await _run(1.0)
	var bad := "" if c.global_position.is_equal_approx(at) else "slides on in a pause"
	c.process_mode = Node.PROCESS_MODE_INHERIT
	await _run(6.0)
	if bad == "" and c.global_position.distance_to(Vector3(0, 0, -26)) > 0.05:
		bad = "does not walk on afterwards"
	await _done([c])
	return bad

func test_feet_do_not_slide() -> String:
	var c := _person("strider")
	c.walk_to(Transform3D(Basis.IDENTITY, Vector3(0, 0, -6)))
	await _run(1.4)
	var foot := c.skeleton.find_bone("Bip01 L Toe0")
	var last := Vector3.INF
	var slide := 0.0
	var planted := 0.0
	var t := 0.0
	while t < 2.2:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		var p: Vector3 = c.skeleton.global_transform * c.skeleton.get_bone_global_pose(foot).origin
		if last != Vector3.INF and p.y < 0.022 and last.y < 0.022:
			slide += Vector2(p.x - last.x, p.z - last.z).length()
			planted += dt
		last = p
	await _done([c])
	if planted < 0.2:
		return "never planted"
	return "" if slide / planted < 0.45 else "a planted foot slides at %.2f m/s" % (slide / planted)

func test_seated_hands_reach_the_keys() -> String:
	var c := _person("typist", "working", Vector3(5, 0, 0), true)
	await _run(2.5)
	var out := ""
	for side: String in ["L", "R"]:
		var tip: Vector3 = c.skeleton.global_transform * c.skeleton.get_node("Tips" + side).get_child(0).position if c.skeleton.has_node("Tips" + side) else Vector3.ZERO
		if tip == Vector3.ZERO:
			var b := BoneAttachment3D.new()
			b.bone_name = "Bip01 %s Finger22" % side
			b.name = "Tips" + side
			c.skeleton.add_child(b)
			await _run(0.1)
			tip = b.global_position
		var keys := c.station.to_global(Vector3(0, 0.775, 0.09))
		if absf(tip.y - keys.y) > 0.03 or absf(tip.z - keys.z) > 0.09 or absf(tip.x - keys.x) > 0.22:
			out = "%s finger at %s, keys at %s" % [side, tip, keys]
	var w := c.station
	await _done([c, w])
	return out

func test_phone_call() -> String:
	var c := _person("caller", "working", Vector3(8, 0, 0), true)
	await _run(1.0)
	await c.pick_up_phone()
	await _run(1.0)
	var out := ""
	var ear: Vector3 = c._crown.global_transform * Cast.handset_in_head(c.gender) * Vector3(0, 0.08, 0)
	var piece: Vector3 = c._handset.global_transform * Vector3(0, 0.08, 0)
	if ear.distance_to(piece) > 0.03:
		out = "handset is %.2f m off the ear" % ear.distance_to(piece)
	var said := [0]
	c.speech_finished.connect(func() -> void: said[0] += 1)
	c.speak(null, [[0, 1, 1.0], [200, 10, 1.0], [600, 13, 1.0], [900, 0, 0.0]], "phone")
	await _run(0.5)
	if c.face.loudness() < 0.5:
		out = "the mouth stays shut: %.2f" % c.face.loudness()
	await _run(0.8)
	if said[0] != 1:
		out = "speech finished %d times" % said[0]
	await c.hang_up_phone()
	if c.on_phone or c._handset != null:
		out = "still holds the handset"
	await _run(2.0)
	if c.behaviour.look_target(null) == null:
		out = "does not go back to work"
	var w := c.station
	await _done([c, w])
	return out

func test_stands_up_when_it_needs_you_and_sits_down_again() -> String:
	var c := _person("asker", "working", Vector3(12, 0, 0), true)
	await _run(0.5)
	c.apply({"name": "asker", "state": "needs_input"})
	await _run(9.0)
	var out := ""
	if c.posture != Character.Posture.STANDING:
		out = "does not stand: %d" % c.posture
	elif c.global_position.distance_to(c.station.stand.global_position) > 0.1:
		out = "stands at %s" % c.global_position
	c.apply({"name": "asker", "state": "working"})
	await _run(9.0)
	if out == "" and c.posture != Character.Posture.SEATED:
		out = "does not sit: %d" % c.posture
	elif out == "" and c.global_position.distance_to(c.station.seat.global_position) > 0.03:
		out = "sits at %s" % c.global_position
	var w := c.station
	await _done([c, w])
	return out

func test_states_look_as_designed() -> String:
	var want := {"working": Character.Posture.SEATED, "limit_reached": Character.Posture.SEATED, "unknown": Character.Posture.SEATED,
		"needs_input": Character.Posture.STANDING, "errored": Character.Posture.STANDING, "done": Character.Posture.STANDING}
	var people := []
	var x := 20.0
	for s: String in want:
		var c := _person("s_" + s, "idle", Vector3(x, 0, 0), true)
		people.append(c)
		x += 4.0
	await _run(0.5)
	for i in people.size():
		people[i].apply({"name": "x", "state": want.keys()[i], "avatar": "medical_male_01"})
	await _run(8.0)
	var out := ""
	for i in people.size():
		var c: Character = people[i]
		if c.posture != want[c.state]:
			out = "%s has posture %d" % [c.state, c.posture]
	if not (people[1] as Character)._held.has("headphones"):
		out = "no headphones at the limit"
	if (people[0] as Character)._held.size() > 0:
		out = "a busy person holds something"
	var stations := people.map(func(c: Character) -> Node: return c.station)
	await _done(people + stations)
	return out

## Whoever needs you sees you coming, whatever they were at.
func test_turns_to_you_when_you_come() -> String:
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(60, 1.7, 200)
	cam.make_current()
	var c := _person("caller", "needs_input", Vector3(60, 0, 60), true)
	await _run(9.0)
	cam.global_position = Vector3(66, 1.7, 60)
	await _run(2.5)
	var to := cam.global_position - c.global_position
	var off := absf(wrapf(atan2(-to.x, -to.z) - c.global_rotation.y, -PI, PI))
	await _done([c, c.station, cam])
	return "" if off < 0.3 else "still faces %.0f degrees away" % rad_to_deg(off)

func test_nobody_sits_on_air() -> String:
	var c := _person("homeless", "working", Vector3(50, 0, 0))
	await _run(3.0)
	var out := "" if c.head_position().y > 1.5 else "the head is at %.2f" % c.head_position().y
	await _done([c])
	return out

func test_gestures_exist() -> String:
	var c := _person("mime", "idle", Vector3(54, 0, 0))
	await _run(0.2)
	var out := ""
	for id: String in ["wave", "shrug", "cheer", "clap", "laugh", "point", "angry", "think", "yawn", "stretch", "dance"]:
		c.gesture(id)
		if c.mixer.base_clip in [&"idle_a", &"idle_b", &"idle_c"]:
			out = "%s does nothing" % id
		await _run(0.4)
	c.gesture("nod")
	if c.rig.nod_time > 0.1:
		out = "no nod"
	await _done([c])
	return out

func test_hanging_up_at_once() -> String:
	var c := _person("hasty", "working", Vector3(60, 0, 0), true)
	await _run(0.5)
	c.pick_up_phone()
	await _run(0.3)
	await c.hang_up_phone()
	await _run(2.0)
	var out := ""
	if c.on_phone or c._handset != null or c.rig.reach_goal > 0.0 or c.rig.ear_goal > 0.0:
		out = "still busy with the phone"
	elif c.rig.tap_goal < 1.0:
		out = "does not type again"
	var w := c.station
	await _done([c, w])
	return out

func test_hand_reaches_the_phone() -> String:
	for avatar: String in ["medical_male_01", "business_female_02"]:
		var ws: Workstation = StationMock.new()
		add_child(ws)
		ws.setup({"id": avatar}, Color.ORANGE)
		var c := CharacterFactory.create({"id": avatar, "agent": {"name": "x", "state": "working", "avatar": avatar}})
		add_child(c)
		c.assign(ws)
		await _run(1.0)
		c.pick_up_phone()
		await _run(0.6)
		var palm: Vector3 = c.hand_socket().global_transform.orthonormalized() * c.rig.in_palm("R", Transform3D(Basis.IDENTITY, Vector3(0.085, 0.035, 0))).origin
		var gap := palm.distance_to(ws.phone.global_transform * Character.CRADLE.origin)
		await _done([c, ws])
		if gap > 0.13:
			return "%s stops %.2f m short" % [avatar, gap]
	return ""

func test_walks_round_a_corner() -> String:
	var region := NavigationRegion3D.new()
	var mesh := NavigationMesh.new()
	mesh.vertices = PackedVector3Array([Vector3(-0.6, 0, 0.6), Vector3(0.6, 0, 0.6), Vector3(0.6, 0, -4), Vector3(-0.6, 0, -4), Vector3(0.6, 0, -5.2), Vector3(-0.6, 0, -5.2), Vector3(6, 0, -4), Vector3(6, 0, -5.2)])
	mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	mesh.add_polygon(PackedInt32Array([3, 2, 4, 5]))
	mesh.add_polygon(PackedInt32Array([2, 6, 7, 4]))
	region.navigation_mesh = mesh
	add_child(region)
	var c := _person("guide", "idle", Vector3.ZERO)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _run(0.2)
	var hits := [0]
	c.arrived.connect(func() -> void: hits[0] += 1)
	c.walk_to(Transform3D(Basis.IDENTITY, Vector3(5.5, 0, -4.6)))
	var out := ""
	var t := 0.0
	while t < 12.0 and hits[0] == 0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var p := c.global_position
		if p.x > 0.75 and p.z > -3.85:
			out = "cuts the corner at %s" % p
	if hits[0] != 1:
		out = "does not arrive: %s" % c.global_position
	await _done([c, region])
	return out

func test_idle_people_chat() -> String:
	var a := _person("anna", "idle", Vector3(80, 0, 0))
	var b := _person("bert", "idle", Vector3(83, 0, 1))
	var met := false
	var spoke := {}
	var t := 0.0
	while t < 60.0 and spoke.size() < 2:
		await get_tree().process_frame
		t += get_process_delta_time()
		if a.behaviour._partner == b and b.behaviour._partner == a:
			met = true
			for c: Character in [a, b]:
				if c.face.murmuring:
					spoke[c] = true
	await _run(1.0)
	var out := ""
	var to_b := (b.global_position - a.global_position).normalized()
	if not met:
		out = "they never meet"
	elif spoke.size() < 2:
		out = "only one of them talks"
	elif a.global_position.distance_to(b.global_position) > 1.4 or a.global_position.distance_to(b.global_position) < 0.8:
		out = "they stand %.2f m apart" % a.global_position.distance_to(b.global_position)
	elif (-a.global_basis.z).dot(to_b) < 0.8 or (-b.global_basis.z).dot(-to_b) < 0.8:
		out = "they do not face each other"
	a.apply({"name": "anna", "state": "needs_input"})
	await _run(2.0)
	if out == "" and (b.behaviour._partner != null or b.face.murmuring or a.face.murmuring):
		out = "one is left talking"
	await _done([a, b])
	return out

## A call comes in while someone is up for a coffee: they come back, sit down and stay for the call.
func test_comes_back_to_the_desk() -> String:
	var c := _person("back", "idle", Vector3.ZERO, true)
	await _run(0.3)
	c.walk_to(Transform3D(Basis.IDENTITY, Vector3(2.5, 0, 2.5)))
	await _run(6.0)
	c.return_to_station()
	await _run(1.5)
	Engine.time_scale = 2.0
	var bad := "" if await c.take_seat() else "did not sit down"
	if bad == "" and c.posture != Character.Posture.SEATED:
		bad = "sat down and got up"
	await c.pick_up_phone()
	if bad == "" and (not c.on_phone or c.posture != Character.Posture.SEATED or c._handset_mine):
		bad = "does not take the call at the desk"
	await _done([c, c.station])
	return bad

## The call that they were called back for never comes: they take up what they were doing.
func test_called_back_for_nothing() -> String:
	var c := _person("nothing", "needs_input", Vector3.ZERO, true)
	Engine.time_scale = 2.0
	await _run(7.0)
	var bad := "" if c.posture == Character.Posture.STANDING else "does not stand up to begin with"
	if not await c.take_seat():
		bad = "did not sit down"
	await _run(7.0)
	if bad == "" and c.posture != Character.Posture.STANDING:
		bad = "stays in the chair"
	await _done([c, c.station])
	return bad

## Someone who loses the desk in the middle of a call leaves the handset there, and still walks out.
func test_leaves_without_the_handset() -> String:
	var bad := ""
	for gone: bool in [false, true]:
		var c := _person("leaver", "working", Vector3.ZERO, true)
		var ws := c.station
		await _run(0.3)
		await c.pick_up_phone()
		c.hang_up_phone()
		c.station = null
		if gone:
			ws.free()
		await _run(1.5)
		if c._handset or c.on_phone or c.hand_socket().get_child_count() > 0:
			bad = "still holds the handset"
		elif not gone and ws.phone.get("_handset").get_parent() != ws.phone:
			bad = "the handset is not back on the cradle"
		c.walk_to(Transform3D(Basis.IDENTITY, Vector3(0, 0, 3)))
		await _run(7.0)
		if bad == "" and c.global_position.distance_to(Vector3(0, 0, 3)) > 0.1:
			bad = "is stuck at %s" % c.global_position
		await _done([c] if gone else [c, ws])
	return bad
