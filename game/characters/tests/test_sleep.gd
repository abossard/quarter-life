extends Node
## Who sleeps, how it looks on the bones, and that everything wakes them.

const LONG := 3600000.0

func _worker(id: String, state := "idle", x := 0.0) -> Character:
	Character.always_animate = true
	Engine.time_scale = 1.0
	var ws: Workstation = Workstation.new()
	add_child(ws)
	ws.position.x = x
	ws.setup({"id": id}, Color.ORANGE)
	var c := CharacterFactory.create({"id": id, "agent": {"name": id, "state": state, "avatar": "medical_male_01", "state_since": Store.now_ms() - LONG}})
	add_child(c)
	c.assign(ws)
	return c

func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()

func _done(c: Character) -> void:
	for n: Node in [c.station, c]:
		if is_instance_valid(n):
			n.queue_free()
	Engine.time_scale = 1.0
	await get_tree().process_frame

func _blink(c: Character) -> float:
	return c.face._now["blink_l"]

## Where bones are after all modifiers: a skeleton shows that only at this moment.
func _watch(c: Character, bones: Array[String]) -> Dictionary:
	var at := {}
	c.sleep.modification_processed.connect(func() -> void:
		for b in bones:
			at[b] = c.skeleton.global_transform * c.skeleton.get_bone_global_pose(c.skeleton.find_bone("Bip01 " + b)).origin)
	return at

func test_already_asleep_when_you_arrive() -> String:
	var c := _worker("early bird")
	await _run(0.5)
	var out := ""
	if not c.asleep or not People.sleeps("early bird"):
		out = "is awake"
	elif c.sleep.depth() < 1.0 or _blink(c) < 0.95:
		out = "only half asleep: %.2f, eyes %.2f" % [c.sleep.depth(), _blink(c)]
	await _done(c)
	if out == "" and People.sleeps("early bird"):
		out = "still sleeps after leaving the keep"
	return out

func test_yawns_and_nods_before_sleep() -> String:
	var c := _worker("tired", "working")
	await _run(0.5)
	var fell := [0]
	c.fell_asleep.connect(func() -> void: fell[0] += 1)
	c.apply({"name": "tired", "state": "idle", "state_since": Store.now_ms() - LONG})
	Engine.time_scale = 3.0
	await _run(4.0)
	var out := "" if not c.asleep else "drops like a stone"
	var nodded := false
	var t := 0.0
	while not c.asleep and t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		nodded = nodded or c.sleep.nodding()
	if out == "" and not c.asleep: out = "never sleeps"
	if out == "" and not nodded: out = "does not nod off"
	if out == "" and fell[0] != 1: out = "fell asleep %d times" % fell[0]
	await _done(c)
	return out

func test_the_busy_never_sleep() -> String:
	var out := ""
	var busy: Array[Character] = []
	for state: String in ["working", "needs_input", "errored", "limit_reached", "unknown"]:
		busy.append(_worker("busy " + state, state, busy.size() * 5.0))
	Engine.time_scale = 6.0
	await _run(20.0)
	for c in busy:
		if c.asleep or c.sleep.nodding():
			out = c.state + " sleeps"
		await _done(c)
	if out != "":
		return out
	for agent: Dictionary in [{"state": "done", "finished_unread": true}, {"state": "idle", "queued": 2}]:
		agent.merge({"name": "x", "state_since": Store.now_ms() - LONG})
		if People.is_asleep(agent):
			return "%s sleeps" % agent
	return ""

func test_everything_wakes_them() -> String:
	var ways := {
		"phone": func(c: Character) -> void: c.pick_up_phone(),
		"walk": func(c: Character) -> void: c.walk_to(Transform3D(Basis.IDENTITY, c.station.position + Vector3(2.0, 0, 2.0))),
		"seat": func(c: Character) -> void: c.take_seat(),
		"speech": func(c: Character) -> void: c.speak(null, [[0, 10, 1.0], [900, 0, 1.0]]),
		"listening": func(c: Character) -> void: c.listen(true),
		"wave": func(c: Character) -> void: c.gesture("wave"),
		"nod": func(c: Character) -> void: c.gesture("nod"),
		"clip": func(c: Character) -> void: c.play_once(&"clap"),
		"work": func(c: Character) -> void: c.apply({"name": "x", "state": "working", "state_since": Store.now_ms()}),
		"trouble": func(c: Character) -> void: c.apply({"name": "x", "state": "errored", "state_since": Store.now_ms()}),
		"question": func(c: Character) -> void: c.apply({"name": "x", "state": "needs_input", "state_since": Store.now_ms()}),
		"task": func(c: Character) -> void: c.apply({"name": "x", "state": "idle", "queued": 1, "state_since": Store.now_ms() - LONG}),
		"mail": func(c: Character) -> void: c.apply({"name": "x", "state": "idle", "unread": 1, "state_since": Store.now_ms() - LONG}),
		"bell": func(c: Character) -> void: c.station.phone.ring(true),
	}
	var out := ""
	var woke := {}
	var all := {}
	for way: String in ways:
		var c := _worker("woken by " + way, "idle", all.size() * 6.0)
		all[way] = c
		woke[way] = 0
		c.woke_up.connect(func() -> void: woke[way] += 1)
	await _run(0.3)
	for way: String in ways:
		if not (all[way] as Character).asleep:
			out = way + ": was awake already"
		(ways[way] as Callable).call(all[way])
	await _run(1.6)
	for way: String in ways:
		var c: Character = all[way]
		if c.asleep or woke[way] != 1:
			out = way + ": sleeps on"
		elif c.sleep.depth() > 0.0 or c.face.sleep > 0.0 or c.face.jaw > 0.05:
			out = way + ": wakes only by half"
		elif People.sleeps(c.window_id):
			out = way + ": is still on the list"
	if not all["phone"].on_phone or all["phone"]._handset == null:
		out = "phone: no handset"
	if not all["wave"].mixer.upper_clip in [&"wave_a", &"wave_b"]:
		out = "wave: %s" % all["wave"].mixer.upper_clip
	Engine.time_scale = 2.0
	await _run(12.0)
	var walker: Character = all["walk"]
	if walker.global_position.distance_to(walker.station.position + Vector3(2.0, 0, 2.0)) > 0.05:
		out = "walk: got to %s" % walker.global_position
	if all["speech"].face.talking():
		out = "speech: talks on"
	if all["work"].rig.tap_goal < 1.0 and not all["work"].mixer.base_clip.begins_with("sit"):
		out = "work: does nothing"
	for way: String in ways:
		if (all[way] as Character).asleep:
			out = way + ": back to sleep at once"
		await _done(all[way])
	return out

func test_goes_to_the_desk_to_sleep() -> String:
	var c := _worker("walker", "idle")
	await _run(0.2)
	c.walk_to(Transform3D(Basis.IDENTITY, Vector3(1.2, 0, 2.2)))
	Engine.time_scale = 2.0
	await _run(8.0)
	var stood := c.posture == Character.Posture.STANDING and not c.asleep
	c.behaviour._up_until = 0.0
	c.return_to_station()
	Engine.time_scale = 3.0
	var t := 0.0
	while not c.asleep and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	var out := ""
	if not stood: out = "sleeps on their feet"
	elif not c.asleep or c.posture != Character.Posture.SEATED: out = "does not come back to sleep"
	await _done(c)
	return out

## The head, the hands and the back are where the pose says, clear of the desk.
func test_poses_fit_the_desk() -> String:
	for avatar: String in ["medical_male_01", "female_adult_05"]:
		for pose: String in CharacterSleep.POSES:
			var c := _worker("%s %s" % [avatar, pose])
			await _run(0.1)
			c.sleep.pose = pose
			c.sleep._solved = false
			var bones := _watch(c, ["L Hand", "L Forearm", "L Finger2", "L Finger22", "R Hand", "R Forearm", "R Finger2", "R Finger22"])
			await _run(0.4)
			var top := c.station.global_position.y + DeskSet.TOP
			var head := c.head_position()
			var out := ""
			if bones.size() != 8:
				out = "sees no bones"
			for bone: String in bones:
				var p: Vector3 = bones[bone]
				if p.z < c.station.global_position.z and p.y < top + 0.005 and p.y > top - 0.3:
					out = "%s is in the desk at %s" % [bone, p]
			if pose == "arms" and (head.y > top + 0.35 or head.z > c.station.global_position.z + 0.1):
				out = "the head is not on the desk: %s" % head
			if pose != "arms" and head.y < top + 0.25:
				out = "the head hangs at %.2f" % head.y
			await _done(c)
			if out != "":
				return "%s, %s: %s" % [avatar, pose, out]
	return ""

func test_a_wheelchair_wants_upright_poses() -> String:
	var c := _worker("wheels", "working")
	c.sleep.upright = true
	for i in 12:
		c.sleep._seed = i
		c.sleep.lie_down(c, true)
		if not c.sleep.pose in CharacterSleep.UPRIGHT:
			await _done(c)
			return c.sleep.pose
	await _done(c)
	return ""

func test_they_breathe() -> String:
	var c := _worker("breather")
	await _run(0.3)
	var bones := _watch(c, ["L UpperArm"])
	Engine.time_scale = 2.0
	await get_tree().process_frame
	var low := INF
	var high := -INF
	var t := 0.0
	while t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var y: float = bones["L UpperArm"].y
		low = minf(low, y)
		high = maxf(high, y)
	await _done(c)
	return "" if high - low > 0.003 and high - low < 0.05 else "the shoulders move %.4f m" % (high - low)
